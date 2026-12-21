import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/models.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/chat_view.dart';

class _RecordingTransport implements Ru41Transport {
  final calls = <String, List<Map<String, dynamic>?>>{};

  @override
  String get label => 'recording';

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    calls.putIfAbsent(method, () => []).add(params);
    if (method == 'interactions.list') return const [];
    return const {};
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();

  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('待审批卡片内联在助手回合下，点选项会发 reply', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final transport = _RecordingTransport();
    final controller = AppController(transport);
    addTearDown(controller.dispose);

    controller.conversations.add(
      Conversation(
        id: 'c1',
        updatedAt: 1,
        turns: [
          ChatTurn(role: ChatRole.user, text: '帮我交作业', at: 1),
          ChatTurn(
            role: ChatRole.assistant,
            text: '草稿写好了。',
            at: 2,
            taskId: 9,
            status: TaskStatus.running,
          ),
        ],
      ),
    );
    controller.selectConversation('c1');
    controller.interactions = [
      Interaction(
        id: 'int_1',
        method: 'approval',
        status: 'pending',
        summary: '是否把实验报告提交到教学平台？',
        options: const [
          {'decision': 'accept', 'label': '提交'},
          {'decision': 'reject', 'label': '不提交'},
        ],
        expiresAt:
            DateTime.now()
                .add(const Duration(hours: 2))
                .millisecondsSinceEpoch ~/
            1000,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('是否把实验报告提交到教学平台？'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '提交'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '提交'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final replies = transport.calls['interactions.reply'] ?? const [];
    expect(replies, hasLength(1));
    expect(replies.first?['id'], 'int_1');
    expect(replies.first?['response'], {'decision': 'accept', 'label': '提交'});
  });
}
