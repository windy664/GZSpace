/// 编译期配置。
///
/// 开发阶段直连生产机，不走登录流程。改地址不需要动代码：
///
/// ```bash
/// flutter run -d linux \
///   --dart-define=RU41_BASE_URL=http://192.168.1.223:4141 \
///   --dart-define=RU41_TOKEN=<token>
/// ```
///
/// `RU41_TOKEN` 留空时请求不带 Authorization 头 —— 后端如果要求认证，
/// 界面会直接把 401 显示出来，而不是假装连上了。
library;

class AppConfig {
  const AppConfig._();

  static const String baseUrl = String.fromEnvironment(
    'RU41_BASE_URL',
    defaultValue: 'http://192.168.1.223:4141',
  );

  static const String token = String.fromEnvironment('RU41_TOKEN');
}
