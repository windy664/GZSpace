import 'transport.dart';

enum ZhihuishuQrStatus {
  pending,
  scanned,
  confirmed,
  expired,
  failed,
  cancelled,
  unknown;

  static ZhihuishuQrStatus parse(String? raw) => switch (raw) {
    'pending' => ZhihuishuQrStatus.pending,
    'scanned' => ZhihuishuQrStatus.scanned,
    'confirmed' => ZhihuishuQrStatus.confirmed,
    'expired' => ZhihuishuQrStatus.expired,
    'failed' => ZhihuishuQrStatus.failed,
    'cancelled' => ZhihuishuQrStatus.cancelled,
    _ => ZhihuishuQrStatus.unknown,
  };
}

class ZhihuishuLoginStatus {
  const ZhihuishuLoginStatus({
    required this.loggedIn,
    this.method = 'cookies',
    this.checkedAt,
  });

  final bool loggedIn;
  final String method;
  final DateTime? checkedAt;

  factory ZhihuishuLoginStatus.fromJson(Map<String, dynamic> json) =>
      ZhihuishuLoginStatus(
        loggedIn: json['logged_in'] == true,
        method: '${json['method'] ?? 'cookies'}',
        checkedAt: DateTime.tryParse('${json['checked_at'] ?? ''}'),
      );
}

class ZhihuishuQrSession {
  const ZhihuishuQrSession({
    required this.sessionId,
    required this.status,
    required this.qrLink,
    required this.qrImageBase64,
    required this.expiresAt,
    this.method = 'qrcode',
  });

  final String sessionId;
  final String method;
  final ZhihuishuQrStatus status;
  final String qrLink;
  final String qrImageBase64;
  final DateTime? expiresAt;

  factory ZhihuishuQrSession.fromJson(Map<String, dynamic> json) =>
      ZhihuishuQrSession(
        sessionId: '${json['session_id'] ?? ''}',
        method: '${json['method'] ?? 'qrcode'}',
        status: ZhihuishuQrStatus.parse('${json['status'] ?? 'pending'}'),
        qrLink: '${json['qr_link'] ?? ''}',
        qrImageBase64: '${json['qr_image_base64'] ?? ''}',
        expiresAt: DateTime.tryParse('${json['expires_at'] ?? ''}'),
      );
}

class ZhihuishuQrState {
  const ZhihuishuQrState({
    required this.sessionId,
    required this.status,
    this.message,
    this.outcome,
  });

  final String sessionId;
  final ZhihuishuQrStatus status;
  final String? message;
  final String? outcome;

  factory ZhihuishuQrState.fromJson(Map<String, dynamic> json) =>
      ZhihuishuQrState(
        sessionId: '${json['session_id'] ?? ''}',
        status: ZhihuishuQrStatus.parse('${json['status'] ?? ''}'),
        message: (json['message'] as String?)?.trim().isEmpty == true
            ? null
            : json['message'] as String?,
        outcome: (json['outcome'] as String?)?.trim().isEmpty == true
            ? null
            : json['outcome'] as String?,
      );
}

/// 智慧树扫码登录 API（Ru41 后端代理 cookies 写入）。
class ZhihuishuLoginService {
  const ZhihuishuLoginService(this.transport);

  final Ru41Transport transport;

  Future<ZhihuishuLoginStatus> status() async {
    final raw = await transport.call('zhihuishu.login.status');
    final map = _asMap(raw);
    return ZhihuishuLoginStatus.fromJson(map);
  }

  Future<ZhihuishuQrSession> start() async {
    final raw = await transport.call('zhihuishu.login.qr', const {});
    final map = _asMap(raw);
    final session = ZhihuishuQrSession.fromJson(map);
    if (session.sessionId.isEmpty) {
      throw const TransportException('bad_response', '后端没有返回 session_id');
    }
    return session;
  }

  Future<ZhihuishuQrState> poll(String sessionId) async {
    final raw = await transport.call('zhihuishu.login.qr.status', {
      'session_id': sessionId,
    });
    final map = _asMap(raw);
    return ZhihuishuQrState.fromJson(map);
  }

  Future<void> cancel(String sessionId) async {
    await transport.call('zhihuishu.login.qr.cancel', {
      'session_id': sessionId,
    });
  }

  Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    throw const TransportException('bad_response', '后端返回格式不正确');
  }
}
