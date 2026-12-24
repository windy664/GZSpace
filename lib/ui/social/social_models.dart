/// 社交聊天的演示数据模型（纯前端 demo，未接后端）。
library;

enum MessageState { sending, sent, delivered, read }

class SocialMessage {
  SocialMessage({
    required this.id,
    required this.text,
    required this.fromMe,
    required this.at,
    this.state = MessageState.read,
    this.replyTo,
    this.reaction,
  });

  final String id;
  final String text;
  final bool fromMe;
  final DateTime at;
  MessageState state;

  /// 引用回复的摘要（TG 的 reply）。
  String? replyTo;

  /// 表情回应（TG 的 reaction）。
  String? reaction;
}

class SocialContact {
  SocialContact({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.messages,
    this.online = false,
    this.unread = 0,
    this.group = false,
  });

  final String id;
  final String name;

  /// 列表里的最后一条预览（为空时用最后一条消息）。
  final String subtitle;
  final List<SocialMessage> messages;
  final bool online;
  int unread;
  final bool group;

  String get initial => name.trim().isEmpty ? '?' : name.trim().substring(0, 1);
}

List<SocialContact> demoContacts() {
  final now = DateTime.now();
  return [
    SocialContact(
      id: 'wang',
      name: '王小明',
      subtitle: '',
      online: true,
      unread: 2,
      messages: [
        SocialMessage(
          id: 'w1',
          text: '明天的课你去吗？',
          fromMe: false,
          at: now.subtract(const Duration(minutes: 42)),
        ),
        SocialMessage(
          id: 'w2',
          text: '去，顺便把实验报告交了',
          fromMe: true,
          at: now.subtract(const Duration(minutes: 40)),
        ),
        SocialMessage(
          id: 'w3',
          text: '好，那 8:50 在楼下等你 🚲',
          fromMe: false,
          at: now.subtract(const Duration(minutes: 3)),
        ),
      ],
    ),
    SocialContact(
      id: 'group',
      name: '数据库课程设计',
      subtitle: '',
      group: true,
      messages: [
        SocialMessage(
          id: 'g1',
          text: '分工我整理好了，大家看一下',
          fromMe: false,
          at: now.subtract(const Duration(hours: 3)),
        ),
        SocialMessage(
          id: 'g2',
          text: '收到，我今晚把 ER 图补完',
          fromMe: true,
          at: now.subtract(const Duration(hours: 2, minutes: 30)),
        ),
      ],
    ),
    SocialContact(
      id: 'li',
      name: '李老师',
      subtitle: '',
      online: false,
      messages: [
        SocialMessage(
          id: 'l1',
          text: '实验报告周五前提交到平台即可',
          fromMe: false,
          at: now.subtract(const Duration(days: 1, hours: 2)),
        ),
      ],
    ),
  ];
}
