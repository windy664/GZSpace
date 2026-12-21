import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/chat_view.dart';

class _Noop implements Ru41Transport {
  @override
  String get label => 'noop';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async =>
      null;
  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('权限模式可以切换', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(id: 'c1', updatedAt: 1, turns: []),
    );
    controller.selectConversation('c1');
    expect(controller.accessMode, AccessMode.auto);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('自主模式'));
    await tester.pumpAndSettle();
    expect(find.text('完全访问'), findsOneWidget);
    await tester.tap(find.text('完全访问'));
    await tester.pumpAndSettle();

    expect(controller.accessMode, AccessMode.full);
  });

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
