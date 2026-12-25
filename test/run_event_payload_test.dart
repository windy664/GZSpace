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
}
