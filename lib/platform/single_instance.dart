/// 桌面单实例：第二次启动只唤醒已有窗口，不再开第二个进程。
///
/// 实现只用 `dart:io`（不引新依赖，也不依赖平台插件）：
/// - 第一个实例监听 `127.0.0.1:<port>`；
/// - 后到的实例连一下、发 `show` 就退出；
/// - 第一个实例收到连接后把窗口显示/置前（`window_manager`）。
///
/// 为什么用回环 TCP 而不是锁文件：Windows/macOS/Linux 行为一致，
/// 进程崩溃时端口随进程释放（没有「残留锁文件」问题）。
library;

import 'dart:async';
import 'dart:io';

class SingleInstance {
  SingleInstance({this.port = 47831, this.host = '127.0.0.1'});

  final int port;
  final String host;

  ServerSocket? _server;

  /// 激活事件：第二次启动（或再次点快捷方式）时触发。
  ///
  /// 非 broadcast、保留事件——窗口还没 ready 时到来的激活不会丢。
  final _activations = StreamController<void>();

  Stream<void> get activations => _activations.stream;

  bool get isPrimary => _server != null;

  /// 抢主实例。`false` 表示已有实例在跑（并已通知它显示窗口）。
  Future<bool> acquire() async {
    try {
      final server = await ServerSocket.bind(
        InternetAddress(host),
        port,
        shared: false,
      );
      _server = server;
      server.listen(
        (socket) async {
          try {
            socket.write('show');
            await socket.flush();
          } catch (_) {
            // 对端提前断开不影响主实例。
          } finally {
            await socket.close();
          }
          if (!_activations.isClosed) _activations.add(null);
        },
        onError: (_) {},
      );
      return true;
    } on SocketException {
      await _notifyPrimary();
      return false;
    }
  }

  Future<void> _notifyPrimary() async {
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(milliseconds: 800),
      );
      socket.write('show');
      await socket.flush();
      await socket.close();
    } catch (_) {
      // 端口在但连不上（旧版本/异常进程）：当作没有实例，正常启动。
    }
  }

  Future<void> dispose() async {
    await _server?.close();
    _server = null;
    // 没有监听者时 `close()` 的 Future 不会完成，不能 await（测试里会挂）。
    if (!_activations.isClosed) {
      unawaited(_activations.close());
    }
  }
}
