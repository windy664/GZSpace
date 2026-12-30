/// 聊天页磁盘缓存：会话列表 + 历史 + 成员 + 预览。
///
/// 打开聊天先读这里再静默联网刷新，避免每次白屏等待。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'messages_models.dart';

class MessagesDiskCache {
  MessagesDiskCache({this.root});

  final Directory? root;
  Timer? _debounce;

  Future<Directory> _dir() async {
    final base = root ?? await getApplicationSupportDirectory();
    if (!await base.exists()) await base.create(recursive: true);
    return base;
  }

  Future<File> _file() async =>
      File('${(await _dir()).path}/messages_cache.json');

  Future<MessagesCacheSnapshot?> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.isEmpty) return null;
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      return MessagesCacheSnapshot.fromJson(Map<String, dynamic>.from(json));
    } catch (_) {
      return null;
    }
  }

  /// 合并写入；短时间多次调用只落盘一次。
  void scheduleSave(MessagesCacheSnapshot snapshot) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      unawaited(_write(snapshot));
    });
  }

  Future<void> saveNow(MessagesCacheSnapshot snapshot) async {
    _debounce?.cancel();
    await _write(snapshot);
  }

  Future<void> _write(MessagesCacheSnapshot snapshot) async {
    try {
      final file = await _file();
      await file.writeAsString(jsonEncode(snapshot.toJson()), flush: true);
    } catch (_) {
      // 磁盘失败不影响聊天主流程。
    }
  }

  void dispose() {
    _debounce?.cancel();
  }
}

class MessagesCacheSnapshot {
  const MessagesCacheSnapshot({
    required this.platforms,
    required this.conversations,
    required this.histories,
    required this.members,
    required this.previews,
    required this.previewAtsMs,
    required this.hasMore,
    required this.nextBeforeIds,
    required this.selfIds,
    this.currentKey,
  });

  final List<MessagePlatform> platforms;
  final List<MessageConversation> conversations;
  final Map<String, List<MsgMessage>> histories;
  final Map<String, List<MessageMember>> members;
  final Map<String, String> previews;
  final Map<String, int> previewAtsMs;
  final Map<String, bool> hasMore;
  final Map<String, String?> nextBeforeIds;
  final Map<String, String> selfIds;
  final String? currentKey;

  Map<String, dynamic> toJson() => {
    // v2：丢弃 v1 的 self_ids —— 旧版会按头像认「我」，而平台默认头像
    // 是多人共用的公共图片，错认后会把别人的消息永久画成自己的。
    'v': 2,
    'saved_at': DateTime.now().millisecondsSinceEpoch,
    'platforms': platforms.map((e) => e.toJson()).toList(),
    'conversations': conversations.map((e) => e.toJson()).toList(),
    'histories': {
      for (final e in histories.entries)
        e.key: e.value.map((m) => m.toJson()).toList(),
    },
    'members': {
      for (final e in members.entries)
        e.key: e.value.map((m) => m.toJson()).toList(),
    },
    'previews': previews,
    'preview_ats': previewAtsMs,
    'has_more': hasMore,
    'next_before_ids': nextBeforeIds,
    'self_ids': selfIds,
    if (currentKey != null) 'current_key': currentKey,
  };

  factory MessagesCacheSnapshot.fromJson(Map<String, dynamic> json) {
    List<MsgMessage> parseMessages(dynamic raw) {
      if (raw is! List) return const [];
      return [
        for (final item in raw)
          if (item is Map<String, dynamic>)
            MsgMessage.fromJson(item)
          else if (item is Map)
            MsgMessage.fromJson(Map<String, dynamic>.from(item)),
      ];
    }

    List<MessageMember> parseMembers(dynamic raw) {
      if (raw is! List) return const [];
      return [
        for (final item in raw)
          if (item is Map<String, dynamic>)
            MessageMember.fromJson(item)
          else if (item is Map)
            MessageMember.fromJson(Map<String, dynamic>.from(item)),
      ];
    }

    Map<String, List<MsgMessage>> histories = {};
    final histRaw = json['histories'];
    if (histRaw is Map) {
      for (final e in histRaw.entries) {
        histories['${e.key}'] = parseMessages(e.value);
      }
    }

    Map<String, List<MessageMember>> members = {};
    final memRaw = json['members'];
    if (memRaw is Map) {
      for (final e in memRaw.entries) {
        members['${e.key}'] = parseMembers(e.value);
      }
    }

    Map<String, String> previews = {};
    final prevRaw = json['previews'];
    if (prevRaw is Map) {
      for (final e in prevRaw.entries) {
        previews['${e.key}'] = '${e.value}';
      }
    }

    Map<String, int> previewAts = {};
    final atRaw = json['preview_ats'];
    if (atRaw is Map) {
      for (final e in atRaw.entries) {
        final v = e.value;
        if (v is num) previewAts['${e.key}'] = v.toInt();
      }
    }

    Map<String, bool> hasMore = {};
    final moreRaw = json['has_more'];
    if (moreRaw is Map) {
      for (final e in moreRaw.entries) {
        hasMore['${e.key}'] = e.value == true;
      }
    }

    Map<String, String?> nextBefore = {};
    final nextRaw = json['next_before_ids'];
    if (nextRaw is Map) {
      for (final e in nextRaw.entries) {
        final v = e.value?.toString().trim();
        nextBefore['${e.key}'] = (v == null || v.isEmpty) ? null : v;
      }
    }

    Map<String, String> selfIds = {};
    final version = (json['v'] as num?)?.toInt() ?? 1;
    // v1 的 self_ids 可能来自旧版「按头像认自己」的错误推断：默认头像多人共用，
    // 错认后对方的每条消息都会显示在自己这一侧。旧缓存不再信任，交给现在
    // 的权威来源（智慧树 cookie nid / 发送响应）或唯一姓名重新推断。
    final selfRaw = version >= 2 ? json['self_ids'] : null;
    if (selfRaw is Map) {
      for (final e in selfRaw.entries) {
        selfIds['${e.key}'] = '${e.value}';
      }
    }

    final platforms = [
      for (final item in (json['platforms'] as List?) ?? const [])
        if (item is Map<String, dynamic>)
          MessagePlatform.fromJson(item)
        else if (item is Map)
          MessagePlatform.fromJson(Map<String, dynamic>.from(item)),
    ];
    final conversations = [
      for (final item in (json['conversations'] as List?) ?? const [])
        if (item is Map<String, dynamic>)
          MessageConversation.fromJson(item)
        else if (item is Map)
          MessageConversation.fromJson(Map<String, dynamic>.from(item)),
    ];

    return MessagesCacheSnapshot(
      platforms: platforms,
      conversations: conversations,
      histories: histories,
      members: members,
      previews: previews,
      previewAtsMs: previewAts,
      hasMore: hasMore,
      nextBeforeIds: nextBefore,
      selfIds: selfIds,
      currentKey: json['current_key']?.toString(),
    );
  }
}
