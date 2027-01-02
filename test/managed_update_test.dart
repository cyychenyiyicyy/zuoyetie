import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zuoyetie/data/plugins/plugin_archive.dart';
import 'package:zuoyetie/data/plugins/plugin_storage_native.dart';
import 'package:zuoyetie/data/repositories/central_control_repository.dart';
import 'package:zuoyetie/data/update_handoff.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';

Uint8List _buildStoredMortiseZip(Map<String, String> entries) {
  final body = BytesBuilder(copy: false);
  final central = BytesBuilder(copy: false);
  var count = 0;
  for (final e in entries.entries) {
    final nameBytes = Uint8List.fromList(utf8.encode(e.key));
    final data = Uint8List.fromList(utf8.encode(e.value));
    final checksum = PluginArchive.crc32(data);
    final localOffset = body.length;
    final lh = ByteData(30);
    lh.setUint32(0, 0x04034b50, Endian.little);
    lh.setUint16(4, 20, Endian.little);
    lh.setUint16(12, 33, Endian.little);
    lh.setUint32(14, checksum, Endian.little);
    lh.setUint32(18, data.length, Endian.little);
    lh.setUint32(22, data.length, Endian.little);
    lh.setUint16(26, nameBytes.length, Endian.little);
    final lhBytes = lh.buffer.asUint8List();
    body.add(lhBytes);
    body.add(nameBytes);
    body.add(data);
    final ch = ByteData(46);
    ch.setUint32(0, 0x02014b50, Endian.little);
    ch.setUint16(4, 20, Endian.little);
    final chBytes = ch.buffer.asUint8List();
    chBytes.setRange(6, 30, lhBytes, 4);
    ch.setUint32(42, localOffset, Endian.little);
    central.add(chBytes);
    central.add(nameBytes);
    count++;
  }
  final cdOffset = body.length;
  final cdBytes = central.takeBytes();
  body.add(cdBytes);
  final eocd = ByteData(22);
  eocd.setUint32(0, 0x06054b50, Endian.little);
  eocd.setUint16(8, count, Endian.little);
  eocd.setUint16(10, count, Endian.little);
  eocd.setUint32(12, cdBytes.length, Endian.little);
  eocd.setUint32(16, cdOffset, Endian.little);
  body.add(eocd.buffer.asUint8List());
  return body.takeBytes();
}

void main() {
  test('plugin bundles stay inside the configured server path', () async {
    var requests = 0;
    final repo = CentralControlRepository(
      client: MockClient((request) async {
        requests++;
        expect(
          request.url.path,
          '/campus/app/api/v1/device/plugins/demo/bundle',
        );
        expect(request.followRedirects, isFalse);
        return http.Response('{"id":"demo"}', 200);
      }),
    );
    const cfg = CentralControlConfig(
      serverUrl: 'https://example.org/campus/app/',
    );
    const path = '/api/v1/device/plugins/demo/bundle';
    expect((await repo.downloadPluginBundle(cfg, path))['id'], 'demo');
    for (final bad in [
      'https://other.example/campus/app$path',
      'https://example.org$path',
      '$path?other=1',
      '/api/v1/device/plugins/../bundle',
    ]) {
      await expectLater(repo.downloadPluginBundle(cfg, bad), throwsException);
    }
    expect(requests, 1);
  });

  test(
    'class plugin push downloads, verifies and installs behind a reverse proxy',
    () async {
      final dir = await Directory.systemTemp.createTemp('zyt-push-');
      final process = await Process.start('node', [
        '--input-type=module',
        '-e',
        r"""
import {createApp} from './companions/server/server.mjs';
import {once} from 'node:events';
const server=createApp({DATA_DIR:process.argv[1],PUBLIC_BASE_URL:'http://localhost/school/board'});
server.listen(0,'127.0.0.1');
await once(server,'listening');
const base='http://127.0.0.1:'+server.address().port+'/school/board';
let cookie='';
async function post(path,body){
 const res=await fetch(base+'/api/v1/'+path,{method:'POST',headers:{cookie,'content-type':'application/json'},body:JSON.stringify(body)});
 if(!res.ok)throw Error(path+' '+res.status);
 cookie=res.headers.get('set-cookie')?.split(';')[0]||cookie;
 return res.json();
}
await post('admin/setup',{orgName:'Test',username:'admin',password:'test-password',initialClasses:[{name:'Test',enrollCode:'ENROLL11'}]});
const dev=await post('enroll/class',{enrollCode:'ENROLL11',platform:'windows',machineId:'TEST',deviceName:'Test'});
const {crc32} = await import('node:zlib');
function zipStored(entries){
 const body=[],index=[]; let offset=0;
 for(const [name,content] of Object.entries(entries)){
  const fn=Buffer.from(name,'ascii'), data=Buffer.from(content,'utf8');
  const h=Buffer.alloc(30); h.writeUInt32LE(0x04034b50,0); h.writeUInt16LE(20,4); h.writeUInt16LE(33,12);
  h.writeUInt32LE(crc32(data),14); h.writeUInt32LE(data.length,18); h.writeUInt32LE(data.length,22); h.writeUInt16LE(fn.length,26);
  const c=Buffer.alloc(46); c.writeUInt32LE(0x02014b50,0); c.writeUInt16LE(20,4); h.copy(c,6,4); c.writeUInt32LE(offset,42);
  index.push(c,fn); body.push(h,fn,data); offset+=h.length+fn.length+data.length;
 }
 const d=Buffer.concat(index), e=Buffer.alloc(22);
 e.writeUInt32LE(0x06054b50,0); e.writeUInt16LE(Object.keys(entries).length,8); e.writeUInt16LE(Object.keys(entries).length,10);
 e.writeUInt32LE(d.length,12); e.writeUInt32LE(offset,16);
 return Buffer.concat([...body,d,e]);
}
const code='managed.mortise-countdown';
const pkg=zipStored({'manifest.json':JSON.stringify({id:code,version:'1.0.0',permissions:['theme:write'],theme:{title:'倒计时主题',accent:'#0F766E'}})});
const up=await fetch(base+'/api/v1/admin/plugins/upload-mortise',{method:'POST',headers:{cookie,'content-type':'application/octet-stream'},body:pkg});
if(!up.ok)throw Error('upload-mortise '+up.status);
const classes=await (await fetch(base+'/api/v1/admin/classes',{headers:{cookie}})).json();
console.log(JSON.stringify({base,token:dev.deviceToken,id:dev.deviceId}));
process.stdin.once('data',async()=>{
 const response=await fetch(base+'/api/v1/admin/plugins/'+code+'/assignments',{method:'PUT',headers:{cookie,'content-type':'application/json'},body:JSON.stringify({assignments:[{scope:'class',targetId:classes[0].id,mode:'required'}]})});
 if(!response.ok)throw Error('assignment '+response.status);
});
process.stdin.once('end',()=>process.exit(0));
""",
        dir.path,
      ]);
      addTearDown(() async {
        await process.stdin.close();
        await process.exitCode;
        await dir.delete(recursive: true);
      });
      final line = await process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first;
      final session = jsonDecode(line) as Map<String, dynamic>;
      final cfg = CentralControlConfig(
        serverUrl: session['base'] as String,
        deviceId: session['id'] as String,
        deviceToken: session['token'] as String,
        enrolled: true,
      );
      final repo = CentralControlRepository();
      final stream = http.Client();
      addTearDown(stream.close);
      final events = repo.openEventStream(cfg, stream);
      await events
          .firstWhere((e) {
            if (e.event == 'hello' ||
                e.event == 'ready' ||
                e.event == 'connected') {
              process.stdin.writeln('assign');
            }
            return e.event == 'plugins';
          })
          .timeout(const Duration(seconds: 10));
      final snapshot = await repo.fetchDeviceState(cfg);
      final directive = snapshot.config.managedPlugins.single;
      expect(directive.id, 'managed.mortise-countdown');
      final bundle = await repo.downloadPluginBundle(
        snapshot.config,
        directive.downloadUrl,
      );
      final target = p.join(dir.path, 'client');
      final plugin = await installPluginFromBundle(
        target,
        bundle,
        bundleSha256: directive.sha256,
      );
      expect(plugin?.id, directive.id);
      expect(
        await verifyManagedPluginIntegrity(
          target,
          directive.id,
          directive.sha256,
        ),
        isTrue,
      );
    },
  );

  test('startup, idle, immediate, and overnight maintenance windows', () {
    const startup = CentralUpdateDirective();
    const idle = CentralUpdateDirective(timing: 'idle');
    const window = CentralUpdateDirective(timing: 'window');
    const immediate = CentralUpdateDirective(timing: 'immediate');
    final noon = DateTime(2026, 12, 19, 12);

    expect(startup.canInstall(noon, atStartup: true), isTrue);
    expect(startup.canInstall(noon, atStartup: false), isFalse);
    expect(startup.bypassesIdleWait, isFalse);

    // idle timing works at any time of day, still respecting idle detection
    expect(idle.canInstall(noon, atStartup: true), isTrue);
    expect(idle.canInstall(noon, atStartup: false), isTrue);
    expect(idle.bypassesIdleWait, isFalse);

    // immediate timing installs immediately without maintenance-window or idle wait
    expect(immediate.canInstall(noon, atStartup: true), isTrue);
    expect(immediate.canInstall(noon, atStartup: false), isTrue);
    expect(immediate.bypassesIdleWait, isTrue);

    expect(window.canInstall(noon, atStartup: true), isFalse);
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

    // Idle wait detector checks kBoardIdleRestartDelay (2 minutes)
    resetBoardInputForTest();
    expect(boardInUse, isFalse);
    expect(boardIdleRemaining(), Duration.zero);
    recordBoardInput();
    expect(boardInUse, isTrue);
    expect(boardIdleRemaining() > Duration.zero, isTrue);
    expect(boardIdleRemaining() <= kBoardIdleRestartDelay, isTrue);
    resetBoardInputForTest();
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

  test('managed plugin integrity check verifies Mortise bundle SHA-256 and rejects legacy bundles', () async {
    final tmp = await Directory.systemTemp.createTemp('zyt-plug-int-');
    addTearDown(() => tmp.delete(recursive: true));

    // Legacy non-Mortise bundle must be rejected in v2.1.0
    final legacyBundle = <String, dynamic>{
      'id': 'school.legacy',
      'version': '1.0.0',
      'hasNodeRuntime': false,
      'manifest': <String, dynamic>{
        'id': 'school.legacy',
        'name': 'Legacy',
        'version': '1.0.0',
        'permissions': <String>['dock:page'],
      },
      'files': <String, dynamic>{
        'manifest.json': '{"id":"school.legacy","name":"Legacy","version":"1.0.0"}',
      },
    };
    expect(await installPluginFromBundle(tmp.path, legacyBundle), isNull);

    // Valid Mortise managed bundle installs and passes integrity verification
    final mortiseBytes = _buildStoredMortiseZip({
      'manifest.json': jsonEncode({
        'id': 'school.demo',
        'version': '1.0.0',
        'permissions': ['theme:write'],
        'theme': {'title': 'Demo', 'accent': '#0F766E'},
      }),
    });
    final archiveDigest = (await Sha256().hash(mortiseBytes)).bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final manifest = <String, dynamic>{
      'schemaVersion': 3,
      'id': 'school.demo',
      'name': 'Demo',
      'version': '1.0.0',
      'permissions': <String>['theme:write'],
      'mortise': <String, dynamic>{
        'api': 1,
        'digest': archiveDigest,
        'permissions': <String>['theme:write'],
        'theme': <String, dynamic>{'title': 'Demo', 'accent': '#0F766E'},
      },
    };
    final files = <String, dynamic>{
      'package.mortise.b64': base64Encode(mortiseBytes),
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
    final sha = digest.bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final installed = await installPluginFromBundle(
      tmp.path,
      bundle,
      bundleSha256: sha,
    );
    expect(installed, isNotNull);
    expect(installed!.isMortise, isTrue);
    expect(
      await verifyManagedPluginIntegrity(tmp.path, 'school.demo', sha),
      isTrue,
    );
    // Tampering with an installed file must fail verification against signed sha
    final pkgFile = File(p.join(tmp.path, 'school.demo', 'package.mortise.b64'));
    await pkgFile.writeAsString('tampered');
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

  test(
    'CentralPolicy autoStart distinguishes unset null vs explicit true/false',
    () {
      final unset = CentralPolicy.fromJson(const <String, dynamic>{
        'theme': 'light',
      });
      expect(unset.autoStart, isNull);
      expect(unset.toJson().containsKey('autoStart'), isFalse);

      final enabled = CentralPolicy.fromJson(const <String, dynamic>{
        'autoStart': true,
      });
      expect(enabled.autoStart, isTrue);
      expect(enabled.toJson()['autoStart'], isTrue);

      final disabled = CentralPolicy.fromJson(const <String, dynamic>{
        'autoStart': false,
      });
      expect(disabled.autoStart, isFalse);
      expect(disabled.toJson()['autoStart'], isFalse);
    },
  );

  test(
    'prepareInstaller reports real helper error instead of Bad state: No element',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      if (!Platform.isWindows && !Platform.isLinux) return;
      final dir = await Directory.systemTemp.createTemp('zyt-handoff-err-');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final missing = p.join(
        dir.path,
        Platform.isWindows ? 'missing.zip' : 'missing.tar.gz',
      );
      Object? firstErr;
      try {
        await prepareInstaller(
          missing,
          sha256: '0' * 64,
          version: '2.0.1',
        );
      } catch (e) {
        firstErr = e;
      }
      expect(firstErr, isNotNull);
      expect(firstErr.toString(), isNot(contains('Bad state: No element')));
      expect(firstErr.toString(), isNot(contains('FormatException')));

      // Verify _handingOff lock resets cleanly after failure so retry works.
      Object? secondErr;
      try {
        await prepareInstaller(
          missing,
          sha256: '0' * 64,
          version: '2.0.1',
        );
      } catch (e) {
        secondErr = e;
      }
      expect(secondErr, isNotNull);
      expect(secondErr.toString(), isNot(contains('已有更新正在进行')));
      expect(secondErr.toString(), isNot(contains('Bad state: No element')));
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
