import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/local_store.dart';
import 'package:gzspace/core/models.dart';

void main() {
  test('对话与身份可以往返持久化', () async {
    final dir = await Directory.systemTemp.createTemp('gzspace-store-');
    addTearDown(() => dir.delete(recursive: true));

    final store = LocalStore(root: dir);
    final turns = [
      ChatTurn(role: ChatRole.user, text: '今天有什么', at: 1),
      ChatTurn(
        role: ChatRole.assistant,
        text: '三件事',
        at: 2,
        taskId: 42,
        status: TaskStatus.succeeded,
      ),
    ];
    await store.saveChat(turns);
    await store.saveProfile(
      const UserProfile(
        name: '温迪',
        studentId: '2023123456',
        avatarUrl: 'https://image.zhihuishu.com/a.jpg',
      ),
    );

    final loaded = await store.loadChat();
    expect(loaded, hasLength(2));
    expect(loaded.first.role, ChatRole.user);
    expect(loaded.last.taskId, 42);
    expect(loaded.last.status, TaskStatus.succeeded);

    final profile = await store.loadProfile();
    expect(profile?.name, '温迪');
    expect(profile?.studentId, '2023123456');
    expect(profile?.avatarUrl, 'https://image.zhihuishu.com/a.jpg');
  });

  test('空文件名或损坏 JSON 不抛异常', () async {
    final dir = await Directory.systemTemp.createTemp('gzspace-store-');
    addTearDown(() => dir.delete(recursive: true));
    await File('${dir.path}/chat.json').writeAsString('{oops');
    final store = LocalStore(root: dir);
    expect(await store.loadChat(), isEmpty);
    expect(await store.loadProfile(), isNull);
  });
}
