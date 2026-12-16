import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/http_sync_client.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';

void main() {
  // Run this test in both the ordinary and PLANTREE_WORKSPACE_PREVIEW builds.
  const preview = bool.fromEnvironment('PLANTREE_WORKSPACE_PREVIEW');
  test(
    'P5 server selection is isolated only in workspace previews ($preview)',
    () {
      Uri normalize(String input) => HttpSyncClient.normalizeServerUri(
        Uri.parse(input),
        allowInsecureHttp: true,
        allowInsecureLocal: true,
      );
      const local = 'http://127.0.0.1:18105';
      expect(normalize(local), normalize('$local/'));
      for (final address in [
        'https://example.invalid',
        'https://127.0.0.1:18105',
        'http://127.0.0.1:18106',
        'http://localhost:18105',
        '$local/api',
      ]) {
        if (preview) {
          expect(
            () => normalize(address),
            throwsA(
              isA<SyncRemoteException>().having(
                (e) => e.code,
                'code',
                'preview_only',
              ),
            ),
          );
        } else {
          expect(normalize(address), Uri.parse(address));
        }
      }
      for (final invalid in [
        '$local?other',
        '$local#extra',
        'http://name@127.0.0.1:18105',
      ]) {
        expect(() => normalize(invalid), throwsFormatException);
      }
    },
  );
}
