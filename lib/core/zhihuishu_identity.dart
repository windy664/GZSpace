/// 从本机 polymas / 智慧树 cookie 读取当前用户头像与姓名。
///
/// Ru41 生产机也用同一份 cookie 文件形态；桌面端默认读
/// `~/.local/share/polymas-openai/cookies.json`，可用 `POLYMAS_COOKIE_FILE` 覆盖。
library;

import 'dart:convert';
import 'dart:io';

class ZhihuishuIdentity {
  const ZhihuishuIdentity({
    required this.name,
    required this.avatarUrl,
    this.nid,
    this.uuid,
  });

  final String name;
  final String avatarUrl;
  final String? nid;
  final String? uuid;
}

/// 解析智慧树身份；文件不存在或字段缺失时返回 null。
Future<ZhihuishuIdentity?> loadZhihuishuIdentity({String? cookiePath}) async {
  final path = cookiePath?.trim().isNotEmpty == true
      ? cookiePath!.trim()
      : _defaultCookiePath();
  final file = File(path);
  if (!await file.exists()) return null;
  try {
    final raw = jsonDecode(await file.readAsString());
    if (raw is! Map) return null;
    final encoded = raw['AI-POLY-UINFO']?.toString();
    if (encoded == null || encoded.trim().isEmpty) return null;
    final decoded = Uri.decodeComponent(encoded);
    final info = jsonDecode(decoded);
    if (info is! Map) return null;
    final avatar = '${info['avatar'] ?? info['headPicUrl'] ?? ''}'.trim();
    final name = '${info['realName'] ?? info['userName'] ?? info['name'] ?? ''}'
        .trim();
    if (avatar.isEmpty && name.isEmpty) return null;
    return ZhihuishuIdentity(
      name: name,
      avatarUrl: avatar,
      nid: info['nid']?.toString(),
      uuid: info['uuid']?.toString() ?? info['zhsUuid']?.toString(),
    );
  } catch (_) {
    return null;
  }
}

String _defaultCookiePath() {
  final fromEnv = Platform.environment['POLYMAS_COOKIE_FILE']?.trim();
  if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
  final home = Platform.environment['HOME'] ?? '';
  return '$home/.local/share/polymas-openai/cookies.json';
}
