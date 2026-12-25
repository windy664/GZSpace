import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 运行期连接配置：优先用系统钥匙串里的值，没有才退回编译期注入。
///
/// - Android：EncryptedSharedPreferences / Keystore
/// - iOS / macOS：Keychain
/// - Windows：DPAPI（Credentials）
/// - Linux：libsecret（GNOME Keyring / KWallet）
class SecureConfig {
  static const _baseKey = 'ru41_base_url';
  static const _tokenKey = 'ru41_token';

  static const _storage = FlutterSecureStorage();

  /// 读回已保存的配置；任一项缺失就返回 null（由调用方用编译期默认值）。
  static Future<({String baseUrl, String token})?> load() async {
    try {
      final base = await _storage.read(key: _baseKey);
      final token = await _storage.read(key: _tokenKey);
      if (base == null || base.trim().isEmpty) return null;
      return (baseUrl: base.trim(), token: (token ?? '').trim());
    } catch (_) {
      // 钥匙串不可用（比如没装 libsecret）时安静退回编译期配置。
      return null;
    }
  }

  static Future<bool> save({
    required String baseUrl,
    required String token,
  }) async {
    try {
      await _storage.write(key: _baseKey, value: baseUrl.trim());
      await _storage.write(key: _tokenKey, value: token.trim());
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> clear() async {
    try {
      await _storage.delete(key: _baseKey);
      await _storage.delete(key: _tokenKey);
    } catch (_) {
      // 同上：清理失败不影响当前会话。
    }
  }
}
