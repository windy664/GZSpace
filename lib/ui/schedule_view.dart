import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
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

  /// 当前展示的那一周的周一（本地 00:00）。
  late DateTime _weekStart = _mondayOf(DateTime.now());

  static DateTime _mondayOf(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - 1));
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final transport = widget.controller.transport;
    if (transport == null) return;
    setState(() {
      _loading = true;
      _notice = null;
    });
    try {
      // 一次取 5 周，左右翻周就不用反复请求。
      final result = await transport.call('calendar.list', {
        'days': 35,
        'limit': 500,
      });
      final list = (result as List?)
          ?.whereType<Map<String, dynamic>>()
          .map(EventOccurrence.fromJson)
          .toList();
      if (!mounted) return;
      setState(() {
        _events = list ?? const [];
      });
    } on TransportException catch (error) {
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

  String _describe(TransportException error) =>
      error.code == 'network' ? '网络超时或连接中断' : error.code;

  List<DateTime> get _days => [
    for (var index = 0; index < 7; index++)
      _weekStart.add(Duration(days: index)),
  ];

  bool _inWeek(EventOccurrence event) {
    final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
        .toLocal();
    return !start.isBefore(_weekStart) &&
        start.isBefore(_weekStart.add(const Duration(days: 7)));
  }

  /// 当前周的条目按天分桶，每天内按开始时间排序。
  Map<DateTime, List<EventOccurrence>> _byDay() {
    final map = <DateTime, List<EventOccurrence>>{
      for (final day in _days) day: [],
    };
    for (final event in _events) {
      if (!_inWeek(event)) continue;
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

  /// 时间轴的起止小时：只覆盖本周日程真正占用的范围。
  /// 没有日程时返回 (0, 0)，由界面显示空态。
  (int, int) _hourRange() {
    int? from;
    int? to;
    for (final event in _events.where(_inWeek)) {
      final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
          .toLocal();
      final end = DateTime.fromMillisecondsSinceEpoch(event.endsAt * 1000)
          .toLocal();
      final startMinutes = start.hour * 60 + start.minute;
      final endMinutes = end.hour * 60 + end.minute;
      final fromHour = startMinutes ~/ 60;
      final toHour = ((endMinutes + 59) ~/ 60).clamp(0, 24);
      if (from == null || fromHour < from) from = fromHour;
      if (to == null || toHour > to) to = toHour;
    }
    if (from == null || to == null) return (0, 0);
    return (from, to > from ? to : from + 1);
  }

  void _shiftWeek(int delta) {
    setState(() {
      _weekStart = _weekStart.add(Duration(days: 7 * delta));
    });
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
      builder: (context) => _CreateDialog(initialDate: _weekStart),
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
    final days = _days;
    final last = days.last;
    final thisWeek = _weekStart == _mondayOf(DateTime.now());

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
            tooltip: '上一周',
            onTap: () => _shiftWeek(-1),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '${days.first.month} 月 ${days.first.day} 日 – '
              '${last.month} 月 ${last.day} 日',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _BarButton(
            icon: Icons.chevron_right,
            tooltip: '下一周',
            onTap: () => _shiftWeek(1),
          ),
          if (!thisWeek)
            TextButton(
              onPressed: () =>
                  setState(() => _weekStart = _mondayOf(DateTime.now())),
              child: const Text('回到本周'),
            ),
          const Spacer(),
          Text(
            '${_events.where(_inWeek).length} 项',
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
    final byDay = _byDay();
    final (fromHour, toHour) = _hourRange();
    final hasEvents = fromHour < toHour;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: const Text('日程'),
        actions: [
          IconButton(
            tooltip: '新建日程',
            onPressed: () => _create(context),
            icon: const Icon(Icons.add),
          ),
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
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 40),
                children: [
                  if (!hasEvents)
                    _EmptyHint(weekStart: _weekStart)
                  else
                    _WeekTable(
                      weekStart: _weekStart,
                      byDay: byDay,
                      fromHour: fromHour,
                      toHour: toHour,
                      onDetails: _details,
                      onCancel: _cancel,
                    ),
                  const SizedBox(height: 24),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: _TodoCard(),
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
    required this.weekStart,
    required this.byDay,
    required this.fromHour,
    required this.toHour,
    required this.onDetails,
    required this.onCancel,
  });

  final DateTime weekStart;
  final Map<DateTime, List<EventOccurrence>> byDay;
  final int fromHour;
  final int toHour;
  final void Function(EventOccurrence) onDetails;
  final void Function(EventOccurrence) onCancel;

  @override
  State<_WeekTable> createState() => _WeekTableState();
}

class _WeekTableState extends State<_WeekTable> {
  final _hScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToToday());
  }

  @override
  void didUpdateWidget(covariant _WeekTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.weekStart != widget.weekStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToToday());
    }
  }

  @override
  void dispose() {
    _hScroll.dispose();
    super.dispose();
  }

  void _scrollToToday() {
    if (!mounted || !_hScroll.hasClients) return;
    final now = DateTime.now();
    final days = [
      for (var index = 0; index < 7; index++)
        widget.weekStart.add(Duration(days: index)),
    ];
    final today = DateTime(now.year, now.month, now.day);
    final index = days.indexWhere((day) => day == today);
    if (index < 0) return;
    final dayWidth = (_hScroll.position.viewportDimension + 0.0) > 0
        ? ((_hScroll.position.viewportDimension - _gutter) / 7).clamp(
            112.0,
            240.0,
          )
        : 132.0;
    final target = index * dayWidth - 100;
    _hScroll.jumpTo(
      target.clamp(0, _hScroll.position.maxScrollExtent).toDouble(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fromHour = widget.fromHour;
    final toHour = widget.toHour;
    final gridHeight = (toHour - fromHour) * _rowHeight;
    final days = [
      for (var index = 0; index < 7; index++)
        widget.weekStart.add(Duration(days: index)),
    ];
    final now = DateTime.now();
    final todayKey = DateTime(now.year, now.month, now.day);
    final dayNames = ['一', '二', '三', '四', '五', '六', '日'];

    return SizedBox(
      height: _headerHeight + 1 + gridHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final dayWidth = ((constraints.maxWidth - _gutter) / 7).clamp(
            112.0,
            240.0,
          );
          final contentWidth = _gutter + dayWidth * 7;

          return Scrollbar(
            controller: _hScroll,
            child: SingleChildScrollView(
              controller: _hScroll,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: contentWidth,
                height: _headerHeight + 1 + gridHeight,
                child: Column(
                  children: [
                    SizedBox(
                      height: _headerHeight,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(width: _gutter),
                          for (var index = 0; index < 7; index++)
                            _DayHeaderCell(
                              width: dayWidth,
                              name: dayNames[index],
                              date: days[index],
                              today: days[index] == todayKey,
                            ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: theme.colorScheme.outlineVariant),
                    SizedBox(
                      height: gridHeight,
                      child: Stack(
                        children: [
                          // 时间刻度与横线
                          for (var hour = fromHour; hour < toHour; hour++) ...[
                            Positioned(
                              left: _gutter,
                              right: 0,
                              top: (hour - fromHour) * _rowHeight,
                              height: 1,
                              child: ColoredBox(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                            Positioned(
                              left: 4,
                              width: _gutter - 12,
                              top: ((hour - fromHour) * _rowHeight - 8).clamp(
                                1.0,
                                double.infinity,
                              ),
                              child: Text(
                                '${hour.toString().padLeft(2, '0')}:00',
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
                          // 今天底色 + 列分隔线
                          for (var index = 0; index < 7; index++)
                            Positioned(
                              left: _gutter + index * dayWidth,
                              top: 0,
                              width: dayWidth,
                              height: gridHeight,
                              child: IgnorePointer(
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: days[index] == todayKey
                                        ? theme.colorScheme.primary.withValues(
                                            alpha: 0.035,
                                          )
                                        : null,
                                    border: Border(
                                      left: BorderSide(
                                        color: theme.colorScheme.outlineVariant
                                            .withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          // 日程块
                          for (var index = 0; index < 7; index++)
                            for (final slot in _layout(
                              widget.byDay[days[index]] ?? const [],
                              fromHour,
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
                          // 现在指示线
                          if (days.contains(todayKey))
                            Positioned(
                              left: _gutter + (todayKey.weekday - 1) * dayWidth,
                              top:
                                  ((now.hour * 60 + now.minute) -
                                      fromHour * 60) /
                                  60 *
                                  _rowHeight,
                              width: dayWidth,
                              child: IgnorePointer(
                                child: Row(
                                  children: [
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.error,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    Expanded(
                                      child: Container(
                                        height: 1.4,
                                        color: theme.colorScheme.error,
                                      ),
                                    ),
                                  ],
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
        },
      ),
    );
  }

  /// 同一天内按时间排布；重叠的条目分列并排。
  List<_Slot> _layout(List<EventOccurrence> events, int fromHour) {
    final items = [
      for (final event in events)
        (
          event: event,
          start: _minutesOf(event.startsAt),
          end: _minutesOf(event.endsAt),
        ),
    ]..sort((a, b) => a.start.compareTo(b.start));

    final slots = <_Slot>[];
    var clusterStart = 0;
    while (clusterStart < items.length) {
      var clusterEnd = clusterStart;
      var maxEnd = items[clusterStart].end;
      while (clusterEnd + 1 < items.length &&
          items[clusterEnd + 1].start < maxEnd) {
        clusterEnd++;
        if (items[clusterEnd].end > maxEnd) maxEnd = items[clusterEnd].end;
      }
      final cluster = items.sublist(clusterStart, clusterEnd + 1);
      final lanes = <int>[];
      final laneOf = <int>[];
      for (final item in cluster) {
        var lane = lanes.indexWhere((end) => end <= item.start);
        if (lane < 0) {
          lane = lanes.length;
          lanes.add(0);
        }
        lanes[lane] = item.end;
        laneOf.add(lane);
      }
      final laneCount = lanes.length;
      for (var index = 0; index < cluster.length; index++) {
        final item = cluster[index];
        final startMin = item.start.clamp(fromHour * 60, 24 * 60);
        final endMin = item.end.clamp(startMin + 20, 24 * 60);
        slots.add(
          _Slot(
            event: item.event,
            top: (startMin - fromHour * 60) / 60 * _rowHeight + 2,
            height: ((endMin - startMin) / 60 * _rowHeight - 4).clamp(
              26.0,
              double.infinity,
            ),
            left: laneOf[index] / laneCount,
            width: 1 / laneCount,
            lane: laneOf[index],
          ),
        );
      }
      clusterStart = clusterEnd + 1;
    }
    return slots;
  }

  static int _minutesOf(int unixSeconds) {
    final at = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000)
        .toLocal();
    return at.hour * 60 + at.minute;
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
            '这周没有日程',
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

/// 长期待办（演示）：复选框 + 内容，勾选后划线；可随手添加。
class _TodoCard extends StatefulWidget {
  const _TodoCard();

  @override
  State<_TodoCard> createState() => _TodoCardState();
}

class _DemoTodo {
  _DemoTodo(this.title, {this.done = false});

  final String title;
  bool done;
}

class _TodoCardState extends State<_TodoCard> {
  final _items = <_DemoTodo>[
    _DemoTodo('读完《操作系统概念》第 6–8 章'),
    _DemoTodo('把 GZSpace 的知识库接上后端'),
    _DemoTodo('整理本学期所有课程笔记', done: true),
    _DemoTodo('每周跑三次 5 公里'),
  ];
  final _input = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  int get _doneCount => _items.where((item) => item.done).length;

  void _add() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    setState(() => _items.add(_DemoTodo(text)));
    _input.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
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
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '长期 · 演示',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '$_doneCount / ${_items.length}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          for (final item in _items)
            _TodoRow(
              key: ValueKey(item.title),
              item: item,
              onToggle: () => setState(() => item.done = !item.done),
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
                    onSubmitted: (_) => _add(),
                    style: theme.textTheme.bodyMedium,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      hintText: '添加长期待办…',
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
  }
}

class _TodoRow extends StatefulWidget {
  const _TodoRow({super.key, required this.item, required this.onToggle});

  final _DemoTodo item;
  final VoidCallback onToggle;

  @override
  State<_TodoRow> createState() => _TodoRowState();
}

class _TodoRowState extends State<_TodoRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = widget.item.done;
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
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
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
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 160),
                  style: theme.textTheme.bodyMedium!.copyWith(
                    color: done
                        ? theme.colorScheme.outline
                        : theme.colorScheme.onSurface,
                    decoration: done
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                    decorationColor: theme.colorScheme.outline,
                  ),
                  child: Text(widget.item.title),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
