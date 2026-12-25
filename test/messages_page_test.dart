import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/local_store.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/social/messages_page.dart';

class _Messages implements Ru41Transport {
  final calls = <String, List<Map<String, dynamic>?>>{};
  final sent = <String>[];

  @override
  String get label => 'messages';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    calls.putIfAbsent(method, () => []).add(params);
    switch (method) {
      case 'messages.platforms':
        return [
          {
            'id': 'chaoxing',
            'name': '学习通',
            'capabilities': {
              'members': true,
              'history': true,
              'send_text': true,
              'recall': true,
              'create_conversation': true,
            },
          },
          {
            'id': 'zhihuishu',
            'name': '智慧树',
            'capabilities': {
              'members': true,
              'history': true,
              'send_text': true,
              'recall': true,
              'create_conversation': false,
              'rename_conversation': false,
            },
          },
        ];
      case 'messages.conversations':
        return [
          {
            'platform': params?['platform'],
            'id': 'c1',
            'name': '测试群',
            'kind': 'group',
            'member_count': 2,
          },
        ];
      case 'messages.members':
        return [
          {'platform': 'chaoxing', 'id': 'm1', 'name': '何毅', 'role': 'Member'},
          {'platform': 'chaoxing', 'id': 'me', 'name': '我', 'role': 'Member'},
        ];
      case 'messages.history':
        return [
          {
            'platform': 'chaoxing',
            'id': 'h1',
            'conversation_id': 'c1',
            'sender_id': 'm1',
            'sender_name': '',
            'timestamp': 1798124423000,
            'text': '第一条',
            'kind': 'text',
          },
          {
            'platform': 'chaoxing',
            'id': 'h2',
            'conversation_id': 'c1',
            'sender_id': 'me',
            'sender_name': '我',
            'timestamp': 1798124424000,
            'text': '我的消息',
            'kind': 'text',
          },
        ];
      case 'messages.send':
        final text = '${params?['text']}';
        sent.add(text);
        return {
          'sender_id': 'me',
          'message': {
            'platform': 'chaoxing',
            'id': 's1',
            'conversation_id': 'c1',
            'sender_id': 'me',
            'sender_name': '我',
            'timestamp': 1798124425000,
            'text': text,
            'kind': 'text',
          },
        };
      case 'messages.recall':
        return {'ok': true};
    }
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

Future<_Messages> _pump(WidgetTester tester, {String? profileName}) async {
  tester.view.physicalSize = const Size(1300, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final transport = _Messages();
  final controller = AppController(transport);
  if (profileName != null) {
    controller.profile = UserProfile(name: profileName);
  }
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(home: MessagesPage(controller: controller)),
  );
  await tester.pump(const Duration(milliseconds: 400));
  return transport;
}

void main() {
  testWidgets('平台能力位决定「新建群聊」是否出现', (tester) async {
    await _pump(tester);
    expect(find.byTooltip('新建群聊'), findsOneWidget);

    // 智慧树 create_conversation=false → 不显示
    await tester.tap(find.text('智慧树'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('新建群聊'), findsNothing);
    expect(find.text('测试群'), findsWidgets);
  });

  testWidgets('历史加载并用成员补 sender_name（学习通）', (tester) async {
    await _pump(tester);

    expect(find.text('测试群'), findsWidgets);
    expect(find.text('第一条'), findsOneWidget);
    // 学习通历史没有 sender_name，成员表按 sender_id 补名字
    expect(find.text('何毅'), findsWidgets);
    expect(find.text('我的消息'), findsOneWidget);
  });

  testWidgets('发送文本走后端接口并显示消息', (tester) async {
    final transport = await _pump(tester);

    await tester.enterText(find.byType(TextField).last, '你好');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump(const Duration(milliseconds: 500));

    expect(transport.sent, ['你好']);
    expect(find.text('你好'), findsOneWidget);
  });

  testWidgets('自己的消息右键可撤回', (tester) async {
    final transport = await _pump(tester, profileName: '我');

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('我的消息')),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('撤回'), findsOneWidget);
    await tester.tap(find.text('撤回'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('撤回').last);
    await tester.pump(const Duration(milliseconds: 300));

    expect(transport.calls['messages.recall']!.single!['message_id'], 'h2');
  });
}
