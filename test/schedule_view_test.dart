import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/schedule_view.dart';

class _Calendar implements Ru41Transport {
  _Calendar(this.items);

  final List<Map<String, dynamic>> items;
  final calls = <String, List<Map<String, dynamic>?>>{};

  @override
  String get label => 'calendar';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    calls.putIfAbsent(method, () => []).add(params);
    if (method == 'calendar.list') return items;
    if (method == 'calendar.conflicts') return const [];
    return const {};
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('没有日程时显示空态', (tester) async {
    final controller = AppController(_Calendar(const []));
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: ScheduleView(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('这周还没有日程'), findsOneWidget);
  });

  testWidgets('按天分组的日程能渲染标题、时间与地点', (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 9, 0);
    final tomorrow = today.add(const Duration(days: 1));
    final controller = AppController(
      _Calendar([
        {
          'event_id': 'evt_1',
          'title': '组会',
          'location': '线上',
          'starts_at': today.millisecondsSinceEpoch ~/ 1000,
          'ends_at': (today.millisecondsSinceEpoch ~/ 1000) + 3600,
          'recurring': false,
        },
        {
          'event_id': 'evt_2',
          'title': '数据库系统',
          'location': 'G703',
          'starts_at': tomorrow.millisecondsSinceEpoch ~/ 1000,
          'ends_at': (tomorrow.millisecondsSinceEpoch ~/ 1000) + 5400,
          'recurring': true,
        },
      ]),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: ScheduleView(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('今天'), findsOneWidget);
    expect(find.text('组会'), findsOneWidget);
    expect(find.textContaining('线上'), findsOneWidget);
    expect(find.text('数据库系统'), findsOneWidget);
    expect(find.textContaining('G703'), findsOneWidget);
  });
}
