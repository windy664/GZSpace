import 'package:flutter_test/flutter_test.dart';
import 'package:gzspace/core/emoji.dart';
import 'package:gzspace/core/emoji_data.dart';
import 'package:gzspace/core/messages_models.dart';

void main() {
  test('表情短码转成 emoji（用户示例）', () {
    expect(convertEmojiCodes('～[握手][握手]'), '～🤝🤝');
  });

  test('经典 QQ / TIM 短码与英文别名都能识别', () {
    expect(convertEmojiCodes('[微笑]'), '🙂');
    expect(convertEmojiCodes('[奋斗]'), '💪');
    expect(convertEmojiCodes('[糗大了]'), '😳');
    expect(convertEmojiCodes('[發][发财]'), '🀄🀄');
    expect(convertEmojiCodes('[Smile]'), '🙂');
  });

  test('未知方括号内容原样保留，不误伤正常文字', () {
    expect(convertEmojiCodes('[作业]明天交'), '[作业]明天交');
    expect(convertEmojiCodes('矩阵 [1,2] 和 [a b]'), '矩阵 [1,2] 和 [a b]');
    expect(convertEmojiCodes('没有表情'), '没有表情');
  });

  test('消息展示时转换，原始 text 保持不动（复制/重发用原文）', () {
    final message = MsgMessage(
      platform: 'zhihuishu',
      id: 'm1',
      conversationId: 'c1',
      senderId: 'u1',
      timestampMs: 1,
      text: '收到～[握手][握手]',
    );
    expect(message.displayText, '收到～🤝🤝');
    expect(message.text, '收到～[握手][握手]');
  });

  test('词表已覆盖主流短码（来自开源项目生成）', () {
    expect(emojiByCode.length, greaterThanOrEqualTo(300));
    expect(emojiByCode['握手'], '🤝');
  });
}
