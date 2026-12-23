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

/// 本地生成快照：`GOLDEN=1 flutter test --update-goldens test/streaming_golden_test.dart`
void main() {
  final enabled = Platform.environment['GOLDEN'] == '1';

  testWidgets('流式思考与工具调用快照', (tester) async {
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
          ChatTurn(role: ChatRole.user, text: '看下明天课表，顺便查电费', at: 1),
          ChatTurn(
            role: ChatRole.assistant,
            text: '明天 3-4 节《数据库系统》，G703。电费余额 23.6 元。',
            at: 2,
            taskId: 42,
            status: TaskStatus.succeeded,
          ),
        ],
      ),
    );
    controller.selectConversation('c1');

    // 用真实事件接口喂进去，模拟后端流
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.thinking',
        data: {'task_id': 42, 'text': '先调 jwxt 拿课表，再查 ecard 余额。'},
      ),
    );
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.tool',
        data: {'task_id': 42, 'tool': 'jwxt.classes', 'phase': 'end'},
      ),
    );
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.tool',
        data: {'task_id': 42, 'tool': 'ecard.balance', 'phase': 'end'},
      ),
    );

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

    // 展开思考过程
    await tester.tap(find.textContaining('思考过程'));
    await tester.pump(const Duration(milliseconds: 300));

    await expectLater(
      find.byType(ChatView),
      matchesGoldenFile('goldens/streaming.png'),
    );
  }, skip: !enabled);
}
