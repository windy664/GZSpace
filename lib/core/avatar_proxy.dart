/// 学习通头像 CDN 防盗链：经 Ru41 `GET /api/v1/messages/avatar` 代理。
///
/// 智慧树等其它域名仍直连原 URL。
library;

/// 后端白名单图床（与 Ru41 messages avatar 代理一致）。
const _chaoxingAvatarHosts = {
  'photo.chaoxing.com',
  'p.cldisk.com',
  'p.ananas.chaoxing.com',
  'im.chaoxing.com',
};

bool needsChaoxingAvatarProxy(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  return _chaoxingAvatarHosts.contains(host);
}

/// 解析后的头像请求：可能是原 URL，或带 Bearer 的代理 URL。
class ResolvedAvatar {
  const ResolvedAvatar({required this.url, this.headers});

  final String url;
  final Map<String, String>? headers;
}

/// [raw] 为空时 [ResolvedAvatar.url] 为空串。
ResolvedAvatar resolveMessageAvatar(
  String? raw, {
  required String baseUrl,
  required String token,
}) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty) return const ResolvedAvatar(url: '');
  if (!needsChaoxingAvatarProxy(trimmed)) {
    return ResolvedAvatar(url: trimmed);
  }
  final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
  if (base.isEmpty) {
    // 未配置后端时只能直连（多半 403），总比空白好排查。
    return ResolvedAvatar(url: trimmed);
  }
  final uri = Uri.parse('$base/api/v1/messages/avatar')
      .replace(queryParameters: {'url': trimmed});
  final headers = token.trim().isEmpty
      ? null
      : {'Authorization': 'Bearer ${token.trim()}'};
  return ResolvedAvatar(url: uri.toString(), headers: headers);
}
