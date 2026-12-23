import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/transport.dart';

/// 装配验证：发消息后自动订阅该任务的运行流。
class _Streaming implements Ru41Transport {
  final feed = StreamController<TransportEvent>.broadcast();
  final subscribed = <int>[];

  @override
  String get label => 'streaming';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    if (method == 'tasks.enqueue') {
      return {'id': 7, 'backend': 'pi', 'status': 'queued', 'summary': null};
    }
    if (method == 'interactions.list') return const [];
    return null;
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();

  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) {
    subscribed.add(taskId);
    return feed.stream;
  }

  @override
  Future<void> dispose() async => feed.close();
}

void main() {
  test('发送消息后自动订阅该任务流，事件落到对应回合', () async {
    final transport = _Streaming();
    final app = AppController(transport);
    addTearDown(app.dispose);
    app.conversations.add(Conversation(id: 'c1', updatedAt: 1, turns: []));
    app.selectConversation('c1');

    await app.sendChat('看下明天课表');
    expect(transport.subscribed, contains(7), reason: '发送后应订阅该任务流');

    transport.feed.add(
      const TransportEvent(
        type: 'run.thinking',
        data: {'task_id': 7, 'text': '先调 jwxt'},
      ),
    );
    transport.feed.add(
      const TransportEvent(
        type: 'run.tool',
        data: {'task_id': 7, 'tool': 'jwxt.classes', 'phase': 'end'},
      ),
    );
    // 事件是异步投递的，等一轮微任务。
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final turn = app.chat.last;
    expect(turn.thinking, '先调 jwxt');
    expect(turn.tools.single.name, 'jwxt.classes');
  });
}
