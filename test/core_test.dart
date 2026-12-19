import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/api_client.dart';
import 'package:gzspace/core/models.dart';

void main() {
  group('SseFrameParser', () {
    test('空行结束一帧，多行 data 用换行拼接', () {
      final parser = SseFrameParser();
      expect(parser.addLine('id: 42'), isNull);
      expect(parser.addLine('event: task.succeeded'), isNull);
      expect(parser.addLine('data: {"a":1}'), isNull);
      expect(parser.addLine('data: second'), isNull);
      final frame = parser.addLine('');
      expect(frame, isNotNull);
      expect(frame!.id, '42');
      expect(frame.event, 'task.succeeded');
      expect(frame.data, '{"a":1}\nsecond');
    });

    test('注释行与无 data 的帧不产生事件', () {
      final parser = SseFrameParser();
      expect(parser.addLine(': keepalive'), isNull);
      expect(parser.addLine('event: ping'), isNull);
      expect(parser.addLine(''), isNull);
    });

    test('value 的一个前导空格被吃掉，其余保留', () {
      final parser = SseFrameParser();
      parser.addLine('data:  two spaces');
      final frame = parser.addLine('');
      expect(frame!.data, ' two spaces');
    });
  });

  group('Interaction', () {
    test('优先用 summary 作为正文', () {
      final item = Interaction.fromDocument({
        'id': 'doc-1',
        'revision': 1,
        'value': {
          'id': 'i-1',
          'method': 'approval',
          'status': 'pending',
          'summary': '是否提交作业？',
          'detail': {'作业': '实验二'},
          'options': [
            {'decision': 'accept'},
          ],
          'expires_at': 0,
        },
      });
      expect(item.body, '是否提交作业？');
      expect(item.pending, isTrue);
      expect(item.options, hasLength(1));
    });

    test('没有 summary 时回退到 detail 的 JSON', () {
      final item = Interaction.fromDocument({
        'id': 'doc-2',
        'value': {
          'id': 'i-2',
          'method': 'question',
          'status': 'pending',
          'detail': {'k': 'v'},
          'options': const [],
          'expires_at': 0,
        },
      });
      expect(item.body, contains('"k": "v"'));
    });
  });

  group('models', () {
    test('TaskItem 按 snake_case 解析状态', () {
      final task = TaskItem.fromJson({
        'id': 7,
        'backend': 'pi',
        'status': 'retry_scheduled',
        'summary': null,
      });
      expect(task.status, TaskStatus.retryScheduled);
      expect(task.status.isTerminal, isFalse);
    });

    test('未知状态不抛异常', () {
      expect(TaskStatus.parse('brand_new'), TaskStatus.unknown);
    });

    test('DomainEvent 缺可选字段也能解析', () {
      final event = DomainEvent.fromJson({
        'id': 1,
        'version': 1,
        'kind': 'task.queued',
        'occurred_at': '2026-12-19T10:00:00Z',
        'resource_id': 'task:1',
        'status': 'queued',
      });
      expect(event.taskId, isNull);
      expect(event.kind, 'task.queued');
    });
  });

  group('baseUrl', () {
    test('去掉结尾斜杠', () {
      expect(
        ApiClient.normalizeBaseUrl('http://192.168.1.223:4141///'),
        'http://192.168.1.223:4141',
      );
    });

    test('空 token 时不带 Authorization 头', () {
      final client = ApiClient(baseUrl: 'http://127.0.0.1:4141');
      expect(client.hasToken, isFalse);
      expect(client.configured, isTrue);
    });
  });
}
