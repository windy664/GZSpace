import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/ffi_transport.dart';
import 'package:gzspace/core/transport.dart';

/// 真机集成测试：需要先构建 `crates/ru41-ffi` 并给出 .so 路径。
///
/// ```bash
/// RU41_FFI_LIB=~/Projects/Ru41/crates/ru41-ffi/target/release/libru41_ffi.so \
///   flutter test test/ffi_transport_test.dart
/// ```
void main() {
  final lib = Platform.environment['RU41_FFI_LIB'] ?? '';
  final skip = lib.isEmpty ? '未设置 RU41_FFI_LIB' : null;

  test('open / call / 事件 / close 全链路', () async {
    final dir = await Directory.systemTemp.createTemp('gzspace-ffi-');
    final db = '${dir.path}/state.db';
    final transport = await FfiTransport.open(libraryPath: lib, dbPath: db);
    addTearDown(() async {
      await transport.dispose();
      await dir.delete(recursive: true);
    });

    final status = await transport.call('meta.status');
    expect(status, isA<Map<String, dynamic>>());
    expect(status['abi_version'], 2);
    expect(status['db_path'], db);

    final events = <String>[];
    final sub = transport.events().listen((event) => events.add(event.type));

    final created = await transport.call('todos.create', {
      'title': '写周报',
      'priority': 'normal',
      'labels': ['工作'],
    });
    expect(created, isA<Map<String, dynamic>>());
    expect(created['title'], '写周报');
    final id = created['id'] as String;

    final listed = await transport.call('todos.list', {'view': 'all'});
    expect(listed, isA<List<dynamic>>());
    expect(listed.length, 1);
    expect(listed.first['id'], id);

    await transport.call('todos.complete', {'id': id});
    final overview = await transport.call('todos.overview');
    expect(overview, isA<Map<String, dynamic>>());

    // 写操作后应收到 todos.changed（同 handle 语义）。
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(events, contains('todos.changed'));

    // 错误模型：code 稳定，不依赖 message。
    await expectLater(
      transport.call('nope'),
      throwsA(
        isA<TransportException>().having(
          (e) => e.code,
          'code',
          'unknown_method',
        ),
      ),
    );
    await sub.cancel();
  }, skip: skip);

  test('open 失败时抛错而不是挂住', () async {
    await expectLater(
      FfiTransport.open(libraryPath: '/nonexistent/libru41_ffi.so'),
      throwsA(isA<TransportException>()),
    );
  }, skip: Platform.isLinux ? null : '只测 Linux 路径');
}
