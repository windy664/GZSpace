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
  testWidgets('悬停出现手柄，按下即可拖动排序', (tester) async {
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

    // 鼠标悬停到第一行，手柄出现
    final hover = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await hover.addPointer(location: Offset.zero);
    await hover.moveTo(tester.getCenter(find.text('会话甲')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.drag_indicator), findsWidgets);

    // 直接按住手柄拖动（无需长按）
    final handle = tester.getCenter(find.byIcon(Icons.drag_indicator).first);
    final drag = await tester.startGesture(handle);
    await tester.pump(const Duration(milliseconds: 50));
    final target = tester.getCenter(find.text('会话乙'));
    await drag.moveBy(target - handle);
    await tester.pump(const Duration(milliseconds: 50));
    await drag.up();
    await tester.pumpAndSettle();

    final order = controller.visibleConversations
        .map((item) => item.id)
        .toList();
    expect(order.first, isNot('a'), reason: '手柄拖动后甲不应仍在首位: $order');
  });
}
