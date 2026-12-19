/// 应用状态：连接、任务、交互与实时事件。
///
/// 开发阶段直连生产机，不走登录流程 —— 地址和 token 都由编译期配置注入
/// （见 `config.dart`）。状态只有一份，界面全部从这里读。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'config.dart';
import 'models.dart';

class AppController extends ChangeNotifier {
  AppController({ApiClient? api}) : _api = api ?? _fromConfig();

  static ApiClient _fromConfig() =>
      ApiClient(baseUrl: AppConfig.baseUrl, token: AppConfig.token);

  final ApiClient _api;
  ApiClient get api => _api;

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

  bool get connected => _api.configured;

  bool get hasPendingInteraction =>
      interactions.any((item) => item.pending && !item.expired);

  /// 当前连接目标，显示在界面上，避免「到底连的哪台机器」说不清。
  String get endpoint => _api.baseUrl;

  Future<void> bootstrap() async {
    await refreshAll();
    _startEvents();
    booting = false;
    notifyListeners();
  }

  Future<void> refreshAll() async {
    busy = true;
    lastError = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _api.listTasks(),
        _api.listInteractions(),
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
    try {
      tasks = await _api.listTasks();
      lastError = null;
    } on ApiException catch (error) {
      lastError = _describe(error);
    }
    notifyListeners();
  }

  Future<void> refreshInteractions() async {
    try {
      interactions = await _api.listInteractions();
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
    busy = true;
    lastError = null;
    notifyListeners();
    try {
      // 幂等键：同一次提交重试不会产生重复任务。
      final key = 'ui:${DateTime.now().microsecondsSinceEpoch}';
      final task = await _api.createTask(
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

  Future<void> cancelTask(int id) => _mutateTask(id, _api.cancelTask);

  Future<void> retryTask(int id) => _mutateTask(id, _api.retryTask);

  Future<void> _mutateTask(
    int id,
    Future<TaskItem> Function(int id) run,
  ) async {
    try {
      final updated = await run(id);
      tasks = [for (final task in tasks) task.id == id ? updated : task];
      lastError = null;
    } on ApiException catch (error) {
      lastError = _describe(error);
    }
    notifyListeners();
  }

  Future<bool> reply(String id, dynamic response) async {
    try {
      await _api.replyInteraction(id, response);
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
    if (!_api.configured) return;
    final stream = EventStream(_api);
    _eventStream = stream;
    _eventSub = stream.start().listen(
      (event) {
        eventsOnline = true;
        // 只保留最近 200 条：事件流是「看最近发生了什么」，不是归档。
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
          lastError = 'token 无效或已过期（检查 --dart-define=RU41_TOKEN）';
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
    if (error.statusCode == 0) return '连不上 ${_api.baseUrl}：${error.code}';
    if (error.unauthorized) {
      return '401 未认证（检查 --dart-define=RU41_TOKEN）';
    }
    return '${error.statusCode} ${error.code}';
  }

  @override
  void dispose() {
    _eventStream?.close();
    _eventSub?.cancel();
    _api.close();
    super.dispose();
  }
}
