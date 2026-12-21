import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/transport.dart';

/// 日程：jwxt 课表网格 + 当日安排占位。
///
/// 课表数据源暂定 jwxt 快照（`StoredMeeting` 形状）。后端目前**没有**
/// 课表 HTTP 接口，这里的调用会明确失败并展示缺口，不假装有数据。
class ScheduleView extends StatefulWidget {
  const ScheduleView({super.key, required this.controller});

  final AppController controller;

  @override
  State<ScheduleView> createState() => _ScheduleViewState();
}

class _CourseMeeting {
  const _CourseMeeting({
    required this.course,
    required this.weekday,
    required this.startSection,
    required this.endSection,
    this.classroom = '',
    this.teacher = '',
  });

  final String course;

  /// 1=周一 … 7=周日。
  final int weekday;
  final int startSection;
  final int endSection;
  final String classroom;
  final String teacher;

  factory _CourseMeeting.fromJson(Map<String, dynamic> json) => _CourseMeeting(
    course: json['course'] as String? ?? '',
    weekday: (json['weekday'] as num?)?.toInt() ?? 0,
    startSection: (json['start_section'] as num?)?.toInt() ?? 0,
    endSection:
        (json['end_section'] as num?)?.toInt() ??
        (json['start_section'] as num?)?.toInt() ??
        0,
    classroom: json['classroom'] as String? ?? '',
    teacher: json['teacher'] as String? ?? '',
  );
}

class _ScheduleViewState extends State<ScheduleView> {
  final List<_CourseMeeting> _meetings = [];
  String? _notice;
  bool _loading = false;
  int? _week;

  static const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  /// 节次分组：与课表常见的两节连排一致。
  static const _sections = [(1, 2), (3, 4), (5, 6), (7, 8), (9, 10), (11, 12)];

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
      final result = await transport.call('timetable.week', {'days': 7});
      final list = <_CourseMeeting>[];
      int? week;
      if (result is Map<String, dynamic>) {
        // /api/v1/timetable：{ week, semester_start, days: [{ meetings: [...] }] }
        week = (result['week'] as num?)?.toInt();
        final days = result['days'];
        if (days is List) {
          for (final day in days.whereType<Map<String, dynamic>>()) {
            final meetings = day['meetings'];
            if (meetings is! List) continue;
            for (final item in meetings.whereType<Map<String, dynamic>>()) {
              list.add(_CourseMeeting.fromJson(item));
            }
          }
        }
      } else if (result is List) {
        // 兼容早期的平面列表形态。
        for (final item in result.whereType<Map<String, dynamic>>()) {
          list.add(_CourseMeeting.fromJson(item));
        }
      }
      if (!mounted) return;
      setState(() {
        _week = week;
        _meetings
          ..clear()
          ..addAll(
            list.where((item) => item.weekday >= 1 && item.weekday <= 7),
          );
      });
    } on TransportException catch (error) {
      if (!mounted) return;
      setState(() {
        _notice = error.code == 'unknown_method'
            ? '后端还没有课表接口（需要 timetable.week 或 GET /api/v1/timetable）'
            : '课表加载失败：${error.code}';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('日程'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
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
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '课程表',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_week != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '第 $_week 周',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  _Timetable(meetings: _meetings, weekdays: _weekdays),
                  const SizedBox(height: 28),
                  Text(
                    '当日安排',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '（待接入：calendar.* / 课程提醒）',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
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

class _Timetable extends StatelessWidget {
  const _Timetable({required this.meetings, required this.weekdays});

  final List<_CourseMeeting> meetings;
  final List<String> weekdays;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Table(
      border: TableBorder.all(color: theme.colorScheme.outlineVariant),
      columnWidths: const {0: FixedColumnWidth(52)},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
          ),
          children: [
            const SizedBox(height: 34),
            for (final day in weekdays)
              Center(child: Text(day, style: theme.textTheme.labelSmall)),
          ],
        ),
        for (final (start, end) in _ScheduleViewState._sections)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: Text(
                    '$start-$end',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              for (var day = 1; day <= 7; day++)
                _Cell(meeting: _find(day, start, end)),
            ],
          ),
      ],
    );
  }

  _CourseMeeting? _find(int weekday, int start, int end) {
    for (final item in meetings) {
      if (item.weekday != weekday) continue;
      final overlaps = item.startSection <= end && item.endSection >= start;
      if (overlaps) return item;
    }
    return null;
  }
}

class _Cell extends StatelessWidget {
  const _Cell({this.meeting});

  final _CourseMeeting? meeting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = meeting;
    if (item == null) {
      return const SizedBox(height: 54);
    }
    return Container(
      height: 54,
      padding: const EdgeInsets.all(4),
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            item.course,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (item.classroom.isNotEmpty)
            Text(
              item.classroom,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
