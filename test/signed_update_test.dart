import 'package:flutter_test/flutter_test.dart';
import 'package:zuoyetie/data/repositories/signed_update_repository.dart';
import 'package:zuoyetie/domain/entities/update_manifest.dart';

void main() {
  group('SignedUpdateRepository', () {
    test('builds canonical signature payload matching yitie sign.js contract', () {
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
      expect(payload, startsWith('classtool-update-v1\n1.2.0\nabc123\n2\n1000\n2000\n'));
      expect(payload, contains('shell:1.2.0:sh1:1\n'));
      expect(payload, contains('core:none\n'));
      expect(payload, contains('pageNames:p1.2.0_0.dat,p1.2.0_1.dat\n'));
    });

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

    test('compares semantic versions properly', () {
      expect(SignedUpdateRepository.compareVersions('1.1.0', '1.0.9'), greaterThan(0));
      expect(SignedUpdateRepository.compareVersions('1.0.0', '1.0.0'), 0);
      expect(SignedUpdateRepository.compareVersions('0.9.9', '1.0.0'), lessThan(0));
    });
  });
}
