/// 编译期配置。
///
/// 开发阶段直连生产机，不走登录流程：
///
/// ```bash
/// flutter run -d linux --dart-define-from-file=dart_defines.json
/// ```
///
/// `dart_defines.json` 里可以是：
///
/// ```json
/// { "RU41_BASE_URL": "http://192.168.1.223:4141",
///   "RU41_TOKEN": "<token>",
///   "RU41_TRANSPORT": "ffi",
///   "RU41_FFI_LIB": "/abs/path/libru41_ffi.so",
///   "RU41_FFI_DB": "/abs/path/state.db" }
/// ```
///
/// `RU41_TRANSPORT` 支持 `http`（默认）与 `ffi`。FFI 模式下必须给
/// `RU41_FFI_LIB`；`RU41_FFI_DB` 留空时由 Rust 走默认查找（移动端必须显式给）。
library;

class AppConfig {
  const AppConfig._();

  static const String baseUrl = String.fromEnvironment(
    'RU41_BASE_URL',
    defaultValue: 'http://192.168.1.223:4141',
  );

  static const String token = String.fromEnvironment('RU41_TOKEN');

  /// `http` 或 `ffi`。
  static const String transport = String.fromEnvironment(
    'RU41_TRANSPORT',
    defaultValue: 'http',
  );

  /// `libru41_ffi.so` / `.dylib` / `ru41_ffi.dll` 的绝对路径。
  static const String ffiLibrary = String.fromEnvironment('RU41_FFI_LIB');

  /// SQLite 路径；空表示由 Rust 决定。
  static const String ffiDbPath = String.fromEnvironment('RU41_FFI_DB');

  static bool get useFfi => transport.toLowerCase() == 'ffi';
}
