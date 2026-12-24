import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_menu.dart';

/// 知识库（演示版）：目录树 + Markdown 编辑器。
///
/// 交互参考 Obsidian：目录树右键、选中文字弹出格式菜单、顶部 Word 式工具栏。
/// 目前是本地假数据，未接后端。
class KnowledgePage extends StatefulWidget {
  const KnowledgePage({super.key});

  @override
  State<KnowledgePage> createState() => _KnowledgePageState();
}

class KNode {
  KNode.note(this.id, this.name, this.content) : isFolder = false;
  KNode.folder(this.id, this.name, [List<KNode>? children])
    : isFolder = true,
      children = children ?? [],
      content = '';

  final String id;
  String name;
  final bool isFolder;
  String content;
  List<KNode> children = const [];
  bool expanded = true;
  bool dirty = false;
}

List<KNode> _demoTree() => [
  KNode.folder('inbox', '00-Inbox-收件箱', [
    KNode.note('n1', '随手记.md', '# 随手记\n\n- 周五前交实验报告\n- 问老师期中范围\n'),
  ]),
  KNode.folder('courses', '01-Courses-课程', [
    KNode.note(
      'n2',
      '操作系统.md',
      '# 操作系统\n\n## 进程调度\n\n- 先来先服务 FCFS\n- 短作业优先 SJF\n- 时间片轮转 RR\n\n> 实验二用 RR，时间片 4ms。\n',
    ),
    KNode.note('n3', '编译原理.md', '# 编译原理\n\n词法分析 → 语法分析 → 语义分析\n'),
  ]),
  KNode.folder('projects', '02-Projects-项目', [
    KNode.note(
      'n4',
      'GZSpace.md',
      '# GZSpace\n\nRu41 的多平台客户端。\n\n## 待办\n\n- [x] 对话页\n- [x] 日程页\n- [ ] 知识库接后端\n',
    ),
  ]),
  KNode.folder('knowledge', '03-Knowledge-知识', [
    KNode.note(
      'n5',
      '提示注入.md',
      '# 提示注入\n\n**定义**：把指令混进数据里，让模型把数据当指令执行。\n\n## 防御\n\n1. 输入隔离\n2. 权限最小化\n3. 输出校验\n',
    ),
  ]),
];

class _KnowledgePageState extends State<KnowledgePage> {
  late final List<KNode> _tree = _demoTree();
  KNode? _selected;
  final _editor = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _select(_findFirstNote(_tree));
    _editor.addListener(_onChanged);
  }

  @override
  void dispose() {
    _editor
      ..removeListener(_onChanged)
      ..dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged() {
    final node = _selected;
    if (node == null || node.content == _editor.text) return;
    node.content = _editor.text;
    node.dirty = true;
    setState(() {});
  }

  KNode? _findFirstNote(List<KNode> nodes) {
    for (final node in nodes) {
      if (!node.isFolder) return node;
      final found = _findFirstNote(node.children);
      if (found != null) return found;
    }
    return null;
  }

  void _select(KNode? node) {
    if (node == null || node.isFolder) return;
    setState(() {
      _selected = node;
      _editor.text = node.content;
      _editor.selection = TextSelection.collapsed(offset: node.content.length);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 880;
          if (!wide) {
            return _Editor(
              node: _selected,
              controller: _editor,
              focus: _focus,
              onWrap: _wrap,
              onPrefix: _prefix,
              onTitle: _renameSelected,
            );
          }
          return Row(
            children: [
              SizedBox(
                width: 280,
                child: _TreePane(
                  tree: _tree,
                  selected: _selected,
                  onSelect: _select,
                  onToggle: (node) =>
                      setState(() => node.expanded = !node.expanded),
                  onAction: _treeAction,
                ),
              ),
              VerticalDivider(
                width: 1,
                color: theme.colorScheme.outlineVariant,
              ),
              Expanded(
                child: _Editor(
                  node: _selected,
                  controller: _editor,
                  focus: _focus,
                  onWrap: _wrap,
                  onPrefix: _prefix,
                  onTitle: _renameSelected,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _renameSelected(String title) {
    final node = _selected;
    if (node == null) return;
    setState(() {
      node.name = title.endsWith('.md') ? title : '$title.md';
      node.dirty = true;
    });
  }

  // ---- 格式命令 -----------------------------------------------------------

  void _wrap(String before, String after) {
    final value = _editor.value;
    final selection = value.selection;
    if (!selection.isValid) return;
    final text = value.text;
    final selected = selection.textInside(text);
    final replacement = '$before$selected$after';
    _editor.value = TextEditingValue(
      text: text.replaceRange(selection.start, selection.end, replacement),
      selection: TextSelection(
        baseOffset: selection.start,
        extentOffset: selection.start + replacement.length,
      ),
    );
    _focus.requestFocus();
  }

  void _prefix(String prefix) {
    final value = _editor.value;
    final text = value.text;
    final selection = value.selection;
    if (!selection.isValid) return;
    final lineStart = text.lastIndexOf('\n', selection.start - 1) + 1;
    _editor.value = TextEditingValue(
      text: text.replaceRange(lineStart, lineStart, prefix),
      selection: TextSelection.collapsed(
        offset: selection.start + prefix.length,
      ),
    );
    _focus.requestFocus();
  }

  // ---- 目录树操作 ---------------------------------------------------------

  Future<void> _treeAction(
    BuildContext context,
    KNode node,
    String action,
    Offset position,
  ) async {
    switch (action) {
      case 'new-note':
        final parent = node.isFolder ? node : _parentOf(node);
        final created = KNode.note(
          'n${DateTime.now().microsecondsSinceEpoch}',
          '未命名.md',
          '# 未命名\n\n',
        );
        setState(() {
          if (parent != null) {
            parent.children = [...parent.children, created];
            parent.expanded = true;
          } else {
            _tree.add(created);
          }
          _selected = created;
          _editor.text = created.content;
        });
      case 'new-folder':
        final parent = node.isFolder ? node : _parentOf(node);
        final created = KNode.folder(
          'f${DateTime.now().microsecondsSinceEpoch}',
          '新建文件夹',
        );
        setState(() {
          if (parent != null) {
            parent.children = [...parent.children, created];
            parent.expanded = true;
          } else {
            _tree.add(created);
          }
        });
      case 'rename':
        final name = await _prompt(context, '重命名', node.name);
        if (name != null) {
          setState(() => node.name = name);
        }
      case 'copy-path':
        final path = _pathOf(node);
        Clipboard.setData(ClipboardData(text: path));
        if (context.mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text('已复制：$path')));
        }
      case 'delete':
        final parent = _parentOf(node);
        setState(() {
          final list = parent?.children ?? _tree;
          list.removeWhere((item) => item.id == node.id);
          if (_selected?.id == node.id) {
            _selected = _findFirstNote(_tree);
            _editor.text = _selected?.content ?? '';
          }
        });
    }
  }

  KNode? _parentOf(KNode target) {
    KNode? walk(List<KNode> nodes) {
      for (final node in nodes) {
        if (node.children.any((child) => child.id == target.id)) return node;
        final found = walk(node.children);
        if (found != null) return found;
      }
      return null;
    }

    return walk(_tree);
  }

  String _pathOf(KNode target) {
    final parts = <String>[];
    KNode? walk(List<KNode> nodes, List<String> prefix) {
      for (final node in nodes) {
        final next = [...prefix, node.name];
        if (node.id == target.id) {
          parts.addAll(next);
          return node;
        }
        if (node.children.isNotEmpty && walk(node.children, next) != null) {
          return node;
        }
      }
      return null;
    }

    walk(_tree, const []);
    return parts.join('/');
  }

  Future<String?> _prompt(
    BuildContext context,
    String title,
    String initial,
  ) async {
    final input = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(controller: input, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    final value = input.text.trim();
    input.dispose();
    return ok == true && value.isNotEmpty ? value : null;
  }
}

// ---------------------------------------------------------------------------
// 目录树
// ---------------------------------------------------------------------------

class _TreePane extends StatelessWidget {
  const _TreePane({
    required this.tree,
    required this.selected,
    required this.onSelect,
    required this.onToggle,
    required this.onAction,
  });

  final List<KNode> tree;
  final KNode? selected;
  final ValueChanged<KNode> onSelect;
  final ValueChanged<KNode> onToggle;
  final Future<void> Function(
    BuildContext context,
    KNode node,
    String action,
    Offset position,
  )
  onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    '知识库',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.create_new_folder_outlined,
                    size: 17,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
              children: [
                for (final node in tree) ..._renderNode(context, node, 0),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _renderNode(BuildContext context, KNode node, int depth) {
    final children = <Widget>[
      _TreeRow(
        node: node,
        depth: depth,
        selected: selected?.id == node.id,
        onTap: () => node.isFolder ? onToggle(node) : onSelect(node),
        onAction: (action, position) =>
            onAction(context, node, action, position),
      ),
    ];
    if (node.isFolder && node.expanded) {
      for (final child in node.children) {
        children.addAll(_renderNode(context, child, depth + 1));
      }
    }
    return children;
  }
}

class _TreeRow extends StatefulWidget {
  const _TreeRow({
    required this.node,
    required this.depth,
    required this.selected,
    required this.onTap,
    required this.onAction,
  });

  final KNode node;
  final int depth;
  final bool selected;
  final VoidCallback onTap;
  final void Function(String action, Offset position) onAction;

  @override
  State<_TreeRow> createState() => _TreeRowState();
}

class _TreeRowState extends State<_TreeRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final node = widget.node;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: (details) => _menu(context, details.globalPosition),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          margin: const EdgeInsets.only(bottom: 1),
          padding: EdgeInsets.fromLTRB(6 + widget.depth * 14, 6, 8, 6),
          decoration: BoxDecoration(
            color: widget.selected
                ? theme.colorScheme.surfaceContainerHigh
                : _hover
                ? theme.colorScheme.surfaceContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              if (node.isFolder)
                Icon(
                  node.expanded
                      ? Icons.keyboard_arrow_down
                      : Icons.keyboard_arrow_right,
                  size: 15,
                  color: theme.colorScheme.onSurfaceVariant,
                )
              else
                const SizedBox(width: 15),
              const SizedBox(width: 4),
              Icon(
                node.isFolder
                    ? (node.expanded
                          ? Icons.folder_open
                          : Icons.folder_outlined)
                    : Icons.description_outlined,
                size: 15,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  node.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
              if (node.dirty)
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context, Offset position) async {
    final node = widget.node;
    await showAppMenu(context, position, [
      AppMenuEntry(
        label: '新建笔记',
        icon: Icons.note_add_outlined,
        onSelected: () => widget.onAction('new-note', position),
      ),
      AppMenuEntry(
        label: '新建文件夹',
        icon: Icons.create_new_folder_outlined,
        onSelected: () => widget.onAction('new-folder', position),
      ),
      AppMenuEntry(
        label: '重命名',
        icon: Icons.drive_file_rename_outline,
        shortcut: 'F2',
        onSelected: () => widget.onAction('rename', position),
      ),
      AppMenuEntry(
        label: '复制路径',
        icon: Icons.copy_outlined,
        onSelected: () => widget.onAction('copy-path', position),
      ),
      AppMenuEntry(
        label: '删除',
        icon: Icons.delete_outline,
        danger: true,
        separatorAfter: true,
        onSelected: () => widget.onAction('delete', position),
      ),
      AppMenuEntry(label: node.name, icon: Icons.info_outline, enabled: false),
    ]);
  }
}

// ---------------------------------------------------------------------------
// 编辑器
// ---------------------------------------------------------------------------

class _Editor extends StatelessWidget {
  const _Editor({
    required this.node,
    required this.controller,
    required this.focus,
    required this.onWrap,
    required this.onPrefix,
    required this.onTitle,
  });

  final KNode? node;
  final TextEditingController controller;
  final FocusNode focus;
  final void Function(String before, String after) onWrap;
  final ValueChanged<String> onPrefix;
  final ValueChanged<String> onTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (node == null) {
      return Center(
        child: Text(
          '从左边选一篇笔记',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 标题
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: TextEditingController(text: node!.name),
                  onSubmitted: onTitle,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: const InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: '无标题',
                  ),
                ),
              ),
              if (node!.dirty)
                Text(
                  '未保存',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            '演示：内容仅在内存，未接后端',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ),
        // Word 式工具栏
        _FormatBar(onWrap: onWrap, onPrefix: onPrefix),
        Divider(height: 1, color: theme.colorScheme.outlineVariant),
        // 编辑区
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: TextField(
              controller: controller,
              focusNode: focus,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.7,
                fontFamily: 'monospace',
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isCollapsed: true,
                hintText: '开始写 Markdown…',
              ),
              contextMenuBuilder: (context, state) {
                return AdaptiveTextSelectionToolbar.buttonItems(
                  anchors: state.contextMenuAnchors,
                  buttonItems: [
                    ContextMenuButtonItem(
                      label: '加粗',
                      onPressed: () {
                        state.hideToolbar();
                        onWrap('**', '**');
                      },
                    ),
                    ContextMenuButtonItem(
                      label: '斜体',
                      onPressed: () {
                        state.hideToolbar();
                        onWrap('*', '*');
                      },
                    ),
                    ContextMenuButtonItem(
                      label: '高亮',
                      onPressed: () {
                        state.hideToolbar();
                        onWrap('==', '==');
                      },
                    ),
                    ContextMenuButtonItem(
                      label: '行内代码',
                      onPressed: () {
                        state.hideToolbar();
                        onWrap('`', '`');
                      },
                    ),
                    ContextMenuButtonItem(
                      label: '复制',
                      onPressed: () {
                        state.hideToolbar();
                        final text = state.textEditingValue.selection
                            .textInside(state.textEditingValue.text);
                        Clipboard.setData(ClipboardData(text: text));
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _FormatBar extends StatelessWidget {
  const _FormatBar({required this.onWrap, required this.onPrefix});

  final void Function(String before, String after) onWrap;
  final ValueChanged<String> onPrefix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget button(IconData icon, String tooltip, VoidCallback onTap) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(
              icon,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    Widget divider() => Container(
      width: 1,
      height: 18,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: theme.colorScheme.outlineVariant,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          button(Icons.format_bold, '加粗', () => onWrap('**', '**')),
          button(Icons.format_italic, '斜体', () => onWrap('*', '*')),
          button(Icons.format_strikethrough, '删除线', () => onWrap('~~', '~~')),
          button(Icons.code, '行内代码', () => onWrap('`', '`')),
          divider(),
          button(Icons.title, '一级标题', () => onPrefix('# ')),
          button(Icons.text_fields, '二级标题', () => onPrefix('## ')),
          divider(),
          button(Icons.format_list_bulleted, '无序列表', () => onPrefix('- ')),
          button(Icons.format_list_numbered, '有序列表', () => onPrefix('1. ')),
          button(Icons.format_quote, '引用', () => onPrefix('> ')),
          button(Icons.check_box_outlined, '待办', () => onPrefix('- [ ] ')),
          divider(),
          button(Icons.link, '链接', () => onWrap('[', '](https://)')),
          button(Icons.horizontal_rule, '分隔线', () => onPrefix('\n---\n')),
        ],
      ),
    );
  }
}
