/// 聊天表情短码 → Unicode emoji。
///
/// 学习通（环信）/ 智慧树（TIM）等平台的历史消息里，表情常是 `[握手]`
/// 这类文字短码；各端渲染不一致时就会直接露出方括号文字。
/// 这里在展示和发送时统一换成 Unicode emoji；短码不认识就原样保留，
/// 不会误伤 `[作业]` 这类正常方括号内容。
///
/// 词表来自 `emoji_data.dart`（由 `tool/gen_emoji_map.py` 从两个 MIT
/// 开源项目生成，352 个简繁中文 / 英文短码），不要手改生成文件。
library;

import 'emoji_data.dart';

/// 只匹配方括号里 1–8 个非空白字符，避免把长段引用当成表情。
final _emojiCodePattern = RegExp(r'\[([^\[\]\s]{1,8})\]');

/// 把 `[握手]` 这类已知表情短码换成 emoji；未知短码原样保留。
String convertEmojiCodes(String text) {
  if (!text.contains('[')) return text;
  return text.replaceAllMapped(_emojiCodePattern, (match) {
    final code = match.group(1)!;
    return emojiByCode[code] ?? match.group(0)!;
  });
}
