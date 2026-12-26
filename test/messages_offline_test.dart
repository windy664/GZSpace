import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/messages_disk_cache.dart';
import 'package:gzspace/core/messages_models.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/social/messages_page.dart';

class _MemoryCache extends MessagesDiskCache {
  _MemoryCache(this.snapshot);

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

class _Offline implements Ru41Transport {
  @override
  String get label => 'offline';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    if (method == 'messages.platforms' || method == 'messages.conversations') {
      throw const TransportException('network', 'offline');
    }
    return const [];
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
  testWidgets('后端连不上时展示磁盘缓存（会话 + 历史）', (tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const snapshot = MessagesCacheSnapshot(
      platforms: [
        MessagePlatform(
          id: 'chaoxing',
          name: '学习通',
          capabilities: MessageCapabilities(),
        ),
      ],
      conversations: [
        MessageConversation(
          platform: 'chaoxing',
          id: 'c1',
          name: '离线群',
          kind: 'group',
          memberCount: 2,
        ),
      ],
      histories: {
        'chaoxing:c1': [
          MsgMessage(
            platform: 'chaoxing',
            id: 'm1',
            conversationId: 'c1',
            senderId: 'u1',
            senderName: '何毅',
            timestampMs: 1798124423000,
            text: '缓存里的消息',
          ),
        ],
      },
      members: {},
      previews: {'chaoxing:c1': '缓存里的消息'},
      previewAtsMs: {'chaoxing:c1': 1798124423000},
      hasMore: {},
      nextBeforeIds: {},
      selfIds: {},
      currentKey: 'chaoxing:c1',
    );
    final cache = _MemoryCache(snapshot);

    final controller = AppController(_Offline());
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: MessagesPage(controller: controller, diskCache: cache),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('离线群'), findsWidgets);
    expect(find.text('缓存里的消息'), findsWidgets);
    // 明确告诉用户这是缓存，不是实时数据
    expect(find.text('离线 · 显示本地缓存'), findsWidgets);

    // 卸掉页面，取消轮询定时器，避免测试结束时还有异步 setState。
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
