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

import 'dart:io';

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

  /// FFI 模式是否同时跑本机调度（抓取 + 到点提醒）；默认开。
  static const bool localEngine = bool.fromEnvironment(
    'RU41_LOCAL_ENGINE',
    defaultValue: true,
  );

  /// 学校两台常用入口：换网段时自动探测，不用重新编译。
  static const List<String> knownBaseUrls = [
    'http://192.168.50.1:4141',
    'http://192.168.1.223:4141',
  ];

  /// 探测顺序：钥匙串保存的 → 编译期 → 已知地址；去重保序。
  static List<String> candidateBaseUrls(String saved, String compiled) {
    final out = <String>[];
    for (final raw in [saved, compiled, ...knownBaseUrls]) {
      final url = raw.trim().replaceAll(RegExp(r'/+$'), '');
      if (url.isEmpty || out.contains(url)) continue;
      out.add(url);
    }
    return out;
  }

  static bool get useFfi => transport.toLowerCase() == 'ffi';

  /// 运行时动态库位置：
  /// 1. 显式 `RU41_FFI_LIB` 优先；
  /// 2. 桌面：可执行文件同目录下的 `libru41_ffi.so` / `.dylib` / `ru41_ffi.dll`；
  /// 3. Android：jniLibs 里的 `libru41_ffi.so`（按库名加载）；
  /// 4. iOS：静态链接进进程，用 `DynamicLibrary.process()`。
  static String get resolvedFfiLibrary {
    if (ffiLibrary.trim().isNotEmpty) return ffiLibrary.trim();
    // 鸿蒙：native 库随 HAP 打进 libs/arm64-v8a，按 soname 加载。
    if (Platform.operatingSystem == 'ohos') return 'libru41_ffi.so';
    if (Platform.isIOS) return '__process__';
    if (Platform.isAndroid) return 'libru41_ffi.so';
    final dir = File(Platform.resolvedExecutable).parent.path;
    final names = Platform.isWindows
        ? const ['ru41_ffi.dll']
        : Platform.isMacOS
        ? const ['libru41_ffi.dylib']
        : const ['libru41_ffi.so'];
    for (final name in names) {
      for (final sub in const ['', 'lib']) {
        final candidate = File(
          sub.isEmpty
              ? '$dir${Platform.pathSeparator}$name'
              : '$dir${Platform.pathSeparator}$sub'
                    '${Platform.pathSeparator}$name',
        );
        if (candidate.existsSync()) return candidate.path;
      }
    }
    // 交给系统库搜索路径（/usr/local/lib 等）。
    return names.first;
  }
}
