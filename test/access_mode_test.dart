import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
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
  test('拖动排序会写入 order', () {
    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.addAll([
      Conversation(id: 'a', updatedAt: 3, turns: []),
      Conversation(id: 'b', updatedAt: 2, turns: []),
      Conversation(id: 'c', updatedAt: 1, turns: []),
    ]);
    controller.reorderConversations(['a', 'b', 'c'], 2, 0, adjusted: true);
    final order = {
      for (final item in controller.conversations) item.id: item.order,
    };
    expect(order['c'], 0);
    expect(order['a'], 1);
    expect(order['b'], 2);
  });
}
