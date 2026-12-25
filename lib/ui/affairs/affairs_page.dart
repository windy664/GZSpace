import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/transport.dart';
import '../../platform/web_page.dart';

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

  static const _tabs = [
    ('all', '全部'),
    ('bsdt', '办事大厅'),
    ('yyzx', '应用中心'),
    ('xgsw', '学工事务'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final transport = widget.controller.transport;
    if (transport == null) return;
    try {
      final result = await transport.call('affairs.list', {'limit': 500});
      final list = (result as List?) ?? const [];
      if (!mounted) return;
      if (list.isEmpty) return;
      setState(() {
        _cards = list
            .whereType<Map<String, dynamic>>()
            .map(_fromJson)
            .whereType<AffairCard>()
            .toList();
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
    }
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
      if (_tab != 'all' && card.tab != _tab) return false;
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
      backgroundColor: theme.colorScheme.surface,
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
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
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
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              children: [
                for (final (id, label) in _tabs) ...[
                  _TabChip(
                    label: label,
                    count: id == 'all'
                        ? _cards.length
                        : _cards.where((card) => card.tab == id).length,
                    selected: _tab == id,
                    onTap: () => setState(() => _tab = id),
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
                      ? '打开表单需要先有 ehall 会话。计划由后端换一次性 ST，'
                            '返回 launch URL，前端用内嵌 WebView 走完 SSO 链。'
                      : '第三方系统各自有 SSO 入口（jwxt / n2c / 超星…），'
                            '同样由后端按域名换 ST 生成 launch URL，前端只负责跳转。',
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
            onPressed: () {
              Navigator.of(context).pop();
              final url = (card.url ?? '').isEmpty
                  ? 'https://ehall.gzus.edu.cn/'
                  : card.url!;
              Navigator.of(this.context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      WebPage(uri: Uri.parse(url), title: card.name),
                ),
              );
            },
            child: const Text('打开'),
          ),
        ],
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
