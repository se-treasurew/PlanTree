import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/android_app_update_gateway.dart';
import 'package:plantree/core/platform/app_update_gateway.dart';
import 'package:plantree/core/platform/app_update_http_gateway.dart';
import 'package:plantree/core/utils/sha256_utils.dart';
import 'package:plantree/domain/models/app_update_models.dart';
import 'package:plantree/domain/services/app_update_service.dart';

class _LoopbackUpdateService extends AppUpdateService {
  const _LoopbackUpdateService();

  @override
  bool isAllowedDownloadUrl(Uri uri) =>
      uri.scheme == 'http' && uri.host == InternetAddress.loopbackIPv4.address;
}

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient(this.payload);

  final List<int> payload;

  @override
  Duration? connectionTimeout;

  @override
  String? userAgent;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _FakeHttpRequest(payload);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeHttpRequest implements HttpClientRequest {
  _FakeHttpRequest(this.payload);

  final List<int> payload;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  bool followRedirects = true;

  @override
  Future<HttpClientResponse> close() async => _FakeHttpResponse(payload);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeHttpResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _FakeHttpResponse(List<int> payload)
    : _contentLength = payload.length,
      _stream = Stream<List<int>>.fromIterable(<List<int>>[payload]);

  final int _contentLength;
  final Stream<List<int>> _stream;

  @override
  final int statusCode = HttpStatus.ok;

  @override
  int get contentLength => _contentLength;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AndroidAppUpdateGateway', () {
    late Directory cache;
    late Directory updateRoot;
    late MethodChannel channel;
    late List<MethodCall> calls;
    late AndroidAppUpdateGateway gateway;

    setUp(() async {
      cache = await Directory.systemTemp.createTemp('plantree_android_update_');
      updateRoot = Directory('${cache.path}${Platform.pathSeparator}updates');
      await updateRoot.create();
      channel = const MethodChannel('com.plantree.app/app_update');
      calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            calls.add(call);
            return null;
          });
      gateway = AndroidAppUpdateGateway(
        cacheDirectoryProvider: () async => cache,
        channel: channel,
      );
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await cache.delete(recursive: true);
    });

    test('hands only verified cache APKs and trusted release URLs to Android', () async {
      final File apk = File(
        '${updateRoot.path}${Platform.pathSeparator}v1.1.0${Platform.pathSeparator}PlanTree-v1.1.0-android-universal.apk',
      );
      await apk.parent.create(recursive: true);
      await apk.writeAsBytes(<int>[1, 2, 3]);

      expect(gateway.detectInstallMode(), AppInstallMode.android);
      await gateway.launchUpdateHandoff(
        mode: AppInstallMode.android,
        downloadedFilePath: apk.path,
        targetVersion: '1.1.0',
      );
      expect(calls.single.method, 'installApk');
      expect(calls.single.arguments, <String, String>{
        'path': await apk.resolveSymbolicLinks(),
      });

      calls.clear();
      await gateway.openExternalUrl(
        'https://github.com/se-treasurew/PlanTree/releases/tag/v1.1.0',
      );
      expect(calls.single.method, 'openExternalUrl');
      await gateway.openExternalUrl('https://evil.example.com/PlanTree.apk');
      expect(calls, hasLength(1));

      final File outside = File(
        '${cache.path}${Platform.pathSeparator}outside.apk',
      );
      await outside.writeAsBytes(<int>[1]);
      await expectLater(
        gateway.launchUpdateHandoff(
          mode: AppInstallMode.android,
          downloadedFilePath: outside.path,
          targetVersion: '1.1.0',
        ),
        throwsA(isA<AppUpdateException>()),
      );
      expect(calls, hasLength(1));
    });
  });

  group('AppUpdateHttpGateway downloads', () {
    late Directory tempRoot;
    late AppUpdateHttpGateway gateway;
    final List<int> payload = List<int>.generate(4096, (int i) => i % 251);

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('plantree_http_update_');
      gateway = AppUpdateHttpGateway(
        updateService: const _LoopbackUpdateService(),
        clientFactory: (_) => _FakeHttpClient(payload),
      );
    });

    tearDown(() async {
      await tempRoot.delete(recursive: true);
    });

    ReleaseAssetInfo asset(String name) => ReleaseAssetInfo(
      name: name,
      downloadUrl: 'http://127.0.0.1/$name',
      sizeBytes: payload.length,
    );

    test('verifies SHA-256 and removes partial files after mismatch or cancellation', () async {
      final Sha256Hasher hasher = Sha256Hasher()..add(payload);
      final String digest = hasher.digestHex();
      final List<(int, int)> progress = <(int, int)>[];
      final String path = await gateway.downloadAndVerifyAsset(
        updateTempRoot: tempRoot,
        asset: asset('PlanTree-v1.1.0-android-universal.apk'),
        targetVersion: '1.1.0',
        expectedSha256: digest,
        onProgress: (int received, int total) =>
            progress.add((received, total)),
        isCancelled: () => false,
      );
      expect(await File(path).readAsBytes(), payload);
      expect(progress.last, (payload.length, payload.length));
      expect(await File('$path.part').exists(), isFalse);

      final ReleaseAssetInfo mismatch = asset(
        'PlanTree-v1.1.1-android-universal.apk',
      );
      await expectLater(
        gateway.downloadAndVerifyAsset(
          updateTempRoot: tempRoot,
          asset: mismatch,
          targetVersion: '1.1.1',
          expectedSha256: '0' * 64,
          onProgress: (_, _) {},
          isCancelled: () => false,
        ),
        throwsA(
          isA<AppUpdateException>().having(
            (AppUpdateException error) => error.message,
            'message',
            contains('SHA-256 不匹配'),
          ),
        ),
      );
      final Directory mismatchDir = Directory(
        '${tempRoot.path}${Platform.pathSeparator}v1.1.1',
      );
      expect(await mismatchDir.list().isEmpty, isTrue);

      final ReleaseAssetInfo cancelled = asset(
        'PlanTree-v1.1.2-android-universal.apk',
      );
      await expectLater(
        gateway.downloadAndVerifyAsset(
          updateTempRoot: tempRoot,
          asset: cancelled,
          targetVersion: '1.1.2',
          expectedSha256: digest,
          onProgress: (_, _) {},
          isCancelled: () => true,
        ),
        throwsA(isA<AppUpdateCancelledException>()),
      );
      final Directory cancelledDir = Directory(
        '${tempRoot.path}${Platform.pathSeparator}v1.1.2',
      );
      expect(await cancelledDir.list().isEmpty, isTrue);
    });
  });
}
