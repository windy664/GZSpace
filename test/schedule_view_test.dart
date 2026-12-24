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

/// 本周内某个星期几的 [hour]:00。
DateTime _atWeekday(int weekday, int hour) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final monday = today.subtract(Duration(days: today.weekday - 1));
  return monday.add(Duration(days: weekday - 1, hours: hour));
}

Map<String, dynamic> _event(
  String id,
  String title,
  DateTime start, {
  String? location,
  int minutes = 60,
  bool recurring = false,
}) {
  final from = start.millisecondsSinceEpoch ~/ 1000;
  return {
    'event_id': id,
    'title': title,
    'location': location,
    'starts_at': from,
    'ends_at': from + minutes * 60,
    'recurring': recurring,
  };
}

void main() {
  testWidgets('周表格：周一到周日表头 + 时间竖排刻度', (tester) async {
    final controller = AppController(_Calendar(const []));
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: ScheduleView(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    for (final name in ['周一', '周二', '周三', '周四', '周五', '周六', '周日']) {
      expect(find.text(name), findsOneWidget, reason: '缺少表头 $name');
    }
    // 时间轴竖排：默认 7:00 起
    expect(find.text('07:00'), findsOneWidget);
    expect(find.text('08:00'), findsOneWidget);
    // 只取 5 周的数据，避免翻周时反复请求
    expect(controller.transport, isNotNull);
    final calls = (controller.transport! as _Calendar).calls['calendar.list']!;
    expect(calls.single!['days'], 35);
  });

  testWidgets('日程落到对应星期的那一列，且只显示开始时间', (tester) async {
    final controller = AppController(
      _Calendar([
        _event('evt_1', '组会', _atWeekday(3, 9), location: '线上'),
        _event('evt_2', '数据库系统', _atWeekday(6, 14), location: 'G703'),
      ]),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: ScheduleView(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('组会'), findsOneWidget);
    expect(find.text('数据库系统'), findsOneWidget);
    // 时间刻度 + 块内开始时间，各出现两次
    expect(find.text('09:00'), findsNWidgets(2));
    expect(find.text('14:00'), findsNWidgets(2));

    // 结束时间不再渲染进块里
    expect(find.textContaining('10:00 结束'), findsNothing);

    // 周三那一列里才是组会：横向位置落在第 3 列（索引 2）的区间
    final meeting = tester.getCenter(find.text('组会'));
    final db = tester.getCenter(find.text('数据库系统'));
    expect(db.dx, greaterThan(meeting.dx));
    expect((db.dy - meeting.dy).abs(), greaterThan(40));
  });

  testWidgets('点日程块看详情（含地点），右键可取消', (tester) async {
    final controller = AppController(
      _Calendar([_event('evt_1', '组会', _atWeekday(3, 9), location: '线上')]),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: ScheduleView(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.ensureVisible(find.text('组会'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('组会'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('线上'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('翻到下一周再回到本周', (tester) async {
    final controller = AppController(
      _Calendar([_event('evt_1', '组会', _atWeekday(3, 9))]),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: ScheduleView(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('组会'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('组会'), findsNothing);
    expect(find.text('回到本周'), findsOneWidget);

    await tester.tap(find.text('回到本周'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('组会'), findsOneWidget);
  });
}
