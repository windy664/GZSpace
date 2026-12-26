import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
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
  testWidgets('助手消息用 Markdown 渲染，用户消息保持纯文本', (tester) async {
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
          ChatTurn(role: ChatRole.user, text: '今天做什么', at: 1),
          ChatTurn(
            role: ChatRole.assistant,
            text: '1. **交报告**\n2. 组会\n\n```bash\nru41 status\n```',
            at: 2,
            taskId: 7,
            status: TaskStatus.succeeded,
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

    expect(find.byType(GptMarkdown), findsOneWidget);
    // 助手 Markdown 外包 SelectionArea，才能划选复制。
    expect(
      find.ancestor(
        of: find.byType(GptMarkdown),
        matching: find.byType(SelectionArea),
      ),
      findsOneWidget,
    );
    // 用户消息不经过 Markdown 渲染。
    expect(find.text('今天做什么'), findsAtLeastNWidgets(1));
    expect(find.byType(SelectableText), findsWidgets);
  });
}
