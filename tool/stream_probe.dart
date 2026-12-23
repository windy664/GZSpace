import 'dart:io';

import 'package:gzspace/core/http_transport.dart';

/// 用前端的 TaskStream 客户端读真实任务流：
/// `dart run tool/stream_probe.dart <taskId>`
Future<void> main(List<String> args) async {
  final taskId = int.parse(args.first);
  final token = File('/tmp/opencode/ru41-api-token.txt')
      .readAsStringSync()
      .trim();
  final base =
      Platform.environment['RU41_PROBE_BASE'] ?? 'http://192.168.1.223:4141';
  final transport = HttpTransport(baseUrl: base, token: token);
  var count = 0;
  await for (final event in transport.taskStream(taskId)) {
    // ignore: avoid_print
    print('${event.type}\t${event.data}');
    if (++count >= 12) break;
  }
  await transport.dispose();
}
