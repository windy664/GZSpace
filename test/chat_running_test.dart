import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/models.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/chat_view.dart';

class _NoopTransport implements Ru41Transport {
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
  testWidgets('运行中显示停止键与耗时', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_NoopTransport());
    addTearDown(controller.dispose);

    controller.conversations.add(
      Conversation(
        id: 'c1',
        updatedAt: 1,
        turns: [
          ChatTurn(role: ChatRole.user, text: '跑个任务', at: 1),
          ChatTurn(
            role: ChatRole.assistant,
            text: '',
            at: DateTime.now().millisecondsSinceEpoch,
            taskId: 42,
            status: TaskStatus.running,
          ),
        ],
      ),
    );
    controller.selectConversation('c1');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
    expect(find.textContaining('运行中'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward), findsNothing);
  });
}
