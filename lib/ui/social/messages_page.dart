import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_controller.dart';
import '../window_controls.dart';
import '../backdrop.dart';
import '../document_preview_page.dart';
import '../../core/avatar_proxy.dart';
import '../../core/emoji.dart';
import '../../core/messages_disk_cache.dart';
import '../../core/messages_models.dart';
import '../../core/transport.dart';
import '../../core/zhihuishu_identity.dart';
import '../../platform/auth_image.dart';
import 'image_preview_page.dart';
import '../app_menu.dart';

/// 本地送达状态（后端无已读回执；历史默认 delivered，刚发出为 sent）。
enum _MessageState { sending, sent, delivered, read }

/// 聊天：学习通 / 智慧树的统一消息接口（真实后端）+ TG/WhatsApp 风格 UI。
///
/// 能力位驱动 UI：平台不支持的功能不渲染按钮。
/// 历史按 TG 式分页：首屏一页、上滑更旧、轮询只拉新消息。
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key, required this.controller, this.diskCache});

  final AppController controller;

  /// 测试可注入；生产用默认应用数据目录。
  final MessagesDiskCache? diskCache;

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  /// 仅用于能力查询；不再做平台切换 UI。
  List<MessagePlatform> _platforms = const [];

  /// 合并后的多平台会话列表。
  List<MessageConversation> _conversations = const [];
  MessageConversation? _current;
  List<MessageMember> _members = const [];
  List<MsgMessage> _messages = const [];

  /// 按 platform:id 缓存历史 / 成员，打开会话可立刻展示。
  final _historyCache = <String, List<MsgMessage>>{};
  final _membersCache = <String, List<MessageMember>>{};
  final _hasMoreCache = <String, bool>{};
  final _nextBeforeIdCache = <String, String?>{};

  /// 自己在各平台的 id（发送成功后才知道）；用来把消息正确放到右侧。
  final _selfIds = <String, String>{};

  /// 会话列表最后一条预览（后端 Conversation 无 last_message）；键为 platform:id。
  final _previews = <String, String>{};
  final _previewAts = <String, DateTime>{};

  /// 刚发出消息的本地 tick 状态。
  final _localStates = <String, _MessageState>{};

  bool _loadingPlatforms = true;
  bool _loadingConversations = false;
  bool _loadingHistory = false;
  bool _loadingOlder = false;
  bool _sending = false;
  String? _error;
  bool _narrowThread = false;
  Timer? _poll;

  /// 上一次向网络拉平台列表时用的 transport。
  ///
  /// 页面可能比连接更早挂上：那次 `_loadPlatforms` 会因为 transport 为空直接
  /// 返回，只剩磁盘缓存。等 transport 晚到时要补拉一次，否则后端新增的渠道
  /// （例如刚接入的邮件）永远不会出现在缓存里的旧平台表中。
  Object? _platformTransport;

  /// 网络平台表是否已经生效；生效后磁盘缓存不能再覆盖它。
  bool _networkPlatformsLoaded = false;

  /// 智慧树 cookie 里的真实姓名（本机「身份」可能被改成简称）。
  String? _zhihuishuRealName;

  late final _disk = widget.diskCache ?? MessagesDiskCache();
  bool _hydratedFromDisk = false;

  static const _pageLimit = 50;
  static const _maxCachedMessages = 400;

  static String _key(MessageConversation c) => '${c.platform}:${c.id}';

  MessagePlatform? _platformOf(MessageConversation? c) {
    if (c == null) return null;
    for (final p in _platforms) {
      if (p.id == c.platform) return p;
    }
    return null;
  }

  /// 新建群聊走第一个支持 createConversation 的平台。
  MessagePlatform? get _createPlatform {
    for (final p in _platforms) {
      if (p.capabilities.createConversation) return p;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    unawaited(_bootstrap());
  }

  void _onControllerChanged() {
    // 首页比连接更早挂上聊天页时，transport 晚到要补拉一次。
    if (!mounted) return;
    final transport = widget.controller.transport;
    if (transport == null) return;
    if (identical(transport, _platformTransport)) return;
    if (_loadingPlatforms) return;
    unawaited(_loadPlatforms());
  }

  Future<void> _bootstrap() async {
    unawaited(_loadZhihuishuRealName());
    // 磁盘与网络并行：有缓存先上屏，不因读盘堵住联网。
    unawaited(_hydrateFromDisk());
    await _loadPlatforms();
  }

  Future<void> _hydrateFromDisk() async {
    final snap = await _disk.load();
    if (!mounted || snap == null) return;
    // 读盘可能比联网慢：网络平台表已经生效时，旧缓存不能再盖回去。
    if (_networkPlatformsLoaded) return;
    if (snap.conversations.isEmpty && snap.histories.isEmpty) return;
    _platforms = snap.platforms;
    _conversations = snap.conversations;
    _historyCache
      ..clear()
      ..addAll({
        for (final entry in snap.histories.entries)
          entry.key: [
            for (final message in entry.value)
              if (!message.isAnonymousJoinNotice) message,
          ],
      });
    _membersCache
      ..clear()
      ..addAll(snap.members);
    _previews
      ..clear()
      ..addAll(snap.previews);
    _previewAts
      ..clear()
      ..addAll({
        for (final e in snap.previewAtsMs.entries)
          e.key: DateTime.fromMillisecondsSinceEpoch(e.value),
      });
    _hasMoreCache
      ..clear()
      ..addAll(snap.hasMore);
    _nextBeforeIdCache
      ..clear()
      ..addAll(snap.nextBeforeIds);
    // 磁盘里的 self_id 只是参考：已有权威来源（智慧树 cookie nid 等）时不覆盖。
    for (final entry in snap.selfIds.entries) {
      _selfIds.putIfAbsent(entry.key, () => entry.value);
    }
    _sortConversations();
    MessageConversation? current;
    if (snap.currentKey != null) {
      for (final c in _conversations) {
        if (_key(c) == snap.currentKey) {
          current = c;
          break;
        }
      }
    }
    current ??= _conversations.isEmpty ? null : _conversations.first;
    _current = current;
    if (current != null) {
      final key = _key(current);
      _messages = _historyCache[key] ?? const [];
      _members = _membersCache[key] ?? const [];
    }
    _hydratedFromDisk = true;
    _loadingPlatforms = false;
    _loadingConversations = false;
    _loadingHistory = false;
    if (current != null) {
      _poll?.cancel();
      _poll = Timer.periodic(
        const Duration(seconds: 8),
        (_) => _pollNewMessages(current!),
      );
    }
    setState(() {});
  }

  void _persistDisk() {
    // 绝不把「空会话表」写盘，避免一次上游 500 把本地缓存冲掉。
    if (_conversations.isEmpty) return;
    _disk.scheduleSave(
      MessagesCacheSnapshot(
        platforms: _platforms,
        conversations: _conversations,
        histories: Map.of(_historyCache),
        members: Map.of(_membersCache),
        previews: Map.of(_previews),
        previewAtsMs: {
          for (final e in _previewAts.entries)
            e.key: e.value.millisecondsSinceEpoch,
        },
        hasMore: Map.of(_hasMoreCache),
        nextBeforeIds: Map.of(_nextBeforeIdCache),
        selfIds: Map.of(_selfIds),
        currentKey: _current == null ? null : _key(_current!),
      ),
    );
  }

  Future<void> _loadZhihuishuRealName() async {
    final identity = await loadZhihuishuIdentity();
    if (!mounted || identity == null) return;
    var changed = false;
    if (identity.name.trim().isNotEmpty) {
      _zhihuishuRealName = identity.name.trim();
      changed = true;
    }
    // cookie 里的 nid 就是智慧树 IM 成员 id，是「我是谁」的权威来源。
    // 头像靠不住：智慧树的默认头像是公共图片，很多成员共用同一张。
    final nid = identity.nid?.trim() ?? '';
    if (nid.isNotEmpty && _selfIds['zhihuishu'] != nid) {
      _selfIds['zhihuishu'] = nid;
      changed = true;
    }
    if (!changed) return;
    final platform = _current?.platform;
    if (platform != null && _members.isNotEmpty) {
      _inferSelf(_members, platformId: platform);
    }
    setState(() {});
    _persistDisk();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _poll?.cancel();
    _persistDisk();
    _disk.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String? get _selfId {
    final platform = _platformOf(_current);
    return platform == null ? null : _selfIds[platform.id];
  }

  bool _isMine(MsgMessage message) {
    final selfId = _selfId;
    // 已经知道「我」的平台 id 时只认 id：姓名会重名，头像更不可靠——
    // 智慧树 / 学习通的默认头像是公共图片，多人共用同一张 URL，
    // 按头像认人会把别人发的消息画成自己的。
    if (selfId != null && selfId.isNotEmpty) {
      return message.senderId.isNotEmpty && message.senderId == selfId;
    }
    // 还不知道「我」的 id 时才用姓名兜底，且必须能在成员表里唯一确定。
    final profile = widget.controller.profile;
    final names = <String>{
      if (profile != null && profile.name.trim().isNotEmpty)
        profile.name.trim(),
      if (_zhihuishuRealName != null && _zhihuishuRealName!.isNotEmpty)
        _zhihuishuRealName!,
    };
    final senderName = message.senderName.trim();
    if (senderName.isEmpty || !names.contains(senderName)) return false;
    // 同名的人不止一个（或成员表还没有）时，姓名不能证明「是我」。
    final sameName = _members
        .where((member) => member.name.trim() == senderName)
        .toList();
    if (sameName.isEmpty) return _members.isEmpty;
    if (sameName.length > 1) return false;
    return message.senderId.isEmpty || sameName.single.id == message.senderId;
  }

  Future<void> _loadPlatforms() async {
    final transport = widget.controller.transport;
    if (transport == null) {
      setState(() {
        _loadingPlatforms = false;
        if (!_hydratedFromDisk) _error = '未连接后端';
      });
      return;
    }
    _platformTransport = transport;
    // 有磁盘缓存时不挡界面；后台静默刷新。
    if (!_hydratedFromDisk) {
      setState(() {
        _loadingPlatforms = true;
        _error = null;
      });
    }
    try {
      final raw = await transport.call('messages.platforms');
      final list = [
        for (final item in (raw as List?) ?? const [])
          if (item is Map<String, dynamic>) MessagePlatform.fromJson(item),
      ];
      _networkPlatformsLoaded = true;
      if (!mounted) return;
      setState(() => _platforms = list);
      if (list.isNotEmpty) await _loadAllConversations();
      _persistDisk();
    } on TransportException catch (error) {
      if (!mounted) return;
      // 有缓存也保留错误提示（UI 会显示成「离线 · 显示本地缓存」）。
      setState(() => _error = _describe(error));
    } finally {
      if (mounted) setState(() => _loadingPlatforms = false);
    }
  }

  Future<void> _loadAllConversations() async {
    final transport = widget.controller.transport;
    if (transport == null || _platforms.isEmpty) return;
    if (!_hydratedFromDisk && _conversations.isEmpty) {
      setState(() {
        _loadingConversations = true;
        _error = null;
      });
    }
    try {
      // 按平台单独拉：一个平台 500 只影响它自己，已缓存的会话保留。
      final perPlatform = <String, List<MessageConversation>>{};
      final errors = <String>[];
      await Future.wait([
        for (final platform in _platforms)
          () async {
            try {
              final raw = await transport.call('messages.conversations', {
                'platform': platform.id,
              });
              perPlatform[platform.id] = [
                for (final item in (raw as List?) ?? const [])
                  if (item is Map)
                    () {
                      final conv = MessageConversation.fromJson(
                        Map<String, dynamic>.from(item),
                      );
                      return conv.platform.isEmpty
                          ? MessageConversation(
                              platform: platform.id,
                              id: conv.id,
                              nativeId: conv.nativeId,
                              name: conv.name,
                              avatar: conv.avatar,
                              kind: conv.kind,
                              memberCount: conv.memberCount,
                              disabled: conv.disabled,
                            )
                          : conv;
                    }(),
              ];
            } on TransportException catch (error) {
              errors.add('${platform.name}: ${_describe(error)}');
              // 平台失败：沿用缓存里该平台的会话，不清空。
              perPlatform[platform.id] = [
                for (final conv in _conversations)
                  if (conv.platform == platform.id) conv,
              ];
            }
          }(),
      ]);
      final list = [
        for (final platform in _platforms) ...?perPlatform[platform.id],
      ];
      if (!mounted) return;
      if (list.isEmpty) {
        if (errors.isNotEmpty) {
          setState(() => _error = errors.join('；'));
        }
        return;
      }
      final prevPlatform = _current?.platform;
      final prevId = _current?.id;
      MessageConversation? next;
      if (prevPlatform != null && prevId != null) {
        for (final item in list) {
          if (item.platform == prevPlatform && item.id == prevId) {
            next = item;
            break;
          }
        }
      }
      setState(() {
        _conversations = list;
        _current = next;
        _error = errors.isEmpty ? null : errors.join('；');
        _sortConversations();
      });
      // 先打开当前会话，预取放到首帧之后，避免进页抢主线程/带宽。
      if (_current != null) {
        await _open(_current!, fromUser: false);
      } else if (list.isNotEmpty) {
        await _open(list.first, fromUser: false);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          _prefetchAll(list).then((_) {
            if (mounted) _persistDisk();
          }),
        );
      });
      _persistDisk();
    } on TransportException catch (error) {
      if (!mounted) return;
      if (_conversations.isEmpty) setState(() => _error = _describe(error));
    } finally {
      if (mounted) setState(() => _loadingConversations = false);
    }
  }

  void _sortConversations() {
    _conversations = [..._conversations]
      ..sort((a, b) {
        final atA = _previewAts[_key(a)];
        final atB = _previewAts[_key(b)];
        if (atA == null && atB == null) return 0;
        if (atA == null) return 1;
        if (atB == null) return -1;
        return atB.compareTo(atA);
      });
  }

  Future<void> _prefetchAll(List<MessageConversation> list) async {
    // 预取只为左侧预览/排序：小 limit、不拉成员、合并刷新，避免进页卡顿。
    const concurrency = 2;
    const previewLimit = 20;
    var i = 0;
    var dirty = false;
    Future<void> worker() async {
      while (true) {
        final index = i++;
        if (index >= list.length) return;
        final c = list[index];
        final key = _key(c);
        if (_historyCache.containsKey(key)) continue;
        try {
          await _fetchHistoryPage(c, limit: previewLimit);
          dirty = true;
        } on TransportException {
          // 预取失败不影响列表；打开时再拉。
        }
        if (!mounted) return;
      }
    }

    await Future.wait([for (var n = 0; n < concurrency; n++) worker()]);
    if (!mounted || !dirty) return;
    setState(_sortConversations);
  }

  Future<void> _open(
    MessageConversation conversation, {
    bool fromUser = true,
  }) async {
    final key = _key(conversation);
    final cachedMessages = _historyCache[key];
    final cachedMembers = _membersCache[key];
    final cacheHit = cachedMessages != null && cachedMessages.isNotEmpty;
    setState(() {
      _current = conversation;
      _messages = cachedMessages ?? const [];
      _members = cachedMembers ?? const [];
      _loadingHistory = !cacheHit;
      _loadingOlder = false;
      _error = null;
    });
    _poll?.cancel();
    _poll = Timer.periodic(
      const Duration(seconds: 8),
      (_) => _pollNewMessages(conversation),
    );
    await Future.wait([
      _loadMembers(conversation: conversation, silent: cacheHit),
      if (cacheHit)
        _pollNewMessages(conversation)
      else
        _loadInitialHistory(conversation),
    ]);
  }

  Future<void> _fetchMembers(MessageConversation conversation) async {
    final transport = widget.controller.transport;
    final platform = _platformOf(conversation);
    if (transport == null || platform == null) return;
    if (!platform.capabilities.members) return;
    try {
      final raw = await transport.call('messages.members', {
        'platform': conversation.platform,
        'conversation_id': conversation.id,
      });
      final list = [
        for (final item in (raw as List?) ?? const [])
          if (item is Map<String, dynamic>) MessageMember.fromJson(item),
      ];
      if (!mounted) return;
      _membersCache[_key(conversation)] = list;
      _inferSelf(list, platformId: conversation.platform);
      if (_current != null &&
          _current!.platform == conversation.platform &&
          _current!.id == conversation.id) {
        setState(() => _members = list);
      }
      _persistDisk();
    } on TransportException {
      // 成员拿不到不影响历史展示。
    }
  }

  Future<void> _loadMembers({
    MessageConversation? conversation,
    bool silent = false,
  }) async {
    final target = conversation ?? _current;
    if (target == null) return;
    await _fetchMembers(target);
  }

  void _inferSelf(List<MessageMember> members, {required String platformId}) {
    if (_selfIds.containsKey(platformId)) return;
    final profile = widget.controller.profile;
    final names = <String>{
      if (profile != null && profile.name.trim().isNotEmpty)
        profile.name.trim(),
      if (_zhihuishuRealName != null && _zhihuishuRealName!.isNotEmpty)
        _zhihuishuRealName!,
    };
    if (names.isEmpty) return;
    // 不用头像推断：智慧树 / 学习通的默认头像是公共图片，多成员共用，
    // 按头像会把别人认成自己，进而把对方所有消息都画到右侧。
    // 姓名必须唯一命中一个成员，才敢认定是「我」。
    final byName = members.where((m) => names.contains(m.name.trim())).toList();
    if (byName.length == 1) {
      _selfIds[platformId] = byName.single.id;
    }
  }

  Future<MessageHistoryPage> _requestHistory(
    MessageConversation conversation, {
    int limit = _pageLimit,
    String? beforeId,
    int? days,
  }) async {
    final transport = widget.controller.transport;
    final platform = _platformOf(conversation);
    if (transport == null || platform == null) {
      return const MessageHistoryPage(messages: []);
    }
    if (!platform.capabilities.history) {
      return const MessageHistoryPage(messages: []);
    }
    final cursor = (beforeId == null || beforeId.isEmpty) ? null : beforeId;
    final raw = await transport.call('messages.history', {
      'platform': conversation.platform,
      'conversation_id': conversation.id,
      'limit': limit,
      'before_id': ?cursor,
      'days': ?days,
    });
    return MessageHistoryPage.fromJson(raw);
  }

  void _rememberPreview(String key, List<MsgMessage> list) {
    if (list.isEmpty) return;
    final last = list.last;
    _previews[key] = last.displayText;
    _previewAts[key] = last.at;
  }

  List<MsgMessage> _trimCache(List<MsgMessage> list) {
    if (list.length <= _maxCachedMessages) return list;
    return list.sublist(list.length - _maxCachedMessages);
  }

  /// 首屏 / 预取：最近一页，不带小 days。
  Future<List<MsgMessage>> _fetchHistoryPage(
    MessageConversation conversation, {
    int limit = _pageLimit,
  }) async {
    final page = await _requestHistory(conversation, limit: limit);
    if (!mounted) return const [];
    final key = _key(conversation);
    final previous = _historyCache[key] ?? const <MsgMessage>[];
    final seedCursors = previous.isEmpty;
    final merged = <String, MsgMessage>{
      for (final message in previous) message.id: message,
      for (final message in page.messages) message.id: message,
    };
    final list =
        merged.values
            .where((message) => !message.isAnonymousJoinNotice)
            .toList()
          ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
    final trimmed = _trimCache(list);
    _historyCache[key] = trimmed;
    // 仅在首次灌入缓存时写下翻游标；已上翻过的会话不被预取覆盖。
    if (seedCursors) {
      _hasMoreCache[key] = page.hasMore;
      _nextBeforeIdCache[key] =
          page.nextBeforeId ??
          (page.messages.isEmpty ? null : page.messages.first.id);
    }
    _rememberPreview(key, trimmed);
    return trimmed;
  }

  Future<void> _loadInitialHistory(MessageConversation conversation) async {
    if (!mounted) return;
    setState(() => _loadingHistory = true);
    try {
      final list = await _fetchHistoryPage(conversation, limit: _pageLimit);
      if (!mounted) return;
      if (!_isCurrent(conversation)) return;
      setState(() {
        _messages = list;
        _error = null;
        _sortConversations();
      });
      _persistDisk();
      _scrollToBottom();
    } on TransportException catch (error) {
      if (!mounted) return;
      if (!_hydratedFromDisk) setState(() => _error = _describe(error));
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  /// 轮询：days=1，只 append 比当前更新的消息。
  Future<void> _pollNewMessages(MessageConversation conversation) async {
    try {
      final page = await _requestHistory(
        conversation,
        limit: _pageLimit,
        days: 1,
      );
      if (!mounted || !_isCurrent(conversation)) return;
      final key = _key(conversation);
      final previous = _historyCache[key] ?? _messages;
      final known = {for (final m in previous) m.id};
      final newestTs = previous.isEmpty
          ? 0
          : previous.map((m) => m.timestampMs).reduce((a, b) => a > b ? a : b);
      final additions = [
        for (final message in page.messages)
          if (!known.contains(message.id) && message.timestampMs >= newestTs)
            message,
      ];
      if (additions.isEmpty) return;
      final merged = [...previous, ...additions]
        ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
      final trimmed = _trimCache(merged);
      _historyCache[key] = trimmed;
      _rememberPreview(key, trimmed);
      final atBottom =
          !_scroll.hasClients ||
          _scroll.position.maxScrollExtent - _scroll.position.pixels < 80;
      setState(() {
        _messages = trimmed;
        _sortConversations();
      });
      _persistDisk();
      if (atBottom) _scrollToBottom();
    } on TransportException {
      // 轮询失败静默。
    }
  }

  /// 上滑：before_id 拉更旧，prepend 并保持滚动位置。
  Future<void> _loadOlderMessages() async {
    final conversation = _current;
    if (conversation == null || _loadingOlder || _loadingHistory) return;
    final key = _key(conversation);
    if (_hasMoreCache[key] == false) return;
    final beforeId =
        _nextBeforeIdCache[key] ??
        (_messages.isEmpty ? null : _messages.first.id);
    if (beforeId == null || beforeId.isEmpty) return;
    setState(() => _loadingOlder = true);
    final oldMax = _scroll.hasClients ? _scroll.position.maxScrollExtent : 0.0;
    final oldPixels = _scroll.hasClients ? _scroll.position.pixels : 0.0;
    try {
      final page = await _requestHistory(
        conversation,
        limit: _pageLimit,
        beforeId: beforeId,
      );
      if (!mounted || !_isCurrent(conversation)) return;
      final known = {for (final m in _messages) m.id};
      final older = [
        for (final message in page.messages)
          if (!known.contains(message.id)) message,
      ];
      _hasMoreCache[key] = page.hasMore;
      _nextBeforeIdCache[key] =
          page.nextBeforeId ?? (older.isEmpty ? null : older.first.id);
      if (older.isEmpty) {
        setState(() {});
        return;
      }
      final merged = [...older, ..._messages]
        ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
      // 上翻后若超上限，丢掉最新侧以外的过旧——保留窗口顶部附近。
      final trimmed = merged.length <= _maxCachedMessages
          ? merged
          : merged.sublist(0, _maxCachedMessages);
      _historyCache[key] = trimmed;
      _rememberPreview(key, trimmed);
      setState(() => _messages = trimmed);
      _persistDisk();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final newMax = _scroll.position.maxScrollExtent;
        _scroll.jumpTo(oldPixels + (newMax - oldMax));
      });
    } on TransportException catch (error) {
      if (!mounted) return;
      _showSnack(_describe(error));
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  bool _isCurrent(MessageConversation conversation) =>
      _current != null &&
      _current!.platform == conversation.platform &&
      _current!.id == conversation.id;

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  String _describe(TransportException error) {
    if (error.code == 'network') return '网络超时或连接中断';
    if (error.statusCode == 503) return '消息服务未配置（503）';
    return '${error.code}${error.message.isEmpty ? '' : '：${error.message}'}';
  }

  Future<void> _send({String? replyQuote}) async {
    var text = convertEmojiCodes(_input.text.trim());
    final transport = widget.controller.transport;
    final conversation = _current;
    final platform = _platformOf(conversation);
    if (text.isEmpty ||
        _sending ||
        transport == null ||
        platform == null ||
        conversation == null ||
        conversation.disabled ||
        !platform.capabilities.sendText) {
      return;
    }
    if (replyQuote != null && replyQuote.isNotEmpty) {
      text = '「$replyQuote」\n$text';
    }
    setState(() => _sending = true);
    try {
      final result = await transport.call('messages.send', {
        'platform': conversation.platform,
        'conversation_id': conversation.id,
        'text': text,
      });
      // 后端直接返回 ConversationMessage；兼容误包一层 message 的旧形状。
      final payload = _asMessageMap(result);
      if (payload != null) {
        final sender = '${payload['sender_id'] ?? ''}';
        if (sender.isNotEmpty) {
          _selfIds[platform.id] = sender;
        }
        final sent = MsgMessage.fromJson(payload);
        if (sent.id.isNotEmpty) {
          final key = _key(conversation);
          _localStates[sent.id] = _MessageState.sent;
          _previews[key] = sent.displayText;
          _previewAts[key] = sent.at;
          final next = [..._messages, sent]
            ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
          _historyCache[key] = next;
          setState(() {
            _messages = next;
            _sortConversations();
          });
          _persistDisk();
        }
      }
      if (!mounted) return;
      _input.clear();
      await _pollNewMessages(conversation);
      _scrollToBottom();
    } on TransportException catch (error) {
      if (!mounted) return;
      _showSnack(_describe(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// 把 send 响应当成消息 DTO：顶层就是消息，或包在 `message` 里。
  Map<String, dynamic>? _asMessageMap(dynamic result) {
    if (result is! Map) return null;
    final map = Map<String, dynamic>.from(result);
    final nested = map['message'];
    if (nested is Map) {
      return Map<String, dynamic>.from(nested);
    }
    if (map.containsKey('id') &&
        (map.containsKey('text') || map.containsKey('kind'))) {
      return map;
    }
    return null;
  }

  Future<void> _recall(MsgMessage message) async {
    final transport = widget.controller.transport;
    final conversation = _current;
    final platform = _platformOf(conversation);
    if (transport == null || platform == null || conversation == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('撤回这条消息？'),
        content: Text(message.displayText, maxLines: 3),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('撤回'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await transport.call('messages.recall', {
        'platform': conversation.platform,
        'conversation_id': conversation.id,
        'message_id': message.id,
      });
      if (!mounted) return;
      // 以服务端为准：成功后重新拉历史，确认到底变成「已撤回」还是被漫游删掉。
      await _loadInitialHistory(conversation);
      if (!mounted) return;
      final stillThere = _messages.any((item) => item.id == message.id);
      if (!stillThere) {
        // 上游直接把这条删了：本地补一条「已撤回」提示（只在后端 200 之后）。
        final key = _key(conversation);
        final recalled = MsgMessage(
          platform: message.platform,
          id: message.id,
          conversationId: message.conversationId,
          senderId: message.senderId,
          senderName: message.senderName,
          timestampMs: message.timestampMs,
          text: '',
          kind: 'recalled',
        );
        final next = [for (final item in _messages) item, recalled]
          ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
        _historyCache[key] = next;
        _localStates.remove(message.id);
        setState(() => _messages = next);
      }
      _showSnack('已撤回');
    } on TransportException catch (error) {
      if (!mounted) return;
      if (error.code == 'network') {
        // 超时可能后端已经撤了：刷新一次再判断，别直接报失败。
        _showSnack('撤回请求超时，正在刷新确认…');
        await _loadInitialHistory(conversation);
        if (!mounted) return;
        final stillThere = _messages.any(
          (item) => item.id == message.id && !item.isRecalled,
        );
        if (!stillThere) _showSnack('已撤回');
      } else {
        _showSnack(_describe(error));
      }
    }
  }

  Future<void> _manage(String action) async {
    final transport = widget.controller.transport;
    final conversation = _current;
    if (transport == null) return;
    try {
      switch (action) {
        case 'create':
          final createPlatform = _createPlatform;
          if (createPlatform == null) return;
          final name = await _prompt('新建群聊', '群名称');
          if (name == null) return;
          final created = await transport.call('messages.create', {
            'platform': createPlatform.id,
            'name': name,
          });
          await _loadAllConversations();
          if (created is Map) {
            final id = '${created['id'] ?? ''}';
            final platformId = '${created['platform'] ?? createPlatform.id}';
            if (id.isNotEmpty) {
              for (final item in _conversations) {
                if (item.platform == platformId && item.id == id) {
                  await _open(item);
                  break;
                }
              }
            }
          }
        case 'rename':
          final platform = _platformOf(conversation);
          if (conversation == null || platform == null) return;
          final name = await _prompt(
            '重命名群聊',
            '新名称',
            initial: conversation.name,
          );
          if (name == null) return;
          await transport.call('messages.rename', {
            'platform': conversation.platform,
            'conversation_id': conversation.id,
            'name': name,
          });
          await _loadAllConversations();
        case 'dissolve':
          final platform = _platformOf(conversation);
          if (conversation == null || platform == null) return;
          final ok = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('解散这个群聊？'),
              content: Text(conversation.name),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('解散'),
                ),
              ],
            ),
          );
          if (ok != true) return;
          await transport.call('messages.dissolve', {
            'platform': conversation.platform,
            'conversation_id': conversation.id,
          });
          await _loadAllConversations();
        case 'add':
          final platform = _platformOf(conversation);
          if (conversation == null || platform == null) return;
          final ids = await _prompt('添加成员', '成员 ID（逗号分隔）');
          if (ids == null) return;
          final memberIds = ids
              .split(',')
              .map((item) => item.trim())
              .where((item) => item.isNotEmpty)
              .toList();
          if (memberIds.isEmpty) return;
          await transport.call('messages.addMembers', {
            'platform': conversation.platform,
            'conversation_id': conversation.id,
            'member_ids': memberIds,
          });
          await _loadMembers(conversation: conversation);
          _showSnack('已添加 ${memberIds.length} 位成员');
        case 'remove':
          final platform = _platformOf(conversation);
          if (conversation == null || platform == null || _members.isEmpty) {
            return;
          }
          final member = await _pickMember();
          if (member == null) return;
          await transport.call('messages.removeMember', {
            'platform': conversation.platform,
            'conversation_id': conversation.id,
            'member_id': member.id,
          });
          await _loadMembers(conversation: conversation);
          _showSnack('已移除 ${member.name}');
      }
    } on TransportException catch (error) {
      if (!mounted) return;
      _showSnack(_describe(error));
    }
  }

  Future<String?> _prompt(
    String title,
    String label, {
    String initial = '',
  }) async {
    final input = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: input,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (_) => Navigator.of(context).pop(true),
        ),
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

  Future<MessageMember?> _pickMember() async {
    return showDialog<MessageMember>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('移除成员'),
        content: SizedBox(
          width: 360,
          height: 320,
          child: ListView(
            children: [
              for (final member in _members)
                ListTile(
                  leading: _PersonAvatar(
                    name: member.name,
                    url: member.avatar,
                    baseUrl: widget.controller.baseUrl,
                    token: widget.controller.token,
                    size: 36,
                  ),
                  title: Text(member.name),
                  subtitle: member.role.isEmpty ? null : Text(member.role),
                  onTap: () => Navigator.of(context).pop(member),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  _MessageState _stateOf(MsgMessage message) =>
      _localStates[message.id] ?? _MessageState.delivered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: pageBackground(context),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 880;
          final list = _ConversationPane(
            // 窄屏只显示列表（点进会话才全屏聊天），横向铺满。
            width: wide ? 300 : constraints.maxWidth,
            conversations: _conversations,
            selected: _current,
            previews: _previews,
            previewAts: _previewAts,
            conversationKey: _key,
            baseUrl: widget.controller.baseUrl,
            token: widget.controller.token,
            showWindowControls: !wide || !_narrowThread,
            loading: _loadingPlatforms || _loadingConversations,
            error: _error,
            offline:
                _error != null &&
                _hydratedFromDisk &&
                _conversations.isNotEmpty,
            onSelect: (conversation) {
              _open(conversation);
              setState(() => _narrowThread = true);
            },
            onCreate: _createPlatform != null ? () => _manage('create') : null,
            onFindPeople: _findPeople,
            onRetry: _loadPlatforms,
          );
          final currentKey = _current == null ? '' : _key(_current!);
          final thread = _ThreadPane(
            key: ValueKey(currentKey),
            platform: _platformOf(_current),
            conversation: _current,
            members: _members,
            messages: _messages,
            loading: _loadingHistory,
            loadingOlder: _loadingOlder,
            hasMoreOlder: _current == null
                ? false
                : (_hasMoreCache[currentKey] ?? false),
            sending: _sending,
            baseUrl: widget.controller.baseUrl,
            token: widget.controller.token,
            showWindowControls: wide || _narrowThread,
            input: _input,
            scroll: _scroll,
            isMine: _isMine,
            stateOf: _stateOf,
            onSend: _send,
            onRecall: _recall,
            onManage: _manage,
            onMembers: () => _showMembers(context),
            onLoadOlder: _loadOlderMessages,
            onBack: wide ? null : () => setState(() => _narrowThread = false),
            error: _error,
            offline:
                _error != null &&
                _hydratedFromDisk &&
                _conversations.isNotEmpty,
          );
          if (wide) {
            return Row(
              children: [
                list,
                VerticalDivider(
                  width: 1,
                  color: theme.colorScheme.outlineVariant,
                ),
                Expanded(child: thread),
              ],
            );
          }
          return _narrowThread ? thread : list;
        },
      ),
    );
  }

  /// 找人：后端聚合搜索（300ms debounce），选中后按能力位决定能否拉进群。
  Future<void> _findPeople() async {
    final transport = widget.controller.transport;
    final conversation = _current;
    final platform = _platformOf(conversation);
    if (transport == null || platform == null) return;
    final person = await showDialog<MessagePerson>(
      context: context,
      builder: (context) => _PeoplePicker(
        transport: transport,
        platform: platform,
        baseUrl: widget.controller.baseUrl,
        token: widget.controller.token,
      ),
    );
    if (person == null || !mounted) return;
    if (conversation == null) return;
    if (!platform.capabilities.addMembers) {
      _showSnack('${platform.name} 当前不支持添加成员');
      return;
    }
    try {
      await transport.call('messages.addMembers', {
        'platform': conversation.platform,
        'conversation_id': conversation.id,
        'member_ids': [person.id],
      });
      await _loadMembers(conversation: conversation);
      if (!mounted) return;
      _showSnack('已添加 ${person.displayName}');
    } on TransportException catch (error) {
      if (!mounted) return;
      _showSnack(_describe(error));
    }
  }

  Future<void> _showMembers(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('成员（${_members.length}）'),
        content: SizedBox(
          width: 380,
          height: 380,
          child: _members.isEmpty
              ? const Center(child: Text('没有成员信息'))
              : ListView(
                  children: [
                    for (final member in _members)
                      ListTile(
                        dense: true,
                        leading: _PersonAvatar(
                          name: member.name,
                          url: member.avatar,
                          baseUrl: widget.controller.baseUrl,
                          token: widget.controller.token,
                          size: 36,
                        ),
                        title: Text(member.name),
                        subtitle: member.role.isEmpty
                            ? null
                            : Text(member.role),
                      ),
                  ],
                ),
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
}

// ---------------------------------------------------------------------------
// 左侧：合并会话列表（无平台切换）
// ---------------------------------------------------------------------------

class _ConversationPane extends StatelessWidget {
  const _ConversationPane({
    required this.width,
    required this.conversations,
    required this.selected,
    required this.previews,
    required this.previewAts,
    required this.conversationKey,
    required this.baseUrl,
    required this.token,
    required this.showWindowControls,
    required this.loading,
    required this.error,
    required this.offline,
    required this.onSelect,
    required this.onCreate,
    required this.onFindPeople,
    required this.onRetry,
  });

  final double width;
  final List<MessageConversation> conversations;
  final MessageConversation? selected;
  final Map<String, String> previews;
  final Map<String, DateTime> previewAts;
  final String Function(MessageConversation) conversationKey;
  final String baseUrl;
  final String token;
  final bool showWindowControls;
  final bool loading;
  final String? error;
  final bool offline;
  final ValueChanged<MessageConversation> onSelect;
  final VoidCallback? onCreate;
  final VoidCallback onFindPeople;
  final VoidCallback onRetry;

  Future<void> _openAddMenu(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final position = box == null
        ? Offset.zero
        : box.localToGlobal(Offset(0, box.size.height + 4));
    await showAppMenu(context, position, [
      if (onCreate != null)
        AppMenuEntry(
          label: '新建群聊',
          icon: Icons.group_add_outlined,
          onSelected: onCreate,
        ),
      AppMenuEntry(
        label: '添加联系人',
        icon: Icons.person_add_alt,
        onSelected: onFindPeople,
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: width,
      color: glassBackground(
        context,
        theme.colorScheme.surfaceContainerLow,
        alpha: 0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Text(
                    '聊天',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Builder(
                    builder: (context) => IconButton(
                      tooltip: '新建',
                      onPressed: () => _openAddMenu(context),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.add, size: 18),
                    ),
                  ),
                  if (showWindowControls && useCustomWindowControls)
                    const WindowControls(padding: EdgeInsets.zero),
                ],
              ),
            ),
          ),
          if (loading) const LinearProgressIndicator(minHeight: 2),
          if (error != null)
            Container(
              margin: const EdgeInsets.fromLTRB(10, 4, 10, 4),
              padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
              decoration: BoxDecoration(
                color: offline
                    ? theme.colorScheme.surfaceContainerHigh
                    : theme.colorScheme.errorContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  if (offline)
                    Icon(
                      Icons.cloud_off_outlined,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  if (offline) const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      offline ? '离线 · 显示本地缓存' : error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: offline
                            ? theme.colorScheme.onSurfaceVariant
                            : theme.colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(onPressed: onRetry, child: const Text('重试')),
                ],
              ),
            ),
          Expanded(
            child: conversations.isEmpty && !loading
                ? Center(
                    child: Text(
                      '没有会话',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: conversations.length,
                    itemBuilder: (context, index) {
                      final conversation = conversations[index];
                      final key = conversationKey(conversation);
                      final selectedHere =
                          selected?.platform == conversation.platform &&
                          selected?.id == conversation.id;
                      // TG：列表逐条从下方浮起，越靠下延迟越大（封顶）。
                      return _StaggerIn(
                        key: ValueKey('conv-$key'),
                        index: index,
                        child: _ConversationRow(
                          conversation: conversation,
                          selected: selectedHere,
                          // 选中会话不展示 last 预览，避免与气泡正文重复（测试按 findsOneWidget）。
                          preview: selectedHere ? '' : (previews[key] ?? ''),
                          previewAt: selectedHere ? null : previewAts[key],
                          baseUrl: baseUrl,
                          token: token,
                          onTap: () => onSelect(conversation),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// TG 会话列表入场：逐条从下方浮起并淡入，按位置错峰。
///
/// 只播一次：行的 State 由 `conversationKey` 保住，轮询重建不会重播。
class _StaggerIn extends StatefulWidget {
  const _StaggerIn({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<_StaggerIn>
    with SingleTickerProviderStateMixin {
  static const _step = Duration(milliseconds: 32);
  static const _duration = Duration(milliseconds: 220);

  late final Duration _delay = _step * widget.index.clamp(0, 8);
  late final int _totalMicros = (_delay + _duration).inMicroseconds;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _delay + _duration,
  )..forward();

  late final Animation<double> _t = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      _delay.inMicroseconds / _totalMicros,
      1,
      curve: Curves.easeOutCubic,
    ),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _t,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.12),
          end: Offset.zero,
        ).animate(_t),
        child: widget.child,
      ),
    );
  }
}

/// WhatsApp 消息气泡入场：从尾巴那一角放大并淡入。
///
/// 历史消息直接显示；只有新到的消息才播。
class _BubbleIn extends StatefulWidget {
  const _BubbleIn({
    super.key,
    required this.animate,
    required this.mine,
    required this.child,
  });

  final bool animate;
  final bool mine;
  final Widget child;

  @override
  State<_BubbleIn> createState() => _BubbleInState();
}

class _BubbleInState extends State<_BubbleIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: widget.animate ? 0 : 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: t,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.88, end: 1).animate(t),
        alignment: widget.mine ? Alignment.bottomRight : Alignment.bottomLeft,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(t),
          child: widget.child,
        ),
      ),
    );
  }
}

class _ConversationRow extends StatefulWidget {
  const _ConversationRow({
    required this.conversation,
    required this.selected,
    required this.preview,
    required this.previewAt,
    required this.baseUrl,
    required this.token,
    required this.onTap,
  });

  final MessageConversation conversation;
  final bool selected;
  final String preview;
  final DateTime? previewAt;
  final String baseUrl;
  final String token;
  final VoidCallback onTap;

  @override
  State<_ConversationRow> createState() => _ConversationRowState();
}

class _ConversationRowState extends State<_ConversationRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conversation = widget.conversation;
    // 私聊没有消息时不要拿「2 人」冒充内容；只有群聊才显示人数。
    final preview = conversationSubtitle(conversation, widget.preview);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          decoration: BoxDecoration(
            color: widget.selected
                ? theme.colorScheme.surfaceContainerHigh
                : _hover
                ? theme.colorScheme.surfaceContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              _PersonAvatar(
                name: conversation.name,
                url: conversation.avatar,
                baseUrl: widget.baseUrl,
                token: widget.token,
                group: conversation.isGroup,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conversation.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (widget.previewAt != null)
                          Text(
                            _clock(widget.previewAt!),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.outline,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    if (preview.isEmpty)
                      const SizedBox(height: 16)
                    else
                      Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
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

  String _clock(DateTime at) {
    final now = DateTime.now();
    if (at.year == now.year && at.month == now.month && at.day == now.day) {
      return '${at.hour.toString().padLeft(2, '0')}:'
          '${at.minute.toString().padLeft(2, '0')}';
    }
    return '${at.month}-${at.day}';
  }
}

// ---------------------------------------------------------------------------
// 右侧：消息流
// ---------------------------------------------------------------------------

class _ThreadPane extends StatefulWidget {
  const _ThreadPane({
    super.key,
    required this.platform,
    required this.conversation,
    required this.members,
    required this.messages,
    required this.loading,
    required this.loadingOlder,
    required this.hasMoreOlder,
    required this.sending,
    required this.baseUrl,
    required this.token,
    required this.showWindowControls,
    required this.input,
    required this.scroll,
    required this.isMine,
    required this.stateOf,
    required this.onSend,
    required this.onRecall,
    required this.onManage,
    required this.onMembers,
    required this.onLoadOlder,
    required this.onBack,
    required this.error,
    required this.offline,
  });

  final MessagePlatform? platform;
  final MessageConversation? conversation;
  final List<MessageMember> members;
  final List<MsgMessage> messages;
  final bool loading;
  final bool loadingOlder;
  final bool hasMoreOlder;
  final bool sending;
  final String baseUrl;
  final String token;
  final bool showWindowControls;
  final TextEditingController input;
  final ScrollController scroll;
  final bool Function(MsgMessage) isMine;
  final _MessageState Function(MsgMessage) stateOf;
  final Future<void> Function({String? replyQuote}) onSend;
  final ValueChanged<MsgMessage> onRecall;
  final ValueChanged<String> onManage;
  final VoidCallback onMembers;
  final VoidCallback onLoadOlder;
  final VoidCallback? onBack;
  final String? error;
  final bool offline;

  @override
  State<_ThreadPane> createState() => _ThreadPaneState();
}

class _ThreadPaneState extends State<_ThreadPane> {
  final _focus = FocusNode();
  bool _atBottom = true;
  MsgMessage? _reply;
  int _lastCount = 0;

  /// 已经出现过的消息：历史消息直接显示，只有新到的才做入场动画。
  final Set<String> _seen = {};

  /// 本帧需要播放入场动画的消息 id。
  final Set<String> _entering = {};

  @override
  void initState() {
    super.initState();
    _lastCount = widget.messages.length;
    _seen.addAll(widget.messages.map((m) => m.id));
    widget.scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToBottom());
  }

  @override
  void didUpdateWidget(covariant _ThreadPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scroll != widget.scroll) {
      oldWidget.scroll.removeListener(_onScroll);
      widget.scroll.addListener(_onScroll);
    }
    final count = widget.messages.length;
    if (count != _lastCount) {
      _lastCount = count;
      if (_atBottom) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _animateToBottom());
      }
    }
    // 只把这一批新到的标成入场；滚出屏幕再滚回来不重播。
    for (final message in widget.messages) {
      if (_seen.add(message.id)) _entering.add(message.id);
    }
    if (_entering.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _entering.clear());
    }
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_onScroll);
    _focus.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!widget.scroll.hasClients) return;
    final position = widget.scroll.position;
    final bottom = position.maxScrollExtent - position.pixels < 80;
    if (bottom != _atBottom) setState(() => _atBottom = bottom);
    // 仅在「真的滚得动」且靠近顶部时自动上翻；短列表点按钮即可。
    if (widget.hasMoreOlder &&
        !widget.loadingOlder &&
        !widget.loading &&
        position.maxScrollExtent > 0 &&
        position.pixels < 72) {
      widget.onLoadOlder();
    }
  }

  void _jumpToBottom() {
    if (!widget.scroll.hasClients) return;
    widget.scroll.jumpTo(widget.scroll.position.maxScrollExtent);
  }

  void _animateToBottom() {
    if (!widget.scroll.hasClients) return;
    widget.scroll.animateTo(
      widget.scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _submit() {
    if (widget.sending) return;
    final quote = _reply?.displayText;
    setState(() => _reply = null);
    widget.onSend(replyQuote: quote);
    _focus.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    _submit();
    return KeyEventResult.handled;
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conversation = widget.conversation;
    if (conversation == null) {
      return Stack(
        children: [
          Center(
            child: Text(
              '选择左侧一个会话',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (widget.showWindowControls && useCustomWindowControls)
            const Positioned(
              top: 0,
              right: 0,
              child: WindowControls(padding: EdgeInsets.zero),
            ),
        ],
      );
    }
    final caps = widget.platform?.capabilities ?? const MessageCapabilities();
    final names = <String, String>{
      for (final member in widget.members) member.id: member.name,
    };
    final avatars = <String, String?>{
      for (final member in widget.members) member.id: member.avatar,
    };
    final messages = widget.messages;

    return Column(
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(color: Colors.transparent),
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  if (widget.onBack != null)
                    GestureDetector(
                      onTap: widget.onBack,
                      child: const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: Icon(Icons.arrow_back, size: 20),
                      ),
                    ),
                  _PersonAvatar(
                    name: conversation.name,
                    url: conversation.avatar,
                    baseUrl: widget.baseUrl,
                    token: widget.token,
                    group: conversation.isGroup,
                    size: 34,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          conversation.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          conversation.isGroup
                              ? '群聊${widget.members.isEmpty ? '' : ' · ${widget.members.length} 人'}'
                              : '单聊',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (caps.members)
                    IconButton(
                      tooltip: '成员',
                      onPressed: widget.onMembers,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.people_outline, size: 20),
                    ),
                  Builder(
                    builder: (context) => IconButton(
                      tooltip: '管理',
                      onPressed: () => _openMenu(context),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.more_horiz,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (widget.showWindowControls && useCustomWindowControls)
                    const WindowControls(padding: EdgeInsets.zero),
                ],
              ),
            ),
          ),
        ),
        Divider(height: 1, color: theme.colorScheme.outlineVariant),
        Expanded(
          child: Stack(
            children: [
              Container(
                color: hasImageBackdrop(context)
                    ? Colors.transparent
                    : theme.colorScheme.surfaceContainerLowest,
                child: widget.loading && messages.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : messages.isEmpty
                    ? Center(
                        child: Text(
                          widget.error ?? '还没有消息',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: widget.scroll,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        // +1：顶部「加载更旧」占位；ListView.builder 本身只建可视区。
                        itemCount: messages.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return SizedBox(
                              height: 36,
                              child: Center(
                                child: widget.loadingOlder
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : widget.hasMoreOlder
                                    ? TextButton(
                                        onPressed: widget.onLoadOlder,
                                        child: Text(
                                          '加载更早消息',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color:
                                                    theme.colorScheme.outline,
                                              ),
                                        ),
                                      )
                                    : Text(
                                        '没有更早的消息了',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: theme.colorScheme.outline,
                                            ),
                                      ),
                              ),
                            );
                          }
                          final message = messages[index - 1];
                          final previous = index == 1
                              ? null
                              : messages[index - 2];
                          final showDate =
                              previous == null ||
                              !_sameDay(previous.at, message.at);
                          if (message.isNotice) {
                            return Column(
                              key: ValueKey(message.id),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (showDate) _DateSeparator(at: message.at),
                                _NoticeLine(
                                  key: ValueKey('notice-${message.id}'),
                                  text: message.noticeText,
                                ),
                              ],
                            );
                          }
                          final mine = widget.isMine(message);
                          final sameSender =
                              previous != null &&
                              !previous.isNotice &&
                              previous.senderId == message.senderId &&
                              message.timestampMs - previous.timestampMs <
                                  120000;
                          final name = message.senderName.isNotEmpty
                              ? message.senderName
                              : names[message.senderId] ?? '';
                          final showTail =
                              previous == null ||
                              previous.isNotice ||
                              widget.isMine(previous) != mine;
                          // TG：连续同发送者只在第一条旁、贴气泡左上角显示头像。
                          final showAvatar =
                              !mine && conversation.isGroup && !sameSender;
                          return _BubbleIn(
                            key: ValueKey('bubble-${message.id}'),
                            animate: _entering.contains(message.id),
                            mine: mine,
                            child: Column(
                              key: ValueKey(message.id),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (showDate) _DateSeparator(at: message.at),
                                _Bubble(
                                  message: message,
                                  mine: mine,
                                  sender: name,
                                  avatarUrl: avatars[message.senderId],
                                  showAvatar: showAvatar,
                                  reserveAvatarSlot:
                                      !mine && conversation.isGroup,
                                  showSender:
                                      !mine &&
                                      conversation.isGroup &&
                                      !sameSender,
                                  showTail: showTail,
                                  baseUrl: widget.baseUrl,
                                  token: widget.token,
                                  state: widget.stateOf(message),
                                  canRecall: caps.recall && mine,
                                  onAction: (action) =>
                                      _bubbleAction(message, action),
                                  onRecall: () => widget.onRecall(message),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              if (!_atBottom && messages.isNotEmpty)
                Positioned(
                  right: 20,
                  bottom: 12,
                  child: _ScrollToBottom(onTap: _animateToBottom),
                ),
            ],
          ),
        ),
        if (widget.error != null && messages.isNotEmpty)
          Container(
            width: double.infinity,
            color: theme.colorScheme.secondaryContainer,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              widget.error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        if (_reply != null)
          _ReplyBar(
            text: _reply!.displayText,
            fromMe: widget.isMine(_reply!),
            onClose: () => setState(() => _reply = null),
          ),
        if (caps.sendText && !conversation.disabled)
          _Composer(
            controller: widget.input,
            focus: _focus,
            onKey: _onKey,
            onSend: _submit,
            onEmoji: () => _pickEmoji(context),
            onAttach: () => _attach(context),
            sending: widget.sending,
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Text(
              conversation.disabled ? '该会话已停用' : '该平台暂不支持发送文本',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
      ],
    );
  }

  void _bubbleAction(MsgMessage message, String action) {
    switch (action) {
      case 'reply':
        setState(() => _reply = message);
        _focus.requestFocus();
      case 'copy':
        Clipboard.setData(ClipboardData(text: message.text));
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('已复制')));
    }
  }

  Future<void> _openMenu(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final position = box == null
        ? Offset.zero
        : box.localToGlobal(Offset(0, box.size.height + 4));
    final caps = widget.platform?.capabilities ?? const MessageCapabilities();
    await showAppMenu(context, position, [
      if (caps.renameConversation)
        AppMenuEntry(
          label: '重命名群聊',
          icon: Icons.drive_file_rename_outline,
          onSelected: () => widget.onManage('rename'),
        ),
      if (caps.addMembers)
        AppMenuEntry(
          label: '添加成员',
          icon: Icons.person_add_alt,
          onSelected: () => widget.onManage('add'),
        ),
      if (caps.removeMembers)
        AppMenuEntry(
          label: '移除成员',
          icon: Icons.person_remove,
          onSelected: () => widget.onManage('remove'),
        ),
      if (caps.dissolveConversation)
        AppMenuEntry(
          label: '解散群聊',
          icon: Icons.delete_outline,
          danger: true,
          onSelected: () => widget.onManage('dissolve'),
        ),
    ]);
  }

  Future<void> _pickEmoji(BuildContext context) async {
    const emojis = [
      '😀',
      '😂',
      '🥹',
      '😍',
      '😎',
      '🤔',
      '😴',
      '😭',
      '👍',
      '👏',
      '🙏',
      '💪',
      '🎉',
      '❤️',
      '🔥',
      '✅',
      '📚',
      '🚲',
      '☕️',
      '🌙',
      '⭐️',
      '💡',
      '📌',
      '🤝',
    ];
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final emoji in emojis)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => Navigator.of(context).pop(emoji),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(emoji, style: const TextStyle(fontSize: 22)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final selection = widget.input.selection;
    final text = widget.input.text;
    final offset = selection.isValid ? selection.start : text.length;
    widget.input.text =
        text.substring(0, offset) + picked + text.substring(offset);
    widget.input.selection = TextSelection.collapsed(
      offset: offset + picked.length,
    );
    _focus.requestFocus();
  }

  Future<void> _attach(BuildContext context) async {
    await showAppMenu(context, const Offset(360, 200), [
      AppMenuEntry(
        label: '图片',
        icon: Icons.image_outlined,
        onSelected: () => _mock('图片'),
      ),
      AppMenuEntry(
        label: '文件',
        icon: Icons.insert_drive_file_outlined,
        onSelected: () => _mock('文件'),
      ),
      AppMenuEntry(
        label: '位置',
        icon: Icons.place_outlined,
        onSelected: () => _mock('位置'),
      ),
    ]);
  }

  void _mock(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('演示：发送$what（未接后端）')));
  }
}

/// 只有看起来像 Markdown 的正文才走富文本；普通聊天仍用 Text。
///
/// 这样邮件里 `**主题**`、列表、表格能正常排版，又不会把聊天里随手打的
/// `*` / `#` 误当格式，也保住短气泡按文字收缩的布局。
bool _looksLikeMarkdown(String text) => RegExp(
  r'(\*\*[^*\n]+\*\*|```|^\s*#{1,6}\s|^\s*[-*+]\s|^\s*\d+\.\s'
  r'|\[[^\]]+\]\([^)]+\)|^\s*>\s|^\s*\|.*\|)',
  multiLine: true,
).hasMatch(text);

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.sender,
    required this.avatarUrl,
    required this.showAvatar,
    required this.reserveAvatarSlot,
    required this.showSender,
    required this.showTail,
    required this.baseUrl,
    required this.token,
    required this.state,
    required this.canRecall,
    required this.onAction,
    required this.onRecall,
  });

  final MsgMessage message;
  final bool mine;
  final String sender;
  final String? avatarUrl;

  /// TG：群聊对方消息才显示头像；单聊 / 自己的消息不显示。
  final bool showAvatar;

  /// 群聊对方连续消息占位，避免气泡左右跳动。
  final bool reserveAvatarSlot;
  final bool showSender;
  final bool showTail;
  final String baseUrl;
  final String token;
  final _MessageState state;
  final bool canRecall;
  final ValueChanged<String> onAction;
  final VoidCallback onRecall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const radius = Radius.circular(18);
    const tail = Radius.circular(4);
    const avatarSize = 34.0;
    final isMedia =
        message.media != null &&
        message.kind != 'text' &&
        message.kind != 'other';

    // IntrinsicWidth：气泡随文字收缩，避免短消息后面一大片空白。
    final bubble = IntrinsicWidth(
      // Listener 不进手势竞技场，右键菜单与划选可并存。
      child: Listener(
        onPointerDown: (event) {
          if (event.buttons & kSecondaryMouseButton != 0) {
            _menu(context, event.position);
          }
        },
        child: GestureDetector(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 480, minWidth: 52),
            // 多媒体消息不要气泡底色/内边距，直接展示内容。
            padding: isMedia
                ? EdgeInsets.zero
                : const EdgeInsets.fromLTRB(14, 9, 12, 7),
            decoration: isMedia
                ? null
                : BoxDecoration(
                    color: mine
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.only(
                      topLeft: radius,
                      topRight: radius,
                      bottomLeft: mine || !showTail ? radius : tail,
                      bottomRight: mine && showTail ? tail : radius,
                    ),
                  ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showSender && sender.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      sender,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                // 媒体优先：图片直接显示；音视频/文件显示图标 + 文件名。
                if (isMedia)
                  _MediaContent(
                    message: message,
                    baseUrl: baseUrl,
                    token: token,
                  )
                else
                  // SelectionArea + Text：可划选，又保住 IntrinsicWidth 短气泡收缩。
                  SelectionArea(
                    // 关掉系统划选菜单，右键走上面的 Listener → 应用菜单。
                    contextMenuBuilder: (context, state) =>
                        const SizedBox.shrink(),
                    child: _looksLikeMarkdown(message.displayText)
                        ? GptMarkdown(
                            message.displayText,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: mine
                                  ? theme.colorScheme.onPrimaryContainer
                                  : theme.colorScheme.onSurface,
                              height: 1.45,
                            ),
                            followLinkColor: true,
                            isStreaming: false,
                          )
                        : Text(
                            message.displayText,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: mine
                                  ? theme.colorScheme.onPrimaryContainer
                                  : theme.colorScheme.onSurface,
                              height: 1.45,
                            ),
                          ),
                  ),
                SizedBox(height: isMedia ? 4 : 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      _time(message.at),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isMedia || !mine
                            ? theme.colorScheme.outline
                            : theme.colorScheme.onPrimaryContainer.withValues(
                                alpha: 0.6,
                              ),
                      ),
                    ),
                    if (mine) ...[
                      const SizedBox(width: 4),
                      _Ticks(state: state),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: mine
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [bubble],
    );

    // TG：群聊对方消息左侧带头像（贴气泡左上角）；单聊/自己不带头像。
    final body = reserveAvatarSlot
        ? Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: avatarSize,
                height: avatarSize,
                child: showAvatar
                    ? Padding(
                        // 略下移对齐气泡顶圆角，视觉贴在左上角。
                        padding: const EdgeInsets.only(top: 2),
                        child: _PersonAvatar(
                          name: sender.isNotEmpty ? sender : '?',
                          url: avatarUrl,
                          baseUrl: baseUrl,
                          token: token,
                          size: avatarSize,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Flexible(child: column),
            ],
          )
        : column;

    return Padding(
      key: ValueKey('bubble-${message.id}'),
      padding: EdgeInsets.only(
        top: 2,
        bottom: 6,
        left: mine ? 64 : 0,
        right: mine ? 0 : (reserveAvatarSlot ? 40 : 56),
      ),
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: body,
      ),
    );
  }

  String _time(DateTime at) =>
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

  Future<void> _menu(BuildContext context, Offset position) async {
    await showAppMenu(context, position, [
      AppMenuEntry(
        label: '回复',
        icon: Icons.reply,
        onSelected: () => onAction('reply'),
      ),
      AppMenuEntry(
        label: '复制',
        icon: Icons.copy_outlined,
        onSelected: () => onAction('copy'),
      ),
      if (canRecall)
        AppMenuEntry(
          label: '撤回',
          icon: Icons.undo,
          danger: true,
          onSelected: onRecall,
        ),
    ]);
  }
}

class _Ticks extends StatelessWidget {
  const _Ticks({required this.state});

  final _MessageState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = state == _MessageState.read
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5);
    if (state == _MessageState.sending) {
      return SizedBox.square(
        dimension: 11,
        child: CircularProgressIndicator(strokeWidth: 1.3, color: color),
      );
    }
    return Icon(
      state == _MessageState.sent ? Icons.check : Icons.done_all,
      size: 13,
      color: color,
    );
  }
}

/// 系统提示 / 撤回：居中灰条，不走气泡。
/// 附件内容：图片走带鉴权的媒体接口，其它类型先显示文件名/占位。
class _MediaContent extends StatelessWidget {
  const _MediaContent({
    required this.message,
    required this.baseUrl,
    required this.token,
  });

  final MsgMessage message;
  final String baseUrl;
  final String token;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = message.media!;
    if (message.kind == 'image') {
      // id 里可能有 `@TGS#...`，media.url() 已做 URL 编码。
      return GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ImagePreviewPage(
              url: media.url(baseUrl),
              headers: {if (token.isNotEmpty) 'Authorization': 'Bearer $token'},
            ),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: AuthImage(
            url: media.url(baseUrl),
            headers: {if (token.isNotEmpty) 'Authorization': 'Bearer $token'},
            width: 280,
            fit: BoxFit.cover,
            placeholder: Container(
              width: 200,
              height: 120,
              color: theme.colorScheme.surfaceContainerHighest,
            ),
            errorBuilder: (_) => Container(
              width: 200,
              height: 120,
              color: theme.colorScheme.surfaceContainerHighest,
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    size: 22,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '图片加载失败',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final icon = switch (message.kind) {
      'audio' => Icons.audiotrack,
      'video' => Icons.videocam_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
    return GestureDetector(
      onTap: () => _openMedia(context),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  media.name.isEmpty ? message.displayText : media.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                if (media.size > 0)
                  Text(
                    _size(media.size),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openMedia(BuildContext context) async {
    final media = message.media!;
    final headers = {if (token.isNotEmpty) 'Authorization': 'Bearer $token'};
    // Office / PDF 直接在应用内预览；其它文件仍交给系统打开。
    if (isPreviewableDocument(media.name, media.mime)) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DocumentPreviewPage(
            url: media.url(baseUrl),
            name: media.name.isEmpty ? '文档预览' : media.name,
            headers: headers,
          ),
        ),
      );
      return;
    }
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(media.name.isEmpty ? '附件' : media.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('类型：${message.kind}  大小：${_size(media.size)}'),
            const SizedBox(height: 6),
            Text(
              '后端只提供带鉴权的下载地址，需要先下载到本地再打开。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('save'),
            child: const Text('保存到…'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('open'),
            child: const Text('下载并打开'),
          ),
        ],
      ),
    );
    if (action == null || !context.mounted) return;
    try {
      final bytes = await _fetch(headers);
      if (!context.mounted) return;
      if (action == 'save') {
        final location = await getSaveLocation(
          suggestedName: media.name.isEmpty ? 'attachment' : media.name,
        );
        if (location == null) return;
        await File(location.path).writeAsBytes(bytes, flush: true);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('已保存到 ${location.path}')));
      } else {
        final dir = await Directory.systemTemp.createTemp('gzspace_media');
        final name = media.name.isEmpty ? 'attachment' : media.name;
        final file = File('${dir.path}/$name');
        await file.writeAsBytes(bytes, flush: true);
        final ok = await launchUrl(
          Uri.file(file.path),
          mode: LaunchMode.externalApplication,
        );
        if (!ok && context.mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(content: Text('没有可用的打开方式')));
        }
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('下载失败：$error')));
    }
  }

  Future<Uint8List> _fetch(Map<String, String> headers) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(
        Uri.parse(message.media!.url(baseUrl)),
      );
      headers.forEach(request.headers.set);
      final response = await request.close();
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw 'HTTP ${response.statusCode}';
      }
      return await consolidateHttpClientResponseBytes(response);
    } finally {
      client.close(force: true);
    }
  }

  static String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _NoticeLine extends StatelessWidget {
  const _NoticeLine({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 与「今天 / 日期」分隔条同一套胶囊样式，不抢聊天气泡的视觉。
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ),
      ),
    );
  }
}

class _DateSeparator extends StatelessWidget {
  const _DateSeparator({required this.at});

  final DateTime at;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today =
        at.year == now.year && at.month == now.month && at.day == now.day;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            today ? '今天' : '${at.month} 月 ${at.day} 日',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _ScrollToBottom extends StatelessWidget {
  const _ScrollToBottom({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          shape: BoxShape.circle,
          border: Border.all(color: theme.colorScheme.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(
          Icons.arrow_downward,
          size: 16,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _ReplyBar extends StatelessWidget {
  const _ReplyBar({
    required this.text,
    required this.fromMe,
    required this.onClose,
  });

  final String text;
  final bool fromMe;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(color: theme.colorScheme.primary, width: 3),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fromMe ? '回复自己' : '回复对方',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 16),
          ),
        ],
      ),
    );
  }
}

/// 输入栏：表情 | 输入 | 附件 | 发送。
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.onKey,
    required this.onSend,
    required this.onEmoji,
    required this.onAttach,
    required this.sending,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final KeyEventResult Function(FocusNode, KeyEvent) onKey;
  final VoidCallback onSend;
  final VoidCallback onEmoji;
  final VoidCallback onAttach;
  final bool sending;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Center(
        child: ListenableBuilder(
          listenable: Listenable.merge([focus, controller]),
          builder: (context, _) {
            final screen = MediaQuery.sizeOf(context).width;
            final narrow = screen < 880;
            final expanded =
                narrow || focus.hasFocus || controller.text.trim().isNotEmpty;
            final maxWidth = narrow ? screen - 32 : 760.0;
            final width = expanded ? maxWidth : maxWidth * 0.72;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: width,
              padding: const EdgeInsets.all(7),
              decoration: hasImageBackdrop(context)
                  ? null
                  : BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: focus.hasFocus
                            ? theme.colorScheme.outline.withValues(alpha: 0.32)
                            : Colors.transparent,
                      ),
                    ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _IconButton(
                    icon: Icons.emoji_emotions_outlined,
                    tooltip: '表情',
                    onTap: onEmoji,
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Focus(
                      onKeyEvent: onKey,
                      child: TextField(
                        controller: controller,
                        focusNode: focus,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.newline,
                        style: theme.textTheme.bodyMedium,
                        decoration: InputDecoration(
                          hintText: '发消息…',
                          border: InputBorder.none,
                          isCollapsed: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 8,
                          ),
                          hintStyle: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                  _IconButton(
                    icon: Icons.attach_file,
                    tooltip: '附件',
                    onTap: onAttach,
                  ),
                  const SizedBox(width: 6),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, value, _) => _SendButton(
                      // 空内容时仍可点，由 _send 拦截；避免 enterText 后未 pump 测不到。
                      enabled: !sending,
                      filled: value.text.trim().isNotEmpty,
                      onTap: onSend,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: SizedBox(
          width: 36,
          height: 40,
          child: Icon(
            icon,
            size: 21,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _SendButton extends StatefulWidget {
  const _SendButton({
    required this.enabled,
    required this.filled,
    required this.onTap,
  });

  final bool enabled;
  final bool filled;
  final VoidCallback onTap;

  @override
  State<_SendButton> createState() => _SendButtonState();
}

class _SendButtonState extends State<_SendButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = widget.enabled;
    final filled = widget.filled;
    return GestureDetector(
      onTap: enabled ? widget.onTap : null,
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      child: AnimatedScale(
        scale: _pressed ? 0.9 : 1,
        duration: const Duration(milliseconds: 110),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: filled
                ? theme.colorScheme.onSurface
                : theme.colorScheme.surfaceContainerHighest,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.send_rounded,
            size: 17,
            color: filled
                ? theme.colorScheme.surface
                : theme.colorScheme.outline,
          ),
        ),
      ),
    );
  }
}

/// 头像：有 URL 用网络图；失败/缺失时群用图标、个人用首字母。
///
/// 学习通图床走 Ru41 `/api/v1/messages/avatar` 代理（带 Bearer）。
class _PersonAvatar extends StatelessWidget {
  const _PersonAvatar({
    required this.name,
    this.url,
    this.baseUrl = '',
    this.token = '',
    this.group = false,
    this.size = 38,
  });

  final String name;
  final String? url;
  final String baseUrl;
  final String token;
  final bool group;
  final double size;

  String get _initial =>
      name.trim().isEmpty ? '?' : name.trim().substring(0, 1);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = group
        ? theme.colorScheme.secondaryContainer
        : theme.colorScheme.primaryContainer;
    final fg = group
        ? theme.colorScheme.onSecondaryContainer
        : theme.colorScheme.onPrimaryContainer;
    final fallback = group
        ? Icon(Icons.groups_2_outlined, size: size * 0.5, color: fg)
        : Text(
            _initial,
            style: theme.textTheme.titleSmall?.copyWith(color: fg),
          );
    final resolved = resolveMessageAvatar(url, baseUrl: baseUrl, token: token);
    if (resolved.url.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: fallback,
      );
    }
    final px = (size * 2).round().clamp(32, 128);
    return ClipOval(
      child: AuthImage(
        url: resolved.url,
        headers: resolved.headers,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: px,
        cacheHeight: px,
        placeholder: Container(
          width: size,
          height: size,
          color: bg,
          alignment: Alignment.center,
          child: fallback,
        ),
        errorBuilder: (_) => Container(
          width: size,
          height: size,
          color: bg,
          alignment: Alignment.center,
          child: fallback,
        ),
      ),
    );
  }
}

/// 找人选择器：后端聚合搜索（id / 真名 / 微信昵称），300ms debounce。
class _PeoplePicker extends StatefulWidget {
  const _PeoplePicker({
    required this.transport,
    required this.platform,
    required this.baseUrl,
    required this.token,
  });

  final Ru41Transport transport;
  final MessagePlatform platform;
  final String baseUrl;
  final String token;

  @override
  State<_PeoplePicker> createState() => _PeoplePickerState();
}

class _PeoplePickerState extends State<_PeoplePicker> {
  final _input = TextEditingController();
  Timer? _debounce;
  List<MessagePerson> _results = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(value));
  }

  Future<void> _search(String query) async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await widget.transport.call('messages.people', {
        'q': query.trim(),
        'platform': widget.platform.id,
      });
      final list = [
        for (final item in (raw as List?) ?? const [])
          if (item is Map<String, dynamic>) MessagePerson.fromJson(item),
      ];
      if (!mounted) return;
      setState(() => _results = list);
    } on TransportException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.code == 'network' ? '网络超时' : error.code;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Row(
        children: [
          const Text('找人'),
          const Spacer(),
          Text(
            widget.platform.name,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        height: 430,
        child: Column(
          children: [
            TextField(
              key: const ValueKey('people-search'),
              controller: _input,
              autofocus: true,
              onChanged: _onChanged,
              decoration: InputDecoration(
                isDense: true,
                hintText: '搜 id / 真名 / 微信昵称',
                prefixIcon: const Icon(Icons.search, size: 18),
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            Expanded(
              child: _results.isEmpty && !_loading
                  ? Center(
                      child: Text(
                        '没找到',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (context, index) {
                        final person = _results[index];
                        return ListTile(
                          dense: true,
                          leading: _PersonAvatar(
                            name: person.name,
                            url: person.avatar,
                            baseUrl: widget.baseUrl,
                            token: widget.token,
                            size: 34,
                          ),
                          title: Text(person.displayName),
                          subtitle: Text(
                            [
                              if (person.direct) '可私聊',
                              if (person.sources.isNotEmpty)
                                '${person.sources.length} 个共同群',
                              if (person.id.isNotEmpty) person.id,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => Navigator.of(context).pop(person),
                        );
                      },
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
      ],
    );
  }
}
