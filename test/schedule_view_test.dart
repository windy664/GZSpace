import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/schedule_view.dart';

class _Calendar implements Ru41Transport {
  _Calendar(this.items, {this.todayItems = const []});

  final List<Map<String, dynamic>> items;
  final List<Map<String, dynamic>> todayItems;
  final calls = <String, List<Map<String, dynamic>?>>{};

  @override
  String get label => 'calendar';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    calls.putIfAbsent(method, () => []).add(params);
    if (method == 'calendar.list') return items;
    if (method == 'calendar.today') return todayItems;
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

Future<void> _pump(WidgetTester tester, _Calendar calendar) async {
  final controller = AppController(calendar);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(home: ScheduleView(controller: controller)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('空周只显示空态，不铺空时段；右上角可新建', (tester) async {
    await _pump(tester, _Calendar(const []));

    expect(find.text('这周没有日程'), findsOneWidget);
    expect(find.text('07:00'), findsNothing);
    expect(find.text('08:00'), findsNothing);
    expect(find.byTooltip('新建日程'), findsOneWidget);
    // 待办区始终在下方
    expect(find.text('待办'), findsOneWidget);
  });

  testWidgets('按天分组、按开始时间排序，只显示开始时间', (tester) async {
    await _pump(
      tester,
      _Calendar([
        _event('evt_1', '组会', _atWeekday(3, 14), location: '线上'),
        _event('evt_2', '数据库系统', _atWeekday(3, 9)),
        _event('evt_3', '早课', _atWeekday(6, 8)),
      ]),
    );

    expect(find.text('组会'), findsOneWidget);
    expect(find.text('数据库系统'), findsOneWidget);
    expect(find.text('早课'), findsOneWidget);

    // 同一天按时间：09:00 在 14:00 上面
    final early = tester.getTopLeft(find.text('数据库系统')).dy;
    final late = tester.getTopLeft(find.text('组会')).dy;
    expect(early, lessThan(late));

    // 时间轴只有「日程开始的时刻」：08:00 / 09:00 / 14:00，空档不排
    expect(find.text('08:00'), findsNWidgets(2));
    expect(find.text('09:00'), findsNWidgets(2)); // 刻度 + 块内
    expect(find.text('14:00'), findsNWidgets(2));
    expect(find.text('07:00'), findsNothing);
    expect(find.text('10:00'), findsNothing);
    expect(find.text('13:00'), findsNothing);
    expect(find.text('20:00'), findsNothing);
    // 结束时间不显示
    expect(find.textContaining('结束'), findsNothing);
    // 地点只在详情里，表格块不显示
    expect(find.textContaining('线上'), findsNothing);
  });

  testWidgets('今天已过去的日程会被 calendar.today 补回来', (tester) async {
    final morning = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
      0,
      30,
    );
    await _pump(
      tester,
      _Calendar(const [], todayItems: [_event('evt_past', '早八', morning)]),
    );

    expect(find.text('早八'), findsOneWidget);
    expect(find.text('00:30'), findsNWidgets(2));
  });

  testWidgets('点日程看详情，右键可取消', (tester) async {
    await _pump(
      tester,
      _Calendar([_event('evt_1', '组会', _atWeekday(3, 9), location: '线上')]),
    );

    await tester.tap(find.text('组会'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('线上'), findsWidgets);
    await tester.tap(find.text('关闭'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('关闭'), findsNothing);
  });

  testWidgets('翻到下一周再回到本周', (tester) async {
    await _pump(tester, _Calendar([_event('evt_1', '组会', _atWeekday(3, 9))]));

    expect(find.text('组会'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('组会'), findsNothing);
    expect(find.text('回到本周'), findsOneWidget);

    await tester.tap(find.text('回到本周'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('组会'), findsOneWidget);
  });

  testWidgets('待办：勾选划线、可添加新条目', (tester) async {
    await _pump(tester, _Calendar(const []));

    expect(find.text('1 / 4'), findsOneWidget);
    await tester.ensureVisible(find.text('读完《操作系统概念》第 6–8 章'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('读完《操作系统概念》第 6–8 章'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('2 / 4'), findsOneWidget);

    final input = find.byType(TextField).last;
    await tester.ensureVisible(input);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(input, '每天背 20 个单词');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('每天背 20 个单词'), findsOneWidget);
    expect(find.text('2 / 5'), findsOneWidget);
  });
}
