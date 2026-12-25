import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/messages_disk_cache.dart';
import 'package:gzspace/core/messages_models.dart';

void main() {
  test('消息磁盘缓存可以往返', () async {
    final dir = await Directory.systemTemp.createTemp('gzspace-msg-cache-');
    addTearDown(() => dir.delete(recursive: true));
    final disk = MessagesDiskCache(root: dir);

    final snap = MessagesCacheSnapshot(
      platforms: [
        MessagePlatform(
          id: 'chaoxing',
          name: '学习通',
          capabilities: const MessageCapabilities(
            history: true,
            sendText: true,
          ),
        ),
      ],
      conversations: const [
        MessageConversation(
          platform: 'chaoxing',
          id: 'c1',
          name: '测试群',
          kind: 'group',
        ),
      ],
      histories: {
        'chaoxing:c1': [
          MsgMessage(
            platform: 'chaoxing',
            id: 'm1',
            conversationId: 'c1',
            senderId: 'u1',
            timestampMs: 1000,
            text: '你好',
          ),
        ],
      },
      members: {
        'chaoxing:c1': [
          const MessageMember(
            platform: 'chaoxing',
            id: 'u1',
            name: '何毅',
            avatar: 'http://x/a.png',
          ),
        ],
      },
      previews: const {'chaoxing:c1': '你好'},
      previewAtsMs: const {'chaoxing:c1': 1000},
      hasMore: const {'chaoxing:c1': true},
      nextBeforeIds: const {'chaoxing:c1': 'm1'},
      selfIds: const {'chaoxing': 'me'},
      currentKey: 'chaoxing:c1',
    );

    await disk.saveNow(snap);
    final loaded = await disk.load();
    expect(loaded, isNotNull);
    expect(loaded!.conversations.single.name, '测试群');
    expect(loaded.histories['chaoxing:c1']!.single.text, '你好');
    expect(loaded.members['chaoxing:c1']!.single.name, '何毅');
    expect(loaded.previews['chaoxing:c1'], '你好');
    expect(loaded.hasMore['chaoxing:c1'], isTrue);
    expect(loaded.currentKey, 'chaoxing:c1');
  });
}
