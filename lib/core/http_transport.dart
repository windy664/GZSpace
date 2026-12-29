/// HTTP 传输：Ru41 的 `/api/v1` + SSE。
///
/// 方法名与 FFI 完全一致（见 `docs/ffi-api.md` §6.2），所以上层切换传输时
/// 不需要改任何解析逻辑。
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'models.dart';
import 'transport.dart';

class HttpTransport implements Ru41Transport, AttachmentUploader {
  HttpTransport({
    required String baseUrl,
    String token = '',
    http.Client? client,
  }) : baseUrl = ApiClient.normalizeBaseUrl(baseUrl),
       token = token.trim(),
       _client = client ?? http.Client();

  final String baseUrl;
  final String token;
  final http.Client _client;

  final _events = StreamController<TransportEvent>.broadcast();
  StreamSubscription<DomainEvent>? _sse;
  EventStream? _stream;
  bool _disposed = false;

  @override
  String get label => baseUrl;

  Map<String, String> get _headers => {
    if (token.isNotEmpty) 'authorization': 'Bearer $token',
    'accept': 'application/json',
  };

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  String _conversationPath(Map<String, dynamic> p, String suffix) {
    final platform = Uri.encodeComponent('${p['platform']}');
    final conversation = Uri.encodeComponent('${p['conversation_id']}');
    return '/api/v1/messages/$platform/conversations/$conversation$suffix';
  }

  /// 服务状态：worker 是否在线、事件游标。
  Future<dynamic> _status() async {
    final body = await _send('GET', _uri('/api/v1/status'));
    if (body is! Map) return null;
    return {
      'abi_version': 0,
      'db_path': '',
      'default_backend': '',
      'todo_offset_minutes': 480,
      'worker_active': body['worker_active'] ?? false,
      'task_running': body['task_running'] ?? body['worker_active'] ?? false,
      'event_cursor': body['event_cursor'] ?? 0,
    };
  }

  Future<dynamic> _send(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final request = http.Request(method, uri)..headers.addAll(_headers);
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      // 没有超时的 HTTP 请求会让启动卡在转圈上（实测）。
      // 消息收发要打上游 IM，比本地 CRUD 慢，调用方可加长 timeout。
      final streamed = await _client.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on TransportException {
      rethrow;
    } catch (error) {
      // 连接被重置 / DNS / 超时：统一成可重试的传输错误，别让裸异常冒到 UI。
      throw TransportException('network', '$error', retryable: true);
    }
    final decoded = response.body.isEmpty
        ? null
        : jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw parseErrorBody(response.statusCode, decoded);
    }
    return decoded;
  }

  /// 附件上传：`multipart/form-data`，字段名 `file`，附带 `field_key`。
  @override
  Future<Map<String, dynamic>> uploadAffairAttachment({
    required String affairId,
    required String fieldKey,
    required String filePath,
    required String fileName,
  }) async {
    final request =
        http.MultipartRequest(
            'POST',
            _uri(
              '/api/v1/affairs/${Uri.encodeComponent(affairId)}/attachments',
            ),
          )
          ..headers.addAll({
            if (token.isNotEmpty) 'authorization': 'Bearer $token',
            'accept': 'application/json',
          });
    request.fields['field_key'] = fieldKey;
    request.files.add(
      await http.MultipartFile.fromPath('file', filePath, filename: fileName),
    );
    final http.Response response;
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 120));
      response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 120));
    } on TransportException {
      rethrow;
    } catch (error) {
      throw TransportException('network', '$error', retryable: true);
    }
    final decoded = response.body.isEmpty
        ? null
        : jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw parseErrorBody(response.statusCode, decoded);
    }
    return decoded is Map<String, dynamic> ? decoded : const {};
  }

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) {
    final p = params ?? const <String, dynamic>{};
    // ignore: avoid_dynamic_calls
    return switch (method) {
      'meta.status' => _status(),
      'timetable.week' => _send(
        'GET',
        _uri('/api/v1/timetable', {
          'days': '${p['days'] ?? 7}',
          if (p['date'] != null) 'date': '${p['date']}',
        }),
      ),
      'backends.list' => _send('GET', _uri('/api/v1/backends')),
      'todos.list' => _send(
        'GET',
        _uri('/api/v1/todos', {
          if (p['view'] != null) 'view': '${p['view']}',
          if (p['limit'] != null) 'limit': '${p['limit']}',
        }),
      ),
      'todos.overview' => _send(
        'GET',
        _uri('/api/v1/todos/overview', {
          if (p['limit'] != null) 'limit': '${p['limit']}',
        }),
      ),
      'todos.create' => _send('POST', _uri('/api/v1/todos'), body: p),
      'todos.complete' => _todoAction(p, 'complete'),
      'todos.cancel' => _todoAction(p, 'cancel'),
      'todos.restore' => _todoAction(p, 'restore'),
      'todos.postpone' => _todoAction(p, 'postpone'),
      'todos.rename' => _todoAction(p, 'rename'),
      'messages.platforms' => _send('GET', _uri('/api/v1/messages/platforms')),
      'messages.people' => _send(
        'GET',
        _uri('/api/v1/messages/people', {
          if (p['q'] != null) 'q': '${p['q']}',
          if (p['platform'] != null && '${p['platform']}'.isNotEmpty)
            'platform': '${p['platform']}',
        }),
      ),
      'messages.conversations' => _send(
        'GET',
        _uri(
          '/api/v1/messages/${Uri.encodeComponent('${p['platform']}')}'
          '/conversations',
        ),
        timeout: const Duration(seconds: 30),
      ),
      'messages.create' => _send(
        'POST',
        _uri(
          '/api/v1/messages/${Uri.encodeComponent('${p['platform']}')}'
          '/conversations',
        ),
        body: {if (p['name'] != null) 'name': p['name']},
        timeout: const Duration(seconds: 30),
      ),
      'messages.members' => _send(
        'GET',
        _uri(_conversationPath(p, '/members')),
        timeout: const Duration(seconds: 30),
      ),
      'messages.history' => _send(
        'GET',
        _uri(_conversationPath(p, '/history'), {
          if (p['limit'] != null) 'limit': '${p['limit']}',
          if (p['before_id'] != null) 'before_id': '${p['before_id']}',
          if (p['days'] != null) 'days': '${p['days']}',
        }),
        timeout: const Duration(seconds: 30),
      ),
      'messages.send' => _send(
        'POST',
        _uri(_conversationPath(p, '/messages')),
        body: {if (p['text'] != null) 'text': p['text']},
        timeout: const Duration(seconds: 60),
      ),
      'messages.recall' => _send(
        'POST',
        _uri(
          _conversationPath(
            p,
            '/messages/${Uri.encodeComponent('${p['message_id']}')}/recall',
          ),
        ),
        timeout: const Duration(seconds: 60),
      ),
      'messages.rename' => _send(
        'POST',
        _uri(_conversationPath(p, '/rename')),
        body: {if (p['name'] != null) 'name': p['name']},
        timeout: const Duration(seconds: 30),
      ),
      'messages.dissolve' => _send(
        'POST',
        _uri(_conversationPath(p, '/dissolve')),
        timeout: const Duration(seconds: 30),
      ),
      'messages.addMembers' => _send(
        'POST',
        _uri(_conversationPath(p, '/members/add')),
        body: {if (p['member_ids'] != null) 'member_ids': p['member_ids']},
        timeout: const Duration(seconds: 30),
      ),
      'messages.removeMember' => _send(
        'POST',
        _uri(_conversationPath(p, '/members/remove')),
        body: {if (p['member_id'] != null) 'member_id': p['member_id']},
        timeout: const Duration(seconds: 30),
      ),
      'zhihuishu.login.status' => _send(
        'GET',
        _uri('/api/v1/zhihuishu/login/status'),
      ),
      'zhihuishu.login.qr' => _send(
        'POST',
        _uri('/api/v1/zhihuishu/login/qr'),
        body: const {},
      ),
      'zhihuishu.login.qr.status' => _send(
        'GET',
        _uri(
          '/api/v1/zhihuishu/login/qr/'
          '${Uri.encodeComponent('${p['session_id']}')}',
        ),
      ),
      'zhihuishu.login.qr.cancel' => _send(
        'POST',
        _uri(
          '/api/v1/zhihuishu/login/qr/'
          '${Uri.encodeComponent('${p['session_id']}')}/cancel',
        ),
      ),
      'affairs.tabs' => _send('GET', _uri('/api/v1/affairs/tabs')),
      'affairs.list' => _send(
        'GET',
        _uri('/api/v1/affairs', {
          if (p['tab'] != null && '${p['tab']}'.isNotEmpty)
            'tab': '${p['tab']}',
          if (p['q'] != null && '${p['q']}'.isNotEmpty) 'q': '${p['q']}',
          if (p['page'] != null) 'page': '${p['page']}',
          if (p['size'] != null) 'size': '${p['size']}',
          if (p['limit'] != null) 'limit': '${p['limit']}',
        }),
      ),
      'affairs.form' => _send(
        'GET',
        _uri('/api/v1/affairs/${Uri.encodeComponent('${p['id']}')}/form'),
      ),
      'affairs.submit' => _send(
        'POST',
        _uri('/api/v1/affairs/${Uri.encodeComponent('${p['id']}')}/submit'),
        body: {if (p['values'] != null) 'values': p['values']},
      ),
      'affairs.launch' => _send(
        'POST',
        _uri('/api/v1/affairs/${Uri.encodeComponent('${p['id']}')}/launch'),
      ),
      'calendar.list' => _send(
        'GET',
        _uri('/api/v1/calendar', {
          // from/to 区间查询（左闭右开，Unix 秒）；两者都给时后端忽略 days。
          if (p['from'] != null) 'from': '${p['from']}',
          if (p['to'] != null) 'to': '${p['to']}',
          if (p['days'] != null) 'days': '${p['days']}',
          if (p['limit'] != null) 'limit': '${p['limit']}',
        }),
      ),
      'calendar.today' => _send('GET', _uri('/api/v1/calendar/today')),
      'calendar.conflicts' => _send(
        'GET',
        _uri('/api/v1/calendar/conflicts', {
          if (p['start'] != null) 'start': '${p['start']}',
          if (p['end'] != null) 'end': '${p['end']}',
        }),
      ),
      'calendar.create' => _send('POST', _uri('/api/v1/calendar'), body: p),
      'calendar.cancel' => _send(
        'POST',
        _uri('/api/v1/calendar/${Uri.encodeComponent('${p['id']}')}/cancel'),
      ),
      'tasks.list' => _send(
        'GET',
        _uri('/api/v1/tasks', {
          if (p['limit'] != null) 'limit': '${p['limit']}',
        }),
      ),
      'tasks.get' => _send(
        'GET',
        _uri('/api/v1/tasks/${Uri.encodeComponent('${p['id']}')}'),
      ),
      'tasks.enqueue' => _send('POST', _uri('/api/v1/tasks'), body: p),
      'tasks.cancel' => _send(
        'POST',
        _uri('/api/v1/tasks/${Uri.encodeComponent('${p['id']}')}/cancel'),
      ),
      'tasks.retry' => _send(
        'POST',
        _uri('/api/v1/tasks/${Uri.encodeComponent('${p['id']}')}/retry'),
      ),
      'interactions.list' => _send('GET', _uri('/api/v1/interactions')),
      'interactions.reply' => _send(
        'POST',
        _uri(
          '/api/v1/interactions/'
          '${Uri.encodeComponent('${p['id']}')}/reply',
        ),
        body: p['response'] as Map<String, dynamic>? ?? const {},
      ),
      _ => Future.error(
        TransportException('unknown_method', 'HTTP 没有实现 $method'),
      ),
    };
  }

  Future<dynamic> _todoAction(Map<String, dynamic> p, String action) {
    final id = Uri.encodeComponent('${p['id']}');
    final body = <String, dynamic>{
      if (p['due'] != null) 'due': p['due'],
      if (p['title'] != null) 'title': p['title'],
    };
    return _send(
      'POST',
      _uri('/api/v1/todos/$id/$action'),
      body: body.isEmpty ? null : body,
    );
  }

  /// `GET /api/v1/tasks/{id}/stream?after=<seq>`：正文/思考/工具增量。
  ///
  /// 事件形状（Ru41 `docs/streaming-events.md`）：
  /// `{kind, task_id, run_id, seq, payload}`；这里把 payload 摊平进 data。
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) async* {
    final uri = _uri('/api/v1/tasks/$taskId/stream', {'after': '$after'});
    final request = http.Request('GET', uri)
      ..headers.addAll({..._headers, 'accept': 'text/event-stream'});
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw TransportException(
        'stream_${response.statusCode}',
        'task stream unavailable',
        retryable: response.statusCode >= 500,
        statusCode: response.statusCode,
      );
    }
    final parser = SseFrameParser();
    await for (final line
        in response.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      final frame = parser.addLine(line);
      if (frame == null) continue;
      final decoded = jsonDecode(frame.data);
      if (decoded is! Map<String, dynamic>) continue;
      final payload = decoded['payload'];
      yield TransportEvent(
        type: decoded['kind'] as String? ?? frame.event ?? 'run.event',
        data: {
          if (payload is Map<String, dynamic>) ...payload,
          'task_id': decoded['task_id'] ?? taskId,
          if (decoded['seq'] != null) 'seq': decoded['seq'],
        },
      );
    }
  }

  @override
  Stream<TransportEvent> events({int? after}) {
    _ensureSse(after: after);
    return _events.stream;
  }

  void _ensureSse({int? after}) {
    if (_sse != null || _disposed) return;
    final stream = EventStream(
      () => ApiClient(baseUrl: baseUrl, token: token, client: http.Client()),
      startAfter: after ?? 0,
    );
    _stream = stream;
    _sse = stream.start().listen(
      (event) => _events.add(
        TransportEvent(type: event.kind, at: null, data: event.toJson()),
      ),
      onError: (Object _) {
        // EventStream 自己会退避重连；这里只标记一次，界面靠重拉兜底。
      },
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _sse?.cancel();
    _sse = null;
    _stream?.close();
    _client.close();
    await _events.close();
  }
}
