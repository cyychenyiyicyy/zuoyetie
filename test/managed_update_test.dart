import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zuoyetie/data/plugins/plugin_storage_native.dart';
import 'package:zuoyetie/data/repositories/central_control_repository.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';

void main() {
  test('startup and overnight maintenance windows', () {
    const startup = CentralUpdateDirective();
    const window = CentralUpdateDirective(timing: 'window');
    final noon = DateTime(2026, 12, 19, 12);
    expect(startup.canInstall(noon, atStartup: true), isTrue);
    expect(startup.canInstall(noon, atStartup: false), isFalse);
    expect(window.canInstall(noon, atStartup: true), isFalse);
    const immediate = CentralUpdateDirective(timing: 'immediate');
    expect(immediate.canInstall(noon, atStartup: true), isTrue);
    expect(immediate.canInstall(noon, atStartup: false), isFalse);
    expect(
      window.canInstall(DateTime(2026, 12, 19, 23), atStartup: false),
      isTrue,
    );
    expect(
      window.canInstall(DateTime(2026, 12, 19, 6), atStartup: false),
      isTrue,
    );
    expect(
      window.canInstall(DateTime(2026, 12, 19, 7), atStartup: false),
      isFalse,
    );
  });
  test(
    'Node signatures bind policy, announcements, permissions, asset and device',
    () async {
      final tmp = await Directory.systemTemp.createTemp('zyt-state-');
      final proc = await Process.run('node', [
        '--input-type=module',
        '-e',
        r"""
import {openDatabase,sha256Hex} from './companions/server/src/db.mjs';
import {createUpdateService} from './companions/server/src/updates.mjs';
const store=openDatabase(process.argv[1]);
const updates=createUpdateService(store,{notifyUpdatePolicyChanged(){}});
await updates.registerUploadedPackage({version:'2.1.0',platform:'linux',fileName:'app.tar.gz',buffer:Buffer.from('sample')});
updates.updatePolicy({mode:'latest',scope:'global'});
const update=updates.resolveForDevice({platform:'linux'});
const plugin={id:'demo',name:'test',version:'1',sha256:'a'.repeat(64),permissions:['dock:page'],hasNodeRuntime:false,allowNode:false,mode:'required',presetSettings:{},lockSettings:false,downloadUrl:'/api/v1/device/plugins/demo/bundle'};
plugin.signature=store.signing.sign('plugin:v2:'+JSON.stringify(plugin));
const state={serverTime:Date.now(),tokenHash:sha256Hex('token'),device:{id:'test'},signingPublicKey:store.signing.publicKeyBase64,
  policy:{allowNodePlugins:false},announcements:[{id:'a',text:'original'}],plugins:[plugin],update};
function sign(s){const signedState=JSON.stringify(s);return {signedState,stateSignature:store.signing.sign('state:v2:'+signedState)};}
const valid=sign(state);
const old=sign({...state,serverTime:Date.now()-86400000});
const badPlugin=sign({...state,plugins:[plugin,{...plugin,id:'broken'}]});
state.update.allowSkip=!state.update.allowSkip;
console.log(JSON.stringify({valid,old,badPlugin,badUpdate:sign(state),key:state.signingPublicKey}));
store.db.close();
""",
        tmp.path,
      ], stdoutEncoding: utf8);
      expect(proc.exitCode, 0, reason: proc.stderr.toString());
      final sample = jsonDecode(
        proc.stdout.toString().trim().split('\n').last,
      ) as Map<String, dynamic>;
      final valid = sample['valid'] as Map<String, dynamic>;
      Future<CentralDeviceStateSnapshot> parse(Map<String, dynamic> raw) =>
          CentralControlRepository.parseDeviceStatePayload(
            serverUrl: 'http://localhost',
            deviceToken: 'token',
            pinnedSigningPublicKey: sample['key'] as String,
            raw: raw,
          );
      final snap = await parse(valid);
      expect(snap.config.announcements.single.text, 'original');
      expect(
        snap.config.updateDirective.release!.assets.single.name,
        'app.tar.gz',
      );
      await expectLater(
        parse({...valid, 'stateSignature': ''}),
        throwsException,
      );
      for (final part in [
        'allowNodePlugins',
        'original',
        'dock:page',
        'app.tar.gz',
      ]) {
        await expectLater(
          parse({
            ...valid,
            'signedState': (valid['signedState'] as String).replaceFirst(
              part,
              'changed',
            ),
          }),
          throwsException,
        );
      }
      final disabled = await parse(sample['badUpdate'] as Map<String, dynamic>);
      expect(disabled.config.updateDirective.release, isNull);
      expect(disabled.rejections, isNotEmpty);
      expect(disabled.config.announcements.single.text, 'original');
      final partial = await parse(sample['badPlugin'] as Map<String, dynamic>);
      expect(partial.config.managedPlugins.single.id, 'demo');
      expect(partial.rejections.single, contains('broken'));
      await expectLater(
        parse(sample['old'] as Map<String, dynamic>),
        throwsException,
      );
      await expectLater(
        CentralControlRepository.parseDeviceStatePayload(
          serverUrl: 'http://localhost',
          deviceToken: 'token',
          pinnedSigningPublicKey: sample['key'] as String,
          previousServerTime:
              snap.config.lastSyncedAt + snap.config.serverClockOffsetMs,
          raw: valid,
        ),
        throwsException,
      );
    },
  );

  test('managed plugin integrity check verifies live files against server-signed bundle SHA-256', () async {
    final tmp = await Directory.systemTemp.createTemp('zyt-plug-int-');
    addTearDown(() => tmp.delete(recursive: true));
    final manifest = <String, dynamic>{
      'id': 'school.demo',
      'name': 'Demo',
      'version': '1.0.0',
      'permissions': <String>['dock:page'],
    };
    final files = <String, dynamic>{
      'manifest.json': jsonEncode(manifest),
      'runtime.mjs': 'console.log("ok");',
    };
    final bundle = <String, dynamic>{
      'id': 'school.demo',
      'version': '1.0.0',
      'hasNodeRuntime': false,
      'manifest': manifest,
      'files': files,
    };
    final coreJson = jsonEncode(bundle);
    final digest = await Sha256().hash(utf8.encode(coreJson));
    final sha = digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final installed = await installPluginFromBundle(
      tmp.path,
      bundle,
      bundleSha256: sha,
    );
    expect(installed, isNotNull);
    expect(
      await verifyManagedPluginIntegrity(tmp.path, 'school.demo', sha),
      isTrue,
    );
    // Tampering with an installed file must fail verification against signed sha
    final runtime = File(p.join(tmp.path, 'school.demo', 'runtime.mjs'));
    await runtime.writeAsString('console.log("tampered");');
    expect(
      await verifyManagedPluginIntegrity(tmp.path, 'school.demo', sha),
      isFalse,
    );
    // Re-install restores clean state, then injecting an unexpected file must fail
    await installPluginFromBundle(tmp.path, bundle, bundleSha256: sha);
    expect(
      await verifyManagedPluginIntegrity(tmp.path, 'school.demo', sha),
      isTrue,
    );
    await File(p.join(tmp.path, 'school.demo', 'extra.js')).writeAsString('x');
    expect(
      await verifyManagedPluginIntegrity(tmp.path, 'school.demo', sha),
      isFalse,
    );
  });

  test('CentralPolicy autoStart distinguishes unset null vs explicit true/false', () {
    final unset = CentralPolicy.fromJson(const <String, dynamic>{'theme': 'light'});
    expect(unset.autoStart, isNull);
    expect(unset.toJson().containsKey('autoStart'), isFalse);

    final enabled = CentralPolicy.fromJson(const <String, dynamic>{'autoStart': true});
    expect(enabled.autoStart, isTrue);
    expect(enabled.toJson()['autoStart'], isTrue);

    final disabled = CentralPolicy.fromJson(const <String, dynamic>{'autoStart': false});
    expect(disabled.autoStart, isFalse);
    expect(disabled.toJson()['autoStart'], isFalse);
  });
}
