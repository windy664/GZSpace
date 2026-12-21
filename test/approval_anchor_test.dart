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
  testWidgets('审批卡片按 task_id 挂到对应回合', (tester) async {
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
          ChatTurn(role: ChatRole.user, text: '做 A', at: 1),
          ChatTurn(
            role: ChatRole.assistant,
            text: 'A 好了',
            at: 2,
            taskId: 11,
            status: TaskStatus.succeeded,
          ),
          ChatTurn(role: ChatRole.user, text: '做 B', at: 3),
          ChatTurn(
            role: ChatRole.assistant,
            text: 'B 需要确认',
            at: 4,
            taskId: 22,
            status: TaskStatus.succeeded,
          ),
        ],
      ),
    );
    controller.selectConversation('c1');
    controller.interactions = [
      Interaction(
        id: 'int_22',
        method: 'approval',
        status: 'pending',
        taskId: 22,
        summary: '任务 B 要写文件，允许吗？',
        options: const [
          {'decision': 'accept', 'label': '允许'},
        ],
        expiresAt:
            DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    final card = tester.getRect(find.text('任务 B 要写文件，允许吗？'));
    final turnB = tester.getRect(find.text('B 需要确认'));
    final turnA = tester.getRect(find.text('A 好了'));

    // 卡片应靠近 B 回合（在其下方），而不是挂到最早的 A 或最后。
    expect(card.top, greaterThan(turnB.top));
    expect(card.top, greaterThan(turnA.top));
    expect(card.top - turnB.top, lessThan(200));
  });
}
