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
  testWidgets('流式正文、思考与工具调用可以渲染', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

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
            taskId: 42,
            status: TaskStatus.running,
          ),
        ],
      ),
    );
    controller.selectConversation('c1');

    // 模拟后端将来会发的流式事件
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.thinking',
        data: {'task_id': 42, 'text': '先看看课表，再查截止时间。'},
      ),
    );
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.tool',
        data: {'task_id': 42, 'tool': 'jwxt.classes', 'phase': 'start'},
      ),
    );
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.delta',
        data: {'task_id': 42, 'text': '今天有 3 件事'},
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('今天有 3 件事'), findsOneWidget);
    expect(find.text('jwxt.classes'), findsOneWidget);
    expect(find.textContaining('思考过程'), findsOneWidget);

    // 展开思考
    await tester.tap(find.textContaining('思考过程'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('先看看课表'), findsOneWidget);
  });
}
