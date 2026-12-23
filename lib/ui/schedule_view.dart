import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/models_local.dart';
import '../core/transport.dart';
import 'app_menu.dart';

/// 日程：Ru41 统一日程（与学习通双向同步）。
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
      final result = await transport.call('calendar.list', {
        'days': 7,
        'limit': 100,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = _groupByDay();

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
          Expanded(
            child: days.isEmpty
                ? Center(
                    child: Text(
                      '这周还没有日程',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                      children: [
                        for (final day in days) ...[
                          _DayHeader(date: day.key, count: day.value.length),
                          for (final event in day.value)
                            _EventRow(
                              event: event,
                              onCancel: () => _cancel(event),
                            ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// 按本地日期分组，今天在最前，其余按时间。
  List<MapEntry<DateTime, List<EventOccurrence>>> _groupByDay() {
    final map = <DateTime, List<EventOccurrence>>{};
    for (final event in _events) {
      final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
          .toLocal();
      final day = DateTime(start.year, start.month, start.day);
      map.putIfAbsent(day, () => []).add(event);
    }
    final entries = map.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    for (final entry in entries) {
      entry.value.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    }
    return entries;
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

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.date, required this.count});

  final DateTime date;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today =
        date.year == now.year && date.month == now.month && date.day == now.day;
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    String two(int value) => value.toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
      child: Row(
        children: [
          Text(
            today ? '今天' : '周${weekdays[date.weekday - 1]}',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: today ? theme.colorScheme.primary : null,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${two(date.month)}-${two(date.day)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
          const Spacer(),
          Text(
            '$count',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

class _EventRow extends StatefulWidget {
  const _EventRow({required this.event, required this.onCancel});

  final EventOccurrence event;
  final VoidCallback onCancel;

  @override
  State<_EventRow> createState() => _EventRowState();
}

class _EventRowState extends State<_EventRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final event = widget.event;
    final start = DateTime.fromMillisecondsSinceEpoch(event.startsAt * 1000)
        .toLocal();
    final end = DateTime.fromMillisecondsSinceEpoch(event.endsAt * 1000)
        .toLocal();
    String two(int value) => value.toString().padLeft(2, '0');

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onSecondaryTapUp: (details) => _menu(context, details.globalPosition),
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: _hover
                ? theme.colorScheme.surfaceContainerLow
                : theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                child: Text(
                  '${two(start.hour)}:${two(start.minute)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event.title, style: theme.textTheme.bodyMedium),
                    Text(
                      [
                        '${two(end.hour)}:${two(end.minute)} 结束',
                        if (event.location != null &&
                            event.location!.isNotEmpty)
                          event.location!,
                        if (event.recurring) '重复',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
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
