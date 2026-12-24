import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/ui/social/social_chat_page.dart';

void main() {
  testWidgets('聊天页：会话列表、发送、正在输入与自动回复', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: SocialChatPage()));
    await tester.pump(const Duration(milliseconds: 300));

    // 三个演示会话
    expect(find.text('王小明'), findsWidgets);
    expect(find.text('数据库课程设计'), findsOneWidget);
    expect(find.text('李老师'), findsOneWidget);

    // 发送
    await tester.enterText(find.byType(TextField), '晚上一起自习？');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump(const Duration(milliseconds: 200));
    // 消息流 + 会话列表预览都会出现
    expect(find.text('晚上一起自习？'), findsWidgets);

    // 1.2s 后出现「正在输入」
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    // 3 个呼吸点在 typing 指示器里（用 Opacity 包裹）
    expect(find.byType(Opacity), findsWidgets);

    // 2.4s 后收到演示回复
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.textContaining('演示回复'), findsWidgets);
  });
}
