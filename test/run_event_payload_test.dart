import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/models.dart';
import 'package:gzspace/core/transport.dart';

class _Noop implements Ru41Transport {
  @override
  String get label => 'noop';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async =>
      null;
  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

void main() {
  test('事件字段是对象/数字时不会崩（只取可当文字的部分）', () {
    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(
        id: 'c1',
        updatedAt: 1,
        turns: [
          ChatTurn(
            role: ChatRole.assistant,
            text: '',
            at: 1,
            taskId: 7,
            status: TaskStatus.running,
          ),
        ],
      ),
    );

    // 后端演进期可能把 text/tool/phase 发成结构化对象。
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.tool',
        data: {
          'task_id': 7,
          'tool': {
            'name': 'read',
            'input': {'path': '/tmp/a'},
          },
          'phase': {'value': 'start'},
          'detail': {'text': '读取文件'},
        },
      ),
    );
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.delta',
        data: {
          'task_id': 7,
          'text': {'text': '完成'},
        },
      ),
    );
    // 数字/空值也不能炸。
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.thinking',
        data: {'task_id': 7, 'text': 42},
      ),
    );

    final turn = controller.conversations.first.turns.first;
    expect(turn.tools.single.name, 'read');
    expect(turn.tools.single.detail, '读取文件');
    expect(turn.text, '完成');
  });

  test('思考与正文按事件顺序交错，不合成一大块', () {
    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    final turn = ChatTurn(
      role: ChatRole.assistant,
      at: 1,
      taskId: 3,
      status: TaskStatus.running,
    );
    controller.conversations.add(
      Conversation(id: 'c1', updatedAt: 1, turns: [turn]),
    );

    void thinking(String text) {
      controller.applyRunEvent(
        TransportEvent(
          type: 'run.thinking',
          data: {'task_id': 3, 'text': text},
        ),
      );
    }

    void delta(String text) {
      controller.applyRunEvent(
        TransportEvent(type: 'run.delta', data: {'task_id': 3, 'text': text}),
      );
    }

    thinking('先查课表。');
    delta('今天有两节课。');
    thinking('再看作业。');
    delta('还有一份报告。');

    expect(turn.parts.map((part) => part.kind), [
      TurnPartKind.thinking,
      TurnPartKind.answer,
      TurnPartKind.thinking,
      TurnPartKind.answer,
    ]);
    expect(turn.parts.map((part) => part.text).toList(), [
      '先查课表。',
      '今天有两节课。',
      '再看作业。',
      '还有一份报告。',
    ]);
    // 兼容聚合字段。
    expect(turn.thinking, '先查课表。再看作业。');
    expect(turn.text, '今天有两节课。还有一份报告。');
  });

  test('同名工具重复 start 不叠标签；end 关掉对应调用；可再次起停', () {
    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    final turn = ChatTurn(
      role: ChatRole.assistant,
      text: '',
      at: 1,
      taskId: 9,
      status: TaskStatus.running,
    );
    controller.conversations.add(
      Conversation(id: 'c1', updatedAt: 1, turns: [turn]),
    );

    void tool(String phase) {
      controller.applyRunEvent(
        TransportEvent(
          type: 'run.tool',
          data: {'task_id': 9, 'tool': 'search', 'phase': phase},
        ),
      );
    }

    tool('start');
    tool('start'); // 重复
    expect(turn.tools, hasLength(1));
    expect(turn.tools.single.running, isTrue);

    tool('end');
    expect(turn.tools.single.running, isFalse);

    tool('start');
    tool('end');
    expect(turn.tools, hasLength(2));
    expect(turn.tools.every((item) => !item.running), isTrue);
  });
}
