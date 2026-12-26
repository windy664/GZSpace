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
  final historyCalls = <Map<String, dynamic>?>[];
  bool failZhihuishuConversations = false;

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
        if (params?['platform'] == 'zhihuishu') {
          if (failZhihuishuConversations) {
            throw const TransportException(
              'internal',
              'zhihuishu down',
              retryable: false,
            );
          }
          return [
            {
              'platform': 'zhihuishu',
              'id': 'z1',
              'name': '智慧树群',
              'kind': 'group',
              'member_count': 3,
            },
          ];
        }
        return [
          {
            'platform': 'chaoxing',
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
        historyCalls.add(params);
        final before = params?['before_id']?.toString();
        final days = params?['days'];
        if (before == 'h1') {
          return {
            'messages': [
              {
                'platform': 'chaoxing',
                'id': 'h0',
                'conversation_id': 'c1',
                'sender_id': 'm1',
                'sender_name': '何毅',
                'timestamp': 1798124422000,
                'text': '更早一条',
                'kind': 'text',
              },
            ],
            'has_more': false,
            'next_before_id': null,
          };
        }
        if (days == 1) {
          return {
            'messages': [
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
            ],
            'has_more': true,
            'next_before_id': 'h1',
          };
        }
        if (params?['platform'] == 'zhihuishu') {
          return {
            'messages': [
              {
                'platform': 'zhihuishu',
                'id': 'zh1',
                'conversation_id': 'z1',
                'sender_id': 'u1',
                'sender_name': '刘丹',
                'timestamp': 1798124400000,
                'text': '智慧树旧消息',
                'kind': 'text',
              },
            ],
            'has_more': false,
            'next_before_id': null,
          };
        }
        return {
          'messages': [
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
          ],
          'has_more': true,
          'next_before_id': 'h1',
        };
      case 'messages.send':
        final text = '${params?['text']}';
        sent.add(text);
        return {
          'platform': 'chaoxing',
          'id': 's1',
          'conversation_id': 'c1',
          'sender_id': 'me',
          'sender_name': '我',
          'timestamp': 1798124425000,
          'text': text,
          'kind': 'text',
        };
      case 'messages.recall':
        return {'success': true};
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

Future<_Messages> _pump(
  WidgetTester tester, {
  String? profileName,
  Size size = const Size(1300, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final transport = _Messages();
  final controller = AppController(transport);
  if (profileName != null) {
    controller.profile = UserProfile(name: profileName);
  }
  addTearDown(controller.dispose);
  addTearDown(() async {
    // 卸掉页面以取消轮询 Timer。
    await tester.pumpWidget(const SizedBox.shrink());
  });
  await tester.pumpWidget(
    MaterialApp(home: MessagesPage(controller: controller)),
  );
  await tester.pump(); // bootstrap
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 800));
  return transport;
}

void main() {
  testWidgets('合并多平台会话，无平台 ChoiceChip，新建仍可用', (tester) async {
    await _pump(tester);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byTooltip('新建群聊'), findsOneWidget);
    expect(find.text('测试群'), findsWidgets);
    expect(find.text('智慧树群'), findsWidgets);
  });

  testWidgets('窄屏会话列表铺满宽度，点进会话后可返回', (tester) async {
    await _pump(tester, size: const Size(720, 780));
    expect(tester.getSize(find.byType(MessagesPage)).width, 720);
    expect(find.text('测试群'), findsWidgets);
    // 列表态不应同时看到聊天输入框。
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('测试群').first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('第一条'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('测试群'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('智慧树会话失败时学习通列表仍可用', (tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final transport = _Messages()..failZhihuishuConversations = true;
    final controller = AppController(transport);
    addTearDown(controller.dispose);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
    });
    await tester.pumpWidget(
      MaterialApp(home: MessagesPage(controller: controller)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('测试群'), findsWidgets);
    expect(find.text('智慧树群'), findsNothing);
  });

  testWidgets('按最新消息时间排序：测试群在智慧树群之上', (tester) async {
    await _pump(tester);
    final testY = tester.getTopLeft(find.text('测试群').first).dy;
    final zhsY = tester.getTopLeft(find.text('智慧树群').first).dy;
    expect(testY < zhsY, isTrue);
  });

  testWidgets('首屏读 messages 分页对象，不带小 days', (tester) async {
    final transport = await _pump(tester);
    await tester.tap(find.text('测试群').first);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('第一条'), findsOneWidget);
    expect(find.text('何毅'), findsWidgets);
    expect(find.text('我的消息'), findsOneWidget);

    final firstPages = transport.historyCalls.where(
      (p) =>
          p?['platform'] == 'chaoxing' &&
          p?['before_id'] == null &&
          p?['days'] == null,
    );
    expect(firstPages.isNotEmpty, isTrue);
    expect(firstPages.first?['limit'], 50);
  });

  testWidgets('上滑用 before_id 拉更旧并 prepend', (tester) async {
    final transport = await _pump(tester);
    await tester.tap(find.text('测试群').first);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('加载更早消息'), findsOneWidget);
    await tester.tap(find.text('加载更早消息'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('更早一条'), findsOneWidget);
    expect(transport.historyCalls.any((p) => p?['before_id'] == 'h1'), isTrue);
  });

  testWidgets('发送文本走后端接口并显示消息', (tester) async {
    final transport = await _pump(tester);
    await tester.tap(find.text('测试群').first);
    await tester.pump(const Duration(milliseconds: 400));

    await tester.enterText(find.byType(TextField).last, '你好');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump(const Duration(milliseconds: 500));

    expect(transport.sent, ['你好']);
    expect(find.text('你好'), findsOneWidget);
  });

  testWidgets('自己的消息右键可撤回', (tester) async {
    final transport = await _pump(tester, profileName: '我');
    await tester.tap(find.text('测试群').first);
    await tester.pump(const Duration(milliseconds: 400));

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
