/// C ABI 传输：`dart:ffi` + 专用 isolate。
///
/// 为什么必须用 isolate（契约 §4.2）：Dart 的 `Pointer` **不能跨 isolate 传递**，
/// 所以句柄在哪个 isolate 创建，就只能在那个 isolate 使用。这里开一个常驻
/// worker isolate，UI 与它之间只传 JSON 字符串。
///
/// 事件回调（契约 §9）：Rust 从任意后台线程调 `ru41_event_cb`，Dart 侧用
/// `NativeCallable.listener` 接收 —— 它能被任意线程调用，但会在**创建它的
/// isolate 的事件循环**上执行，所以回调里只做「复制字符串 + 转发」，绝不阻塞。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import 'transport.dart';

class FfiTransport implements Ru41Transport {
  FfiTransport._(this._control, this._worker, this._inbox);

  final SendPort _control;
  final Isolate _worker;
  final ReceivePort _inbox;
  StreamSubscription<dynamic>? _subscription;

  final _pending = <int, Completer<dynamic>>{};
  final _events = StreamController<TransportEvent>.broadcast();
  final _opened = Completer<void>();
  int _nextId = 0;
  bool _closed = false;
  String _dbPath = '';

  @override
  String get label => 'ffi:${_dbPath.isEmpty ? 'local' : _dbPath}';

  /// 打开瘦核心。
  ///
  /// [libraryPath] 是 `libru41_ffi.so/.dylib` 或 `ru41_ffi.dll` 的绝对路径；
  /// [dbPath] 为空时由 Rust 走默认查找（桌面可以，移动端必须传）。
  static Future<FfiTransport> open({
    required String libraryPath,
    String? dbPath,
  }) async {
    final inbox = ReceivePort();
    final handshake = Completer<SendPort>();
    FfiTransport? transport;
    final buffered = <dynamic>[];

    final subscription = inbox.listen((message) {
      if (message is Map && message['op'] == 'handshake') {
        if (!handshake.isCompleted) {
          handshake.complete(message['port'] as SendPort);
        }
        return;
      }
      if (transport == null) {
        // open 结果可能在 transport 构造完成前到达，先缓存。
        buffered.add(message);
        return;
      }
      transport._handle(message);
    });

    final worker = await Isolate.spawn(
      _workerMain,
      <Object?>[inbox.sendPort, libraryPath, dbPath ?? ''],
      onError: inbox.sendPort,
      onExit: inbox.sendPort,
    );

    SendPort control;
    try {
      control = await handshake.future.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      await subscription.cancel();
      inbox.close();
      worker.kill(priority: Isolate.immediate);
      throw const TransportException('unavailable', 'FFI isolate 启动超时');
    }

    transport = FfiTransport._(control, worker, inbox);
    transport._subscription = subscription;
    for (final message in buffered) {
      transport._handle(message);
    }
    buffered.clear();

    try {
      await transport._opened.future.timeout(const Duration(seconds: 70));
    } on TimeoutException {
      await transport.dispose();
      throw const TransportException('busy', 'ru41_open 超时', retryable: true);
    }
    return transport;
  }

  void _handle(dynamic message) {
    if (message is! Map) return;
    switch (message['op']) {
      case 'opened':
        if (!_opened.isCompleted) _opened.complete();
      case 'open_failed':
        final error = TransportException(
          message['code'] as String? ?? 'unavailable',
          message['message'] as String? ?? 'open failed',
        );
        if (!_opened.isCompleted) _opened.completeError(error);
      case 'result':
        final id = message['id'] as int?;
        final completer = _pending.remove(id);
        if (completer == null) return;
        final rc = message['rc'] as int? ?? -1;
        if (rc == 0) {
          completer.complete(_decode(message['body'] as String?));
        } else {
          completer.completeError(_error(rc, message['body'] as String?));
        }
      case 'event':
        final raw = message['json'] as String?;
        if (raw != null) _emit(raw);
      case 'changed':
        _emit('{"type":"changed"}');
      case 'closed':
        _closed = true;
        final pendingClose = _pending.remove(message['id'] as int?);
        pendingClose?.complete(null);
      case 'fatal':
        for (final completer in _pending.values) {
          completer.completeError(
            TransportException(
              'internal',
              message['message'] as String? ?? 'worker crashed',
            ),
          );
        }
        _pending.clear();
    }
  }

  void _emit(String raw) {
    try {
      final json = jsonDecode(raw);
      if (json is Map<String, dynamic>) {
        _events.add(
          TransportEvent(
            type: json['type'] as String? ?? 'changed',
            at: (json['at'] as num?)?.toInt(),
          ),
        );
      }
    } catch (_) {
      // 事件解析失败不致命：界面靠「重拉列表」兜底。
    }
  }

  dynamic _decode(String? body) {
    if (body == null || body.isEmpty) return null;
    return jsonDecode(body);
  }

  TransportException _error(int rc, String? body) {
    if (body != null && body.isNotEmpty) {
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map) return parseErrorBody(rc, decoded);
      } catch (_) {}
    }
    return TransportException('internal', 'FFI rc=$rc');
  }

  Future<dynamic> _request(
    String op, {
    Map<String, dynamic>? params,
    Duration? timeLimit,
  }) {
    if (_closed) {
      return Future.error(
        const TransportException('unavailable', 'transport closed'),
      );
    }
    final id = _nextId++;
    final completer = Completer<dynamic>();
    _pending[id] = completer;
    _control.send(<String, Object?>{
      'op': op,
      'id': id,
      'body': params == null ? null : jsonEncode(params),
    });
    // 契约给的上界是 10s；留 2s 给 isolate 往返。
    return completer.future.timeout(
      timeLimit ?? const Duration(seconds: 12),
      onTimeout: () {
        _pending.remove(id);
        throw const TransportException('busy', '调用超时', retryable: true);
      },
    );
  }

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) =>
      _request('call', params: {'method': method, 'params': params ?? {}});

  @override
  Stream<TransportEvent> events() => _events.stream;

  /// 读取 `meta.status` 并记录 db 路径，供 [label] 展示。
  Future<void> primeStatus() async {
    final status = await call('meta.status');
    if (status is Map) _dbPath = status['db_path'] as String? ?? '';
  }

  @override
  Future<void> dispose() async {
    if (_closed) {
      await _shutdown();
      return;
    }
    try {
      await _request('close', timeLimit: const Duration(seconds: 6));
    } catch (_) {
      // 关闭失败也要往下走：下面会强杀 isolate。
    }
    _closed = true;
    await _shutdown();
  }

  Future<void> _shutdown() async {
    await _subscription?.cancel();
    _subscription = null;
    _inbox.close();
    if (!_events.isClosed) await _events.close();
    _worker.kill(priority: Isolate.beforeNextEvent);
  }
}

// ---------------------------------------------------------------------------
// worker isolate：所有 FFI 调用都发生在这里
// ---------------------------------------------------------------------------

typedef _AbiVersionC = Uint32 Function();
typedef _OpenC = Int32 Function(Pointer<Utf8>, Pointer<Pointer<Void>>);
typedef _CallC = Int32 Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Pointer<Utf8>>,
);
typedef _CloseC = Int32 Function(Pointer<Void>);
typedef _FreeStringC = Void Function(Pointer<Utf8>);
typedef _SubscribeC = Int32 Function(
  Pointer<Void>,
  Pointer<NativeFunction<Void Function(Pointer<Utf8>, Pointer<Void>)>>,
  Pointer<Void>,
  Pointer<Uint64>,
);
typedef _UnsubscribeC = Int32 Function(Pointer<Void>, Uint64);

const int _expectedAbi = 1;

void _workerMain(List<Object?> args) {
  final mainPort = args[0] as SendPort;
  final libraryPath = args[1] as String;
  final dbPath = args[2] as String;

  final inbox = ReceivePort();
  mainPort.send(<String, Object?>{'op': 'handshake', 'port': inbox.sendPort});

  DynamicLibrary library;
  try {
    library = DynamicLibrary.open(libraryPath);
  } catch (error) {
    mainPort.send(<String, Object?>{
      'op': 'open_failed',
      'code': 'unavailable',
      'message': '无法加载 $libraryPath：$error',
    });
    return;
  }

  final abiVersion = library.lookupFunction<_AbiVersionC, int Function()>(
    'ru41_abi_version',
  );
  if (abiVersion() != _expectedAbi) {
    mainPort.send(<String, Object?>{
      'op': 'open_failed',
      'code': 'abi_mismatch',
      'message': 'ABI 版本不匹配：期望 $_expectedAbi',
    });
    return;
  }

  final open = library
      .lookupFunction<
        _OpenC,
        int Function(Pointer<Utf8>, Pointer<Pointer<Void>>)
      >('ru41_open');
  final call = library
      .lookupFunction<
        _CallC,
        int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Pointer<Utf8>>)
      >('ru41_call');
  final close = library.lookupFunction<_CloseC, int Function(Pointer<Void>)>(
    'ru41_close',
  );
  final freeString = library
      .lookupFunction<_FreeStringC, void Function(Pointer<Utf8>)>(
        'ru41_free_string',
      );
  final subscribe = library
      .lookupFunction<
        _SubscribeC,
        int Function(
          Pointer<Void>,
          Pointer<NativeFunction<Void Function(Pointer<Utf8>, Pointer<Void>)>>,
          Pointer<Void>,
          Pointer<Uint64>,
        )
      >('ru41_subscribe');
  final unsubscribe = library
      .lookupFunction<_UnsubscribeC, int Function(Pointer<Void>, int)>(
        'ru41_unsubscribe',
      );

  final handlePtr = calloc<Pointer<Void>>();
  final config = dbPath.isEmpty
      ? '{}'
      : jsonEncode(<String, dynamic>{'db_path': dbPath});
  final configPtr = config.toNativeUtf8();
  final rc = open(configPtr, handlePtr);
  calloc.free(configPtr);
  final handle = handlePtr.value;
  calloc.free(handlePtr);
  if (rc != 0 || handle == nullptr) {
    mainPort.send(<String, Object?>{
      'op': 'open_failed',
      'code': 'unavailable',
      'message': 'ru41_open rc=$rc',
    });
    return;
  }

  // NativeCallable.listener：可被任意线程调用，回调投递到本 isolate。
  final callback =
      NativeCallable<Void Function(Pointer<Utf8>, Pointer<Void>)>.listener((
        Pointer<Utf8> data,
        Pointer<Void> _,
      ) {
        // ⚠️ 绝对不要读 data：listener 是异步投递，Rust 在回调返回后立即
        // 释放了那块 CString，读它就是 use-after-free（实测 FormatException，
        // 并会杀死 worker isolate）。契约修好前只当唤醒信号用。
        mainPort.send(<String, Object?>{'op': 'changed'});
      });
  final subIdPtr = calloc<Uint64>();
  final subRc = subscribe(handle, callback.nativeFunction, nullptr, subIdPtr);
  final subId = subIdPtr.value;
  calloc.free(subIdPtr);
  // 订阅失败不阻止使用：只是没有本地变更通知。

  mainPort.send(<String, Object?>{'op': 'opened'});

  inbox.listen((message) {
    if (message is! Map) return;
    switch (message['op']) {
      case 'call':
        final id = message['id'] as int?;
        final request = message['body'] as String? ?? '{}';
        final reqPtr = request.toNativeUtf8();
        final outPtr = calloc<Pointer<Utf8>>();
        final callRc = call(handle, reqPtr, outPtr);
        calloc.free(reqPtr);
        final bodyPtr = outPtr.value;
        final body = bodyPtr == nullptr ? null : bodyPtr.toDartString();
        if (bodyPtr != nullptr) freeString(bodyPtr);
        calloc.free(outPtr);
        mainPort.send(<String, Object?>{
          'op': 'result',
          'id': id,
          'rc': callRc,
          'body': body,
        });
      case 'close':
        if (subRc == 0) unsubscribe(handle, subId);
        callback.close();
        final closeRc = close(handle);
        mainPort.send(<String, Object?>{
          'op': 'closed',
          'id': message['id'],
          'rc': closeRc,
        });
        inbox.close();
    }
  });
}
