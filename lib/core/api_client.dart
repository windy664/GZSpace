/// Ru41 HTTP API 客户端。
///
/// 对应后端 `src/ingress/http/mod.rs` 的路由与 `openapi.rs` 的规范：
/// 全部接口走 `Authorization: Bearer <token>`，事件流是 SSE，
/// 断线用 `Last-Event-ID` 续传。
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// 接口错误。`code` 直接取后端返回的 `{"error": "..."}`。
class ApiException implements Exception {
  const ApiException(this.statusCode, this.code);

  final int statusCode;
  final String code;

  bool get unauthorized => statusCode == 401;

  @override
  String toString() => 'ApiException($statusCode, $code)';
}

/// 一条 SSE 帧。
class SseFrame {
  const SseFrame({required this.id, required this.event, required this.data});

  final String? id;
  final String? event;
  final String data;
}

class ApiClient {
  ApiClient({
    required String baseUrl,
    required String token,
    http.Client? client,
  }) : baseUrl = _normalize(baseUrl),
       token = token.trim(),
       _client = client ?? http.Client();

  /// 去掉结尾斜杠，避免拼出 `//api/v1`。
  static String _normalize(String raw) {
    var value = raw.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  final String baseUrl;
  final String token;
  final http.Client _client;

  /// 连接是否配置完整（调用方用来决定要不要显示设置页）。
  bool get configured => baseUrl.isNotEmpty && token.length >= 24;

  Map<String, String> get _headers => {
    'authorization': 'Bearer $token',
    'accept': 'application/json',
  };

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException(0, error.toString());
    }
  }

  /// 解析 JSON，并把非 2xx 转成 [ApiException]。
  Future<dynamic> _decode(http.Response response) async {
    final body = response.body.isEmpty
        ? null
        : jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final code = body is Map && body['error'] is String
          ? body['error'] as String
          : 'http_${response.statusCode}';
      throw ApiException(response.statusCode, code);
    }
    return body;
  }

  Future<List<TaskItem>> listTasks({int limit = 50}) => _guard(() async {
    final response = await _client.get(
      _uri('/api/v1/tasks', {'limit': '$limit'}),
      headers: _headers,
    );
    final body = await _decode(response) as List;
    return body
        .whereType<Map<String, dynamic>>()
        .map(TaskItem.fromJson)
        .toList();
  });

  /// 提交任务。`key` 是幂等键，同一个 key 重复提交只会有一个任务。
  Future<TaskItem> createTask({
    required String key,
    required String prompt,
    String? backend,
  }) => _guard(() async {
    final response = await _client.post(
      _uri('/api/v1/tasks'),
      headers: {..._headers, 'content-type': 'application/json'},
      body: jsonEncode({
        'key': key,
        'prompt': prompt,
        if (backend != null && backend.isNotEmpty) 'backend': backend,
      }),
    );
    return TaskItem.fromJson(await _decode(response) as Map<String, dynamic>);
  });

  Future<TaskItem> cancelTask(int id) => _guard(() async {
    final response = await _client.post(
      _uri('/api/v1/tasks/$id/cancel'),
      headers: _headers,
    );
    return TaskItem.fromJson(await _decode(response) as Map<String, dynamic>);
  });

  Future<TaskItem> retryTask(int id) => _guard(() async {
    final response = await _client.post(
      _uri('/api/v1/tasks/$id/retry'),
      headers: _headers,
    );
    return TaskItem.fromJson(await _decode(response) as Map<String, dynamic>);
  });

  Future<List<BackendInfo>> listBackends() => _guard(() async {
    final response = await _client.get(
      _uri('/api/v1/backends'),
      headers: _headers,
    );
    final body = await _decode(response) as List;
    return body
        .whereType<Map<String, dynamic>>()
        .map(BackendInfo.fromJson)
        .toList();
  });

  Future<List<Interaction>> listInteractions() => _guard(() async {
    final response = await _client.get(
      _uri('/api/v1/interactions'),
      headers: _headers,
    );
    final body = await _decode(response) as List;
    return body
        .whereType<Map<String, dynamic>>()
        .map(Interaction.fromDocument)
        .toList();
  });

  /// 回复交互。`response` 必须是该交互 `options` 之一，后端会校验。
  Future<void> replyInteraction(String id, dynamic response) =>
      _guard(() async {
        final result = await _client.post(
          _uri('/api/v1/interactions/${Uri.encodeComponent(id)}/reply'),
          headers: {..._headers, 'content-type': 'application/json'},
          body: jsonEncode(response),
        );
        await _decode(result);
      });

  /// 订阅 SSE。调用方负责重连与游标（见 [EventStream]）。
  ///
  /// 返回的流在连接断开时正常结束，不抛异常——重连策略属于上层。
  Stream<SseFrame> events({int after = 0, String? lastEventId}) async* {
    // 后端用 query `after` 定位起点，`Last-Event-ID` 头优先于它。
    final uri = lastEventId == null
        ? _uri('/api/v1/events', {'after': '$after'})
        : _uri('/api/v1/events');
    final request = http.Request('GET', uri)
      ..headers.addAll({
        ..._headers,
        'accept': 'text/event-stream',
        'last-event-id': ?lastEventId,
      });

    final response = await _client.send(request);
    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      throw ApiException(response.statusCode, body.isEmpty ? 'sse' : body);
    }

    var id = StringBuffer();
    var event = StringBuffer();
    var data = StringBuffer();
    var hasData = false;

    final lines = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (line.isEmpty) {
        if (hasData) {
          yield SseFrame(
            id: id.isEmpty ? null : id.toString(),
            event: event.isEmpty ? null : event.toString(),
            data: data.toString(),
          );
        }
        id = StringBuffer();
        event = StringBuffer();
        data = StringBuffer();
        hasData = false;
        continue;
      }
      if (line.startsWith(':')) continue;
      final colon = line.indexOf(':');
      final field = colon == -1 ? line : line.substring(0, colon);
      var value = colon == -1 ? '' : line.substring(colon + 1);
      if (value.startsWith(' ')) value = value.substring(1);
      switch (field) {
        case 'id':
          id = StringBuffer(value);
        case 'event':
          event = StringBuffer(value);
        case 'data':
          if (hasData) data.write('\n');
          data.write(value);
          hasData = true;
      }
    }
  }

  void close() => _client.close();
}

/// 带断线续传与服务端游标的事件订阅。
///
/// 后端游标是数据库自增 id：断线时带上最后一条事件 id，重连后从下一条
/// 继续；`events_unavailable` 不推进游标，这类事件直接丢弃即可。
class EventStream {
  EventStream(this.client, {int startAfter = 0}) : _after = startAfter;

  final ApiClient client;
  int _after;
  String? _lastEventId;
  bool _closed = false;

  Stream<DomainEvent> start() async* {
    var backoff = const Duration(seconds: 1);
    while (!_closed) {
      try {
        await for (final frame in client.events(
          after: _after,
          lastEventId: _lastEventId,
        )) {
          backoff = const Duration(seconds: 1);
          if (frame.event == 'events_unavailable') continue;
          final decoded = _tryDecode(frame.data);
          if (decoded == null) continue;
          final event = DomainEvent.fromJson(decoded);
          _after = event.id;
          _lastEventId = event.id.toString();
          yield event;
        }
      } on ApiException catch (error) {
        // 认证失败重连也没有意义，交给上层提示。
        if (error.unauthorized) rethrow;
      }
      if (_closed) break;
      await Future<void>.delayed(backoff);
      final next = backoff.inSeconds * 2;
      backoff = Duration(seconds: next > 30 ? 30 : next);
    }
  }

  Map<String, dynamic>? _tryDecode(String raw) {
    try {
      final value = jsonDecode(raw);
      return value is Map<String, dynamic> ? value : null;
    } catch (_) {
      return null;
    }
  }

  void close() => _closed = true;
}
