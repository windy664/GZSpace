/// 应用状态：连接、任务、交互与实时事件。
///
/// 状态只有一份，界面全部从 [AppController] 读；不引入额外状态管理库，
/// 个人助手这个体量 `ChangeNotifier` 足够，也少一层依赖。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'models.dart';
import 'settings_store.dart';

class AppController extends ChangeNotifier {
  AppController({SettingsStore? store}) : store = store ?? SettingsStore();

  final SettingsStore store;

  ApiClient? _api;
  ApiClient? get api => _api;

  StreamSubscription<DomainEvent>? _eventSub;
  EventStream? _eventStream;

  bool booting = true;
  bool busy = false;
  String? lastError;

  List<TaskItem> tasks = const [];
  List<Interaction> interactions = const [];
  List<DomainEvent> events = const [];

  /// 事件流是否在线。离线时界面显示「未连接」，不给假数据。
  bool eventsOnline = false;

  bool get connected => _api != null;

  bool get hasPendingInteraction =>
      interactions.any((item) => item.pending && !item.expired);

  Future<void> bootstrap() async {
    final saved = await store.load();
    if (saved != null && saved.isValid) {
      await _attach(saved);
    }
    booting = false;
    notifyListeners();
  }

  Future<void> connect(AppSettings settings) async {
    await store.save(settings);
    await _attach(settings);
    notifyListeners();
  }

  Future<void> disconnect() async {
    await _detach();
    await store.clear();
    tasks = const [];
    interactions = const [];
    events = const [];
    notifyListeners();
  }

  Future<void> _attach(AppSettings settings) async {
    await _detach();
    _api = ApiClient(baseUrl: settings.baseUrl, token: settings.token);
    await refreshAll();
    _startEvents();
  }

  Future<void> _detach() async {
    await _eventSub?.cancel();
    _eventSub = null;
    _eventStream?.close();
    _eventStream = null;
    eventsOnline = false;
    _api?.close();
    _api = null;
  }

  Future<void> refreshAll() async {
    if (_api == null) return;
    busy = true;
    lastError = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _api!.listTasks(),
        _api!.listInteractions(),
      ]);
      tasks = results[0] as List<TaskItem>;
      interactions = results[1] as List<Interaction>;
    } on ApiException catch (error) {
      lastError = _describe(error);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshTasks() async {
    if (_api == null) return;
    try {
      tasks = await _api!.listTasks();
      lastError = null;
    } on ApiException catch (error) {
      lastError = _describe(error);
    }
    notifyListeners();
  }

  Future<void> refreshInteractions() async {
    if (_api == null) return;
    try {
      interactions = await _api!.listInteractions();
      lastError = null;
    } on ApiException catch (error) {
      lastError = _describe(error);
    }
    notifyListeners();
  }

  Future<TaskItem?> submitTask({
    required String prompt,
    String? backend,
  }) async {
    if (_api == null) return null;
    busy = true;
    lastError = null;
    notifyListeners();
    try {
      // 幂等键：同一次提交重试不会产生重复任务。
      final key = 'ui:${DateTime.now().microsecondsSinceEpoch}';
      final task = await _api!.createTask(
        key: key,
        prompt: prompt,
        backend: backend,
      );
      tasks = [task, ...tasks];
      return task;
    } on ApiException catch (error) {
      lastError = _describe(error);
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> cancelTask(int id) =>
      _mutateTask(id, (api) => api.cancelTask(id));

  Future<void> retryTask(int id) => _mutateTask(id, (api) => api.retryTask(id));

  Future<void> _mutateTask(
    int id,
    Future<TaskItem> Function(ApiClient api) run,
  ) async {
    final api = _api;
    if (api == null) return;
    try {
      final updated = await run(api);
      tasks = [for (final task in tasks) task.id == id ? updated : task];
      lastError = null;
    } on ApiException catch (error) {
      lastError = _describe(error);
    }
    notifyListeners();
  }

  Future<bool> reply(String id, dynamic response) async {
    final api = _api;
    if (api == null) return false;
    try {
      await api.replyInteraction(id, response);
      await refreshInteractions();
      return true;
    } on ApiException catch (error) {
      // 409 = 已过期/已回答/运行不活跃：刷新让界面回到真实状态。
      lastError = _describe(error);
      await refreshInteractions();
      return false;
    }
  }

  void _startEvents() {
    final api = _api;
    if (api == null) return;
    final stream = EventStream(api);
    _eventStream = stream;
    _eventSub = stream.start().listen(
      (event) {
        eventsOnline = true;
        // 只保留最近 200 条，事件流是「看最近发生了什么」，不是归档。
        events = [event, ...events].take(200).toList();
        // 任务/交互相关事件顺手刷新对应列表，避免额外轮询。
        if (event.kind.contains('interaction')) {
          refreshInteractions();
        } else if (event.taskId != null) {
          refreshTasks();
        }
        notifyListeners();
      },
      onError: (Object error) {
        eventsOnline = false;
        if (error is ApiException && error.unauthorized) {
          lastError = 'token 无效或已过期';
        }
        notifyListeners();
      },
      onDone: () {
        eventsOnline = false;
        notifyListeners();
      },
    );
  }

  String _describe(ApiException error) {
    if (error.statusCode == 0) return '连不上服务器：${error.code}';
    if (error.unauthorized) return 'token 无效或已过期';
    return '${error.statusCode} ${error.code}';
  }

  @override
  void dispose() {
    _eventStream?.close();
    _eventSub?.cancel();
    _api?.close();
    super.dispose();
  }
}
