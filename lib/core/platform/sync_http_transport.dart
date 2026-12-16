import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../domain/repositories/sync_backend.dart';

/// HTTP details shared by the authentication and sync endpoints.
class SyncHttpTransport {
  SyncHttpTransport(this.server, this.timeout, this.eventIdleTimeout)
    : _client = (HttpClient()..connectionTimeout = timeout) {
    if (server.scheme == 'http') {
      _client.findProxy = (_) => 'DIRECT';
    }
  }

  static const int _responseLimit = 32 * 1024 * 1024;
  static const int _errorLimit = 16 * 1024;
  static const int _eventLineLimit = 8192;

  final Uri server;
  final Duration timeout;
  final Duration eventIdleTimeout;
  final HttpClient _client;

  static bool isLoopbackHost(String host) => const <String>{
    '127.0.0.1',
    '::1',
    'localhost',
  }.contains(host.toLowerCase());

  static Uri normalizeServerUri(
    Uri input, {
    required bool allowInsecureLocal,
    bool allowInsecureHttp = false,
  }) {
    const preview = bool.fromEnvironment('PLANTREE_WORKSPACE_PREVIEW');
    if (preview &&
        (input.scheme != 'http' ||
            input.host != '127.0.0.1' ||
            input.port != 18105 ||
            (input.path.isNotEmpty && input.path != '/'))) {
      throw const SyncRemoteException('preview_only');
    }
    final bool isLoopback = isLoopbackHost(input.host);
    final bool httpAllowed =
        input.scheme == 'http' &&
        (allowInsecureHttp || (allowInsecureLocal && isLoopback));
    if (input.scheme != 'https' && !httpAllowed) {
      throw const FormatException('同步服务器地址必须使用 HTTPS，或先勾选允许明文 HTTP 连接。');
    }
    if (!input.hasAuthority ||
        input.host.isEmpty ||
        input.authority.contains('@') ||
        input.hasQuery ||
        input.hasFragment ||
        input.port < 1 ||
        input.port > 65535) {
      throw const FormatException('同步服务器地址包含无效的主机、端口或选项。');
    }
    final List<String> path = input.pathSegments.toList();
    while (path.isNotEmpty && path.last.isEmpty) {
      path.removeLast();
    }
    final RegExp segmentPattern = RegExp(r'^[a-zA-Z0-9_.~-]+$');
    if (path.any(
      (String segment) =>
          !segmentPattern.hasMatch(segment) ||
          segment == '.' ||
          segment == '..',
    )) {
      throw const FormatException('同步服务器地址包含无效的路径。');
    }
    return Uri(
      scheme: input.scheme,
      host: input.host,
      port: input.hasPort ? input.port : null,
      pathSegments: path,
    );
  }

  Future<SyncJson> requestObject(
    String method,
    String endpoint, {
    Map<String, String>? query,
    SyncJson? payload,
    String? accessToken,
    bool planning = false,
  }) async {
    final HttpClientResponse response = await _open(
      method,
      endpoint,
      query: query,
      payload: payload,
      accessToken: accessToken,
      planning: planning,
    );
    if (response.statusCode == HttpStatus.noContent) {
      await _discard(response);
      return <String, Object?>{};
    }
    return _readObject(response, _responseLimit);
  }

  Future<Stream<int>> events(
    String accessToken, {
    bool planning = false,
  }) async {
    final HttpClientResponse response = await _open(
      'GET',
      'sync/events',
      accessToken: accessToken,
      accept: 'text/event-stream',
      planning: planning,
    );
    if (response.headers.contentType?.mimeType != 'text/event-stream') {
      await _discard(response);
      throw const SyncRemoteException(
        'invalid_event_stream',
        '同步服务器返回了无效的事件流。',
      );
    }
    return _eventHints(response);
  }

  Future<HttpClientResponse> _open(
    String method,
    String endpoint, {
    Map<String, String>? query,
    SyncJson? payload,
    String? accessToken,
    String accept = 'application/json',
    bool planning = false,
  }) async {
    final Uri uri = server.replace(
      pathSegments: <String>[
        ...server.pathSegments,
        'api',
        planning ? 'v2' : 'v1',
        ...endpoint.split('/'),
      ],
      queryParameters: query,
    );
    HttpClientRequest? request;
    try {
      request = await _client.openUrl(method, uri).timeout(timeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, accept);
      if (accessToken != null) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $accessToken',
        );
      }
      if (payload != null) {
        final List<int> bytes = utf8.encode(jsonEncode(payload));
        request.headers.contentType = ContentType.json;
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final HttpClientResponse response = await request.close().timeout(
        timeout,
      );
      await _checkStatus(response);
      return response;
    } on TimeoutException {
      request?.abort();
      throw const SyncRemoteException('timeout', '连接同步服务器超时。');
    } on IOException {
      throw const SyncRemoteException('network', '无法连接同步服务器。');
    } on StateError {
      throw const SyncRemoteException('transport_closed', '同步连接已关闭。');
    }
  }

  Future<void> _checkStatus(HttpClientResponse response) async {
    final int status = response.statusCode;
    if (status >= 200 && status < 300) return;
    if (status == HttpStatus.unauthorized) {
      await _discard(response);
      throw SyncRemoteException('unauthorized', '登录已失效或凭据有误。', status);
    }
    if (status >= 300 && status < 400) {
      await _discard(response);
      throw SyncRemoteException(
        'redirect_not_allowed',
        '服务器地址发生重定向，请使用最终地址。',
        status,
      );
    }
    SyncJson? body;
    try {
      body = await _readObject(response, _errorLimit);
    } on SyncRemoteException {
      // The HTTP status is useful even if the server did not return JSON.
    }
    final Object? rawCode = body?['error'];
    final String code =
        rawCode is String && RegExp(r'^[a-z0-9_]{1,64}$').hasMatch(rawCode)
        ? rawCode
        : 'http_$status';
    final Object? detail = body?['message'];
    final String? message =
        code == 'invalid_sync' &&
            detail is String &&
            detail.length <= 400 &&
            !RegExp(r'[\x00-\x1f\x7f]').hasMatch(detail)
        ? detail
        : null;
    throw SyncRemoteException(code, message, status);
  }

  Future<SyncJson> _readObject(HttpClientResponse response, int limit) async {
    final BytesBuilder bytes = BytesBuilder(copy: false);
    final Stopwatch elapsed = Stopwatch()..start();
    try {
      if (response.contentLength > limit) {
        await _discard(response);
        throw _tooLarge;
      }
      await for (final List<int> chunk in response.timeout(timeout)) {
        if (elapsed.elapsed > timeout) {
          throw const SyncRemoteException('timeout', '读取同步响应超时。');
        }
        if (bytes.length + chunk.length > limit) throw _tooLarge;
        bytes.add(chunk);
      }
      final Object? decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
      if (decoded is SyncJson) return decoded;
    } on FormatException {
      throw _invalidResponse;
    } on TimeoutException {
      throw const SyncRemoteException('timeout', '读取同步响应超时。');
    } on IOException {
      throw const SyncRemoteException('network', '读取同步响应时连接中断。');
    }
    throw _invalidResponse;
  }

  static const SyncRemoteException _tooLarge = SyncRemoteException(
    'response_too_large',
    '同步服务器响应过大。',
  );
  static const SyncRemoteException _invalidResponse = SyncRemoteException(
    'invalid_response',
    '同步服务器返回了无效的响应。',
  );

  Future<void> _discard(HttpClientResponse response) async {
    await response.listen((List<int> _) {}).cancel();
  }

  Stream<int> _eventHints(HttpClientResponse response) async* {
    String event = '';
    String data = '';
    try {
      await for (final String line in _eventLines(response)) {
        if (line.isEmpty) {
          if (event == 'sync_hint' && data.isNotEmpty) {
            final int? hint = _hintNumber(data);
            if (hint != null) yield hint;
          }
          event = '';
          data = '';
        } else if (!line.startsWith(':')) {
          final int separator = line.indexOf(':');
          final String name = separator == -1
              ? line
              : line.substring(0, separator);
          String value = separator == -1 ? '' : line.substring(separator + 1);
          if (value.startsWith(' ')) value = value.substring(1);
          if (name == 'event') event = value;
          if (name == 'data') {
            data = data.isEmpty ? value : '$data\n$value';
            if (data.length > _eventLineLimit) throw _tooLarge;
          }
        }
      }
    } on FormatException {
      throw const SyncRemoteException(
        'invalid_event_stream',
        '同步服务器返回了无效的事件流。',
      );
    } on TimeoutException {
      throw const SyncRemoteException('timeout', '同步事件连接超时。');
    } on IOException {
      throw const SyncRemoteException('network', '同步事件连接中断。');
    }
  }

  Stream<String> _eventLines(HttpClientResponse response) async* {
    final BytesBuilder line = BytesBuilder(copy: false);
    bool afterCarriageReturn = false;
    await for (final List<int> chunk in response.timeout(eventIdleTimeout)) {
      for (final int byte in chunk) {
        if (byte == 10 && afterCarriageReturn) {
          afterCarriageReturn = false;
          continue;
        }
        afterCarriageReturn = byte == 13;
        if (byte == 10 || byte == 13) {
          yield utf8.decode(line.takeBytes());
        } else {
          if (line.length >= _eventLineLimit) throw _tooLarge;
          line.addByte(byte);
        }
      }
    }
  }

  int? _hintNumber(String data) {
    try {
      final Object? decoded = jsonDecode(data);
      final Object? sequence = decoded is SyncJson
          ? decoded['latest_seq']
          : null;
      if (sequence is int && sequence >= 0) return sequence;
    } on FormatException {
      // Polling remains authoritative if a hint is malformed.
    }
    return null;
  }

  void dispose() => _client.close(force: true);
}
