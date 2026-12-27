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

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // 先思考：当前段展开。
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.thinking',
        data: {'task_id': 42, 'text': '先看看课表，再查截止时间。'},
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('正在思考'), findsOneWidget);
    expect(find.textContaining('先看看课表'), findsOneWidget);

    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.tool',
        data: {'task_id': 42, 'tool': 'jwxt.classes', 'phase': 'start'},
      ),
    );
    // 再吐正文：思考段自动折叠，正文出现。
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.delta',
        data: {'task_id': 42, 'text': '今天有 3 件事'},
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('今天有 3 件事'), findsOneWidget);
    expect(find.text('jwxt.classes'), findsOneWidget);
    expect(find.textContaining('思考过程'), findsOneWidget);
    // 工具标签在上，思考控件在下
    expect(
      tester.getTopLeft(find.text('jwxt.classes')).dy,
      lessThan(tester.getTopLeft(find.textContaining('思考过程')).dy),
    );
    expect(find.textContaining('先看看课表'), findsNothing);

    // 再思考一段：新开一块并展开，旧的保持折叠。
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.thinking',
        data: {'task_id': 42, 'text': '补充截止时间。'},
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('正在思考'), findsOneWidget);
    expect(find.textContaining('补充截止时间'), findsOneWidget);
    expect(find.textContaining('先看看课表'), findsNothing);
  });
  testWidgets('同名工具合并成 ×N，点开能看每次详情', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(
        id: 'c2',
        updatedAt: 1,
        turns: [
          ChatTurn(
            role: ChatRole.assistant,
            text: '',
            at: 1,
            taskId: 43,
            status: TaskStatus.running,
          ),
        ],
      ),
    );
    controller.selectConversation('c2');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    for (var index = 0; index < 3; index++) {
      controller.applyRunEvent(
        TransportEvent(
          type: 'run.tool',
          data: {
            'task_id': 43,
            'tool': 'bash',
            'phase': 'start',
            'detail': 'ls /tmp/$index',
          },
        ),
      );
      controller.applyRunEvent(
        TransportEvent(
          type: 'run.tool',
          data: {
            'task_id': 43,
            'tool': 'bash',
            'phase': 'end',
            'detail': 'ls /tmp/$index',
          },
        ),
      );
    }
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('bash ×3'), findsOneWidget);
    expect(find.text('bash'), findsNothing);

    await tester.tap(find.text('bash ×3'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('第 1 次'), findsOneWidget);
    expect(find.textContaining('ls /tmp/0'), findsOneWidget);
  });

  testWidgets('思考过程变长时自动跟随到底部', (tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(
        id: 'c3',
        updatedAt: 1,
        turns: [
          ChatTurn(role: ChatRole.user, text: '开始吧', at: 1),
          ChatTurn(
            role: ChatRole.assistant,
            text: '',
            at: 2,
            taskId: 44,
            status: TaskStatus.running,
          ),
        ],
      ),
    );
    controller.selectConversation('c3');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    for (var index = 0; index < 120; index++) {
      controller.applyRunEvent(
        TransportEvent(
          type: 'run.thinking',
          data: {'task_id': 44, 'text': '思考第 $index 段，需要换行。\\n'},
        ),
      );
    }
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    final list = tester.widget<ListView>(find.byType(ListView).first);
    final scroll = list.controller!;
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    expect(scroll.position.pixels, closeTo(scroll.position.maxScrollExtent, 2));
  });
}
