// 桌面单实例判据：第二个实例不能抢到主实例，且要唤醒第一个。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gzspace/platform/single_instance.dart';

/// 找一个空闲端口：绑 0 拿端口后立刻释放，再交给被测对象。
Future<int> freePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

void main() {
  test('第二个实例抢不到主实例，并唤醒第一个', () async {
    final port = await freePort();
    final primary = SingleInstance(port: port);
    expect(await primary.acquire(), isTrue);
    expect(primary.isPrimary, isTrue);

    final activated = primary.activations.first;
    final secondary = SingleInstance(port: port);
    expect(await secondary.acquire(), isFalse);
    expect(secondary.isPrimary, isFalse);

    await activated.timeout(const Duration(seconds: 2));
    await primary.dispose();
    await secondary.dispose();
  });

  test('主实例退出后端口释放，可以重新成为主实例', () async {
    final port = await freePort();
    final first = SingleInstance(port: port);
    expect(await first.acquire(), isTrue);
    await first.dispose();

    final again = SingleInstance(port: port);
    expect(await again.acquire(), isTrue);
    await again.dispose();
  });

  test('激活事件在没人监听时也不会丢（窗口未 ready 的情况）', () async {
    final port = await freePort();
    final primary = SingleInstance(port: port);
    expect(await primary.acquire(), isTrue);

    final secondary = SingleInstance(port: port);
    expect(await secondary.acquire(), isFalse);
    // 故意晚一点再监听：缓冲应保留事件。
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await primary.activations.first.timeout(const Duration(seconds: 2));

    await primary.dispose();
    await secondary.dispose();
  });
}
