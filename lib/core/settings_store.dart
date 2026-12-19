/// 本地设置：服务器地址与 API token。
///
/// token 属于凭据，优先放系统钥匙串（flutter_secure_storage：macOS/iOS
/// Keychain、Windows DPAPI、Linux libsecret、Android Keystore）。Linux 上如果
/// 没有 secret service（没装 keyring / 没跑 D-Bus），会退化成「仅本次运行
/// 有效」，并让 [persistent] 为 false —— 不静默，界面必须提示用户。
library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AppSettings {
  const AppSettings({required this.baseUrl, required this.token});

  final String baseUrl;
  final String token;

  bool get isValid => baseUrl.trim().isNotEmpty && token.trim().length >= 24;
}

class SettingsStore {
  SettingsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _baseUrlKey = 'ru41.base_url';
  static const _tokenKey = 'ru41.token';

  final FlutterSecureStorage _storage;

  /// 钥匙串不可用时暂存内存，避免功能直接不可用。
  AppSettings? _memory;

  /// 上次读写是否走了持久化存储。
  bool persistent = true;

  Future<AppSettings?> load() async {
    try {
      final baseUrl = await _storage.read(key: _baseUrlKey);
      final token = await _storage.read(key: _tokenKey);
      if (baseUrl == null || token == null) return _memory;
      return AppSettings(baseUrl: baseUrl, token: token);
    } catch (_) {
      persistent = false;
      return _memory;
    }
  }

  Future<void> save(AppSettings settings) async {
    _memory = settings;
    try {
      await _storage.write(key: _baseUrlKey, value: settings.baseUrl);
      await _storage.write(key: _tokenKey, value: settings.token);
      persistent = true;
    } catch (_) {
      persistent = false;
    }
  }

  Future<void> clear() async {
    _memory = null;
    try {
      await _storage.delete(key: _baseUrlKey);
      await _storage.delete(key: _tokenKey);
    } catch (_) {
      persistent = false;
    }
  }
}
