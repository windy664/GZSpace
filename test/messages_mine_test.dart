import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/local_store.dart';
import 'package:gzspace/core/messages_disk_cache.dart';
import 'package:gzspace/core/messages_models.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/social/messages_page.dart';

/// 智慧树的默认头像：多人共用同一张公共图片（不是个人头像）。
const _sharedAvatar =
    'https://image.zhihuishu.com/zhs/ablecommons/demo/201804/'
    '2fda728cc2b64f888783641eda8d30fb.jpg';

class _MemCache extends MessagesDiskCache {
  _MemCache(this.snapshot);

  final MessagesCacheSnapshot snapshot;

  @override
  Future<MessagesCacheSnapshot?> load() async => snapshot;

  @override
  void scheduleSave(MessagesCacheSnapshot snapshot) {}

  @override
  Future<void> saveNow(MessagesCacheSnapshot snapshot) async {}

  @override
  void dispose() {}
}

class _ZhsMessages implements Ru41Transport {
  @override
  String get label => 'messages';

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    switch (method) {
      case 'messages.platforms':
        return [
          {
            'id': 'zhihuishu',
            'name': '智慧树',
            'capabilities': {'members': true, 'history': true},
          },
        ];
      case 'messages.conversations':
        return [
          {
            'platform': 'zhihuishu',
            'id': 'z1',
            'name': '测试班群',
            'kind': 'group',
            'member_count': 3,
          },
        ];
      case 'messages.members':
        return [
          {
            'platform': 'zhihuishu',
            'id': 'rHSwcfWYnt',
            'name': '蔡承峰',
            'avatar': _sharedAvatar,
          },
          {
            'platform': 'zhihuishu',
            'id': '2DLnOao9yh',
            'name': '193****9883',
            'avatar': _sharedAvatar,
          },
          {
            'platform': 'zhihuishu',
            'id': 'v79rdURMlp',
            'name': '高东发',
            'avatar': 'https://example.com/other.png',
          },
        ];
      case 'messages.history':
        return {
          'messages': [
            {
              'platform': 'zhihuishu',
              'id': 'm1',
              'conversation_id': 'z1',
              'sender_id': '2DLnOao9yh',
              'sender_name': '黄俊翔',
              'timestamp': 1798533698000,
              'text': '老师我肚子痛晚点到@高东发 ',
              'kind': 'text',
            },
          ],
          'has_more': false,
          'next_before_id': null,
        };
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

Future<void> _pump(
  WidgetTester tester, {
  required String profileName,
  MessagesCacheSnapshot? snapshot,
}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(_ZhsMessages());
  controller.profile = UserProfile(name: profileName, avatarUrl: _sharedAvatar);
  addTearDown(controller.dispose);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
  });
  await tester.pumpWidget(
    MaterialApp(
      home: MessagesPage(
        controller: controller,
        diskCache: snapshot == null ? null : _MemCache(snapshot),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 800));
  await tester.tap(find.text('测试班群').first);
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('共用默认头像的别人的消息不能画成自己的', (tester) async {
    // 本地资料头像 = 智慧树默认头像，与发送者（黄俊翔）的成员头像一模一样。
    await _pump(tester, profileName: '高');

    final text = find.text('老师我肚子痛晚点到@高东发 ');
    expect(text, findsOneWidget);
    // 对方的群聊消息靠左，并显示发送者姓名。
    expect(
      tester.getCenter(text).dx,
      lessThan(tester.view.physicalSize.width / 2),
      reason: '别人的消息应在左侧',
    );
    expect(find.text('黄俊翔'), findsOneWidget);
  });

  testWidgets('已知自己的平台 id 时只按 id 判断，同名也不当成自己', (tester) async {
    const snapshot = MessagesCacheSnapshot(
      platforms: [
        MessagePlatform(
          id: 'zhihuishu',
          name: '智慧树',
          capabilities: MessageCapabilities(members: true, history: true),
        ),
      ],
      conversations: [
        MessageConversation(
          platform: 'zhihuishu',
          id: 'z1',
          name: '测试班群',
          kind: 'group',
        ),
      ],
      histories: {},
      members: {},
      previews: {},
      previewAtsMs: {},
      hasMore: {},
      nextBeforeIds: {},
      selfIds: {'zhihuishu': 'rHSwcfWYnt'},
    );
    // 本地昵称恰好和发送者同名，但 id 不是自己。
    await _pump(tester, profileName: '黄俊翔', snapshot: snapshot);

    final text = find.text('老师我肚子痛晚点到@高东发 ');
    expect(text, findsOneWidget);
    expect(
      tester.getCenter(text).dx,
      lessThan(tester.view.physicalSize.width / 2),
      reason: '同名的人发的消息也应在左侧',
    );
  });
}
