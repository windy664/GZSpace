import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import 'backdrop.dart';
import 'window_controls.dart';
import '../core/models_local.dart';
import '../core/transport.dart';
import 'app_menu.dart';

/// 日程：Ru41 统一日程（与学习通双向同步）。
///
/// 只接 `calendar.*`：课表、手建日程、学习通同步回来的条目都在这里，
/// 前端不再单独画 jwxt 课表。
///
/// 展示方式是「周 × 时间」表格：周一→周日横排，时间竖排；纵向只铺
/// 当天真正有日程的时段（不铺 07:00–23:00 的空档），横向可左右滑动。
/// 表格下面附一段长期待办（演示数据）。
class ScheduleView extends StatefulWidget {
  const ScheduleView({super.key, required this.controller});

  final AppController controller;

  @override
  State<ScheduleView> createState() => _ScheduleViewState();
}

class _ScheduleViewState extends State<ScheduleView> {
  List<EventOccurrence> _events = const [];
  String? _notice;
  bool _loading = false;

  /// 第一页从「昨天」开始（本地 00:00）：先看到刚过去的，再往未来翻。
  late DateTime _pageStart = _dayOf(
    DateTime.now().subtract(const Duration(days: 1)),
  );

  /// 当前这一页显示几天：宽屏 7 天，平板 5 天，手机竖屏 3 天。
  int _pageSize = 7;
  bool _bootstrapped = false;

  static DateTime _dayOf(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  int _pageSizeFor(double width) => width >= 700 ? 7 : (width >= 520 ? 5 : 3);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bootstrapped) return;
    _bootstrapped = true;
    _pageSize = _pageSizeFor(MediaQuery.sizeOf(context).width);
    _load();
  }

  Future<void> _load() async {
    final transport = widget.controller.transport;
    if (transport == null) return;
    setState(() {
      _loading = true;
      _notice = null;
    });
    // 只查当前这一页 [页首 00:00, 页尾次日 00:00)，左闭右开。
    final from = _pageStart.millisecondsSinceEpoch ~/ 1000;
    final to =
        _pageStart.add(Duration(days: _pageSize)).millisecondsSinceEpoch ~/
        1000;
    try {
      final result = await transport.call('calendar.list', {
        'from': from,
        'to': to,
        'limit': 500,
      });
      final events = <String, EventOccurrence>{};
      for (final item in (result as List?) ?? const []) {
        if (item is! Map<String, dynamic>) continue;
        final event = EventOccurrence.fromJson(item);
        events['${event.eventId}@${event.startsAt}'] = event;
      }
      if (!mounted) return;
      setState(() {
        _events = events.values.toList();
      });
    } on TransportException catch (error) {
      // 老后端不认 from/to：退回「往后 N 天 + 今天」的老路径。
      if (error.code == 'invalid_window' || error.code == 'invalid_argument') {
        await _loadLegacy(error);
        return;
      }
      if (!mounted) return;
      setState(() {
        _notice = error.code == 'unknown_method'
            ? '后端还没有日程接口（需要 calendar.list）'
            : '日程加载失败：${_describe(error)}';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadLegacy(TransportException cause) async {
    final transport = widget.controller.transport;
    if (transport == null) return;
    try {
      final result = await transport.call('calendar.list', {
        'days': 35,
        'limit': 500,
      });
      final events = <String, EventOccurrence>{};
      for (final item in (result as List?) ?? const []) {
        if (item is! Map<String, dynamic>) continue;
        final event = EventOccurrence.fromJson(item);
        events['${event.eventId}@${event.startsAt}'] = event;
      }
      try {
        final today = await transport.call('calendar.today');
        for (final item in (today as List?) ?? const []) {
          if (item is! Map<String, dynamic>) continue;
          final event = EventOccurrence.fromJson(item);
          events['${event.eventId}@${event.startsAt}'] = event;
        }
      } on TransportException {
        // 老后端没有 today 接口也能用。
      }
      if (!mounted) return;
      setState(() {
        _events = events.values.toList();
        _notice = '后端暂不支持区间查询，已退回「往后 35 天」模式';
      });
    } on TransportException catch (error) {
      if (!mounted) return;
      setState(() => _notice = '日程加载失败：${_describe(error)}');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _describe(TransportException error) =>
      error.code == 'network' ? '网络超时或连接中断' : error.code;

  List<DateTime> _daysOf(int size) => [
    for (var index = 0; index < size; index++)
      _pageStart.add(Duration(days: index)),
  ];

  bool _inPage(EventOccurrence event) => _inPageOf(event, _pageSize);

  bool _inPageOf(EventOccurrence event, int size) {
    final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
        .toLocal();
    return !start.isBefore(_pageStart) &&
        start.isBefore(_pageStart.add(Duration(days: size)));
  }

  /// 当前这一页的条目按天分桶，每天内按开始时间排序。
  Map<DateTime, List<EventOccurrence>> _byDay(int size) {
    final map = <DateTime, List<EventOccurrence>>{
      for (final day in _daysOf(size)) day: [],
    };
    for (final event in _events) {
      if (!_inPageOf(event, size)) continue;
      final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
          .toLocal();
      final key = DateTime(start.year, start.month, start.day);
      map[key]?.add(event);
    }
    for (final list in map.values) {
      list.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    }
    return map;
  }

  /// 时间轴：本周所有日程的「开始时间」去重后排序。
  /// 没有日程的时间不出现在轴上，不做连续小时。
  List<int> _timeRows() {
    final rows = <int>{};
    for (final event in _events.where(_inPage)) {
      final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
          .toLocal();
      rows.add(start.hour * 60 + start.minute);
    }
    final list = rows.toList()..sort();
    return list;
  }

  /// 翻页：每次移动一整页（7/5/3 天），并按新范围重新查询。
  void _shiftPage(int delta) {
    setState(() {
      _pageStart = _pageStart.add(Duration(days: _pageSize * delta));
    });
    _load();
  }

  bool get _todayVisible {
    final today = _dayOf(DateTime.now());
    return !today.isBefore(_pageStart) &&
        today.isBefore(_pageStart.add(Duration(days: _pageSize)));
  }

  /// 回到「昨天开头」的那一页。
  void _backToToday() {
    setState(() {
      _pageStart = _dayOf(DateTime.now().subtract(const Duration(days: 1)));
    });
    _load();
  }

  Future<void> _cancel(EventOccurrence event) async {
    final transport = widget.controller.transport;
    if (transport == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('取消这条日程？'),
        content: Text(event.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('保留'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('取消日程'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await transport.call('calendar.cancel', {'id': event.eventId});
      await _load();
    } on TransportException catch (error) {
      if (!mounted) return;
      setState(() => _notice = '取消失败：${_describe(error)}');
    }
  }

  Future<void> _create(BuildContext context) async {
    final transport = widget.controller.transport;
    if (transport == null) return;
    final draft = await showDialog<_EventDraft>(
      context: context,
      builder: (context) => _CreateDialog(
        initialDate: _todayVisible ? _dayOf(DateTime.now()) : _pageStart,
      ),
    );
    if (draft == null || !mounted) return;

    // 冲突检查：只提示，不阻止（用户可能就是要并行）。
    try {
      final conflicts = await transport.call('calendar.conflicts', {
        'start': draft.startsAt,
        'end': draft.endsAt,
      });
      final list = (conflicts as List?) ?? const [];
      if (list.isNotEmpty && mounted) {
        final go = await showDialog<bool>(
          context: this.context,
          builder: (context) => AlertDialog(
            title: const Text('这个时间段已有日程'),
            content: Text(
              list
                  .whereType<Map<String, dynamic>>()
                  .map((item) => '· ${item['title']}')
                  .join('\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('换时间'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('仍然创建'),
              ),
            ],
          ),
        );
        if (go != true) return;
      }
    } on TransportException {
      // 冲突接口不可用时直接创建；后端会保证数据一致。
    }

    try {
      await transport.call('calendar.create', {
        'title': draft.title,
        'starts_at': draft.startsAt,
        'ends_at': draft.endsAt,
        if (draft.location.isNotEmpty) 'location': draft.location,
        'recurrence': 'none',
      });
      await _load();
    } on TransportException catch (error) {
      if (!mounted) return;
      setState(() => _notice = '创建失败：${_describe(error)}');
    }
  }

  Future<void> _details(EventOccurrence event) async {
    final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
        .toLocal();
    final end = DateTime.fromMillisecondsSinceEpoch(event.endsAt * 1000)
        .toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    final theme = Theme.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(event.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${start.month} 月 ${start.day} 日　'
              '${two(start.hour)}:${two(start.minute)}'
              ' – ${two(end.hour)}:${two(end.minute)}',
            ),
            if (event.location != null && event.location!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  event.location!,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            if (event.recurring)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '每周重复',
                  style: TextStyle(color: theme.colorScheme.outline),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _weekBar(ThemeData theme) {
    final last = _pageStart.add(Duration(days: _pageSize - 1));
    final sameMonth = _pageStart.month == last.month;

    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          _BarButton(
            icon: Icons.chevron_left,
            tooltip: '上一页',
            onTap: () => _shiftPage(-1),
          ),
          // 窄屏（手机竖屏 3 天视图）里这段日期会和右侧按钮挤爆 Row：
          // 让它可收缩并省略，保证 400px 宽也不横向溢出。
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                sameMonth
                    ? '${_pageStart.month} 月 ${_pageStart.day} – ${last.day} 日'
                    : '${_pageStart.month} 月 ${_pageStart.day} 日 – '
                          '${last.month} 月 ${last.day} 日',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          _BarButton(
            icon: Icons.chevron_right,
            tooltip: '下一页',
            onTap: () => _shiftPage(1),
          ),
          if (!_todayVisible)
            TextButton(onPressed: _backToToday, child: const Text('回到今天')),
          const Spacer(),
          Text(
            '${_events.where(_inPage).length} 项',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
          const SizedBox(width: 4),
          _BarButton(
            icon: Icons.refresh,
            tooltip: '刷新',
            onTap: _loading ? null : _load,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pageSize = _pageSizeFor(MediaQuery.sizeOf(context).width);
    if (pageSize != _pageSize) {
      _pageSize = pageSize;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    final byDay = _byDay(_pageSize);
    final rows = _timeRows();
    final hasEvents = rows.isNotEmpty;
    final days = _daysOf(_pageSize);

    return Scaffold(
      backgroundColor: pageBackground(context),
      appBar: AppBar(
        title: const Text('日程'),
        actions: [
          IconButton(
            tooltip: '新建日程',
            onPressed: () => _create(context),
            icon: const Icon(Icons.add),
          ),
          if (useCustomWindowControls)
            const WindowControls(padding: EdgeInsets.zero),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (_notice != null)
            Container(
              width: double.infinity,
              color: theme.colorScheme.secondaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                _notice!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
            ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          _weekBar(theme),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                await Future.wait([_load(), widget.controller.refreshTodos()]);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 40),
                children: [
                  if (!hasEvents)
                    _EmptyHint(weekStart: _pageStart)
                  else
                    _WeekTable(
                      key: ValueKey(_pageStart),
                      days: days,
                      byDay: byDay,
                      rows: rows,
                      onDetails: _details,
                      onCancel: _cancel,
                      onPrev: () => _shiftPage(-1),
                      onNext: () => _shiftPage(1),
                    ),
                  const SizedBox(height: 24),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _TodoCard(controller: widget.controller),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 周表格
// ---------------------------------------------------------------------------

const double _rowHeight = 52;
const double _gutter = 58;
const double _headerHeight = 50;

class _WeekTable extends StatefulWidget {
  const _WeekTable({
    super.key,
    required this.days,
    required this.byDay,
    required this.rows,
    required this.onDetails,
    required this.onCancel,
    required this.onPrev,
    required this.onNext,
  });

  /// 这一页要显示的日期（从昨天开始，宽度决定 7/5/3 天）。
  final List<DateTime> days;
  final Map<DateTime, List<EventOccurrence>> byDay;

  /// 时间轴：本页所有日程开始时间去重排序（分钟）。空档不出现。
  final List<int> rows;
  final void Function(EventOccurrence) onDetails;
  final void Function(EventOccurrence) onCancel;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  State<_WeekTable> createState() => _WeekTableState();
}

class _WeekTableState extends State<_WeekTable> {
  String _label(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = widget.rows;
    final days = widget.days;
    final gridHeight = rows.length * _rowHeight + 1;
    final now = DateTime.now();
    final todayKey = DateTime(now.year, now.month, now.day);
    final dayNames = ['一', '二', '三', '四', '五', '六', '日'];
    final rowIndex = <int, int>{
      for (var index = 0; index < rows.length; index++) rows[index]: index,
    };

    return GestureDetector(
      // 手机上左右滑 = 翻页；桌面用上面的箭头。
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -180) {
          widget.onNext();
        } else if (velocity > 180) {
          widget.onPrev();
        }
      },
      child: SizedBox(
        height: _headerHeight + 1 + gridHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final dayWidth = (constraints.maxWidth - _gutter) / days.length;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 表头 + 网格（同一列宽，滚动时不会错位）
                Expanded(
                  child: Column(
                    children: [
                      SizedBox(
                        height: _headerHeight,
                        child: Row(
                          children: [
                            const SizedBox(width: _gutter),
                            for (var index = 0; index < days.length; index++)
                              _DayHeaderCell(
                                width: dayWidth,
                                name: dayNames[days[index].weekday - 1],
                                date: days[index],
                                today: days[index] == todayKey,
                              ),
                          ],
                        ),
                      ),
                      Divider(
                        height: 1,
                        color: theme.colorScheme.outlineVariant,
                      ),
                      SizedBox(
                        height: gridHeight,
                        child: Stack(
                          children: [
                            // 时间刻度：只有日程真正开始的时刻
                            for (
                              var index = 0;
                              index < rows.length;
                              index++
                            ) ...[
                              Positioned(
                                left: _gutter,
                                right: 0,
                                top: index * _rowHeight,
                                height: 1,
                                child: ColoredBox(
                                  color: theme.colorScheme.outlineVariant
                                      .withValues(alpha: 0.7),
                                ),
                              ),
                              Positioned(
                                left: 4,
                                width: _gutter - 12,
                                top: index * _rowHeight + 3,
                                child: Text(
                                  _label(rows[index]),
                                  textAlign: TextAlign.right,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.outline,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            Positioned(
                              left: _gutter,
                              right: 0,
                              top: rows.length * _rowHeight,
                              height: 1,
                              child: ColoredBox(
                                color: theme.colorScheme.outlineVariant,
                              ),
                            ),
                            // 今天底色 + 列分隔线
                            for (var index = 0; index < days.length; index++)
                              Positioned(
                                left: _gutter + index * dayWidth,
                                top: 0,
                                width: dayWidth,
                                height: gridHeight,
                                child: IgnorePointer(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: days[index] == todayKey
                                          ? theme.colorScheme.primary
                                                .withValues(alpha: 0.035)
                                          : null,
                                      border: Border(
                                        left: BorderSide(
                                          color: theme
                                              .colorScheme
                                              .outlineVariant
                                              .withValues(alpha: 0.6),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            // 日程块：落在它开始时间对应的那一行
                            for (var index = 0; index < days.length; index++)
                              for (final slot in _layout(
                                widget.byDay[days[index]] ?? const [],
                                rowIndex,
                              ))
                                Positioned(
                                  left:
                                      _gutter +
                                      index * dayWidth +
                                      3 +
                                      slot.left * (dayWidth - 8),
                                  top: slot.top,
                                  width: slot.width * (dayWidth - 8),
                                  height: slot.height,
                                  child: _GridEvent(
                                    event: slot.event,
                                    colorIndex: slot.lane,
                                    onTap: () => widget.onDetails(slot.event),
                                    onCancel: () => widget.onCancel(slot.event),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// 同一天、同一开始时间的条目并排；不同时间各占一行。
  List<_Slot> _layout(List<EventOccurrence> events, Map<int, int> rowIndex) {
    final grouped = <int, List<EventOccurrence>>{};
    for (final event in events) {
      final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
          .toLocal();
      final minutes = start.hour * 60 + start.minute;
      if (!rowIndex.containsKey(minutes)) continue;
      grouped.putIfAbsent(minutes, () => []).add(event);
    }

    final slots = <_Slot>[];
    for (final entry in grouped.entries) {
      final row = rowIndex[entry.key]!;
      final count = entry.value.length;
      for (var index = 0; index < count; index++) {
        slots.add(
          _Slot(
            event: entry.value[index],
            top: row * _rowHeight + 2,
            height: _rowHeight - 4,
            left: index / count,
            width: 1 / count,
            lane: index,
          ),
        );
      }
    }
    return slots;
  }
}

class _Slot {
  const _Slot({
    required this.event,
    required this.top,
    required this.height,
    required this.left,
    required this.width,
    required this.lane,
  });

  final EventOccurrence event;
  final double top;
  final double height;
  final double left;
  final double width;
  final int lane;
}

class _DayHeaderCell extends StatelessWidget {
  const _DayHeaderCell({
    required this.width,
    required this.name,
    required this.date,
    required this.today,
  });

  final double width;
  final String name;
  final DateTime date;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: today
                ? theme.colorScheme.primary
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '周$name',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: today
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '${date.day}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: today
                      ? theme.colorScheme.onPrimary.withValues(alpha: 0.8)
                      : theme.colorScheme.outline,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GridEvent extends StatefulWidget {
  const _GridEvent({
    required this.event,
    required this.colorIndex,
    required this.onTap,
    required this.onCancel,
  });

  final EventOccurrence event;
  final int colorIndex;
  final VoidCallback onTap;
  final VoidCallback onCancel;

  @override
  State<_GridEvent> createState() => _GridEventState();
}

class _GridEventState extends State<_GridEvent> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final event = widget.event;
    final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
        .toLocal();
    final palette = [
      theme.colorScheme.primary,
      theme.colorScheme.tertiary,
      theme.colorScheme.secondary,
      theme.colorScheme.error,
    ];
    final accent = palette[widget.colorIndex % palette.length];
    String two(int value) => value.toString().padLeft(2, '0');

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: (details) => _menu(context, details.globalPosition),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 44;
            Widget timeLabel() => Text(
              '${two(start.hour)}:${two(start.minute)}',
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            );
            Widget title({int maxLines = 4}) => Text(
              event.title,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface,
                height: 1.25,
                fontWeight: FontWeight.w500,
              ),
            );

            return AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  accent.withValues(alpha: _hover ? 0.26 : 0.17),
                  theme.colorScheme.surface,
                ),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: accent.withValues(alpha: 0.35)),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 左侧色条：区分不同日程
                    ColoredBox(color: accent, child: const SizedBox(width: 3)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 4, 6, 4),
                        child: compact
                            ? Row(
                                children: [
                                  timeLabel(),
                                  const SizedBox(width: 5),
                                  Expanded(child: title(maxLines: 1)),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  timeLabel(),
                                  const SizedBox(height: 1),
                                  Flexible(child: title()),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context, Offset position) async {
    await showAppMenu(context, position, [
      AppMenuEntry(
        label: '取消日程',
        icon: Icons.event_busy_outlined,
        danger: true,
        onSelected: widget.onCancel,
      ),
    ]);
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.weekStart});

  final DateTime weekStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      padding: const EdgeInsets.symmetric(vertical: 22),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(
            Icons.event_available_outlined,
            size: 26,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 8),
          Text(
            '这几天没有日程',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '右上角 + 新建',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

/// 待办卡：接 Ru41 的 `/api/v1/todos`，按总览五个视图合成一条列表。
///
/// 勾选 → `todos.complete`；输入 → `todos.create`。
class _TodoCard extends StatefulWidget {
  const _TodoCard({required this.controller});

  final AppController controller;

  @override
  State<_TodoCard> createState() => _TodoCardState();
}

class _TodoCardState extends State<_TodoCard> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  /// 已经点了勾、等碎纸动画播完再发请求的条目（乐观完成）。
  final _leaving = <String>{};
  bool _adding = false;
  bool _requested = false;

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// 逾期 → 今天 → 近期 → 长期 → 未排期，后端已按视图分好组。
  List<TodoItem> get _items {
    final overview = widget.controller.todos;
    if (overview == null) return const [];
    return [
      ...overview.overdue,
      ...overview.today,
      ...overview.recent,
      ...overview.longTerm,
      ...overview.inbox,
    ];
  }

  void _snack(String text) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _complete(TodoItem item) async {
    if (_leaving.contains(item.id)) return;
    setState(() => _leaving.add(item.id));
    // 等碎纸播到一半再落库，动画和网络不互相卡。
    await Future<void>.delayed(const Duration(milliseconds: 380));
    final ok = await widget.controller.todoAction(
      'todos.complete',
      id: item.id,
    );
    if (!mounted) return;
    setState(() => _leaving.remove(item.id));
    if (!ok) {
      _snack('完成失败：${widget.controller.lastError ?? '接口不可用'}');
    }
  }

  Future<void> _add() async {
    final text = _input.text.trim();
    if (text.isEmpty || _adding) return;
    setState(() => _adding = true);
    final ok = await widget.controller.createTodo(title: text);
    if (!mounted) return;
    setState(() => _adding = false);
    if (ok) {
      _input.clear();
      _focus.requestFocus();
    } else {
      _snack('添加失败：${widget.controller.lastError ?? '接口不可用'}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 跟课表卡片同一套主题着色：主色淡底 + 主色描边。
    final accent = theme.colorScheme.primary;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final items = _items;
        final connected = widget.controller.transport != null;
        // 连接晚于页面时补拉一次，别一直停在「正在读取待办…」。
        if (connected && widget.controller.todos == null && !_requested) {
          _requested = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) widget.controller.refreshTodos();
          });
        }
        return Container(
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              accent.withValues(alpha: 0.16),
              theme.colorScheme.surface,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent.withValues(alpha: 0.30)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.checklist_rtl,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '待办',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '全部',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accent,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${items.length}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                  child: Text(
                    !connected
                        ? '未连接后端'
                        : widget.controller.todos == null
                        ? '正在读取待办…'
                        : '没有待办',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                )
              else
                // 固定行高 + AnimatedPositioned：完成后整行平滑上移。
                SizedBox(
                  height: items.length * _todoRowHeight,
                  child: Stack(
                    children: [
                      for (var index = 0; index < items.length; index++)
                        AnimatedPositioned(
                          key: ValueKey(items[index].id),
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutCubic,
                          top: index * _todoRowHeight,
                          left: 0,
                          right: 0,
                          height: _todoRowHeight,
                          child: _TodoRow(
                            item: items[index],
                            done: _leaving.contains(items[index].id),
                            onToggle: () => _complete(items[index]),
                          ),
                        ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Row(
                  children: [
                    Icon(Icons.add, size: 16, color: theme.colorScheme.outline),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _input,
                        focusNode: _focus,
                        enabled: connected,
                        onSubmitted: (_) => _add(),
                        style: theme.textTheme.bodyMedium,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          hintText: connected ? '添加待办…' : '未连接后端',
                          hintStyle: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TodoRow extends StatefulWidget {
  const _TodoRow({
    required this.item,
    required this.done,
    required this.onToggle,
  });

  final TodoItem item;
  final bool done;
  final VoidCallback onToggle;

  @override
  State<_TodoRow> createState() => _TodoRowState();
}

const double _todoRowHeight = 38;

class _TodoRowState extends State<_TodoRow>
    with SingleTickerProviderStateMixin {
  bool _hover = false;
  bool _crumbling = false;

  late final AnimationController _crumble =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 520),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _crumbling = false);
        }
      });

  @override
  void didUpdateWidget(covariant _TodoRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 只在「勾上」的瞬间碎一次；取消勾选不播。
    if (!oldWidget.done && widget.done) {
      setState(() => _crumbling = true);
      _crumble.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _crumble.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = widget.done;
    final style = theme.textTheme.bodyMedium!.copyWith(
      color: done ? theme.colorScheme.outline : theme.colorScheme.onSurface,
      decoration: done ? TextDecoration.lineThrough : TextDecoration.none,
      decorationColor: theme.colorScheme.outline,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggle,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: _hover
                ? theme.colorScheme.surfaceContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              _Check(checked: done, onTap: widget.onToggle),
              const SizedBox(width: 10),
              Expanded(
                child: Stack(
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 180),
                      style: style,
                      child: Text(widget.item.title),
                    ),
                    // 碎纸效果：把文字切成几条，向下掉落 + 旋转 + 淡出（TG 同款手感）
                    if (_crumbling)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: _CrumbleText(
                            text: widget.item.title,
                            style: theme.textTheme.bodyMedium!,
                            progress: _crumble,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 把一段文字切成 [bands] 条，随 [progress] 逐条下落、旋转、淡出。
class _CrumbleText extends StatelessWidget {
  const _CrumbleText({
    required this.text,
    required this.style,
    required this.progress,
  });

  final String text;
  final TextStyle style;
  final Animation<double> progress;

  static const int _bands = 7;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final t = Curves.easeInCubic.transform(progress.value);
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            for (var band = 0; band < _bands; band++)
              Opacity(
                opacity: (1 - t * 1.15).clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(
                    (band.isEven ? 1 : -1) * (8 + band * 2) * t,
                    (10 + band * 6) * t,
                  ),
                  child: Transform.rotate(
                    angle: (band.isEven ? 1 : -1) * 0.08 * (band + 1) * t,
                    child: ClipRect(
                      clipper: _BandClipper(band, _bands),
                      child: Text(text, style: style),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _BandClipper extends CustomClipper<Rect> {
  const _BandClipper(this.band, this.bands);

  final int band;
  final int bands;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    size.height * band / bands,
    size.width,
    size.height / bands + 1,
  );

  @override
  bool shouldReclip(covariant _BandClipper oldClipper) =>
      oldClipper.band != band || oldClipper.bands != bands;
}

/// 圆形复选框：勾选时填色 + 打勾缩放。
class _Check extends StatelessWidget {
  const _Check({required this.checked, required this.onTap});

  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 19,
        height: 19,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: checked ? theme.colorScheme.primary : Colors.transparent,
          border: Border.all(
            color: checked
                ? theme.colorScheme.primary
                : theme.colorScheme.outline,
            width: 1.6,
          ),
        ),
        child: AnimatedScale(
          scale: checked ? 1 : 0.6,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutBack,
          child: Icon(
            Icons.check,
            size: 13,
            color: checked ? theme.colorScheme.onPrimary : Colors.transparent,
          ),
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.icon, required this.tooltip, this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          width: 30,
          height: 30,
          child: Icon(
            icon,
            size: 18,
            color: onTap == null
                ? theme.colorScheme.outline
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _EventDraft {
  const _EventDraft({
    required this.title,
    required this.startsAt,
    required this.endsAt,
    required this.location,
  });

  final String title;
  final int startsAt;
  final int endsAt;
  final String location;
}

class _CreateDialog extends StatefulWidget {
  const _CreateDialog({required this.initialDate});

  final DateTime initialDate;

  @override
  State<_CreateDialog> createState() => _CreateDialogState();
}

class _CreateDialogState extends State<_CreateDialog> {
  final _title = TextEditingController();
  final _location = TextEditingController();
  late DateTime _date = widget.initialDate;
  TimeOfDay _start = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 10, minute: 0);
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final floor = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(days: 1));
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: _date.isBefore(floor) ? _date : floor,
      lastDate: DateTime(
        now.year,
        now.month,
        now.day,
      ).add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
    });
  }

  DateTime _at(TimeOfDay time) =>
      DateTime(_date.year, _date.month, _date.day, time.hour, time.minute);

  void _submit() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = '标题不能为空');
      return;
    }
    final start = _at(_start);
    final end = _at(_end);
    if (!end.isAfter(start)) {
      setState(() => _error = '结束时间要晚于开始时间');
      return;
    }
    Navigator.of(context).pop(
      _EventDraft(
        title: title,
        startsAt: start.millisecondsSinceEpoch ~/ 1000,
        endsAt: end.millisecondsSinceEpoch ~/ 1000,
        location: _location.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String two(int value) => value.toString().padLeft(2, '0');
    return AlertDialog(
      title: const Text('新建日程'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '标题',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _location,
              decoration: const InputDecoration(
                labelText: '地点（可选）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event, size: 16),
                  label: Text(
                    '${_date.year}-${two(_date.month)}-${two(_date.day)}',
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => _pickTime(start: true),
                  child: Text('${two(_start.hour)}:${two(_start.minute)}'),
                ),
                const Text('–'),
                TextButton(
                  onPressed: () => _pickTime(start: false),
                  child: Text('${two(_end.hour)}:${two(_end.minute)}'),
                ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('创建')),
      ],
    );
  }
}
