import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/models.dart';
import 'package:gzspace/core/transport.dart';

class _Replay implements Ru41Transport {
  final requested = <int>[];

  @override
  String get label => 'replay';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    if (method == 'tasks.list') {
      return [
        {'id': 9, 'backend': 'pi', 'status': 'succeeded', 'summary': '旧结果'},
      ];
    }
    if (method == 'interactions.list') return const [];
    return null;
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();

  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) {
    requested.add(taskId);
    return Stream.fromIterable(const [
      TransportEvent(
        type: 'run.thinking',
        data: {'task_id': 9, 'text': '历史思考'},
      ),
      TransportEvent(
        type: 'run.tool',
        data: {'task_id': 9, 'tool': 'read', 'phase': 'end'},
      ),
      TransportEvent(type: 'run.delta', data: {'task_id': 9, 'text': '重复片段'}),
    ]);
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  test('打开会话会回放未加载过的历史回合', () async {
    final transport = _Replay();
    final app = AppController(transport);
    addTearDown(app.dispose);
    app.conversations.add(
      Conversation(
        id: 'c1',
        updatedAt: 1,
        turns: [
          ChatTurn(
            role: ChatRole.assistant,
            text: '旧结果',
            at: 1,
            taskId: 9,
            status: TaskStatus.succeeded,
          ),
        ],
      ),
    );

    app.selectConversation('c1');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(transport.requested, contains(9));
    final turn = app.chat.single;
    expect(turn.thinking, '历史思考');
    expect(turn.text, '旧结果', reason: '终态回放不应把正文再追加一遍');
    expect(turn.tools.single.name, 'read');
  });
}
