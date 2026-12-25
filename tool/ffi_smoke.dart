import 'dart:io';

import 'package:gzspace/core/ffi_transport.dart';

/// FFI 冒烟：直接开库、调一次 meta.status，验证动态库 / ABI / 调用链。
///
///   dart run tool/ffi_smoke.dart build/linux/x64/release/bundle/lib/libru41_ffi.so /tmp/opencode/ffi-smoke.db
Future<void> main(List<String> args) async {
  final lib = args.isNotEmpty
      ? args[0]
      : 'build/linux/x64/release/bundle/lib/libru41_ffi.so';
  final db = args.length > 1 ? args[1] : '/tmp/opencode/ffi-smoke.db';
  if (!File(lib).existsSync()) {
    stderr.writeln('找不到 $lib');
    exit(2);
  }
  final transport = await FfiTransport.open(libraryPath: lib, dbPath: db);
  try {
    final status = await transport.call('meta.status');
    stdout.writeln('label=${transport.label}');
    stdout.writeln('status=$status');
  } finally {
    await transport.dispose();
  }
}
