import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/models.dart';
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
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('底座芯片可以从菜单切换', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(id: 'c1', updatedAt: 1, turns: []),
    );
    controller.selectConversation('c1');
    controller.backends = const [
      BackendInfo(id: 'codex', name: 'codex'),
      BackendInfo(id: 'pi', name: 'pi', model: 'intern/Sage-S2.1-Flash'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // 没有选择、后端也没给默认时显示「默认模型」，不猜第一个。
    expect(controller.activeBackend, isNull);
    await tester.tap(find.text('默认模型'));
    await tester.pumpAndSettle();

    // 菜单里显示的是模型名，不是路由键。
    expect(find.text('intern/Sage-S2.1-Flash'), findsOneWidget);
    await tester.tap(find.text('intern/Sage-S2.1-Flash'));
    await tester.pumpAndSettle();

    expect(controller.activeBackend, 'pi');
    expect(controller.activeModelLabel, 'intern/Sage-S2.1-Flash');
  });
}
