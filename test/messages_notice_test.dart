import 'package:flutter_test/flutter_test.dart';
import 'package:gzspace/core/messages_models.dart';

void main() {
  test('system / recalled 文案与 notice 判定', () {
    final system = MsgMessage.fromJson({
      'platform': 'zhihuishu',
      'id': '1',
      'conversation_id': 'g',
      'sender_id': '',
      'sender_name': '',
      'timestamp': 1,
      'text': '加入群聊',
      'kind': 'system',
    });
    expect(system.isNotice, isTrue);
    expect(system.displayText, '加入群聊');

    final recalled = MsgMessage.fromJson({
      'platform': 'zhihuishu',
      'id': '2',
      'conversation_id': 'g',
      'sender_id': 'u1',
      'sender_name': '张三',
      'timestamp': 2,
      'text': '',
      'kind': 'recalled',
    });
    expect(recalled.isRecalled, isTrue);
    expect(recalled.displayText, '张三 撤回了一条消息');

    final anon = MsgMessage.fromJson({
      'platform': 'chaoxing',
      'id': '3',
      'conversation_id': 'g',
      'sender_id': 'u2',
      'timestamp': 3,
      'text': '',
      'kind': 'recalled',
    });
    expect(anon.displayText, '一条消息被撤回');
  });
}
