import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/schedule_view.dart';

class _Calendar implements Ru41Transport {
  _Calendar(this.items, {List<Map<String, dynamic>>? todos})
    : todos =
          todos ??
          [
            todoJson('t1', '读完《操作系统概念》第 6–8 章'),
            todoJson('t2', '把 GZSpace 的知识库接上后端'),
          ];

  final List<Map<String, dynamic>> items;

  /// 未完成待办；完成/新建直接改这个列表，overview 按它现算。
  final List<Map<String, dynamic>> todos;
  final calls = <String, List<Map<String, dynamic>?>>{};
  int _nextId = 10;

  @override
  String get label => 'calendar';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    calls.putIfAbsent(method, () => []).add(params);
    if (method == 'calendar.list') {
      final from = params?['from'] as int?;
      final to = params?['to'] as int?;
      if (from != null && to != null) {
        return items.whereType<Map<String, dynamic>>().where((item) {
          final start = item['starts_at'] as int;
          return start >= from && start < to;
        }).toList();
      }
      return items;
    }
    if (method == 'calendar.today') return const [];
    if (method == 'calendar.conflicts') return const [];
    if (method == 'todos.overview') {
      return {
        'overdue': <Map<String, dynamic>>[],
        'today': <Map<String, dynamic>>[],
        'recent': <Map<String, dynamic>>[],
        'long_term': <Map<String, dynamic>>[],
        'inbox': todos.where((t) => t['status'] == 'active').toList(),
      };
    }
    if (method == 'todos.create') {
      final title = params?['title'] as String? ?? '';
      todos.add(todoJson('t${_nextId++}', title));
      return todos.last;
    }
    if (method == 'todos.complete') {
      final id = params?['id'] as String?;
      for (final todo in todos) {
        if (todo['id'] == id) todo['status'] = 'completed';
      }
      return const {};
    }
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

Map<String, dynamic> todoJson(String id, String title) => {
  'id': id,
  'title': title,
  'status': 'active',
  'priority': 'normal',
  'labels': <String>[],
};

/// 今天 + [offset] 天的 [hour]:00。
DateTime _day(int offset, int hour) {
  final now = DateTime.now();
  return DateTime(
    now.year,
    now.month,
    now.day,
    hour,
  ).add(Duration(days: offset));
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

Future<_Calendar> _pump(
  WidgetTester tester,
  _Calendar calendar, {
  Size size = const Size(1200, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(calendar);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(home: ScheduleView(controller: controller)),
  );
  await tester.pump(const Duration(milliseconds: 300));
  // 待办卡首帧会补拉 overview。
  await tester.pump(const Duration(milliseconds: 100));
  return calendar;
}

void main() {
  testWidgets('第一页从昨天开始，时间轴只排日程所在的时刻', (tester) async {
    await _pump(
      tester,
      _Calendar([
        _event('evt_y', '昨天的复盘', _day(-1, 10)),
        _event('evt_t1', '数据库系统', _day(0, 9)),
        _event('evt_t2', '组会', _day(1, 14), location: '线上'),
        // 超过一页（7 天）的条目不该出现
        _event('evt_far', '下周的事', _day(9, 9)),
      ]),
    );

    // 昨天的日程在第一列
    expect(find.text('昨天的复盘'), findsOneWidget);
    expect(find.text('数据库系统'), findsOneWidget);
    expect(find.text('组会'), findsOneWidget);
    expect(find.text('下周的事'), findsNothing);

    // 时间行只有 09:00 / 10:00 / 14:00（刻度+块内各一次）
    expect(find.text('10:00'), findsNWidgets(2));
    expect(find.text('09:00'), findsNWidgets(2));
    expect(find.text('14:00'), findsNWidgets(2));
    for (final empty in ['07:00', '11:00', '12:00', '13:00', '20:00']) {
      expect(find.text(empty), findsNothing, reason: '不该出现空档 $empty');
    }

    // 地点只在详情里
    expect(find.textContaining('线上'), findsNothing);
  });

  testWidgets('今天已过去的日程用 from/to 也能查回来', (tester) async {
    final calendar = await _pump(
      tester,
      _Calendar([_event('evt_past', '早八', _day(0, 1))]),
    );

    expect(find.text('早八'), findsOneWidget);
    expect(find.text('01:00'), findsNWidgets(2));

    // 请求按页面区间走：昨天 00:00 起、左闭右开
    final call = calendar.calls['calendar.list']!.single;
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    expect(
      call!['from'],
      DateTime(
            yesterday.year,
            yesterday.month,
            yesterday.day,
          ).millisecondsSinceEpoch ~/
          1000,
    );
    expect(call['days'], isNull);
  });

  testWidgets('空页显示空态，不铺空表', (tester) async {
    await _pump(tester, _Calendar(const []));

    expect(find.text('这几天没有日程'), findsOneWidget);
    expect(find.text('07:00'), findsNothing);
    expect(find.byTooltip('新建日程'), findsOneWidget);
    expect(find.text('待办'), findsOneWidget);
  });

  testWidgets('点日程看详情，右键可取消', (tester) async {
    await _pump(
      tester,
      _Calendar([_event('evt_1', '组会', _day(0, 9), location: '线上')]),
    );

    await tester.tap(find.text('组会'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('线上'), findsWidgets);
    await tester.tap(find.text('关闭'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('关闭'), findsNothing);
  });

  testWidgets('翻页后今天不在视野，可一键回到今天', (tester) async {
    await _pump(tester, _Calendar([_event('evt_1', '组会', _day(0, 9))]));

    expect(find.text('组会'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('组会'), findsNothing);
    expect(find.text('回到今天'), findsOneWidget);

    await tester.tap(find.text('回到今天'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('组会'), findsOneWidget);
  });

  testWidgets('手机竖屏一页 3 天，不横向溢出', (tester) async {
    await _pump(
      tester,
      _Calendar([
        _event('evt_y', '昨天的事', _day(-1, 9)),
        _event('evt_0', '今天的事', _day(0, 9)),
        _event('evt_1', '明天的事', _day(1, 9)),
        _event('evt_2', '后天的事', _day(2, 9)),
      ]),
      size: const Size(400, 800),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('昨天的事'), findsOneWidget);
    expect(find.text('今天的事'), findsOneWidget);
    expect(find.text('明天的事'), findsOneWidget);
    // 一页 3 天：后天的已经在下一页
    expect(find.text('后天的事'), findsNothing);
    // 时间轴同样只出现日程时刻
    expect(find.text('09:00'), findsWidgets);
    expect(find.text('10:00'), findsNothing);
  });

  testWidgets('勾选待办：先碎纸划线，再走后端 complete 并移除', (tester) async {
    final calendar = await _pump(tester, _Calendar(const []));
    await tester.pumpAndSettle();

    expect(find.text('读完《操作系统概念》第 6–8 章'), findsOneWidget);
    await tester.ensureVisible(find.text('读完《操作系统概念》第 6–8 章'));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('读完《操作系统概念》第 6–8 章'));
    await tester.pump(const Duration(milliseconds: 120));

    // 乐观完成：先划线，不等网络。
    final styles = tester.widgetList<AnimatedDefaultTextStyle>(
      find.ancestor(
        of: find.text('读完《操作系统概念》第 6–8 章'),
        matching: find.byType(AnimatedDefaultTextStyle),
      ),
    );
    expect(
      styles.any((w) => w.style.decoration == TextDecoration.lineThrough),
      isTrue,
      reason: '勾选后应有删除线',
    );

    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.text('读完《操作系统概念》第 6–8 章'), findsNothing);
    final call = calendar.calls['todos.complete']!.single;
    expect(call, {'id': 't1'});
  });

  testWidgets('添加待办走后端 create 并出现在列表里', (tester) async {
    final calendar = await _pump(tester, _Calendar(const []));
    await tester.pumpAndSettle();

    final input = find.byType(TextField).last;
    await tester.ensureVisible(input);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(input, '每天背 20 个单词');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));

    expect(find.text('每天背 20 个单词'), findsOneWidget);
    final call = calendar.calls['todos.create']!.single;
    expect(call!['title'], '每天背 20 个单词');
  });
}
