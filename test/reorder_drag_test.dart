import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/conversation_list.dart';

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
  testWidgets('长按拖动可以改变会话顺序', (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.addAll([
      Conversation(id: 'a', updatedAt: 3, turns: [], title: '会话甲'),
      Conversation(id: 'b', updatedAt: 2, turns: [], title: '会话乙'),
      Conversation(id: 'c', updatedAt: 1, turns: [], title: '会话丙'),
    ]);
    controller.selectConversation('a');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 280,
            height: 800,
            child: ConversationList(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(controller.visibleConversations.map((item) => item.id).toList(), [
      'a',
      'b',
      'c',
    ]);

    final start = tester.getCenter(find.text('会话甲'));
    final gesture = await tester.startGesture(start);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    // 移到第二行中心（DragTarget 需要指针落在目标行内）。
    final target = tester.getCenter(find.text('会话乙'));
    await gesture.moveBy(target - start);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.up();
    await tester.pumpAndSettle();

    final order = controller.visibleConversations
        .map((item) => item.id)
        .toList();
    expect(order.first, isNot('a'), reason: '长按拖动后甲不应仍在第一位: $order');
  });
}
