import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../backdrop.dart';
import '../window_controls.dart';
import '../../core/transport.dart';
import '../../platform/web_page.dart';
import 'affair_form_page.dart';

/// 办事：ehall 事务中心的原生卡片视图（演示数据）。
///
/// 线上结构见 `docs/backend-proposal-affairs.md`：后端用 Ru41 的 CAS 会话
/// 拉 `myPage` 页签 + `/api/affair/uis/affairs`，归一化成 tabs/cards；
/// 前端只渲染，不解析网页。教学表单点开需要后端换一次性 ST（launch URL）。
class AffairsPage extends StatefulWidget {
  const AffairsPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<AffairsPage> createState() => _AffairsPageState();
}

/// 卡片形态：表单（走 ehall 流程）或跳转链接（第三方/子站）。
enum AffairKind { form, link }

class AffairCard {
  const AffairCard({
    required this.id,
    required this.name,
    required this.department,
    required this.tab,
    required this.category,
    required this.kind,
    this.url,
    this.heat = 0,
  });

  final String id;
  final String name;
  final String department;

  /// `bsdt` / `yyzx` / `xgsw`
  final String tab;
  final String category;
  final AffairKind kind;
  final String? url;
  final int heat;
}

class _AffairsPageState extends State<AffairsPage> {
  List<AffairCard> _cards = _demoCards;
  String _tab = 'all';
  String _query = '';
  bool _live = false;
  String? _notice;
  bool _launching = false;
  String _launchLabel = '正在加载…';
  bool _loadingTab = false;

  /// 每个页签的卡片缓存（按后端 tab 过滤，保证计数与后端一致）。
  final _cache = <String, List<AffairCard>>{};

  /// 每个页签后端给的总数（含未加载页签）。
  final _totals = <String, int>{};

  /// 后端页签（不含「全部」）；失败时用固定三项兜底。
  List<({String id, String name})> _tabs = const [
    (id: 'bsdt', name: '办事大厅'),
    (id: 'yyzx', name: '应用中心'),
    (id: 'xgsw', name: '学工事务'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final transport = widget.controller.transport;
    if (transport == null) return;
    // 先拿页签（失败就沿用兜底），再拉全量卡片。
    try {
      final raw = await transport.call('affairs.tabs');
      final list = (raw as List?) ?? const [];
      final tabs = <({String id, String name})>[];
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final id = item['id'] as String?;
        final name = item['name'] as String?;
        if (id == null || name == null || id.isEmpty) continue;
        tabs.add((id: id, name: name));
      }
      if (tabs.isNotEmpty && mounted) {
        setState(() => _tabs = tabs);
      }
    } on TransportException {
      // 页签接口不可用：用固定三项，不影响列表。
    }

    await _loadTab('all');
    await _loadTotals();
  }

  /// 只拉每个页签的总数（size=1），让页签上的计数与后端一致。
  Future<void> _loadTotals() async {
    final transport = widget.controller.transport;
    if (transport == null) return;
    final tabs = _tabs.map((tab) => tab.id).toList();
    final results = await Future.wait([
      for (final tab in tabs)
        transport
            .call('affairs.list', {'tab': tab, 'page': 1, 'size': 1})
            .then<Object?>((value) => value)
            .catchError((Object _) => null),
    ]);
    if (!mounted) return;
    setState(() {
      for (var index = 0; index < tabs.length; index++) {
        final value = results[index];
        if (value is Map<String, dynamic>) {
          final total = (value['total'] as num?)?.toInt();
          if (total != null) _totals[tabs[index]] = total;
        }
      }
    });
  }

  /// 按页签拉卡片（后端过滤，计数与后端一致）；成功后缓存。
  Future<void> _loadTab(String tab) async {
    final transport = widget.controller.transport;
    if (transport == null) return;
    final cached = _cache[tab];
    if (cached != null) {
      if (mounted) setState(() => _cards = cached);
      return;
    }
    if (mounted) setState(() => _loadingTab = true);
    try {
      final result = await transport.call('affairs.list', {
        if (tab != 'all') 'tab': tab,
        'page': 1,
        'size': 500,
        'limit': 500,
      });
      final raw = result is Map<String, dynamic> ? result['items'] : result;
      final list = (raw as List?) ?? const [];
      final total = result is Map<String, dynamic>
          ? (result['total'] as num?)?.toInt()
          : null;
      final cards = list
          .whereType<Map<String, dynamic>>()
          .map(_fromJson)
          .whereType<AffairCard>()
          .toList();
      if (!mounted) return;
      if (cards.isEmpty) return;
      _cache[tab] = cards;
      _totals[tab] = total ?? cards.length;
      setState(() {
        _cards = cards;
        _live = true;
        _notice = null;
      });
    } on TransportException {
      // 后端还没有 affairs.list：保持演示数据，页面顶部会说明。
      if (!mounted) return;
      setState(() {
        _live = false;
        _notice = null;
      });
    } finally {
      if (mounted) setState(() => _loadingTab = false);
    }
  }

  void _selectTab(String tab) {
    if (_tab == tab) return;
    setState(() => _tab = tab);
    _loadTab(tab);
  }

  AffairCard? _fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final name = json['name'] as String?;
    if (id == null || name == null) return null;
    return AffairCard(
      id: id,
      name: name,
      department: json['department'] as String? ?? '',
      tab: json['tab'] as String? ?? 'bsdt',
      category: json['category'] as String? ?? '',
      kind: json['kind'] == 'form' ? AffairKind.form : AffairKind.link,
      url: json['url'] as String?,
      heat: (json['heat'] as num?)?.toInt() ?? 0,
    );
  }

  List<AffairCard> get _visible {
    final query = _query.trim();
    return _cards.where((card) {
      if (!_live && _tab != 'all' && card.tab != _tab) return false;
      if (query.isEmpty) return true;
      return card.name.contains(query) ||
          card.department.contains(query) ||
          card.category.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cards = _visible;

    return Scaffold(
      backgroundColor: pageBackground(context),
      appBar: AppBar(
        title: const Text('办事'),
        actions: [
          if (!_live)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    '演示数据',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
          if (useCustomWindowControls)
            const WindowControls(padding: EdgeInsets.zero),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              if (_loadingTab) const LinearProgressIndicator(minHeight: 2),
              if (_notice != null)
                Container(
                  width: double.infinity,
                  color: theme.colorScheme.secondaryContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Text(
                    _notice!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        onChanged: (value) => setState(() => _query = value),
                        style: theme.textTheme.bodyMedium,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: '搜索事项、部门…',
                          hintStyle: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                          prefixIcon: Icon(
                            Icons.search,
                            size: 18,
                            color: theme.colorScheme.outline,
                          ),
                          filled: true,
                          fillColor: theme.colorScheme.surfaceContainerHigh,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 6,
                  ),
                  children: [
                    for (final tab in [
                      (id: 'all', name: '全部'),
                      for (final item in _tabs) (id: item.id, name: item.name),
                    ]) ...[
                      _TabChip(
                        label: tab.name,
                        count: _live
                            ? (_totals[tab.id] ?? 0)
                            : tab.id == 'all'
                            ? _cards.length
                            : _cards.where((card) => card.tab == tab.id).length,
                        selected: _tab == tab.id,
                        onTap: () => _selectTab(tab.id),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: cards.isEmpty
                    ? Center(
                        child: Text(
                          '没有匹配的事项',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 320,
                              mainAxisExtent: 96,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                            ),
                        itemCount: cards.length,
                        itemBuilder: (context, index) => _AffairTile(
                          card: cards[index],
                          onTap: () => _open(cards[index]),
                        ),
                      ),
              ),
            ],
          ),
          if (_launching) ...[
            const Positioned.fill(
              child: ModalBarrier(dismissible: false, color: Color(0x33000000)),
            ),
            Positioned.fill(
              child: Center(child: _LaunchOverlay(label: _launchLabel)),
            ),
          ],
        ],
      ),
    );
  }

  /// 表单：后端下发字段 → 原生填写 → 后端提交。
  /// **不走任何链接跳转**；链接类卡片才用 launch URL。
  Future<void> _launch(AffairCard card) async {
    if (_launching) return;
    final transport = widget.controller.transport;
    if (card.kind == AffairKind.form) {
      if (transport == null) {
        _toast('未连接后端');
        return;
      }
      _launchLabel = '正在加载表单…';
      setState(() => _launching = true);
      try {
        final raw = await transport.call('affairs.form', {'id': card.id});
        final schema = raw is Map<String, dynamic>
            ? AffairFormSchema.fromJson(raw)
            : null;
        if (!mounted) return;
        setState(() => _launching = false);
        if (schema == null || schema.fields.isEmpty) {
          _toast('后端没有返回表单字段（affairs.form）');
          return;
        }
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) => AffairFormPage(
              controller: widget.controller,
              cardId: card.id,
              schema: schema,
            ),
          ),
        );
      } on TransportException catch (error) {
        if (!mounted) return;
        setState(() => _launching = false);
        _toast(
          error.code == 'unknown_method'
              ? '后端还没有 affairs.form：表单需要由后端取好字段再下发'
              : '表单加载失败：${error.code}',
        );
      }
      return;
    }
    await _webLaunch(card);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 先向后端换一次性 launch URL（种会话），再进 target。
  /// 换失败就退回卡片自带的原链接（可能需要用户已登录浏览器/WebView）。
  Future<void> _webLaunch(AffairCard card) async {
    if (_launching) return;
    _launchLabel = '正在准备入口…';
    setState(() => _launching = true);
    final transport = widget.controller.transport;
    Uri? start;
    Uri? target;
    String? failure;
    try {
      if (transport != null) {
        final result = await transport.call('affairs.launch', {'id': card.id});
        if (result is Map) {
          final url = result['url'];
          final then = result['target'];
          if (url is String && url.isNotEmpty) start = Uri.tryParse(url);
          if (then is String && then.isNotEmpty) target = Uri.tryParse(then);
        }
      }
    } on TransportException catch (error) {
      failure = switch (error.code) {
        'network' => '网络中断',
        'internal' => '后端换取入口失败',
        _ => error.code,
      };
    }
    start ??= Uri.tryParse(
      (card.url ?? '').isEmpty ? 'https://ehall.gzus.edu.cn/' : card.url!,
    );
    if (!mounted) return;
    setState(() => _launching = false);
    if (start == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('这张卡片没有可用的链接')));
      return;
    }
    if (failure != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('换取入口失败（$failure），已用原链接')));
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WebPage(uri: start!, then: target, title: card.name),
      ),
    );
  }

  Future<void> _open(AffairCard card) async {
    final theme = Theme.of(context);
    final isForm = card.kind == AffairKind.form;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(card.name),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InfoRow(label: '部门', value: card.department),
              _InfoRow(label: '分类', value: card.category),
              _InfoRow(
                label: '形态',
                value: isForm ? '表单（校内流程）' : '跳转链接（第三方/子站）',
              ),
              if ((card.url ?? '').isNotEmpty)
                _InfoRow(label: '链接', value: card.url!),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isForm
                      ? '表单由后端取好字段下发，前端原生填写；提交也走后端，'
                            '不跳转网页、不暴露会话。'
                      : '第三方系统各自有 SSO 入口（jwxt / n2c / 超星…），'
                            '由后端按域名换 ST 生成 launch URL，前端只负责跳转。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: _launching
                ? null
                : () {
                    Navigator.of(context).pop();
                    _launch(card);
                  },
            child: Text(_launching ? '准备中…' : '打开'),
          ),
        ],
      ),
    );
  }
}

class _LaunchOverlay extends StatelessWidget {
  const _LaunchOverlay({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey('affairs-launching'),
      color: theme.colorScheme.surface,
      elevation: 6,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox.square(
              dimension: 26,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            const SizedBox(height: 14),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.onSurface
              : theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: selected
                    ? theme.colorScheme.surface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected
                    ? theme.colorScheme.surface.withValues(alpha: 0.65)
                    : theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AffairTile extends StatefulWidget {
  const _AffairTile({required this.card, required this.onTap});

  final AffairCard card;
  final VoidCallback onTap;

  @override
  State<_AffairTile> createState() => _AffairTileState();
}

class _AffairTileState extends State<_AffairTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = widget.card;
    final isForm = card.kind == AffairKind.form;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _hover
                ? theme.colorScheme.surfaceContainerLow
                : theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _hover
                  ? theme.colorScheme.primary.withValues(alpha: 0.45)
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isForm
                          ? theme.colorScheme.primary.withValues(alpha: 0.12)
                          : theme.colorScheme.tertiary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      isForm ? Icons.description_outlined : Icons.open_in_new,
                      size: 17,
                      color: isForm
                          ? theme.colorScheme.primary
                          : theme.colorScheme.tertiary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      card.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      card.department,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      isForm ? '表单' : '链接',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(value, style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 演示数据（真实抓取的事项目录；未接后端前用来校排版）
// ---------------------------------------------------------------------------

const _demoCards = <AffairCard>[
  // 办事大厅（表单）
  AffairCard(
    id: 'bsdt-1',
    name: '二级学院代申请政审',
    department: '学生处(党委学生工作部)',
    tab: 'bsdt',
    category: '一网通办类',
    kind: AffairKind.form,
  ),
  AffairCard(
    id: 'bsdt-2',
    name: '往届生政审代申请',
    department: '学生处(党委学生工作部)',
    tab: 'bsdt',
    category: '一网通办类',
    kind: AffairKind.form,
  ),
  AffairCard(
    id: 'bsdt-3',
    name: '江门校区物资借用申请',
    department: '学生工作部',
    tab: 'bsdt',
    category: '一网通办类',
    kind: AffairKind.form,
  ),
  AffairCard(
    id: 'bsdt-4',
    name: '江门校区校共享厨房使用申请',
    department: '学生工作部',
    tab: 'bsdt',
    category: '一网通办类',
    kind: AffairKind.form,
  ),
  AffairCard(
    id: 'bsdt-5',
    name: '江门校区一站式社区功能室使用申请',
    department: '学生工作部',
    tab: 'bsdt',
    category: '一网通办类',
    kind: AffairKind.form,
  ),
  AffairCard(
    id: 'bsdt-6',
    name: '江门校区学生桌椅借用申请',
    department: '教务与教学保障部',
    tab: 'bsdt',
    category: '一网通办类',
    kind: AffairKind.form,
  ),
  AffairCard(
    id: 'bsdt-7',
    name: '校园卡密码修改',
    department: '财务处',
    tab: 'bsdt',
    category: '一网通办类',
    kind: AffairKind.form,
  ),
  AffairCard(
    id: 'bsdt-8',
    name: '招生就业处公章申请',
    department: '招生就业处',
    tab: 'bsdt',
    category: '一网通办类',
    kind: AffairKind.form,
  ),
  AffairCard(
    id: 'bsdt-9',
    name: '在校生政治资格审查申请20250523',
    department: '学生处(党委学生工作部)',
    tab: 'bsdt',
    category: '一网通办类',
    kind: AffairKind.form,
  ),
  AffairCard(
    id: 'bsdt-10',
    name: '新版-学生课程请假申请20240319版',
    department: '学生处(党委学生工作部)',
    tab: 'bsdt',
    category: '学生请假申请',
    kind: AffairKind.form,
  ),
  AffairCard(
    id: 'bsdt-11',
    name: '学生临时使用教室申请统计新',
    department: '教务与教学保障部',
    tab: 'bsdt',
    category: '流程统计',
    kind: AffairKind.form,
  ),
  // 应用中心（链接）
  AffairCard(
    id: 'yyzx-1',
    name: '智慧树AI教学中心',
    department: '教务处',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
    url: 'https://zhsoc.zhihuishu.com/',
    heat: 98,
  ),
  AffairCard(
    id: 'yyzx-2',
    name: '第二课堂移动端',
    department: '学校团委',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
    url: 'https://n2ca.gzus.edu.cn/gzuslogin',
  ),
  AffairCard(
    id: 'yyzx-3',
    name: '第二课堂',
    department: '学校团委',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
    url: 'https://n2c.gzus.edu.cn/gzuslogin',
  ),
  AffairCard(
    id: 'yyzx-4',
    name: '校本智慧教育认证门户',
    department: '教务处',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'yyzx-5',
    name: '好课平台',
    department: '教务处',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'yyzx-6',
    name: '图书馆系统',
    department: '图书馆',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'yyzx-7',
    name: '教学综合信息服务平台学生入口',
    department: '教务处',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
    url: 'https://jwxt.gzus.edu.cn/sso/lyiotlogin',
  ),
  AffairCard(
    id: 'yyzx-8',
    name: '教学质量管理平台',
    department: '教务处(科研处)',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'yyzx-9',
    name: '一卡通小程序',
    department: '总务处',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
    url: 'https://ecardhall.gzus.edu.cn',
  ),
  AffairCard(
    id: 'yyzx-10',
    name: '一卡通服务',
    department: '总务处',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'yyzx-11',
    name: '安全中心',
    department: '信息与教育技术中心',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'yyzx-12',
    name: '报修网',
    department: '信息与教育技术中心',
    tab: 'yyzx',
    category: '业务应用类',
    kind: AffairKind.link,
  ),
  // 学工事务（链接）
  AffairCard(
    id: 'xgsw-1',
    name: '打印中心',
    department: '学生处(党委学生工作部)',
    tab: 'xgsw',
    category: '学工管理',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'xgsw-2',
    name: '学工流程服务',
    department: '学生处(党委学生工作部)',
    tab: 'xgsw',
    category: '学工管理',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'xgsw-3',
    name: '勤工助学',
    department: '学生处',
    tab: 'xgsw',
    category: '学工管理',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'xgsw-4',
    name: '综合测评',
    department: '学生处(党委学生工作部)',
    tab: 'xgsw',
    category: '学工管理',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'xgsw-5',
    name: '学生信息',
    department: '学生处(党委学生工作部)',
    tab: 'xgsw',
    category: '学工管理',
    kind: AffairKind.link,
  ),
  AffairCard(
    id: 'xgsw-6',
    name: '广州软件-处分解除申请流程',
    department: '广州软件学院',
    tab: 'xgsw',
    category: '学工管理',
    kind: AffairKind.link,
  ),
];
