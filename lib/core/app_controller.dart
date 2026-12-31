/// 应用状态：任务、审批、待办与实时事件。
///
/// 数据只从 [Ru41Transport] 来 —— HTTP 和 C ABI 是同一个接口的两种实现，
/// 界面不关心底层是 socket 还是 FFI。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import 'chat.dart';
import 'image_theme.dart';
import 'config.dart';
import 'local_transport.dart';
import 'http_transport.dart';
import '../platform/background.dart';
import '../platform/notifications.dart';
import '../platform/wake_plan.dart';
import 'secure_config.dart';
import 'local_store.dart';
import 'models.dart';
import 'models_local.dart';
import 'transport.dart';
import 'zhihuishu_identity.dart';

enum AppThemeMode { system, light, dark }

/// 权限/执行模式（Codex 的 approval mode）。
enum AccessMode {
  plan,
  confirm,
  auto,
  full;

  String get label => switch (this) {
    AccessMode.plan => '计划模式',
    AccessMode.confirm => '变更前确认',
    AccessMode.auto => '自主模式',
    AccessMode.full => '完全访问',
  };

  String get hint => switch (this) {
    AccessMode.plan => '只读调研，先给出计划，不改任何东西',
    AccessMode.confirm => '每一步改动前都询问你',
    AccessMode.auto => '小改动自动执行，风险操作前询问',
    AccessMode.full => '不做任何确认，直接执行',
  };
}

class AppController extends ChangeNotifier with WidgetsBindingObserver {
  AppController([this._transport, LocalStore? store])
    : _store = store ?? LocalStore();

  final LocalStore _store;

  /// 运行期连接配置（钥匙串优先，缺省用编译期注入）。
  String _baseUrl = AppConfig.baseUrl;
  String _token = AppConfig.token;

  String get baseUrl => _baseUrl;
  String get token => _token;

  Ru41Transport? _transport;
  Ru41Transport? get transport => _transport;

  StreamSubscription<TransportEvent>? _eventSub;

  /// 最近一次算出的后台计划（暂停时直接交给系统，不用现算）。
  WakePlan _lastPlan = WakePlan.empty;
  bool _observerAdded = false;

  bool booting = true;
  bool busy = false;
  String? lastError;

  List<TaskItem> tasks = const [];
  List<Interaction> interactions = const [];
  List<DomainEvent> events = const [];
  TodoOverview? todos;
  MetaStatus? meta;

  /// 已注册的 Agent 底座（`backends.list`）。
  List<BackendInfo> backends = const [];

  /// 用户选定的底座；空表示用后端默认。
  String? selectedBackend;

  /// 用户选定的模型 id（来自 `/backends[].models`）；空表示该底座默认模型。
  String? selectedModel;

  String? get activeBackend {
    if (selectedBackend != null && selectedBackend!.isNotEmpty) {
      return selectedBackend;
    }
    final fromMeta = meta?.defaultBackend;
    if (fromMeta != null && fromMeta.isNotEmpty) return fromMeta;
    // /status 还没给 default_backend 时，优先选「能报出具体模型」的底座
    // （当前是 pi），避免显示「默认模型」这种空话。
    for (final item in backends) {
      if (item.model != null && item.model!.trim().isNotEmpty) return item.id;
    }
    return backends.isEmpty ? null : backends.first.id;
  }

  /// 界面上展示的模型名：优先用户选的模型，其次底座默认 model，最后 id。
  String? get activeModelLabel {
    final selected = selectedModel?.trim();
    if (selected != null && selected.isNotEmpty) return selected;
    final id = activeBackend;
    if (id == null) return null;
    for (final item in backends) {
      if (item.id == id) return item.label;
    }
    return id;
  }

  /// 全部会话，按更新时间倒序。首项为当前会话。
  final List<Conversation> conversations = [];

  String? _activeId;

  Conversation? get activeConversation {
    for (final item in conversations) {
      if (item.id == _activeId) return item;
    }
    return conversations.isEmpty ? null : conversations.first;
  }

  /// 当前会话的消息（界面只渲染这一份）。
  List<ChatTurn> get chat => activeConversation?.turns ?? const [];

  /// 本机使用者身份（仅展示）。
  UserProfile? profile;

  /// 侧栏宽度（可拖拽）与收起状态。
  double sidebarWidth = 260;
  bool sidebarCollapsed = false;

  /// 主题：跟随系统 / 浅色 / 深色。
  AppThemeMode themeMode = AppThemeMode.system;

  /// 旧的四模式字段（后端不支持，保留迁移）。
  AccessMode accessMode = AccessMode.auto;

  /// 当前选中的原生权限项 id；空表示用后端默认。
  String? selectedAccessMode;

  /// 只在主题变化时通知，避免整棵 MaterialApp 跟着数据刷新重建。
  final themeModeNotifier = ValueNotifier<AppThemeMode>(AppThemeMode.system);

  /// 当前图片主题；null 表示纯色主题。
  ImageThemeSelection? imageTheme;
  final imageThemeNotifier = ValueNotifier<ImageThemeSelection?>(null);
  ImageThemeTuning imageTuning = const ImageThemeTuning();

  /// 工作区（Codex 的 Project）。默认工作区始终存在。
  List<Workspace> workspaces = [const Workspace(id: 'default', name: '默认')];
  String workspaceId = 'default';

  /// 某个工作区下的会话（默认工作区包含空串历史数据）。
  List<Conversation> conversationsIn(String id) {
    final items = conversations.where((item) {
      if (id == 'default') {
        return item.workspaceId.isEmpty || item.workspaceId == 'default';
      }
      return item.workspaceId == id;
    }).toList();
    items.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      if (a.order != b.order) return a.order.compareTo(b.order);
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return items;
  }

  /// 当前对话所属的工作区名（没有对话时回落到当前筛选）。
  String get activeWorkspaceName {
    final id = activeConversation?.workspaceId ?? '';
    if (id.isEmpty || id == 'default') return '默认';
    for (final item in workspaces) {
      if (item.id == id) return item.name;
    }
    return workspace?.name ?? '默认';
  }

  Workspace? get workspace {
    for (final item in workspaces) {
      if (item.id == workspaceId) return item;
    }
    return null;
  }

  /// 当前工作区下的会话（空工作区 = 全部，含默认工作区）；
  /// 置顶在前，其余按手动顺序/更新时间。
  List<Conversation> get visibleConversations {
    final items = workspaceId.isEmpty
        ? [...conversations]
        : conversations.where((item) {
            if (workspaceId == 'default') {
              // 空串是历史数据，同样归属「默认」。
              return item.workspaceId.isEmpty || item.workspaceId == 'default';
            }
            return item.workspaceId == workspaceId;
          }).toList();
    items.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      if (a.order != b.order) return a.order.compareTo(b.order);
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return items;
  }

  Timer? _chatPoll;
  Timer? _persist;

  /// 事件流是否在线。HTTP 的 SSE 会显示；FFI 恒为 true（进程内）。
  bool eventsOnline = false;

  bool get connected => _transport != null;

  String get endpoint => _transport?.label ?? _baseUrl;

  /// 本机模式（FFI 起回环 HTTP）：SSE 可用，所以 eventsOnline 也成立。
  bool get isFfi => _transport is LocalTransport;

  /// 执行器是否在线。未知（HTTP 没有这个信息）时为 null。
  bool? get engineActive => meta?.workerActive;

  bool get hasPendingInteraction =>
      interactions.any((item) => item.pending && !item.expired);

  /// 进入前台恢复时取消系统预排的提醒（交给进程内 `todo-remind`），
  /// 退到后台时按账本把下一次唤醒与提醒交给系统。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      BackgroundScheduler.cancelReminders();
      refreshAll();
    } else if (state == AppLifecycleState.paused) {
      unawaited(_scheduleBackground());
    }
  }

  Future<void> _scheduleBackground() async {
    await _syncBackgroundPlan();
    final transport = _transport;
    await BackgroundScheduler.apply(
      _lastPlan,
      dbPath: transport is LocalTransport ? transport.dbPath : null,
    );
  }

  /// 拉调度账本（`engine.status`，HTTP 与 FFI 同一口径）+ 待办，
  /// 算出「下次唤醒 / 预排提醒」。老后端没有这个接口时静默跳过。
  Future<void> _syncBackgroundPlan() async {
    if (!BackgroundScheduler.supported) return;
    final transport = _transport;
    if (transport == null) return;
    var rows = <Map<String, dynamic>>[];
    try {
      final raw = await transport.call('engine.status');
      if (raw is List) {
        rows = raw.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {
      // 接口不存在/网络失败：不排唤醒，其余照旧。
    }
    final overview = todos;
    final all = <TodoItem>[
      ...?overview?.today,
      ...?overview?.recent,
      ...?overview?.longTerm,
      ...?overview?.overdue,
      ...?overview?.inbox,
    ];
    _lastPlan = planWakeups(
      engineRows: rows,
      todos: all,
      now: DateTime.now(),
    );
  }

  Future<void> bootstrap() async {
    if (!_observerAdded) {
      WidgetsBinding.instance.addObserver(this);
      _observerAdded = true;
    }
    try {
      // 先读钥匙串里的连接配置；没有再用编译期注入的默认值。
      final saved = await SecureConfig.load();
      if (saved != null) {
        _baseUrl = saved.baseUrl;
        _token = saved.token;
      }
      // HTTP 模式：换网段后自动在已知地址里挑一个能连上的。
      if (!AppConfig.useFfi) {
        final reachable = await _probeBaseUrl(
          AppConfig.candidateBaseUrls(_baseUrl, AppConfig.baseUrl),
        );
        if (reachable != null) _baseUrl = reachable;
      }
      await _restoreLocal();
      // 自己的头像默认取智慧树（本机 cookie）；不阻塞连接。
      await refreshZhihuishuIdentity();
      _transport ??= await _createTransport();
    } catch (error) {
      lastError = _describe(error);
    } finally {
      // 先放行界面：数据慢/网络卡都不该让用户对着转圈。
      booting = false;
      notifyListeners();
    }
    if (_transport == null) return;
    // 先拿状态（含事件游标），再订阅 SSE，避免从头重放历史事件。
    await Future.wait([refreshAll(), loadBackends()]);
    _listenEvents();
    eventsOnline = isFfi;
    notifyListeners();
    _backfillRecent();
    // 连上后再用后端智慧树成员表校正一次自己的头像。
    unawaited(_refreshAvatarFromZhihuishuMembers());
  }

  /// 用智慧树会话成员里与本机姓名匹配的条目更新头像（后端 avatar）。
  Future<void> _refreshAvatarFromZhihuishuMembers() async {
    final transport = _transport;
    if (transport == null) return;
    try {
      final platforms = await transport.call('messages.platforms');
      final hasZhihuishu =
          platforms is List &&
          platforms.any(
            (item) => item is Map && '${item['id']}' == 'zhihuishu',
          );
      if (!hasZhihuishu) return;
      final convs = await transport.call('messages.conversations', {
        'platform': 'zhihuishu',
      });
      if (convs is! List || convs.isEmpty) return;
      final name = profile?.name.trim() ?? '';
      for (final item in convs.take(5)) {
        if (item is! Map) continue;
        final id = '${item['id'] ?? ''}';
        if (id.isEmpty) continue;
        final raw = await transport.call('messages.members', {
          'platform': 'zhihuishu',
          'conversation_id': id,
        });
        if (raw is! List) continue;
        if (name.isEmpty) return;
        for (final member in raw) {
          if (member is! Map) continue;
          final memberName = '${member['name'] ?? ''}'.trim();
          final avatar = '${member['avatar'] ?? ''}'.trim();
          if (avatar.isEmpty || memberName != name) continue;
          if (profile?.avatarUrl == avatar) return;
          final next = UserProfile(
            name: name,
            studentId: profile?.studentId ?? '',
            avatarUrl: avatar,
          );
          profile = next;
          await _store.saveProfile(next);
          notifyListeners();
          return;
        }
      }
    } catch (_) {
      // 头像是增强项，失败不影响主流程。
    }
  }

  /// 读本地存档：会话与身份。失败不影响连接。
  Future<void> _restoreLocal() async {
    final saved = await _store.loadConversations();
    if (saved.isNotEmpty) {
      conversations.addAll(saved);
      _activeId = saved.first.id;
    } else {
      // 迁移旧的单会话存档。
      final turns = await _store.loadChat();
      if (turns.isNotEmpty) {
        final legacy = Conversation(
          id: _newId(),
          turns: turns,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );
        conversations.add(legacy);
        _activeId = legacy.id;
        await _store.saveConversations(conversations);
      }
    }
    profile = await _store.loadProfile();
    await _restoreUi();
    if (conversations.isEmpty) {
      final first = Conversation(
        id: _newId(),
        turns: [],
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      conversations.add(first);
      _activeId = first.id;
    }
  }

  /// 取当前会话；没有就建一个。
  Conversation _ensureConversation() {
    final active = activeConversation;
    if (active != null) return active;
    final conversation = Conversation(
      id: _newId(),
      turns: [],
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    conversations.insert(0, conversation);
    _activeId = conversation.id;
    return conversation;
  }

  Future<void> _restoreUi() async {
    final ui = await _store.loadUi();
    if (ui != null) {
      sidebarWidth = ui.sidebarWidth.clamp(220, 400);
      sidebarCollapsed = ui.sidebarCollapsed;
      themeMode = switch (ui.themeMode) {
        'light' => AppThemeMode.light,
        'dark' => AppThemeMode.dark,
        _ => AppThemeMode.system,
      };
      themeModeNotifier.value = themeMode;
      imageTheme = ui.imageTheme;
      imageThemeNotifier.value = imageTheme;
      imageTuning = ui.imageTuning;
      selectedAccessMode = ui.accessModeId.isEmpty ? null : ui.accessModeId;
      selectedBackend = ui.backendId.isEmpty ? null : ui.backendId;
      selectedModel = ui.modelId.isEmpty ? null : ui.modelId;
      accessMode = switch (ui.accessMode) {
        'plan' => AccessMode.plan,
        'confirm' => AccessMode.confirm,
        'full' => AccessMode.full,
        _ => AccessMode.auto,
      };
      workspaceId = ui.workspaceId;
      workspaces = [...ui.workspaces];
    }
    if (workspaces.isEmpty) {
      workspaces = [const Workspace(id: 'default', name: '默认')];
    }
    if (workspaceId.isEmpty ||
        !workspaces.any((item) => item.id == workspaceId)) {
      workspaceId = 'default';
    }
  }

  void _persistUi() {
    _store.saveUi(
      UiState(
        sidebarWidth: sidebarWidth,
        sidebarCollapsed: sidebarCollapsed,
        workspaceId: workspaceId,
        workspaces: workspaces,
        accessModeId: selectedAccessMode ?? '',
        backendId: selectedBackend ?? '',
        modelId: selectedModel ?? '',
        imageTheme: imageTheme,
        imageTuning: imageTuning,
        accessMode: switch (accessMode) {
          AccessMode.plan => 'plan',
          AccessMode.confirm => 'confirm',
          AccessMode.auto => 'auto',
          AccessMode.full => 'full',
        },
        themeMode: switch (themeMode) {
          AppThemeMode.light => 'light',
          AppThemeMode.dark => 'dark',
          AppThemeMode.system => 'system',
        },
      ),
    );
  }

  void setSidebarWidth(double width) {
    sidebarWidth = width.clamp(220, 400);
    _persistUi();
    notifyListeners();
  }

  /// 三态循环：跟随系统 → 浅色 → 深色 → 跟随系统。
  void setImageTuning(ImageThemeTuning value) {
    imageTuning = value;
    _persistUi();
    notifyListeners();
  }

  void applyImageTheme(ImageThemeSelection? value) {
    imageTheme = value;
    imageThemeNotifier.value = value;
    _persistUi();
    notifyListeners();
  }

  void setThemeMode(AppThemeMode mode) {
    themeMode = mode;
    themeModeNotifier.value = mode;
    _persistUi();
    notifyListeners();
  }

  void cycleTheme() {
    themeMode = switch (themeMode) {
      AppThemeMode.system => AppThemeMode.light,
      AppThemeMode.light => AppThemeMode.dark,
      AppThemeMode.dark => AppThemeMode.system,
    };
    themeModeNotifier.value = themeMode;
    _persistUi();
    notifyListeners();
  }

  /// 当前底座可用的原生权限选项（pi 为空 → 不显示菜单）。
  List<AccessModeOption> get accessModeOptions {
    final id = activeBackend;
    if (id == null) return const [];
    for (final item in backends) {
      if (item.id == id) return item.accessModes;
    }
    return const [];
  }

  /// 当前底座的「只读」是否是真正的 OS 沙箱。
  bool get accessModeIsSandboxed {
    final id = activeBackend;
    for (final item in backends) {
      if (item.id == id) return item.planIsSandboxed;
    }
    return true;
  }

  void setAccessMode(String? id) {
    selectedAccessMode = (id == null || id.isEmpty) ? null : id;
    _persistUi();
    notifyListeners();
  }

  /// 拖动排序：把 [oldIndex] 的会话移动到 [newIndex]（列表为当前可见列表）。
  void reorderConversations(
    List<String> visibleIds,
    int oldIndex,
    int newIndex, {
    bool adjusted = false,
  }) {
    if (!adjusted && newIndex > oldIndex) newIndex -= 1;
    if (oldIndex == newIndex) return;
    final ids = [...visibleIds];
    final moved = ids.removeAt(oldIndex);
    ids.insert(newIndex, moved);
    for (var index = 0; index < ids.length; index++) {
      for (final item in conversations) {
        if (item.id == ids[index]) item.order = index;
      }
    }
    _store.saveConversations(conversations);
    notifyListeners();
  }

  /// 右键菜单的「上移/下移」：在当前可见列表里交换位置。
  void moveConversation(String id, int delta) {
    final ids = visibleConversations.map((item) => item.id).toList();
    final from = ids.indexOf(id);
    if (from < 0) return;
    final to = from + delta;
    if (to < 0 || to >= ids.length) return;
    final moved = ids.removeAt(from);
    ids.insert(to, moved);
    for (var index = 0; index < ids.length; index++) {
      for (final item in conversations) {
        if (item.id == ids[index]) item.order = index;
      }
    }
    _store.saveConversations(conversations);
    notifyListeners();
  }

  void toggleSidebar() {
    sidebarCollapsed = !sidebarCollapsed;
    _persistUi();
    notifyListeners();
  }

  void selectWorkspace(String id) {
    workspaceId = id;
    _persistUi();
    notifyListeners();
  }

  /// 新建工作区并切过去；名称为空时自动编号，返回新 id。
  String addWorkspace(String name) {
    final trimmed = name.trim();
    final id = _newId();
    workspaces = [
      ...workspaces,
      Workspace(id: id, name: trimmed.isEmpty ? _nextWorkspaceName() : trimmed),
    ];
    workspaceId = id;
    _persistUi();
    notifyListeners();
    return id;
  }

  String _nextWorkspaceName() {
    const base = '新工作区';
    if (!workspaces.any((item) => item.name == base)) return base;
    var index = 2;
    while (workspaces.any((item) => item.name == '$base $index')) {
      index++;
    }
    return '$base $index';
  }

  String _newId() =>
      'c${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  /// 新建会话并切换过去。
  void newConversation() {
    final conversation = Conversation(
      id: _newId(),
      turns: [],
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      workspaceId: workspaceId.isEmpty ? 'default' : workspaceId,
      backendId: selectedBackend ?? '',
      modelId: selectedModel ?? '',
    );
    conversations.insert(0, conversation);
    _activeId = conversation.id;
    _store.saveConversations(conversations);
    notifyListeners();
  }

  void selectConversation(String id) {
    _activeId = id;
    _backfillRecent();
    for (final item in conversations) {
      if (item.id == id) {
        item.lastReadAt = DateTime.now().millisecondsSinceEpoch;
        selectedBackend = item.backendId.isEmpty ? null : item.backendId;
        selectedModel = item.modelId.isEmpty ? null : item.modelId;
      }
    }
    _store.saveConversations(conversations);
    notifyListeners();
  }

  void togglePin(String id) {
    for (final item in conversations) {
      if (item.id == id) item.pinned = !item.pinned;
    }
    _store.saveConversations(conversations);
    notifyListeners();
  }

  void renameConversation(String id, String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    for (final item in conversations) {
      if (item.id == id) {
        item.title = trimmed;
        item.updatedAt = DateTime.now().millisecondsSinceEpoch;
      }
    }
    _store.saveConversations(conversations);
    notifyListeners();
  }

  void renameWorkspace(String id, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    workspaces = [
      for (final item in workspaces)
        item.id == id ? Workspace(id: item.id, name: trimmed) : item,
    ];
    _persistUi();
    notifyListeners();
  }

  /// 删除工作区：其中的会话回到「未归类」，不删除会话本身。
  void deleteWorkspace(String id) {
    if (id == 'default') return;
    workspaces = workspaces.where((item) => item.id != id).toList();
    for (final item in conversations) {
      if (item.workspaceId == id) item.workspaceId = 'default';
    }
    if (workspaceId == id) workspaceId = 'default';
    _store.saveConversations(conversations);
    _persistUi();
    notifyListeners();
  }

  void deleteConversation(String id) {
    conversations.removeWhere((item) => item.id == id);
    if (_activeId == id) {
      _activeId = conversations.isEmpty ? null : conversations.first.id;
    }
    _store.saveConversations(conversations);
    notifyListeners();
  }

  /// 对话变化后延迟落盘，避免每条流式更新都写文件。
  void _schedulePersist() {
    _persist?.cancel();
    _persist = Timer(const Duration(milliseconds: 400), () {
      _store.saveConversations(conversations);
    });
  }

  Future<void> saveProfile({
    required String name,
    String studentId = '',
    String? avatarUrl,
  }) async {
    final avatar = (avatarUrl ?? profile?.avatarUrl)?.trim();
    profile = UserProfile(
      name: name,
      studentId: studentId,
      avatarUrl: (avatar == null || avatar.isEmpty) ? null : avatar,
    );
    await _store.saveProfile(profile!);
    notifyListeners();
  }

  /// 自己的头像默认取智慧树；姓名为空时也顺带补上。
  Future<void> refreshZhihuishuIdentity() async {
    final identity = await loadZhihuishuIdentity();
    if (identity == null) return;
    final current = profile;
    final name = (current?.name.trim().isNotEmpty ?? false)
        ? current!.name.trim()
        : identity.name;
    final studentId = current?.studentId ?? '';
    final avatar = identity.avatarUrl.trim().isEmpty
        ? current?.avatarUrl
        : identity.avatarUrl.trim();
    if (name.isEmpty && (avatar == null || avatar.isEmpty)) return;
    final next = UserProfile(
      name: name.isEmpty ? (current?.name ?? '') : name,
      studentId: studentId,
      avatarUrl: avatar,
    );
    if (current?.name == next.name &&
        current?.studentId == next.studentId &&
        current?.avatarUrl == next.avatarUrl) {
      return;
    }
    profile = next;
    if (!next.isEmpty) await _store.saveProfile(next);
    notifyListeners();
  }

  /// 任务从「进行中」变成终态时弹一条系统通知。
  /// 首次加载（previous 为空）不播报，避免每次启动刷一屏。
  void _notifyTaskTransitions(
    Map<int, TaskStatus> previous,
    List<TaskItem> next,
  ) {
    if (previous.isEmpty) return;
    for (final task in next) {
      final old = previous[task.id];
      if (old == null || old == task.status || !task.status.isTerminal) {
        continue;
      }
      final title = switch (task.status) {
        TaskStatus.succeeded => '任务 #${task.id} 完成',
        TaskStatus.failed => '任务 #${task.id} 失败',
        TaskStatus.cancelled => '任务 #${task.id} 已取消',
        _ => '任务 #${task.id}',
      };
      final body = (task.summary ?? '').trim();
      Notifications.instance.show(
        title: title,
        body: body.isEmpty ? null : body,
      );
    }
  }

  /// 并发探测候选地址；任何一个 HTTP 响应（含 401）都算「地址可达」。
  Future<String?> _probeBaseUrl(List<String> candidates) async {
    if (candidates.isEmpty) return null;
    final results = await Future.wait([
      for (final url in candidates) _reachable(url),
    ]);
    for (var index = 0; index < candidates.length; index++) {
      if (results[index]) return candidates[index];
    }
    return null;
  }

  Future<bool> _reachable(String baseUrl) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final uri = Uri.parse('$baseUrl/api/v1/status');
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(milliseconds: 1500));
      if (_token.isNotEmpty) {
        request.headers.set('Authorization', 'Bearer $_token');
      }
      final response = await request.close().timeout(
        const Duration(milliseconds: 1500),
      );
      await response.drain<void>();
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<Ru41Transport> _createTransport() async {
    if (AppConfig.useFfi) {
      final lib = AppConfig.resolvedFfiLibrary;
      if (lib.isEmpty) {
        throw const TransportException(
          'unavailable',
          'RU41_TRANSPORT=ffi 但找不到 libru41_ffi：'
              '请设置 RU41_FFI_LIB，或放到可执行文件同目录',
        );
      }
      // C1：FFI 起进程内 ru41（回环 HTTP），数据面走完整 `/api/v1`
      // ——聊天/消息/办事/智慧树登录/SSE 都不用再在 FFI 里实现一遍。
      final local = await LocalTransport.open(
        libraryPath: lib,
        dbPath: AppConfig.ffiDbPath.isEmpty ? null : AppConfig.ffiDbPath,
        engine: AppConfig.localEngine,
      );
      return local;
    }
    return HttpTransport(baseUrl: _baseUrl, token: _token);
  }

  Future<void> refreshAll() async {
    final transport = _transport;
    if (transport == null) return;
    busy = true;
    lastError = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        transport.call('tasks.list', {'limit': 20}),
        transport.call('interactions.list'),
        transport.call('todos.overview', {'limit': 100}),
        transport.call('meta.status'),
      ]);
      final previous = {for (final item in tasks) item.id: item.status};
      final next = _decodeList(results[0], TaskItem.fromJson);
      _notifyTaskTransitions(previous, next);
      tasks = next;
      interactions = _decodeList(results[1], Interaction.fromDocument);
      final overview = results[2];
      todos = overview is Map<String, dynamic>
          ? TodoOverview.fromJson(overview)
          : null;
      final status = results[3];
      meta = status is Map<String, dynamic>
          ? MetaStatus.fromJson(status)
          : null;
      unawaited(_syncBackgroundPlan());
    } catch (error) {
      lastError = _describe(error);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> loadBackends() async {
    final transport = _transport;
    if (transport == null) return;
    try {
      final result = await transport.call('backends.list');
      // null 表示该传输没有底座列表（FFI 瘦核心），保留现有数据。
      if (result is! List) return;
      backends = _decodeList(result, BackendInfo.fromJson);
      notifyListeners();
    } catch (_) {
      // 拉取失败时保留上一次的列表，不清空。
    }
  }

  void selectBackend(String? id, {String? model}) {
    selectedBackend = id;
    selectedModel = model;
    final conversation = activeConversation;
    if (conversation != null) {
      conversation
        ..backendId = id ?? ''
        ..modelId = model ?? '';
      _store.saveConversations(conversations);
    }
    _persistUi();
    notifyListeners();
  }

  /// 只刷新一个任务（聊天轮询用）：避免每次拉整表。
  Future<void> refreshTask(int id) async {
    final transport = _transport;
    if (transport == null) return;
    var changed = false;
    try {
      final result = await transport.call('tasks.get', {'id': id});
      if (result is Map<String, dynamic>) {
        final next = TaskItem.fromJson(result);
        final old = tasks.where((item) => item.id == id).toList();
        if (old.isEmpty || old.first.signature != next.signature) {
          tasks = [next, ...tasks.where((item) => item.id != id)];
          changed = true;
        }
        _syncChatFromTasks();
      }
    } catch (error) {
      final message = _describe(error);
      changed = lastError != message;
      lastError = message;
    }
    if (changed) notifyListeners();
  }

  Future<void> refreshTasks() async {
    final transport = _transport;
    if (transport == null) return;
    var changed = false;
    try {
      final next = _decodeList(
        await transport.call('tasks.list', {'limit': 20}),
        TaskItem.fromJson,
      );
      changed =
          _signature(next.map((item) => item.signature)) !=
          _signature(tasks.map((item) => item.signature));
      if (changed) tasks = next;
      lastError = null;
      _syncChatFromTasks();
    } catch (error) {
      changed = lastError != _describe(error);
      lastError = _describe(error);
    }
    if (changed) notifyListeners();
  }

  String _signature(Iterable<String> parts) => parts.join('\u0001');

  Future<void> refreshInteractions() async {
    final transport = _transport;
    if (transport == null) return;
    var changed = false;
    try {
      final next = _decodeList(
        await transport.call('interactions.list'),
        Interaction.fromDocument,
      );
      changed =
          _signature(next.map((item) => item.signature)) !=
          _signature(interactions.map((item) => item.signature));
      if (changed) interactions = next;
      lastError = null;
    } catch (error) {
      changed = lastError != _describe(error);
      lastError = _describe(error);
    }
    if (changed) notifyListeners();
  }

  Future<void> refreshTodos() async {
    final transport = _transport;
    if (transport == null) return;
    try {
      final overview = await transport.call('todos.overview', {'limit': 100});
      todos = overview is Map<String, dynamic>
          ? TodoOverview.fromJson(overview)
          : null;
      lastError = null;
    } catch (error) {
      lastError = _describe(error);
    }
    notifyListeners();
  }

  Future<TaskItem?> submitTask({
    required String prompt,
    String? backend,
  }) async {
    final transport = _transport;
    if (transport == null) return null;
    busy = true;
    lastError = null;
    notifyListeners();
    try {
      // 幂等键：同一次提交重试不会产生重复任务。
      final key = 'ui:${DateTime.now().microsecondsSinceEpoch}';
      final result = await transport.call('tasks.enqueue', {
        'key': key,
        'prompt': prompt,
        'backend': backend ?? selectedBackend,
        if (selectedModel != null && selectedModel!.isNotEmpty)
          'model': selectedModel,
        if (selectedAccessMode != null) 'access_mode': selectedAccessMode,
      });
      final task = result is Map<String, dynamic>
          ? TaskItem.fromJson(result)
          : null;
      if (task != null) tasks = [task, ...tasks];
      return task;
    } catch (error) {
      lastError = _describe(error);
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> cancelTask(int id) => _mutateTask('tasks.cancel', id);

  Future<void> retryTask(int id) => _mutateTask('tasks.retry', id);

  Future<void> _mutateTask(String method, int id) async {
    final transport = _transport;
    if (transport == null) return;
    try {
      final result = await transport.call(method, {'id': id});
      final updated = result is Map<String, dynamic>
          ? TaskItem.fromJson(result)
          : null;
      if (updated != null) {
        tasks = [for (final task in tasks) task.id == id ? updated : task];
      }
      lastError = null;
    } catch (error) {
      lastError = _describe(error);
    }
    notifyListeners();
  }

  /// 发一条消息：入队一个任务，并挂一个助手回合等它的终态摘要。
  ///
  /// Ru41 的一次 agent 运行就是一个任务，所以「对话」在这里等价于
  /// 「连续的任务 + 它们的 summary」。
  Future<void> sendChat(String text) async {
    final prompt = text.trim();
    if (prompt.isEmpty) return;
    final transport = _transport;
    final now = DateTime.now().millisecondsSinceEpoch;

    final conversation = _ensureConversation();
    conversation.turns.add(
      ChatTurn(role: ChatRole.user, text: prompt, at: now),
    );
    final pending = ChatTurn(
      role: ChatRole.assistant,
      text: '',
      at: now,
      status: TaskStatus.queued,
    );
    conversation.turns.add(pending);
    conversation.updatedAt = now;
    lastError = null;
    notifyListeners();

    if (transport == null) {
      pending
        ..status = TaskStatus.failed
        ..text = '没有可用的传输';
      notifyListeners();
      return;
    }

    try {
      // 前端聊天的会话键：Ru41 用它把多轮消息映射到同一个底座原生会话
      // （pi-session，--fork 续接）。会话 id 由本地持久化，重启后仍是同一条。
      final key =
          'ui:conv:${conversation.id}:msg:${DateTime.now().microsecondsSinceEpoch}';
      final result = await transport.call('tasks.enqueue', {
        'key': key,
        'prompt': prompt,
        'backend': selectedBackend,
        if (selectedModel != null && selectedModel!.isNotEmpty)
          'model': selectedModel,
        if (selectedAccessMode != null) 'access_mode': selectedAccessMode,
      });
      if (result is Map<String, dynamic>) {
        final task = TaskItem.fromJson(result);
        tasks = [task, ...tasks.where((item) => item.id != task.id)];
        final index = conversation.turns.indexOf(pending);
        if (index >= 0) {
          chat[index] = ChatTurn(
            role: ChatRole.assistant,
            text: pending.text,
            at: pending.at,
            taskId: task.id,
            status: task.status,
          );
        }
        _ensureChatPolling();
        _schedulePersist();
        _attachRunStream(task.id);
      }
    } on TransportException catch (error) {
      pending
        ..status = TaskStatus.failed
        ..text = _describe(error);
      lastError = _describe(error);
    }
    _schedulePersist();
    notifyListeners();
  }

  /// 取消当前会话里正在跑的那一条（Esc 语义）。
  Future<bool> cancelRunning() async {
    final active = activeConversation;
    if (active == null) return false;
    for (final turn in active.turns.reversed) {
      if (turn.running && turn.taskId != null) {
        await cancelTask(turn.taskId!);
        return true;
      }
    }
    return false;
  }

  /// 输入历史（最近在前），供输入框上下键调用。
  List<String> get promptHistory {
    final texts = <String>[];
    for (final conversation in conversations) {
      for (final turn in conversation.turns) {
        if (turn.role == ChatRole.user && turn.text.trim().isNotEmpty) {
          texts.add(turn.text.trim());
        }
      }
    }
    return texts.reversed.toList();
  }

  /// 清空当前对话（仅内存）。
  /// 兼容旧调用：等价于新建一个空会话。
  void clearChat() => newConversation();

  /// 有任务在跑时轮询任务列表，终态后把 summary 填进对话。
  void _ensureChatPolling() {
    if (_chatPoll?.isActive ?? false) return;
    _chatPoll = Timer.periodic(const Duration(milliseconds: 1500), (timer) {
      // 只轮询「正在跑的那一个任务」，而不是整张任务表。
      int? runningTaskId;
      for (final conversation in conversations) {
        for (final turn in conversation.turns.reversed) {
          if (turn.running && turn.taskId != null) {
            runningTaskId = turn.taskId;
            break;
          }
        }
        if (runningTaskId != null) break;
      }
      if (runningTaskId == null) {
        timer.cancel();
        _chatPoll = null;
        return;
      }
      refreshTask(runningTaskId);
    });
  }

  void _syncChatFromTasks() {
    final byId = {for (final task in tasks) task.id: task};
    var changed = false;
    for (final conversation in conversations) {
      for (var index = 0; index < conversation.turns.length; index++) {
        final turn = conversation.turns[index];
        final taskId = turn.taskId;
        if (taskId == null) continue;
        final task = byId[taskId];
        if (task == null) continue;
        if (turn.status == task.status &&
            (turn.text.isNotEmpty || task.summary == null)) {
          continue;
        }
        // 保留流式交错的思考/正文与工具：轮询只更新状态，不能把过程抹掉。
        final next = ChatTurn(
          role: ChatRole.assistant,
          at: turn.at,
          taskId: task.id,
          status: task.status,
        );
        next.copyStreamFrom(turn);
        // 没有流式正文时，用任务 summary 补一段答案；任务已结束时以 summary
        // 覆盖流式正文（防止 SSE 在终态瞬间断开导致最后一截丢失）。
        final summary = task.summary?.trim() ?? '';
        if (summary.isNotEmpty) {
          if (task.status.isTerminal) {
            next.replaceAnswer(summary);
          } else {
            next.text = summary;
          }
        }
        // 任务已结束时，未收到 end 的工具标签也应收掉，避免一直转圈。
        if (task.status.isTerminal) {
          for (final tool in next.tools) {
            if (tool.running) tool.status = 'done';
          }
        }
        conversation.turns[index] = next;
        conversation.updatedAt = DateTime.now().millisecondsSinceEpoch;
        changed = true;
      }
    }
    if (_runTaskId != null) {
      final tracked = byId[_runTaskId];
      if (tracked == null || tracked.status.isTerminal) {
        _detachRunStream();
      }
    }
    if (changed) {
      _schedulePersist();
      if (!(_chatPoll?.isActive ?? false)) _ensureChatPolling();
    }
  }

  Future<bool> reply(String id, dynamic response) async {
    final transport = _transport;
    if (transport == null) return false;
    try {
      await transport.call('interactions.reply', {
        'id': id,
        'response': response,
      });
      await refreshInteractions();
      return true;
    } on TransportException catch (error) {
      // 409 / conflict = 已过期、已回答：刷新让界面回到真实状态。
      lastError = _describe(error);
      await refreshInteractions();
      return false;
    }
  }

  /// 待办状态流转。`method` 取 `todos.complete|cancel|restore|rename|postpone`。
  Future<bool> todoAction(
    String method, {
    required String id,
    String? due,
    String? title,
  }) async {
    final transport = _transport;
    if (transport == null) return false;
    try {
      await transport.call(method, {'id': id, 'due': ?due, 'title': ?title});
      await refreshTodos();
      return true;
    } catch (error) {
      lastError = _describe(error);
      await refreshTodos();
      return false;
    }
  }

  Future<bool> createTodo({
    required String title,
    int? dueAt,
    String priority = 'normal',
  }) async {
    final transport = _transport;
    if (transport == null) return false;
    try {
      await transport.call('todos.create', {
        'title': title,
        'priority': priority,
        'due_at': ?dueAt,
      });
      await refreshTodos();
      return true;
    } catch (error) {
      lastError = _describe(error);
      return false;
    }
  }

  void _listenEvents() {
    final transport = _transport;
    if (transport == null) return;
    _eventSub?.cancel();
    final startedAt = DateTime.now();
    // 订阅成功即视为在线：没有新事件时不会来帧，不能等第一帧才置 true。
    eventsOnline = true;
    _eventSub = transport
        .events(after: meta?.eventCursor)
        .listen(
          (event) {
            eventsOnline = true;
            final kind = event.type;

            // SSE 首次连接会从游标 0 重放全部历史事件；历史事件不该触发刷新，
            // 否则一次重放就是成百上千个并发请求。
            final at = event.at;
            if (at != null) {
              final occurred = DateTime.fromMillisecondsSinceEpoch(at * 1000);
              final stale = occurred.isBefore(
                startedAt.subtract(const Duration(seconds: 5)),
              );
              if (stale) return;
            }

            if (kind.contains('run.') || kind.contains('agent.')) {
              applyRunEvent(event);
              return;
            }

            // FFI 事件是「某类数据变了」的提示；SSE 是具体业务事件。
            // 两者都只触发重拉，且合并到同一个节流窗口里。
            if (kind.contains('interaction')) {
              _scheduleRefresh(interactions: true);
            } else if (kind.contains('todo')) {
              _scheduleRefresh(todos: true);
            } else if (kind.contains('task') || event.data != null) {
              _scheduleRefresh(tasks: true);
              if (event.data != null) {
                events = [
                  DomainEvent.fromJson(event.data!),
                  ...events,
                ].take(200).toList();
              }
            }
            notifyListeners();
          },
          onError: (Object error) {
            final wasOnline = eventsOnline;
            eventsOnline = false;
            // 断线重连期间不要每次重试都重建整棵树。
            if (wasOnline) notifyListeners();
          },
          onDone: () {
            if (eventsOnline) {
              eventsOnline = false;
              notifyListeners();
            }
          },
        );
  }

  List<T> _decodeList<T>(dynamic raw, T Function(Map<String, dynamic>) parse) =>
      (raw as List?)?.whereType<Map<String, dynamic>>().map(parse).toList() ??
      <T>[];

  /// 单次运行流（后端上线后开）：`--dart-define=RU41_TASK_STREAM=true`
  static const bool taskStreamEnabled = bool.fromEnvironment(
    'RU41_TASK_STREAM',
    defaultValue: true,
  );

  StreamSubscription<TransportEvent>? _runSub;
  int? _runTaskId;

  void _attachRunStream(int taskId) {
    if (!taskStreamEnabled) return;
    _runSub?.cancel();
    _runTaskId = taskId;
    _runSub = _transport
        ?.taskStream(taskId)
        .listen(applyRunEvent, onError: (Object _) {});
  }

  final _backfilled = <int>{};

  /// 打开会话时，为最近的助手回合回放运行流（终态任务会推完即断）。
  /// 这样重启/换设备后历史对话也能看到思考与工具。
  @visibleForTesting
  void backfillRun(int taskId) {
    if (!taskStreamEnabled) return;
    if (!_backfilled.add(taskId)) return;
    _transport
        ?.taskStream(taskId)
        .listen(applyRunEvent, onError: (Object _) {});
  }

  void _backfillRecent() {
    final assistantTurns = chat
        .where((turn) => turn.role == ChatRole.assistant && turn.taskId != null)
        .toList()
        .reversed
        .take(2);
    for (final turn in assistantTurns) {
      if (turn.thinking.isNotEmpty || turn.tools.isNotEmpty) continue;
      backfillRun(turn.taskId!);
    }
  }

  void _detachRunStream() {
    _runSub?.cancel();
    _runSub = null;
    _runTaskId = null;
  }

  Timer? _streamNotifyTimer;

  void _scheduleStreamNotify() {
    if (_streamNotifyTimer?.isActive ?? false) return;
    _streamNotifyTimer = Timer(const Duration(milliseconds: 80), () {
      notifyListeners();
    });
  }

  Timer? _refreshTimer;
  bool _needTasks = false;
  bool _needInteractions = false;
  bool _needTodos = false;

  /// 流式事件：正文片段 / 思考片段 / 工具调用。
  ///
  /// 后端目前**没有**这类事件（DomainEvent 只带状态与引用），这里先按
  /// 约定实现，等后端加了 payload 就能直接亮。
  /// 约定：
  /// - `run.delta`    payload { task_id, text }      → 追加正文
  /// - `run.thinking` payload { task_id, text }      → 追加思考
  /// - `run.tool`     payload { task_id, tool, phase: start|end, detail? }
  @visibleForTesting
  void applyRunEvent(TransportEvent event) {
    final data = event.data;
    if (data == null) return;
    final taskId = (data['task_id'] as num?)?.toInt();
    if (taskId == null) return;
    for (final conversation in conversations) {
      for (final turn in conversation.turns) {
        if (turn.taskId != taskId || turn.role != ChatRole.assistant) continue;
        var handled = false;
        switch (event.type) {
          case 'run.delta':
          case 'agent.delta':
            // 终态回合已经有完整摘要（回放时也会推 delta），再追加会重复。
            if (turn.status?.isTerminal ?? false) return;
            final text = _eventText(data['text']);
            if (text.isEmpty) return;
            // 与思考交替：类型切换就新开一段，保持时间顺序。
            turn.appendAnswer(text);
            handled = true;
          case 'run.thinking':
          case 'agent.thinking':
            final text = _eventText(data['text']);
            if (text.isEmpty) return;
            turn.appendThinking(text);
            handled = true;
          case 'run.tool':
          case 'agent.tool':
            final name = _eventText(data['tool']);
            if (name.isEmpty) return;
            final phaseRaw = _eventText(data['phase']).toLowerCase();
            // start / running → 开；其余（end/done/空）→ 关。
            final starting = phaseRaw == 'start' || phaseRaw == 'running';
            final detail = _eventText(data['detail']);
            if (starting) {
              // 同名已在跑：视为重复 start，不叠第二个转圈标签。
              final open = turn.tools
                  .where((item) => item.name == name && item.running)
                  .toList();
              if (open.isNotEmpty) {
                if (detail.isNotEmpty) open.last.detail = detail;
              } else {
                turn.tools.add(
                  ToolCall(
                    name: name,
                    status: 'running',
                    detail: detail.isEmpty ? null : detail,
                  ),
                );
              }
            } else {
              // 关掉最早仍在跑的同名调用；支持同工具多次起停。
              ToolCall? open;
              for (final item in turn.tools) {
                if (item.name == name && item.running) {
                  open = item;
                  break;
                }
              }
              if (open != null) {
                open
                  ..status = 'done'
                  ..detail = detail.isEmpty ? open.detail : detail;
              } else if (turn.tools.every((item) => item.name != name)) {
                // 只有 end、没有 start（回放常见）：直接记一条完成。
                turn.tools.add(
                  ToolCall(
                    name: name,
                    status: 'done',
                    detail: detail.isEmpty ? null : detail,
                  ),
                );
              }
            }
            handled = true;
        }
        if (handled) _scheduleStreamNotify();
        return;
      }
    }
  }

  /// 事件字段可能是字符串、对象或 null（后端在演进）；只取能当文字的部分。
  String _eventText(dynamic value) {
    if (value is String) return value;
    if (value is Map) {
      for (final key in const [
        'text',
        'name',
        'content',
        'summary',
        'value',
        'phase',
        'tool',
      ]) {
        final inner = value[key];
        if (inner is String && inner.isNotEmpty) return inner;
      }
    }
    return '';
  }

  /// 把短时间内的多条事件合并成一次刷新。
  void _scheduleRefresh({
    bool tasks = false,
    bool interactions = false,
    bool todos = false,
  }) {
    _needTasks |= tasks;
    _needInteractions |= interactions;
    _needTodos |= todos;
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 400), () {
      final needTasks = _needTasks;
      final needInteractions = _needInteractions;
      final needTodos = _needTodos;
      _needTasks = _needInteractions = _needTodos = false;
      if (needTasks) refreshTasks();
      if (needInteractions) refreshInteractions();
      if (needTodos) refreshTodos();
    });
  }

  String _describe(Object error) {
    if (error is! TransportException) {
      return '请求失败：$error';
    }
    if (error.code == 'unauthorized') {
      return '401 未认证（检查 RU41_TOKEN）';
    }
    if (error.code == 'network') {
      return '网络超时或连接中断，请重试';
    }
    if (error.code == 'busy' && error.retryable) {
      return '后端忙，请稍后重试';
    }
    if (error.statusCode == null) {
      return '${error.code}：${error.message}';
    }
    return '${error.statusCode} ${error.code}'
        '${error.message.isEmpty ? '' : '：${error.message}'}';
  }

  /// 保存新连接配置并立刻重连（钥匙串不可用时仍生效于当前进程）。
  Future<({bool stored})> reconnect({
    required String baseUrl,
    required String token,
  }) async {
    final normalized = baseUrl.trim();
    if (normalized.isEmpty) {
      return (stored: false);
    }
    final stored = await SecureConfig.save(baseUrl: normalized, token: token);
    _baseUrl = normalized;
    _token = token.trim();
    _eventSub?.cancel();
    _eventSub = null;
    await _transport?.dispose();
    _transport = null;
    lastError = null;
    eventsOnline = false;
    notifyListeners();
    try {
      _transport = await _createTransport();
      final transport = _transport;
      if (transport is LocalTransport) {
        // 后台 worker 要打开同一份库；首次启动就先记住路径，别等用户退后台。
        await BackgroundScheduler.rememberDbPath(transport.dbPath);
      }
      await refreshAll();
      await loadBackends();
      _listenEvents();
      eventsOnline = isFfi;
    } catch (error) {
      lastError = _describe(error);
    }
    notifyListeners();
    return (stored: stored);
  }

  /// 清掉钥匙串里的覆盖值（下次启动回到编译期默认）。
  Future<void> clearSavedConnection() async {
    await SecureConfig.clear();
  }

  @override
  void dispose() {
    if (_observerAdded) {
      WidgetsBinding.instance.removeObserver(this);
      _observerAdded = false;
    }
    _streamNotifyTimer?.cancel();
    _detachRunStream();
    _refreshTimer?.cancel();
    themeModeNotifier.dispose();
    imageThemeNotifier.dispose();
    _persist?.cancel();
    _chatPoll?.cancel();
    _eventSub?.cancel();
    _transport?.dispose();
    super.dispose();
  }
}
