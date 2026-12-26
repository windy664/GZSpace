import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/messages_models.dart';

void main() {
  test('media 字段解析，并且 id 中的 # 会被 URL 编码', () {
    final message = MsgMessage.fromJson({
      'platform': 'zhihuishu',
      'id': 'm1',
      'conversation_id': 'c1',
      'sender_id': 'u1',
      'timestamp': 1798124423000,
      'text': 'img.jpg',
      'kind': 'image',
      'media': {
        'id': 'm_400e5dc5@TGS#abc',
        'name': 'img.jpg',
        'size': 114346,
        'mime': 'image/jpeg',
      },
    });

    expect(message.media, isNotNull);
    expect(message.media!.name, 'img.jpg');
    expect(message.media!.size, 114346);
    final url = message.media!.url('http://host:4141');
    expect(
      url,
      'http://host:4141/api/v1/messages/media/m_400e5dc5%40TGS%23abc',
    );
    expect(url.contains('#abc'), isFalse);
  });

  test('没有 media 的附件消息仍用 text 占位', () {
    final message = MsgMessage.fromJson({
      'platform': 'chaoxing',
      'id': 'm2',
      'conversation_id': 'c1',
      'sender_id': 'u1',
      'timestamp': 1798124423000,
      'text': '作业.pdf',
      'kind': 'file',
    });
    expect(message.media, isNull);
    expect(message.displayText, '[文件] 作业.pdf');
  });
}
