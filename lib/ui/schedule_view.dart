import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/models_local.dart';
import '../core/transport.dart';
import 'app_menu.dart';

/// 日程：Ru41 统一日程（与学习通双向同步），按「周 × 时间」表格展示。
///
/// 只接 `calendar.*`：课表、手建日程、学习通同步回来的条目都在这里，
/// 前端不再单独画 jwxt 课表。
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

  final _hScroll = ScrollController();
  final _vScroll = ScrollController();
  Timer? _clock;
  bool _autoScrolled = false;

  static DateTime _mondayOf(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - 1));
  }

  @override
  void initState() {
    super.initState();
    _load();
    // 每分钟刷新一次「现在」指示线。
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _hScroll.dispose();
    _vScroll.dispose();
    super.dispose();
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
      _autoScroll();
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

  /// 首次加载时横竖都滚到今天附近。
  void _autoScroll() {
    if (_autoScrolled) return;
    _autoScrolled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final now = DateTime.now();
      final hour = now.hour.clamp(0, 23);
      if (_vScroll.hasClients) {
        final target = (hour - 1) * _rowHeight;
        _vScroll.jumpTo(
          target.clamp(0, _vScroll.position.maxScrollExtent).toDouble(),
        );
      }
      if (_hScroll.hasClients) {
        final index = DateTime.now().weekday - 1;
        final target = index * _dayWidth - 120;
        _hScroll.jumpTo(
          target.clamp(0, _hScroll.position.maxScrollExtent).toDouble(),
        );
      }
    });
  }

  // ---- 网格几何 ---------------------------------------------------------

  static const double _rowHeight = 56;
  static const double _gutter = 58;
  static const double _headerHeight = 54;
  static double _dayWidth = 132;

  List<DateTime> get _days => [
    for (var index = 0; index < 7; index++)
      _weekStart.add(Duration(days: index)),
  ];

  /// 只保留当前周的条目，按天分桶。
  Map<DateTime, List<EventOccurrence>> _byDay() {
    final days = _days;
    final map = <DateTime, List<EventOccurrence>>{
      for (final day in days) day: [],
    };
    for (final event in _events) {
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

  /// 显示时段：默认 7:00–23:00，有更早/更晚的日程就外扩。
  (int, int) _hourRange() {
    var from = 7;
    var to = 23;
    for (final event in _events.where(_inWeek)) {
      final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
          .toLocal();
      final end = DateTime.fromMillisecondsSinceEpoch(event.endsAt * 1000)
          .toLocal();
      if (start.hour < from) from = start.hour;
      final endHour = end.hour + (end.minute > 0 ? 1 : 0);
      if (endHour > to) to = endHour;
    }
    return (from.clamp(0, 23), to.clamp(from + 1, 24));
  }

  bool _inWeek(EventOccurrence event) {
    final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
        .toLocal();
    return !start.isBefore(_weekStart) &&
        start.isBefore(_weekStart.add(const Duration(days: 7)));
  }

  static int _minutesOf(DateTime at) => at.hour * 60 + at.minute;

  // ---- 交互 -------------------------------------------------------------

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
      builder: (context) => const _CreateDialog(),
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

  void _shiftWeek(int delta) {
    setState(() {
      _weekStart = _weekStart.add(Duration(days: 7 * delta));
    });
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
    final days = _days;
    final byDay = _byDay();
    final (fromHour, toHour) = _hourRange();
    final totalHeight = (toHour - fromHour) * _rowHeight;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(title: const Text('日程')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context),
        icon: const Icon(Icons.add),
        label: const Text('新建日程'),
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
            child: LayoutBuilder(
              builder: (context, constraints) {
                final dayWidth = ((constraints.maxWidth - _gutter) / 7).clamp(
                  112.0,
                  240.0,
                );
                _dayWidth = dayWidth;
                final contentWidth = _gutter + dayWidth * 7;
                final dayNames = ['一', '二', '三', '四', '五', '六', '日'];
                final today = DateTime.now();
                final todayKey = DateTime(today.year, today.month, today.day);

                return Scrollbar(
                  controller: _hScroll,
                  child: SingleChildScrollView(
                    controller: _hScroll,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: contentWidth,
                      child: Column(
                        children: [
                          SizedBox(
                            height: _headerHeight,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(width: _gutter),
                                for (var index = 0; index < 7; index++)
                                  _DayHeader(
                                    width: dayWidth,
                                    name: dayNames[index],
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
                          Expanded(
                            child: Scrollbar(
                              controller: _vScroll,
                              child: SingleChildScrollView(
                                controller: _vScroll,
                                child: SizedBox(
                                  height: totalHeight,
                                  child: Stack(
                                    children: [
                                      // 时间刻度与横线
                                      for (
                                        var hour = fromHour;
                                        hour < toHour;
                                        hour++
                                      ) ...[
                                        Positioned(
                                          left: _gutter,
                                          right: 0,
                                          top: (hour - fromHour) * _rowHeight,
                                          height: 1,
                                          child: ColoredBox(
                                            color: theme
                                                .colorScheme
                                                .outlineVariant
                                                .withValues(alpha: 0.7),
                                          ),
                                        ),
                                        Positioned(
                                          left: 4,
                                          width: _gutter - 12,
                                          top:
                                              (hour - fromHour) * _rowHeight -
                                              8,
                                          child: Text(
                                            '${hour.toString().padLeft(2, '0')}:00',
                                            textAlign: TextAlign.right,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      theme.colorScheme.outline,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                          ),
                                        ),
                                      ],
                                      // 周末底色 + 今天底色
                                      for (var index = 0; index < 7; index++)
                                        Positioned(
                                          left: _gutter + index * dayWidth,
                                          top: 0,
                                          width: dayWidth,
                                          height: totalHeight,
                                          child: IgnorePointer(
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: days[index] == todayKey
                                                    ? theme.colorScheme.primary
                                                          .withValues(
                                                            alpha: 0.035,
                                                          )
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
                                      // 日程块
                                      for (var index = 0; index < 7; index++)
                                        for (final slot in _layoutDay(
                                          byDay[days[index]] ?? const [],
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
                                            child: _EventBlock(
                                              event: slot.event,
                                              colorIndex: slot.lane,
                                              onTap: () => _details(slot.event),
                                              onCancel: () =>
                                                  _cancel(slot.event),
                                            ),
                                          ),
                                      // 现在指示线
                                      if (_weekStart == _mondayOf(today))
                                        Positioned(
                                          left:
                                              _gutter +
                                              (today.weekday - 1) * dayWidth,
                                          top:
                                              (_minutesOf(today) -
                                                  fromHour * 60) /
                                              60 *
                                              _rowHeight,
                                          width: dayWidth,
                                          child: IgnorePointer(
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 6,
                                                  height: 6,
                                                  decoration: BoxDecoration(
                                                    color:
                                                        theme.colorScheme.error,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                Expanded(
                                                  child: Container(
                                                    height: 1.4,
                                                    color:
                                                        theme.colorScheme.error,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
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

  /// 同一天内按时间排布；重叠的条目分列并排，不上下叠在一起。
  List<_Slot> _layoutDay(List<EventOccurrence> events, int fromHour) {
    final items = [
      for (final event in events)
        (
          event: event,
          start: _minutesOf(
            DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
                .toLocal(),
          ),
          end: _minutesOf(
            DateTime.fromMillisecondsSinceEpoch(event.endsAt * 1000).toLocal(),
          ),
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
      final lanes = <double>[];
      final assigned = <(int, double)>[];
      for (final item in cluster) {
        var lane = lanes.indexWhere((end) => end <= item.start);
        if (lane < 0) {
          lane = lanes.length;
          lanes.add(0);
        }
        lanes[lane] = item.end.toDouble();
        assigned.add((lane, item.end.toDouble()));
      }
      final laneCount = lanes.length;
      for (var index = 0; index < cluster.length; index++) {
        final item = cluster[index];
        final lane = assigned[index].$1;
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
            left: lane / laneCount,
            width: 1 / laneCount,
            lane: lane,
          ),
        );
      }
      clusterStart = clusterEnd + 1;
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

class _DayHeader extends StatelessWidget {
  const _DayHeader({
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: today
                ? theme.colorScheme.primary
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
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
              const SizedBox(width: 6),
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

class _EventBlock extends StatefulWidget {
  const _EventBlock({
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
  State<_EventBlock> createState() => _EventBlockState();
}

class _EventBlockState extends State<_EventBlock> {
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
  const _CreateDialog();

  @override
  State<_CreateDialog> createState() => _CreateDialogState();
}

class _CreateDialogState extends State<_CreateDialog> {
  final _title = TextEditingController();
  final _location = TextEditingController();
  DateTime _date = DateTime.now();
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
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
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
