import 'dart:io';

import 'package:gzspace/core/ffi_transport.dart';

Future<void> main() async {
  final lib = Platform.environment['RU41_FFI_LIB']!;
  final db = '/tmp/opencode/dart-probe.db';
  for (final path in [db, '$db-wal', '$db-shm']) {
    final file = File(path);
    if (file.existsSync()) file.deleteSync();
  }

  final stopwatch = Stopwatch()..start();
  void mark(String label) {
    stderr.writeln('${stopwatch.elapsedMilliseconds}ms $label');
  }

  mark('opening');
  final t = await FfiTransport.open(libraryPath: lib, dbPath: db);
  mark('opened');

  final status = await t.call('meta.status');
  mark('meta.status -> ${status.runtimeType}');

  final created = await t.call('todos.create', {'title': 'probe'});
  mark('create -> ${created['id']}');

  final list = await t.call('todos.list', {'view': 'all'});
  mark('list -> ${list.length}');

  final id = created['id'] as String;
  final done = await t.call('todos.complete', {'id': id});
  mark('complete -> ${done['status']}');

  await t.dispose();
  mark('disposed');
}
