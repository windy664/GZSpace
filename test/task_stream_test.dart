import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:gzspace/core/http_transport.dart';
import 'package:gzspace/core/transport.dart';

void main() {
  test('解析 /tasks/{id}/stream 的 run.* 事件', () async {
    final frames = [
      {
        'kind': 'run.thinking',
        'task_id': 42,
        'seq': 1,
        'payload': {'text': '先看课表'},
      },
      {
        'kind': 'run.tool',
        'task_id': 42,
        'seq': 2,
        'payload': {
          'tool': 'read',
          'phase': 'start',
          'detail': {'path': 'a.md'},
        },
      },
      {
        'kind': 'run.delta',
        'task_id': 42,
        'seq': 3,
        'payload': {'text': '今天三件事'},
      },
    ];
    final body = frames
        .map(
          (e) =>
              'id: ${e['seq']}\nevent: ${e['kind']}\ndata: ${jsonEncode(e)}\n\n',
        )
        .join();

    final client = MockClient.streaming((request, bodyStream) async {
      expect(request.url.path, '/api/v1/tasks/42/stream');
      expect(request.url.queryParameters['after'], '0');
      return http.StreamedResponse(
        Stream.value(utf8.encode(body)),
        200,
        headers: {'content-type': 'text/event-stream'},
      );
    });

    final transport = HttpTransport(
      baseUrl: 'http://127.0.0.1:4141',
      token: 'x' * 24,
      client: client,
    );
    addTearDown(transport.dispose);

    final events = await transport.taskStream(42).toList();
    expect(events, hasLength(3));
    expect(events[0].type, 'run.thinking');
    expect(events[0].data?['text'], '先看课表');
    expect(events[1].type, 'run.tool');
    expect(events[1].data?['tool'], 'read');
    expect(events[1].data?['task_id'], 42);
    expect(events[2].type, 'run.delta');
    expect(events[2].data?['text'], '今天三件事');
  });

  test('非 200 时抛传输错误', () async {
    final client = MockClient.streaming(
      (request, bodyStream) async =>
          http.StreamedResponse(Stream.value(const <int>[]), 404),
    );
    final transport = HttpTransport(
      baseUrl: 'http://127.0.0.1:4141',
      token: 'x' * 24,
      client: client,
    );
    addTearDown(transport.dispose);

    await expectLater(
      transport.taskStream(9).toList(),
      throwsA(isA<TransportException>()),
    );
  });
}
