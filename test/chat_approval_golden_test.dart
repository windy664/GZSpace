import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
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

/// 仅在本地生成/比对视觉快照：`GOLDEN=1 flutter test --update-goldens ...`
/// CI 默认跳过（不同渲染后端会有像素差异）。
void main() {
  final enabled = Platform.environment['GOLDEN'] == '1';

  testWidgets('审批卡片视觉快照', (tester) async {
    // 测试环境默认没有中文字形，加载系统 Noto 让快照可读。
    final fontFile = File('/usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc');
    if (fontFile.existsSync()) {
      final bytes = fontFile.readAsBytesSync();
      final loader = FontLoader(
        'NotoCJK',
      )..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
      await loader.load();
    }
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
          ChatTurn(role: ChatRole.user, text: '帮我交作业', at: 1),
          ChatTurn(
            role: ChatRole.assistant,
            text: '草稿写好了，共 3200 字。\n\n## 结构\n\n1. 摘要\n2. 实验步骤\n\n正文与标题同字号，只靠字重区分。',
            at: 2,
            taskId: 9,
            status: TaskStatus.succeeded,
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
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4C6FFF)),
          useMaterial3: true,
          fontFamily: 'NotoCJK',
          extensions: [
            GptMarkdownThemeData(
              brightness: Brightness.light,
              h1: const TextStyle(
                fontSize: 16,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
              h2: const TextStyle(
                fontSize: 16,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
              h3: const TextStyle(
                fontSize: 16,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    await expectLater(
      find.byType(ChatView),
      matchesGoldenFile('goldens/chat_approval.png'),
    );
  }, skip: !enabled);
}
