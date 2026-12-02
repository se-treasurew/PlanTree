import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/http_sync_client.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';

void main() {
  test('requires HTTPS except for explicitly enabled loopback', () {
    for (final String address in <String>[
      'http://127.0.0.1:8080',
      'http://plan.example.invalid',
      'https://planner:password@plan.example.invalid',
      'https://plan.example.invalid?token=test',
      'https://plan.example.invalid#section',
      'https://plan.example.invalid/path%2Fpart',
    ]) {
      expect(
        () => HttpSyncClient.normalizeServerUri(Uri.parse(address)),
        throwsFormatException,
        reason: address,
      );
    }
    expect(
      () => HttpSyncClient.normalizeServerUri(
        Uri.parse('http://192.0.2.1:8080'),
        allowInsecureLocal: true,
      ),
      throwsFormatException,
    );
    expect(
      HttpSyncClient.normalizeServerUri(
        Uri.parse('http://192.0.2.1:8080/plantree/'),
        allowInsecureHttp: true,
      ).toString(),
      'http://192.0.2.1:8080/plantree',
    );
    expect(
      HttpSyncClient.normalizeServerUri(
        Uri.parse('http://[::1]:8080/plantree/'),
        allowInsecureLocal: true,
      ).toString(),
      'http://[::1]:8080/plantree',
    );
  });

  test(
    'concurrent 401s coalesce refresh and replay with the new token',
    () async {
      int rejected = 0;
      int refreshCount = 0;
      final List<String?> writes = <String?>[];
      final Completer<void> oldRequestsSeen = Completer<void>();
      final _TestServer server = await _TestServer.start((
        HttpRequest request,
      ) async {
        switch (request.uri.path) {
          case '/api/v1/auth/login':
            await _json(request, _session('first'));
          case '/api/v1/sync/pull':
            final String? token = request.headers.value(
              HttpHeaders.authorizationHeader,
            );
            if (token == 'Bearer access_first') {
              if (++rejected == 2) oldRequestsSeen.complete();
              await _json(request, <String, Object?>{}, status: 401);
            } else {
              expect(token, 'Bearer access_second');
              await _json(request, <String, Object?>{'next_seq': 1});
            }
          case '/api/v1/auth/refresh':
            refreshCount++;
            expect(await _body(request), <String, Object?>{
              'refresh_token': 'refresh_first',
            });
            await oldRequestsSeen.future.timeout(const Duration(seconds: 2));
            await _json(request, _session('second'));
          default:
            await _json(request, <String, Object?>{}, status: 404);
        }
      });
      final HttpSyncClient client = _client(
        server,
        replaceRefreshToken: (String? token) async => writes.add(token),
      );
      await _login(client);

      final List<SyncJson> results = await Future.wait(<Future<SyncJson>>[
        client.pull('test-epoch', 0),
        client.pull('test-epoch', 0),
      ]);
      expect(results.map((SyncJson page) => page['next_seq']), <Object?>[1, 1]);
      expect(rejected, 2);
      expect(refreshCount, 1);
      expect(writes, <String?>['refresh_first', 'refresh_second']);
    },
  );

  test(
    'an expired refresh clears the local credential before prompting sign-in',
    () async {
      final List<String?> writes = <String?>[];
      int refreshCount = 0;
      final _TestServer server = await _TestServer.start((
        HttpRequest request,
      ) async {
        expect(request.uri.path, '/api/v1/auth/refresh');
        refreshCount++;
        await _json(request, <String, Object?>{
          'error': 'unauthorized',
        }, status: 401);
      });
      final HttpSyncClient client = _client(
        server,
        initialRefreshToken: 'revoked_credential',
        replaceRefreshToken: (String? token) async => writes.add(token),
      );
      final Matcher signInRequired = isA<SyncRemoteException>().having(
        (SyncRemoteException error) => error.code,
        'code',
        'sign_in_required',
      );
      await Future.wait(<Future<void>>[
        expectLater(client.me(), throwsA(signInRequired)),
        expectLater(client.pull(null, 0), throwsA(signInRequired)),
      ]);
      expect(writes, <String?>[null]);
      expect(refreshCount, 1);
    },
  );

  test('follows validated base paths and rejects redirects', () async {
    int unrelatedRequests = 0;
    final _TestServer unrelated = await _TestServer.start((
      HttpRequest request,
    ) async {
      unrelatedRequests++;
      await _json(request, <String, Object?>{});
    });
    final _TestServer server = await _TestServer.start((
      HttpRequest request,
    ) async {
      switch (request.uri.path) {
        case '/plan/api/v1/auth/login':
          await _json(request, _session('known'));
        case '/plan/api/v1/sync/push':
          expect(
            request.headers.value(HttpHeaders.authorizationHeader),
            'Bearer access_known',
          );
          expect(await _body(request), <String, Object?>{'batch_id': 'batch'});
          request.response.headers.set(
            HttpHeaders.locationHeader,
            unrelated.root.toString(),
          );
          await _json(request, <String, Object?>{}, status: 307);
        default:
          await _json(request, <String, Object?>{}, status: 404);
      }
    });
    final HttpSyncClient client = _client(server, basePath: '/plan/');
    await _login(client);
    await expectLater(
      client.push(<String, Object?>{'batch_id': 'batch'}),
      throwsA(
        isA<SyncRemoteException>().having(
          (SyncRemoteException error) => error.code,
          'code',
          'redirect_not_allowed',
        ),
      ),
    );
    expect(unrelatedRequests, 0);
  });

  test(
    'SSE accepts fragmented hints and ignores heartbeats and malformed frames',
    () async {
      final _TestServer server = await _TestServer.start((
        HttpRequest request,
      ) async {
        if (request.uri.path == '/api/v1/auth/login') {
          return _json(request, _session('stream'));
        }
        expect(request.uri.path, '/api/v1/sync/events');
        expect(
          request.headers.value(HttpHeaders.authorizationHeader),
          'Bearer access_stream',
        );
        final HttpResponse response = request.response;
        response.bufferOutput = false;
        response.headers.contentType = ContentType('text', 'event-stream');
        response.write(': heartbeat\r\n\r\nevent: sync_hint\ndata: noise\n\n');
        response.write('event: unexpected\ndata: {"latest_seq":9}\n\n');
        response.write('event: sync_hi');
        await response.flush();
        response.write('nt\r\ndata: {\r\ndata: "latest_seq": 42\r\n');
        await response.flush();
        response.write('data: }\r\n\r\n');
        await response.close();
      });
      final HttpSyncClient client = _client(server);
      await _login(client);
      expect(await client.subscribe().toList(), <int>[42]);
    },
  );
}

class _TestServer {
  const _TestServer(this._server);

  static Future<_TestServer> start(
    Future<void> Function(HttpRequest) handler,
  ) async {
    final HttpServer server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final StreamSubscription<HttpRequest> subscription = server.listen(handler);
    addTearDown(() async {
      await server.close(force: true);
      await subscription.cancel();
    });
    return _TestServer(server);
  }

  final HttpServer _server;

  Uri get root =>
      Uri(scheme: 'http', host: _server.address.address, port: _server.port);
}

HttpSyncClient _client(
  _TestServer server, {
  String basePath = '',
  String? initialRefreshToken,
  Future<void> Function(String?)? replaceRefreshToken,
}) {
  final HttpSyncClient client = HttpSyncClient(
    serverUri: server.root.replace(path: basePath),
    allowInsecureLocal: true,
    initialRefreshToken: initialRefreshToken,
    replaceRefreshToken: replaceRefreshToken,
    requestTimeout: const Duration(seconds: 4),
    eventIdleTimeout: const Duration(seconds: 4),
  );
  addTearDown(client.dispose);
  return client;
}

Future<SyncSession> _login(HttpSyncClient client) => client.login(
  username: 'tester',
  password: 'synthetic passphrase',
  deviceId: 'test-device',
  deviceName: 'Transport test',
);

Future<SyncJson> _body(HttpRequest request) async =>
    jsonDecode(await utf8.decoder.bind(request).join()) as SyncJson;

Future<void> _json(
  HttpRequest request,
  SyncJson body, {
  int status = 200,
}) async {
  final HttpResponse response = request.response;
  response.statusCode = status;
  response.headers.contentType = ContentType.json;
  response.write(jsonEncode(body));
  await response.close();
}

SyncJson _session(String suffix) => <String, Object?>{
  'user': <String, String>{'id': 'test-user', 'username': 'tester'},
  'access_token': 'access_$suffix',
  'expires_in': 900,
  'refresh_token': 'refresh_$suffix',
};
