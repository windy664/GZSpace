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
  testWidgets('用户消息靠右、助手消息靠左', (tester) async {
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
          ChatTurn(role: ChatRole.user, text: '短消息', at: 1),
          ChatTurn(
            role: ChatRole.assistant,
            text: '回答',
            at: 2,
            taskId: 1,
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
    await tester.pump(const Duration(milliseconds: 400));

    // 只在消息列表里找，避免命中页头的会话标题。
    final list = find.byType(ListView);
    final user = tester.getRect(
      find.descendant(of: list, matching: find.text('短消息')).first,
    );
    final assistant = tester.getRect(
      find.descendant(of: list, matching: find.textContaining('回答')).first,
    );
    final width = tester.view.physicalSize.width;

    // 用户消息右对齐：中心明显在右半边，且右边缘贴近内容列右侧。
    expect(user.center.dx, greaterThan(width / 2), reason: '用户消息应靠右');
    expect(user.right, greaterThan(assistant.right), reason: '用户气泡应比助手正文更靠右');
    // 助手消息左对齐。
    expect(assistant.center.dx, lessThan(width / 2), reason: '助手消息应靠左');
  });
}
