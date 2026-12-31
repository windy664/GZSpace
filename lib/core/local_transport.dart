/// 本机模式：FFI 起进程内 ru41（回环 HTTP），数据面仍走 HTTP 契约。
///
/// 背景（Ru41 C1）：FFI 只有 21 个方法，而前端用了 40 个（聊天/消息/办事/
/// 智慧树登录/课表/SSE）。重复实现一遍接口没有意义——让 Rust 在同进程里起
/// 一台只监听 `127.0.0.1` 的 `ru41 serve`，端口与令牌随机、由 `local.start`
/// 回写，前端照常走 [HttpTransport]。
///
/// 生命周期：
/// 1. `FfiTransport.open` 打开句柄（SQLite / 凭据库）；
/// 2. `local.start` 起本地栈，拿到 `base_url + token`；
/// 3. 所有 [call]/[events]/[taskStream] 交给 HTTP 传输；
/// 4. `dispose` 时先 `local.stop`，再关句柄。
library;

import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'ffi_transport.dart';
import 'http_transport.dart';
import 'transport.dart';

class LocalTransport implements Ru41Transport {
  LocalTransport._(this._ffi, this._http, this._started);

  final FfiTransport _ffi;
  final HttpTransport _http;
  final Map<String, dynamic> _started;

  /// 本地栈起的 job 名（内建 `todo-remind` + 静态插件）。
  List<String> get jobs =>
      ((_started['jobs'] as List?) ?? const []).map((e) => '$e').toList();

  int get port => (_started['port'] as num?)?.toInt() ?? 0;

  /// 与本地栈共用同一份 SQLite；系统后台执行要靠它打开同一个库。
  String get dbPath => _ffi.dbPath;

  /// 打开句柄并在同进程起本地栈。
  ///
  /// [engine] 为 true 时同时跑调度（抓取 + 到点提醒）；纯阅读可关掉。
  /// 传入 [port] / [token] 只在测试或需要固定地址时用，默认都由 Rust 随机。
  static Future<LocalTransport> open({
    required String libraryPath,
    String? dbPath,
    bool engine = true,
    int? port,
    String? token,
  }) async {
    // 移动端的默认数据目录不能交给 Rust（进程 cwd 是 `/`，`.ru41` 不可写）。
    // 桌面可以用 Rust 的平台目录；Android/iOS 用 path_provider 算好再传。
    var targetDb = dbPath;
    if ((targetDb == null || targetDb.isEmpty) &&
        (Platform.isAndroid || Platform.isIOS)) {
      final dir = await getApplicationSupportDirectory();
      final home = Directory('${dir.path}/ru41');
      await home.create(recursive: true);
      targetDb = '${home.path}/state.db';
    }
    final ffi = await FfiTransport.open(libraryPath: libraryPath, dbPath: targetDb);
    try {
      final started = await ffi.call('local.start', {
        'engine': engine,
        'port': ?port,
        'token': ?token,
      });
      if (started is! Map) {
        throw const TransportException('unavailable', 'local.start 没有返回端口');
      }
      final map = started.map((key, value) => MapEntry('$key', value));
      final baseUrl = '${map['base_url'] ?? ''}';
      final localToken = '${map['token'] ?? ''}';
      if (baseUrl.isEmpty || localToken.isEmpty) {
        throw TransportException(
          'unavailable',
          'local.start 返回不完整：$map',
        );
      }
      await ffi.primeStatus();
      final http = HttpTransport(baseUrl: baseUrl, token: localToken);
      return LocalTransport._(ffi, http, map);
    } catch (_) {
      await ffi.dispose();
      rethrow;
    }
  }

  @override
  String get label => 'local:${_http.baseUrl}';

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) =>
      _http.call(method, params);

  @override
  Stream<TransportEvent> events({int? after}) => _http.events(after: after);

  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      _http.taskStream(taskId, after: after);

  @override
  Future<void> dispose() async {
    try {
      await _ffi.call('local.stop');
    } catch (_) {
      // 停机失败也要关句柄：句柄 Drop 会收掉 runtime。
    }
    await _http.dispose();
    await _ffi.dispose();
  }
}
