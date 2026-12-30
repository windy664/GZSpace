import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/image_theme.dart';
import 'image_theme_card.dart';
import 'image_theme_extractor.dart';
import 'imported_image_theme_card.dart';
import 'model_icons.dart';
import 'backdrop.dart';
import 'zhihuishu_login_dialog.dart';
import 'window_controls.dart';

Future<void> openPreferences(BuildContext context, AppController controller) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PreferencesPage(controller: controller),
    ),
  );
}

enum PreferenceSection {
  general,
  appearance,
  models,
  shortcuts,
  connection,
  personalization,
  behavior,
  memory,
  subagents,
  plugins,
  mcp,
  commands,
  usage,
  projects,
}

extension PreferenceSectionInfo on PreferenceSection {
  String get label => switch (this) {
    PreferenceSection.general => '常规设置',
    PreferenceSection.appearance => '外观',
    PreferenceSection.models => '模型设置',
    PreferenceSection.shortcuts => '键盘快捷键',
    PreferenceSection.connection => '远程连接',
    PreferenceSection.personalization => '个性化',
    PreferenceSection.behavior => '行为与工具',
    PreferenceSection.memory => '记忆',
    PreferenceSection.subagents => '子智能体',
    PreferenceSection.plugins => '插件',
    PreferenceSection.mcp => 'MCP 服务器',
    PreferenceSection.commands => '命令',
    PreferenceSection.usage => '使用统计',
    PreferenceSection.projects => '项目管理',
  };

  IconData get icon => switch (this) {
    PreferenceSection.general => Icons.tune,
    PreferenceSection.appearance => Icons.palette_outlined,
    PreferenceSection.models => Icons.auto_awesome_outlined,
    PreferenceSection.shortcuts => Icons.keyboard_outlined,
    PreferenceSection.connection => Icons.cloud_outlined,
    PreferenceSection.personalization => Icons.face_outlined,
    PreferenceSection.behavior => Icons.handyman_outlined,
    PreferenceSection.memory => Icons.psychology_outlined,
    PreferenceSection.subagents => Icons.account_tree_outlined,
    PreferenceSection.plugins => Icons.extension_outlined,
    PreferenceSection.mcp => Icons.dns_outlined,
    PreferenceSection.commands => Icons.terminal_outlined,
    PreferenceSection.usage => Icons.bar_chart_outlined,
    PreferenceSection.projects => Icons.folder_copy_outlined,
  };

  String get group => switch (this) {
    PreferenceSection.general ||
    PreferenceSection.appearance ||
    PreferenceSection.models ||
    PreferenceSection.shortcuts ||
    PreferenceSection.connection => '基础设置',
    PreferenceSection.usage || PreferenceSection.projects => '数据与统计',
    _ => 'Agent 能力',
  };

  String get description => switch (this) {
    PreferenceSection.general => '启动、语言与日常使用习惯。',
    PreferenceSection.appearance => '主题、字号与界面密度。',
    PreferenceSection.models => '默认模型与生成参数。',
    PreferenceSection.shortcuts => '查看和自定义键盘操作。',
    PreferenceSection.connection => 'Ru41 服务地址与访问令牌。',
    PreferenceSection.personalization => '让 Agent 更了解你的偏好与说话方式。',
    PreferenceSection.behavior => '工具权限、执行策略与通知。',
    PreferenceSection.memory => '跨对话保留的长期信息。',
    PreferenceSection.subagents => '可委派任务的专业子智能体。',
    PreferenceSection.plugins => '扩展 Agent 的能力。',
    PreferenceSection.mcp => '连接外部 Model Context Protocol 服务。',
    PreferenceSection.commands => '在输入框里快速触发的命令。',
    PreferenceSection.usage => '对话、任务与 Token 使用情况。',
    PreferenceSection.projects => '管理工作区与项目。',
  };
}

class PreferencesPage extends StatefulWidget {
  const PreferencesPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<PreferencesPage> createState() => _PreferencesPageState();
}

class _PreferencesPageState extends State<PreferencesPage> {
  PreferenceSection _section = PreferenceSection.general;
  bool _obscureToken = true;
  bool _savingConnection = false;
  String? _connectionError;
  late final TextEditingController _base;
  late final TextEditingController _token;
  late final TextEditingController _maxTokens;
  late final TextEditingController _nickname;
  late final TextEditingController _instructions;
  late final TextEditingController _memoryInput;
  late final TextEditingController _shortcutSearch;

  String _language = '简体中文';
  String _startPage = '对话';
  String _closeBehavior = '退出应用';
  String _fontSize = '标准';
  String _density = '舒适';
  String _replyStyle = '平衡';
  String _reasoning = '中';
  int _accent = 0;
  double _temperature = 0.7;
  double _topP = 1.0;
  double _maxToolSteps = 8;
  late ImageThemeTuning _tuning;
  bool _showAdvancedParams = false;

  final _toggles = <String, bool>{
    'restore_session': true,
    'auto_update': true,
    'confirm_send': false,
    'show_thinking': true,
    'show_tools': true,
    'rounded_avatars': true,
    'stream': true,
    'read_files': true,
    'write_files': true,
    'run_shell': false,
    'web_search': true,
    'auto_low_risk': true,
    'notify_done': true,
    'memory_enabled': true,
    'memory_auto': true,
  };

  final _memories = <String>[
    '默认使用中文回答，代码和技术名词保留英文。',
    '写代码时优先给可运行的完整文件和验证命令。',
    '每周日晚上整理下一周的课程与截止事项。',
  ];

  final _agents = <String, bool>{
    '研究助手': true,
    '代码审查': true,
    '文档整理': false,
    '数学解题': true,
  };

  final _plugins = <String, bool>{
    '学习通助手': true,
    '智慧树助手': true,
    '日程同步': false,
    '网页摘要': true,
    'GitHub 助手': false,
  };

  final _mcp = <String, bool>{
    'ru41-local': true,
    'filesystem': true,
    'browser': false,
    'postgres': false,
  };

  final _commands = <({String name, String description})>[
    (name: '/summary', description: '总结当前对话'),
    (name: '/plan', description: '把目标拆成可执行计划'),
    (name: '/translate', description: '翻译成中文或英文'),
    (name: '/todo', description: '把当前内容转成待办'),
    (name: '/review', description: '审查当前改动'),
  ];

  @override
  void initState() {
    super.initState();
    _base = TextEditingController(text: widget.controller.baseUrl);
    _token = TextEditingController(text: widget.controller.token);
    _maxTokens = TextEditingController(text: '8192');
    _nickname = TextEditingController(text: 'Torin');
    _instructions = TextEditingController();
    _memoryInput = TextEditingController();
    _shortcutSearch = TextEditingController();
    _tuning = widget.controller.imageTuning;
  }

  @override
  void dispose() {
    _base.dispose();
    _token.dispose();
    _maxTokens.dispose();
    _nickname.dispose();
    _instructions.dispose();
    _memoryInput.dispose();
    _shortcutSearch.dispose();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final narrow = MediaQuery.sizeOf(context).width < 780;
        return Scaffold(
          backgroundColor: pageBackground(context),
          body: Column(
            children: [
              _header(context),
              Divider(
                height: 1,
                thickness: 0.6,
                color: theme.colorScheme.outlineVariant,
              ),
              Expanded(
                child: narrow
                    ? Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: DropdownButtonFormField<PreferenceSection>(
                              initialValue: _section,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final section in PreferenceSection.values)
                                  DropdownMenuItem(
                                    value: section,
                                    child: Text(
                                      '${section.group} · ${section.label}',
                                    ),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _section = value);
                                }
                              },
                            ),
                          ),
                          Expanded(child: _content(context, true)),
                        ],
                      )
                    : Row(
                        children: [
                          _nav(context),
                          VerticalDivider(
                            width: 1,
                            thickness: 0.6,
                            color: theme.colorScheme.outlineVariant,
                          ),
                          Expanded(child: _content(context, false)),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 52,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, 0, useCustomWindowControls ? 4 : 16, 0),
        child: Row(
          children: [
            IconButton(
              tooltip: '返回',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back, size: 20),
            ),
            const SizedBox(width: 2),
            Text(
              '首选项',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (useCustomWindowControls)
              const WindowControls(padding: EdgeInsets.zero),
          ],
        ),
      ),
    );
  }

  Widget _nav(BuildContext context) {
    final theme = Theme.of(context);
    final groups = <String, List<PreferenceSection>>{};
    for (final section in PreferenceSection.values) {
      groups.putIfAbsent(section.group, () => []).add(section);
    }
    return SizedBox(
      width: 224,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 20),
        children: [
          for (final entry in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
              child: Text(
                entry.key,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.outline,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            for (final section in entry.value)
              _NavItem(
                section: section,
                selected: _section == section,
                onTap: () => setState(() => _section = section),
              ),
          ],
        ],
      ),
    );
  }

  Widget _content(BuildContext context, bool narrow) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(narrow ? 16 : 28, 22, narrow ? 16 : 28, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _section.label,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            _section.description,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          ..._sectionBody(context),
        ],
      ),
    );
  }

  List<Widget> _sectionBody(BuildContext context) {
    return switch (_section) {
      PreferenceSection.general => _general(context),
      PreferenceSection.appearance => _appearance(context),
      PreferenceSection.models => _models(context),
      PreferenceSection.shortcuts => _shortcuts(context),
      PreferenceSection.connection => _connection(context),
      PreferenceSection.personalization => _personalization(context),
      PreferenceSection.behavior => _behavior(context),
      PreferenceSection.memory => _memory(context),
      PreferenceSection.subagents => _subagents(context),
      PreferenceSection.plugins => _pluginsSection(context),
      PreferenceSection.mcp => _mcpSection(context),
      PreferenceSection.commands => _commandsSection(context),
      PreferenceSection.usage => _usage(context),
      PreferenceSection.projects => _projects(context),
    };
  }

  // ---------------------------------------------------------------------------
  // 基础设置
  // ---------------------------------------------------------------------------

  List<Widget> _general(BuildContext context) {
    return [
      _Card(
        children: [
          _PrefRow(
            icon: Icons.translate,
            title: '界面语言',
            subtitle: '切换后需要重新进入页面。',
            trailing: _dropdown(
              value: _language,
              values: const ['简体中文', 'English'],
              onChanged: (value) => setState(() => _language = value),
            ),
          ),
          _PrefRow(
            icon: Icons.play_circle_outline,
            title: '启动时打开',
            subtitle: '应用启动后默认停留的页面。',
            trailing: _dropdown(
              value: _startPage,
              values: const ['对话', '上次页面', '日程'],
              onChanged: (value) => setState(() => _startPage = value),
            ),
          ),
          _PrefRow(
            icon: Icons.close,
            title: '关闭窗口时',
            subtitle: '桌面端行为。',
            trailing: _dropdown(
              value: _closeBehavior,
              values: const ['退出应用', '最小化到托盘', '每次询问'],
              onChanged: (value) => setState(() => _closeBehavior = value),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      _Card(
        children: [
          _switchRow(context, 'restore_session', '恢复上次会话', '启动后自动打开上次停留的对话。'),
          _switchRow(context, 'auto_update', '自动检查更新', '有稳定版时在后台下载。'),
          _switchRow(context, 'confirm_send', '发送前确认', '按 Enter 发送前再确认一次。'),
        ],
      ),
    ];
  }

  void _setTuning(ImageThemeTuning value) {
    setState(() => _tuning = value);
    widget.controller.setImageTuning(value);
  }

  Future<void> _resetTuning() async {
    const defaults = ImageThemeTuning();
    setState(() => _tuning = defaults);
    widget.controller.setImageTuning(defaults);
    await _retune();
  }

  Future<void> _retune() async {
    final active = widget.controller.imageTheme;
    if (active == null) return;
    try {
      final palette = active.filePath != null
          ? await ImageThemeExtractor.fromFile(
              active.filePath!,
              tuning: _tuning,
            )
          : await ImageThemeExtractor.fromAsset(active.asset, tuning: _tuning);
      if (!mounted) return;
      widget.controller.applyImageTheme(
        ImageThemeSelection(
          id: active.id,
          name: active.name,
          asset: active.asset,
          filePath: active.filePath,
          primary: palette.primary,
          secondary: palette.secondary,
          tertiary: palette.tertiary,
          brightness: palette.brightness == Brightness.dark ? 'dark' : 'light',
          lightOverlay: palette.lightOverlay,
          darkOverlay: palette.darkOverlay,
          blur: palette.blur,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('重新计算失败：$error')));
    }
  }

  Widget _advancedThemeCard(BuildContext context) {
    final theme = Theme.of(context);
    return _Card(
      children: [
        Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 16),
            childrenPadding: const EdgeInsets.only(bottom: 8),
            title: Text(
              '全部公式常量',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              'HCT、遮罩钳制、文字色、采样/缓存、迭代次数。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            children: [
              _paramGroup('取色 HCT'),
              _tuningSlider(
                '主色 tone',
                _tuning.primaryTone,
                20,
                80,
                60,
                (v) => _setTuning(_tuning.copyWith(primaryTone: v)),
              ),
              _tuningSlider(
                '主色 chroma 下限',
                _tuning.primaryMinChroma,
                0,
                100,
                100,
                (v) => _setTuning(_tuning.copyWith(primaryMinChroma: v)),
              ),
              _tuningSlider(
                '主色 chroma 上限',
                _tuning.primaryMaxChroma,
                0,
                140,
                140,
                (v) => _setTuning(_tuning.copyWith(primaryMaxChroma: v)),
              ),
              _tuningSlider(
                '次色 tone',
                _tuning.secondaryTone,
                20,
                80,
                60,
                (v) => _setTuning(_tuning.copyWith(secondaryTone: v)),
              ),
              _tuningSlider(
                '次色 chroma 下限',
                _tuning.secondaryMinChroma,
                0,
                100,
                100,
                (v) => _setTuning(_tuning.copyWith(secondaryMinChroma: v)),
              ),
              _tuningSlider(
                '次色 chroma 上限',
                _tuning.secondaryMaxChroma,
                0,
                140,
                140,
                (v) => _setTuning(_tuning.copyWith(secondaryMaxChroma: v)),
              ),
              _tuningSlider(
                '点缀 tone',
                _tuning.tertiaryTone,
                20,
                80,
                60,
                (v) => _setTuning(_tuning.copyWith(tertiaryTone: v)),
              ),
              _tuningSlider(
                '点缀 chroma 下限',
                _tuning.tertiaryMinChroma,
                0,
                100,
                100,
                (v) => _setTuning(_tuning.copyWith(tertiaryMinChroma: v)),
              ),
              _tuningSlider(
                '点缀 chroma 上限',
                _tuning.tertiaryMaxChroma,
                0,
                140,
                140,
                (v) => _setTuning(_tuning.copyWith(tertiaryMaxChroma: v)),
              ),
              _paramGroup('遮罩钳制'),
              _tuningSlider(
                '浅色最高遮罩',
                _tuning.lightMaxOverlay,
                0.3,
                1,
                70,
                (v) => _setTuning(_tuning.copyWith(lightMaxOverlay: v)),
              ),
              _tuningSlider(
                '深色最低遮罩',
                _tuning.darkMinOverlay,
                0,
                1,
                100,
                (v) => _setTuning(_tuning.copyWith(darkMinOverlay: v)),
              ),
              _tuningSlider(
                '深色最高遮罩',
                _tuning.darkMaxOverlay,
                0,
                1,
                100,
                (v) => _setTuning(_tuning.copyWith(darkMaxOverlay: v)),
              ),
              _tuningSlider(
                '最终最低遮罩',
                _tuning.overlayMin,
                0,
                1,
                100,
                (v) => _setTuning(_tuning.copyWith(overlayMin: v)),
              ),
              _tuningSlider(
                '最终最高遮罩',
                _tuning.overlayMax,
                0,
                1,
                100,
                (v) => _setTuning(_tuning.copyWith(overlayMax: v)),
              ),
              _paramGroup('文字与背景'),
              _colorParam(
                '浅色文字色',
                _tuning.lightTextColor,
                (v) => _setTuning(_tuning.copyWith(lightTextColor: v)),
              ),
              _colorParam(
                '深色文字色',
                _tuning.darkTextColor,
                (v) => _setTuning(_tuning.copyWith(darkTextColor: v)),
              ),
              _tuningSlider(
                '深色背景 tint',
                _tuning.darkTint,
                0,
                0.3,
                30,
                (v) => _setTuning(_tuning.copyWith(darkTint: v)),
              ),
              _tuningSlider(
                '浅色背景 tint',
                _tuning.lightTint,
                0,
                0.3,
                30,
                (v) => _setTuning(_tuning.copyWith(lightTint: v)),
              ),
              _paramGroup('采样与材质'),
              _tuningSlider(
                '亮度统计宽度',
                _tuning.statsWidth.toDouble(),
                80,
                320,
                24,
                (v) => _setTuning(_tuning.copyWith(statsWidth: v.round())),
              ),
              _tuningSlider(
                '背景缓存宽度',
                _tuning.cacheWidth.toDouble(),
                640,
                2560,
                24,
                (v) => _setTuning(_tuning.copyWith(cacheWidth: v.round())),
              ),
              _tuningSlider(
                '二分迭代次数',
                _tuning.binaryIterations.toDouble(),
                8,
                40,
                32,
                (v) =>
                    _setTuning(_tuning.copyWith(binaryIterations: v.round())),
              ),
              _tuningSlider(
                '材质最低不透明度',
                _tuning.surfaceMin,
                0.1,
                1,
                90,
                (v) => _setTuning(_tuning.copyWith(surfaceMin: v)),
              ),
              _tuningSlider(
                '材质最高不透明度',
                _tuning.surfaceMax,
                0.1,
                1,
                90,
                (v) => _setTuning(_tuning.copyWith(surfaceMax: v)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Text(
                  '改动后按「恢复默认」可回到当前这套基准值。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _paramGroup(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _tuningSlider(
    String label,
    double value,
    double min,
    double max,
    int divisions,
    ValueChanged<double> onChanged,
  ) {
    final v = value.clamp(min, max);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Text(
                v.toStringAsFixed(v >= 10 ? 0 : 2),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Slider(
          value: v,
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
          onChangeEnd: (_) => _retune(),
        ),
      ],
    );
  }

  Widget _colorParam(String label, int value, ValueChanged<int> onChanged) {
    final hex =
        '#${(value & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          SizedBox(
            width: 110,
            child: TextFormField(
              initialValue: hex,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onFieldSubmitted: (raw) {
                final parsed = int.tryParse(
                  raw.replaceAll('#', '').replaceAll('0x', ''),
                  radix: 16,
                );
                if (parsed == null) return;
                onChanged(0xFF000000 | (parsed & 0xFFFFFF));
                _retune();
              },
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _appearance(BuildContext context) {
    final controller = widget.controller;
    final colors = [
      const Color(0xFF4C6FFF),
      const Color(0xFF8B5CF6),
      const Color(0xFF14B8A6),
      const Color(0xFFF97316),
      const Color(0xFFEF4444),
      const Color(0xFF64748B),
    ];
    final activeTheme = controller.imageTheme;
    final scrim = activeTheme == null
        ? 0.6
        : activeTheme.brightness == 'dark'
        ? activeTheme.darkOverlay
        : activeTheme.lightOverlay;
    final autoSurface = ImageThemeTuning.autoSurfaceAlpha(
      scrim,
      showThrough: _tuning.autoShowThrough,
    );
    return [
      for (final preset in [aquaMaidTheme, springCampusTheme]) ...[
        ImageThemeCard(controller: widget.controller, preset: preset),
        const SizedBox(height: 14),
      ],
      ImportedImageThemeCard(controller: widget.controller),
      const SizedBox(height: 14),
      if (controller.imageTheme != null) ...[
        _Card(
          children: [
            _PrefRow(
              icon: Icons.tune,
              title: '遮罩微调',
              subtitle: '默认按图片反衬 + WCAG 计算；这里只做微调。',
            ),
            _PrefRow(
              title: '对比度目标',
              subtitle: '标准正文 4.5:1；更严格会更暗。',
              trailing: SegmentedButton<double>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 3, label: Text('3:1')),
                  ButtonSegment(value: 4.5, label: Text('4.5:1')),
                  ButtonSegment(value: 7, label: Text('7:1')),
                ],
                selected: {_tuning.contrastTarget},
                onSelectionChanged: (value) {
                  _setTuning(_tuning.copyWith(contrastTarget: value.first));
                  _retune();
                },
              ),
            ),
            _PrefRow(
              title: '亮暗分界',
              subtitle: '感知亮度高于此值算亮图，使用黑雾。',
              trailing: Text(
                _tuning.brightnessThreshold.toStringAsFixed(2),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Slider(
                value: _tuning.brightnessThreshold,
                min: 0.35,
                max: 0.65,
                divisions: 30,
                onChanged: (value) =>
                    _setTuning(_tuning.copyWith(brightnessThreshold: value)),
                onChangeEnd: (_) => _retune(),
              ),
            ),
            _PrefRow(
              title: '整体加减遮罩',
              subtitle: '负值更透，正值更实。',
              trailing: Text(
                '${(_tuning.extraOverlay * 100).round()}%',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Slider(
                value: _tuning.extraOverlay,
                min: -0.15,
                max: 0.15,
                divisions: 30,
                onChanged: (value) =>
                    _setTuning(_tuning.copyWith(extraOverlay: value)),
                onChangeEnd: (_) => _retune(),
              ),
            ),
            _PrefRow(
              title: '浅色最低遮罩',
              subtitle: '防止公式够、视觉仍被花纹干扰。',
              trailing: Text(
                '${(_tuning.lightFloor * 100).round()}%',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Slider(
                value: _tuning.lightFloor,
                min: 0.2,
                max: 0.8,
                divisions: 30,
                onChanged: (value) =>
                    _setTuning(_tuning.copyWith(lightFloor: value)),
                onChangeEnd: (_) => _retune(),
              ),
            ),
            _PrefRow(
              title: '界面材质不透明度',
              subtitle: '卡片、菜单、选中行统一使用这个透明度。',
              trailing: Text(
                _tuning.autoSurfaceOpacity
                    ? '自动 ${(autoSurface * 100).round()}%'
                    : '${(_tuning.surfaceOpacity * 100).round()}%',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            _PrefRow(
              title: '自动计算',
              subtitle:
                  '按遮罩强度反推，保持卡片下约 '
                  '${(_tuning.autoShowThrough * 100).round()}% 透图。',
              trailing: Switch.adaptive(
                value: _tuning.autoSurfaceOpacity,
                onChanged: (value) {
                  _setTuning(_tuning.copyWith(autoSurfaceOpacity: value));
                  _retune();
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Slider(
                value: _tuning.autoSurfaceOpacity
                    ? autoSurface
                    : _tuning.surfaceOpacity,
                min: 0.25,
                max: 1,
                divisions: 15,
                onChanged: (value) => _setTuning(
                  _tuning.copyWith(
                    autoSurfaceOpacity: false,
                    surfaceOpacity: value,
                  ),
                ),
                onChangeEnd: (_) => _retune(),
              ),
            ),
            if (_tuning.autoSurfaceOpacity) ...[
              _PrefRow(
                title: '自动计算基准',
                subtitle: '卡片下最多透出多少背景图。',
                trailing: Text(
                  '${(_tuning.autoShowThrough * 100).round()}%',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Slider(
                  value: _tuning.autoShowThrough,
                  min: 0.05,
                  max: 0.30,
                  divisions: 25,
                  onChanged: (value) =>
                      _setTuning(_tuning.copyWith(autoShowThrough: value)),
                  onChangeEnd: (_) => _retune(),
                ),
              ),
            ],
            _PrefRow(
              icon: Icons.restart_alt,
              title: '恢复默认',
              subtitle:
                  '对比度 4.5:1、亮暗分界 0.50、额外偏移 -15%、'
                  '浅色下限 50%、材质自动 15% 透图。',
              trailing: OutlinedButton(
                onPressed: _resetTuning,
                child: const Text('恢复默认'),
              ),
            ),
            _PrefRow(
              icon: Icons.code,
              title: '高级参数',
              subtitle: 'HCT、钳制、采样、缓存等公式常量；默认隐藏。',
              trailing: Switch.adaptive(
                value: _showAdvancedParams,
                onChanged: (value) =>
                    setState(() => _showAdvancedParams = value),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_showAdvancedParams) ...[
          _advancedThemeCard(context),
          const SizedBox(height: 14),
        ],
      ],
      _Card(
        children: [
          if (controller.imageTheme == null) ...[
            _PrefRow(
              icon: Icons.brightness_6_outlined,
              title: '主题',
              subtitle: '跟随系统或固定使用浅色/深色。',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: SegmentedButton<AppThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: AppThemeMode.system,
                    label: Text('跟随系统'),
                    icon: Icon(Icons.brightness_auto_outlined, size: 16),
                  ),
                  ButtonSegment(
                    value: AppThemeMode.light,
                    label: Text('浅色'),
                    icon: Icon(Icons.light_mode_outlined, size: 16),
                  ),
                  ButtonSegment(
                    value: AppThemeMode.dark,
                    label: Text('深色'),
                    icon: Icon(Icons.dark_mode_outlined, size: 16),
                  ),
                ],
                selected: {controller.themeMode},
                onSelectionChanged: (value) =>
                    controller.setThemeMode(value.first),
              ),
            ),
          ],
          _PrefRow(
            icon: Icons.color_lens_outlined,
            title: '强调色',
            subtitle: '预览用，尚未同步到全局主题。',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < colors.length; index++)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: GestureDetector(
                      onTap: () => setState(() => _accent = index),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: colors[index],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _accent == index
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _PrefRow(
            icon: Icons.format_size,
            title: '字号',
            trailing: _dropdown(
              value: _fontSize,
              values: const ['小', '标准', '大'],
              onChanged: (value) => setState(() => _fontSize = value),
            ),
          ),
          _PrefRow(
            icon: Icons.space_bar,
            title: '界面密度',
            trailing: _dropdown(
              value: _density,
              values: const ['舒适', '紧凑'],
              onChanged: (value) => setState(() => _density = value),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      _Card(
        children: [
          _switchRow(context, 'show_thinking', '显示思考过程', '在回复上方展开模型的推理摘要。'),
          _switchRow(context, 'show_tools', '显示工具调用', '展示命令、文件读写与搜索结果。'),
          _switchRow(context, 'rounded_avatars', '圆角头像', '侧栏和聊天使用圆形头像。'),
        ],
      ),
    ];
  }

  List<Widget> _models(BuildContext context) {
    final controller = widget.controller;
    final models = <({String backend, String model})>[];
    final seen = <String>{};
    for (final item in controller.backends) {
      for (final model in item.models) {
        if (seen.add(model)) models.add((backend: item.id, model: model));
      }
    }
    final current = controller.activeModelLabel?.trim() ?? '';
    return [
      _Card(
        children: [
          _PrefRow(
            icon: Icons.auto_awesome_outlined,
            title: '当前模型',
            subtitle: controller.activeBackend == null
                ? '尚未连接后端。'
                : '底座 ${controller.activeBackend}',
            trailing: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: models.isEmpty
                  ? Text(
                      current.isEmpty ? '默认' : current,
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  : DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: models.any((item) => item.model == current)
                            ? current
                            : null,
                        hint: const Text('选择模型'),
                        isExpanded: true,
                        items: [
                          for (final item in models)
                            DropdownMenuItem(
                              value: item.model,
                              child: Row(
                                children: [
                                  ModelBrandIcon(model: item.model, size: 16),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      item.model,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          for (final item in models) {
                            if (item.model == value) {
                              controller.selectBackend(
                                item.backend,
                                model: value,
                              );
                              break;
                            }
                          }
                        },
                      ),
                    ),
            ),
          ),
          _PrefRow(
            icon: Icons.device_thermostat,
            title: '温度',
            subtitle: '越高越发散，越低越稳定。',
            trailing: SizedBox(
              width: 200,
              child: Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: _temperature,
                      max: 2,
                      divisions: 20,
                      label: _temperature.toStringAsFixed(2),
                      onChanged: (value) =>
                          setState(() => _temperature = value),
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      _temperature.toStringAsFixed(1),
                      textAlign: TextAlign.right,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _PrefRow(
            icon: Icons.tune,
            title: 'Top P',
            trailing: SizedBox(
              width: 200,
              child: Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: _topP,
                      divisions: 20,
                      label: _topP.toStringAsFixed(2),
                      onChanged: (value) => setState(() => _topP = value),
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      _topP.toStringAsFixed(1),
                      textAlign: TextAlign.right,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _PrefRow(
            icon: Icons.data_object,
            title: '最大输出 Token',
            trailing: SizedBox(
              width: 120,
              child: TextField(
                controller: _maxTokens,
                textAlign: TextAlign.right,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ),
          _PrefRow(
            icon: Icons.psychology_alt_outlined,
            title: '思考强度',
            trailing: _dropdown(
              value: _reasoning,
              values: const ['低', '中', '高'],
              onChanged: (value) => setState(() => _reasoning = value),
            ),
          ),
          _switchRow(context, 'stream', '流式输出', '边生成边显示，长回答更快看到内容。'),
        ],
      ),
    ];
  }

  List<Widget> _shortcuts(BuildContext context) {
    final theme = Theme.of(context);
    final query = _shortcutSearch.text.trim().toLowerCase();
    final items = <({String action, List<String> keys})>[
      (action: '新对话', keys: const ['Ctrl', 'N']),
      (action: '刷新数据', keys: const ['Ctrl', 'R']),
      (action: '切换到对话', keys: const ['Ctrl', '1']),
      (action: '切换到聊天', keys: const ['Ctrl', '2']),
      (action: '切换到日程', keys: const ['Ctrl', '3']),
      (action: '切换到办事', keys: const ['Ctrl', '4']),
      (action: '切换到知识库', keys: const ['Ctrl', '5']),
      (action: '发送消息', keys: const ['Enter']),
      (action: '换行', keys: const ['Shift', 'Enter']),
      (action: '清空 / 停止', keys: const ['Esc']),
      (action: '上一条输入', keys: const ['↑']),
      (action: '下一条输入', keys: const ['↓']),
    ].where((item) => query.isEmpty || item.action.contains(query)).toList();
    return [
      _Card(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              controller: _shortcutSearch,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                isDense: true,
                hintText: '搜索快捷键…',
                prefixIcon: Icon(Icons.search, size: 18),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          for (final item in items)
            _PrefRow(
              title: item.action,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final key in item.keys) ...[
                    _Keycap(key),
                    if (key != item.keys.last) const SizedBox(width: 4),
                  ],
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Text(
              '快捷键编辑为前端预览，暂未绑定到实际配置。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _connection(BuildContext context) {
    final controller = widget.controller;
    return [
      _Card(
        children: [
          _PrefRow(
            icon: Icons.link,
            title: '当前连接',
            subtitle: controller.connected ? '已连接' : '未连接',
            trailing: Text(
              controller.endpoint.isEmpty ? '未配置' : controller.endpoint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _base,
                  decoration: const InputDecoration(
                    labelText: 'Ru41 地址',
                    hintText: 'http://192.168.1.223:4141',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _token,
                  obscureText: _obscureToken,
                  decoration: InputDecoration(
                    labelText: 'API Token',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _obscureToken ? '显示' : '隐藏',
                      onPressed: () =>
                          setState(() => _obscureToken = !_obscureToken),
                      icon: Icon(
                        _obscureToken ? Icons.visibility_off : Icons.visibility,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                if (_connectionError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _connectionError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    TextButton(
                      onPressed: _savingConnection
                          ? null
                          : () async {
                              await controller.clearSavedConnection();
                              if (!context.mounted) return;
                              _toast('已清除保存的地址与 token');
                            },
                      child: const Text('清除'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: _savingConnection
                          ? null
                          : () => _saveConnection(context),
                      child: Text(_savingConnection ? '连接中…' : '保存并重连'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      _Card(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: ZhihuishuLoginTile(controller: controller),
          ),
        ],
      ),
    ];
  }

  Future<void> _saveConnection(BuildContext context) async {
    final url = _base.text.trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      setState(() => _connectionError = '地址要形如 http://host:port');
      return;
    }
    setState(() {
      _savingConnection = true;
      _connectionError = null;
    });
    final result = await widget.controller.reconnect(
      baseUrl: url,
      token: _token.text,
    );
    if (!mounted) return;
    setState(() => _savingConnection = false);
    _toast(result.stored ? '已保存，正在重新连接' : '已应用地址，但未写入钥匙串');
  }

  // ---------------------------------------------------------------------------
  // Agent 能力
  // ---------------------------------------------------------------------------

  List<Widget> _personalization(BuildContext context) {
    return [
      _Card(
        children: [
          _PrefRow(
            icon: Icons.badge_outlined,
            title: '称呼',
            subtitle: 'Agent 在回复里如何称呼你。',
            trailing: SizedBox(
              width: 200,
              child: TextField(
                controller: _nickname,
                textAlign: TextAlign.right,
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ),
          _PrefRow(
            icon: Icons.record_voice_over_outlined,
            title: '回复风格',
            trailing: _dropdown(
              value: _replyStyle,
              values: const ['简洁', '平衡', '详细'],
              onChanged: (value) => setState(() => _replyStyle = value),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '自定义指令',
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _instructions,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    hintText: '例如：回答先给结论；代码必须能直接运行；不确定时先问。',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _behavior(BuildContext context) {
    return [
      _Card(
        children: [
          _switchRow(context, 'read_files', '读取文件', '允许 Agent 读取当前项目里的文件。'),
          _switchRow(context, 'write_files', '写入文件', '允许修改和创建项目文件。'),
          _switchRow(context, 'run_shell', '执行命令', '允许运行 shell 命令与测试。'),
          _switchRow(context, 'web_search', '联网搜索', '允许查网页和最新资料。'),
          _switchRow(context, 'auto_low_risk', '自动执行低风险工具', '读取、搜索等操作不再逐次确认。'),
          _switchRow(context, 'notify_done', '任务结束通知', '后台任务完成时发系统通知。'),
          _PrefRow(
            icon: Icons.repeat,
            title: '最大工具步数',
            subtitle: '一次任务里最多连续调用多少次工具。',
            trailing: SizedBox(
              width: 220,
              child: Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: _maxToolSteps,
                      min: 1,
                      max: 32,
                      divisions: 31,
                      label: _maxToolSteps.round().toString(),
                      onChanged: (value) =>
                          setState(() => _maxToolSteps = value),
                    ),
                  ),
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${_maxToolSteps.round()}',
                      textAlign: TextAlign.right,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _memory(BuildContext context) {
    final theme = Theme.of(context);
    return [
      _Card(
        children: [
          _switchRow(
            context,
            'memory_enabled',
            '启用记忆',
            '允许 Agent 在对话之间保留长期信息。',
          ),
          _switchRow(context, 'memory_auto', '自动保存', '从对话中自动提取值得记住的事实。'),
        ],
      ),
      const SizedBox(height: 14),
      _Card(
        children: [
          for (final memory in _memories)
            _PrefRow(
              icon: Icons.lightbulb_outline,
              title: memory,
              trailing: IconButton(
                tooltip: '删除',
                onPressed: () => setState(() => _memories.remove(memory)),
                icon: const Icon(Icons.close, size: 16),
              ),
            ),
          if (_memories.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '还没有记忆。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _memoryInput,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: '添加一条记忆…',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _addMemory(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: _addMemory,
                  child: const Text('添加'),
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  void _addMemory() {
    final value = _memoryInput.text.trim();
    if (value.isEmpty) return;
    setState(() {
      _memories.add(value);
      _memoryInput.clear();
    });
  }

  List<Widget> _subagents(BuildContext context) {
    final theme = Theme.of(context);
    return [
      _Card(
        children: [
          for (final entry in _agents.entries)
            _PrefRow(
              icon: Icons.smart_toy_outlined,
              title: entry.key,
              subtitle: switch (entry.key) {
                '研究助手' => 'polymas/netsec · 搜索与资料整理',
                '代码审查' => 'polymas/cs · 审查改动并给出修复',
                '文档整理' => 'polymas/qwen · 把笔记整理成文档',
                _ => 'polymas/math · 分步骤解题',
              },
              trailing: Switch.adaptive(
                value: entry.value,
                onChanged: (value) =>
                    setState(() => _agents[entry.key] = value),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => _toast('新建子智能体（前端预览）'),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('新建子智能体'),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        '子智能体可以拥有独立模型、工具权限和上下文。',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.outline,
        ),
      ),
    ];
  }

  List<Widget> _pluginsSection(BuildContext context) {
    final theme = Theme.of(context);
    return [
      _Card(
        children: [
          for (final entry in _plugins.entries)
            _PrefRow(
              icon: Icons.extension_outlined,
              title: entry.key,
              subtitle: switch (entry.key) {
                '学习通助手' => '课程、作业与通知',
                '智慧树助手' => '课程群与消息同步',
                '日程同步' => '把截止事项写进日程',
                '网页摘要' => '把网页正文整理成笔记',
                _ => 'GitHub 仓库与 Issue',
              },
              trailing: Switch.adaptive(
                value: entry.value,
                onChanged: (value) =>
                    setState(() => _plugins[entry.key] = value),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => _toast('插件市场（前端预览）'),
                icon: const Icon(Icons.storefront_outlined, size: 18),
                label: const Text('打开插件市场'),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        '插件市场入口已在侧栏预留，等后端确定安装协议后接上。',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.outline,
        ),
      ),
    ];
  }

  List<Widget> _mcpSection(BuildContext context) {
    return [
      _Card(
        children: [
          for (final entry in _mcp.entries)
            _PrefRow(
              icon: Icons.dns_outlined,
              title: entry.key,
              subtitle: entry.value ? '已连接 · stdio' : '未连接',
              trailing: Switch.adaptive(
                value: entry.value,
                onChanged: (value) {
                  setState(() => _mcp[entry.key] = value);
                  _toast('${entry.key} ${value ? '已连接' : '已断开'}（预览）');
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => _toast('添加 MCP 服务器（前端预览）'),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('添加服务器'),
              ),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _commandsSection(BuildContext context) {
    final theme = Theme.of(context);
    return [
      _Card(
        children: [
          for (final item in _commands)
            _PrefRow(
              icon: Icons.terminal,
              title: item.name,
              subtitle: item.description,
              trailing: const Icon(Icons.chevron_right, size: 18),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => _toast('新建命令（前端预览）'),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('新建命令'),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        '命令会出现在输入框的斜杠菜单里。',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.outline,
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // 数据与统计
  // ---------------------------------------------------------------------------

  List<Widget> _usage(BuildContext context) {
    final theme = Theme.of(context);
    final days = <({String label, double value})>[
      (label: '周一', value: 0.45),
      (label: '周二', value: 0.7),
      (label: '周三', value: 0.35),
      (label: '周四', value: 0.9),
      (label: '周五', value: 0.6),
      (label: '周六', value: 0.25),
      (label: '周日', value: 0.5),
    ];
    final models = <({String name, double percent})>[
      (name: 'intern/Sage-S2.1-Flash', percent: 0.46),
      (name: 'polymas/deepseek-v4.1-flash', percent: 0.27),
      (name: 'polymas/qwen3.8-max', percent: 0.18),
      (name: '其它', percent: 0.09),
    ];
    return [
      LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth < 620 ? 2 : 4;
          final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final stat in [
                (label: '本周对话', value: '42', delta: '+12%'),
                (label: '完成任务', value: '128', delta: '+8%'),
                (label: 'Token', value: '1.24M', delta: '+21%'),
                (label: '平均响应', value: '8.4s', delta: '-1.2s'),
              ])
                SizedBox(
                  width: width,
                  child: _StatCard(
                    label: stat.label,
                    value: stat.value,
                    delta: stat.delta,
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 14),
      _Card(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                Text(
                  '最近 7 天',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  '示例数据',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            child: SizedBox(
              height: 150,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final day in days)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              height: 110 * day.value,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.75,
                                ),
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              day.label,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.outline,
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
        ],
      ),
      const SizedBox(height: 14),
      _Card(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              '模型使用',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final item in models)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: Row(
                children: [
                  ModelBrandIcon(model: item.name, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: item.percent,
                            minHeight: 5,
                            backgroundColor:
                                theme.colorScheme.surfaceContainerHigh,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${(item.percent * 100).round()}%',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ];
  }

  List<Widget> _projects(BuildContext context) {
    final controller = widget.controller;
    final theme = Theme.of(context);
    return [
      _Card(
        children: [
          for (final workspace in controller.workspaces)
            _PrefRow(
              icon: Icons.folder_outlined,
              title: workspace.name,
              subtitle:
                  '${controller.conversationsIn(workspace.id).length} 个对话',
              trailing: workspace.id == 'default'
                  ? Text(
                      '默认',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    )
                  : const Icon(Icons.chevron_right, size: 18),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () {
                  final id = controller.addWorkspace('');
                  _toast('已创建 ${controller.workspaces.last.name}（$id）');
                },
                icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                label: const Text('新建项目'),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        '项目与工作区共用同一份数据。',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.outline,
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // 小部件
  // ---------------------------------------------------------------------------

  Widget _dropdown({
    required String value,
    required List<String> values,
    required ValueChanged<String> onChanged,
  }) {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: value,
        isDense: true,
        items: [
          for (final item in values)
            DropdownMenuItem(value: item, child: Text(item)),
        ],
        onChanged: (next) {
          if (next != null) onChanged(next);
        },
      ),
    );
  }

  Widget _switchRow(
    BuildContext context,
    String key,
    String title,
    String subtitle,
  ) {
    return _PrefRow(
      title: title,
      subtitle: subtitle,
      trailing: Switch.adaptive(
        value: _toggles[key] ?? false,
        onChanged: (value) => setState(() => _toggles[key] = value),
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final PreferenceSection section;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
              Icon(
                widget.section.icon,
                size: 17,
                color: widget.selected
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.section.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          for (var index = 0; index < children.length; index++) ...[
            children[index],
            if (index != children.length - 1)
              Divider(
                height: 1,
                thickness: 0.6,
                indent: 16,
                endIndent: 16,
                color: theme.colorScheme.outlineVariant,
              ),
          ],
        ],
      ),
    );
  }
}

class _PrefRow extends StatelessWidget {
  const _PrefRow({
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.bodyMedium),
                if ((subtitle ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}

class _Keycap extends StatelessWidget {
  const _Keycap(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.delta,
  });

  final String label;
  final String value;
  final String delta;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final positive = !delta.startsWith('-');
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            delta,
            style: theme.textTheme.labelSmall?.copyWith(
              color: positive
                  ? const Color(0xFF16A34A)
                  : theme.colorScheme.error,
            ),
          ),
        ],
      ),
    );
  }
}
