import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:zuoyetie/data/repositories/signed_update_repository.dart';
import 'package:zuoyetie/domain/entities/update_manifest.dart';

void main() {
  group('SignedUpdateRepository', () {
    test(
      'builds canonical signature payload matching yitie sign.js contract',
      () {
        final manifest = SignedUpdateManifest.fromJson(<String, dynamic>{
          'version': '1.2.0',
          'hash': 'abc123',
          'parts': 2,
          'total': 1000,
          'size': 2000,
          'pageNames': <String>['p1.2.0_0.dat', 'p1.2.0_1.dat'],
          'shell': <String, dynamic>{
            'version': '1.2.0',
            'hash': 'sh1',
            'parts': 1,
          },
          'shellNames': <String>['s1.2.0.dat'],
        });

        final payload = manifest.canonicalSignaturePayload();
        expect(
          payload,
          startsWith('classtool-update-v1\n1.2.0\nabc123\n2\n1000\n2000\n'),
        );
        expect(payload, contains('shell:1.2.0:sh1:1\n'));
        expect(payload, contains('core:none\n'));
        expect(payload, contains('pageNames:p1.2.0_0.dat,p1.2.0_1.dat\n'));
      },
    );

    test('rejects missing or invalid Ed25519 signature', () async {
      final repo = SignedUpdateRepository();
      final unsigned = SignedUpdateManifest.fromJson(<String, dynamic>{
        'version': '1.2.0',
      });
      expect(await repo.verifyManifestSignature(unsigned), isFalse);

      final badSig = SignedUpdateManifest.fromJson(<String, dynamic>{
        'version': '1.2.0',
        'signature': <String, dynamic>{
          'alg': 'ed25519',
          'key': 'k1',
          'sig': 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==',
          'hash': 'bad',
        },
      });
      expect(await repo.verifyManifestSignature(badSig), isFalse);
    });

    test('compares semantic and pre-release versions properly', () {
      expect(
        SignedUpdateRepository.compareVersions('1.1.0', '1.0.9'),
        greaterThan(0),
      );
      expect(SignedUpdateRepository.compareVersions('1.0.0', '1.0.0'), 0);
      expect(
        SignedUpdateRepository.compareVersions('0.9.9', '1.0.0'),
        lessThan(0),
      );
      expect(
        SignedUpdateRepository.compareVersions('1.5.0', '1.5.0-beta.2'),
        greaterThan(0),
      );
      expect(
        SignedUpdateRepository.compareVersions('1.5.0-beta.2', '1.5.0-beta.1'),
        greaterThan(0),
      );
    });

    test('filters pre-releases unless includePreRelease is enabled and selects OS assets', () async {
      final releasesPayload = <Map<String, dynamic>>[
        <String, dynamic>{
          'tag_name': 'v10.0.0-beta.1',
          'prerelease': true,
          'draft': false,
          'html_url': 'https://github.com/cyychenyiyicyy/zuoyetie/releases/tag/v10.0.0-beta.1',
          'body': 'Beta preview build',
          'published_at': '2026-12-13T00:00:00Z',
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'zuoyetie_10.0.0-beta.1_amd64.deb',
              'size': 8000000,
              'browser_download_url': 'https://github.com/cyychenyiyicyy/zuoyetie/releases/download/v10.0.0-beta.1/zuoyetie_10.0.0-beta.1_amd64.deb',
            },
            <String, dynamic>{
              'name': 'Zuoyetie-10.0.0-beta.1-linux-x64.tar.gz.sha256',
              'browser_download_url':
                  'https://github.com/zyt/release.tar.gz.sha256',
            },
            {
              'name': 'Zuoyetie-10.0.0-beta.1-linux-x64.tar.gz',
              'size': 9000000,
              'browser_download_url': 'https://github.com/cyychenyiyicyy/zuoyetie/releases/download/v10.0.0-beta.1/Zuoyetie-10.0.0-beta.1-linux-x64.tar.gz',
            },
          ],
        },
        <String, dynamic>{
          'tag_name': 'v9.9.0',
          'prerelease': false,
          'draft': false,
          'html_url':
              'https://github.com/cyychenyiyicyy/zuoyetie/releases/tag/v9.9.0',
          'body': 'Stable release',
          'published_at': '2026-12-12T00:00:00Z',
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'Zuoyetie-9.9.0-windows-x64.zip',
              'size': 12000000,
              'browser_download_url': 'https://github.com/cyychenyiyicyy/zuoyetie/releases/download/v9.9.0/Zuoyetie-9.9.0-windows-x64.zip',
            },
            <String, dynamic>{
              'name': 'Zuoyetie-9.9.0-windows-x64.zip.sha256',
              'size': 96,
              'browser_download_url': 'https://github.com/cyychenyiyicyy/zuoyetie/releases/download/v9.9.0/Zuoyetie-9.9.0-windows-x64.zip.sha256',
            },
          ],
        },
      ];

      final client = MockClient((req) async {
        return http.Response(jsonEncode(releasesPayload), 200);
      });
      final repo = SignedUpdateRepository(client: client);

      final stable = await repo.checkForUpdates(
        includePreRelease: false,
        targetOs: 'windows',
      );
      expect(stable.hasUpdate, isTrue);
      expect(stable.isPreRelease, isFalse);
      expect(stable.latestVersion, '9.9.0');
      expect(stable.recommendedAsset?.name, 'Zuoyetie-9.9.0-windows-x64.zip');
      expect(stable.recommendedAsset?.sha256Url, endsWith('.sha256'));

      final preview = await repo.checkForUpdates(
        includePreRelease: true,
        targetOs: 'linux',
      );
      expect(preview.hasUpdate, isTrue);
      expect(preview.isPreRelease, isTrue);
      expect(preview.latestVersion, '10.0.0-beta.1');
      expect(preview.platformAssets, hasLength(1));
      expect(preview.recommendedAsset?.name, endsWith('.tar.gz'));
    });

    test('downloadReleaseAsset falls back across acceleration mirrors and verifies SHA-256', () async {
      final payloadBytes = utf8.encode('fake-installer-binary-content-v1.5.0');
      final digest = await Sha256().hash(payloadBytes);
      final hex = digest.bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();

      final signer = Ed25519();
      final pair = await signer.newKeyPair();
      final signature = await signer.sign(
        utf8.encode('release:v2:Zuoyetie-1.5.0-Setup-x64.exe:$hex'),
        keyPair: pair,
      );
      var signed = true;
      final requestedUrls = <String>[];
      final client = MockClient.streaming((req, _) async {
        requestedUrls.add(req.url.toString());
        if (req.url.toString().startsWith('https://bad-mirror.example/')) {
          return http.StreamedResponse(const Stream<List<int>>.empty(), 502);
        }
        if (req.url.toString().endsWith('.sig')) {
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(signed ? base64Encode(signature.bytes) : ''),
            ),
            200,
          );
        }
        if (req.url.toString().endsWith('.sha256')) {
          final body = utf8.encode('$hex  Zuoyetie-1.5.0-Setup-x64.exe\n');
          return http.StreamedResponse(
            Stream<List<int>>.value(body),
            200,
            contentLength: body.length,
          );
        }
        return http.StreamedResponse(
          Stream<List<int>>.value(payloadBytes),
          200,
          contentLength: payloadBytes.length,
          headers: const <String, String>{
            'content-type': 'application/octet-stream',
          },
        );
      });

      final repo = SignedUpdateRepository(
        client: client,
        releasePublicKey: base64Encode((await pair.extractPublicKey()).bytes),
      );
      final tmpDir = await Directory.systemTemp.createTemp(
        'zuoyetie_upd_test_',
      );
      addTearDown(() async {
        if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
      });

      final result = await repo.downloadReleaseAsset(
        asset: const UpdateReleaseAsset(
          name: 'Zuoyetie-1.5.0-Setup-x64.exe',
          downloadUrl: 'https://github.com/cyychenyiyicyy/zuoyetie/releases/download/v1.5.0/Zuoyetie-1.5.0-Setup-x64.exe',
          size: 36,
          sha256Url: 'https://github.com/cyychenyiyicyy/zuoyetie/releases/download/v1.5.0/Zuoyetie-1.5.0-Setup-x64.exe.sha256',
        ),
        destinationDir: tmpDir.path,
        useMirror: true,
        customMirror: 'https://bad-mirror.example/',
      );

      expect(requestedUrls.first, startsWith('https://bad-mirror.example/'));
      expect(result.sha256Verified, isTrue);
      expect(result.sha256Hex, hex);
      expect(File(result.filePath).existsSync(), isTrue);
      expect(p.basename(result.filePath), 'Zuoyetie-1.5.0-Setup-x64.exe');
      signed = false;
      await expectLater(
        repo.downloadReleaseAsset(
          asset: UpdateReleaseAsset(
            name: 'Zuoyetie-1.5.0-Setup-x64.exe',
            downloadUrl: 'https://github.com/test.exe',
            expectedSha256: hex,
          ),
          destinationDir: tmpDir.path,
        ),
        throwsA(isA<Exception>()),
      );
    });
  });
}
