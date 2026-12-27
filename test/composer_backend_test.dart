import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/models.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/chat_view.dart';

class _Noop implements Ru41Transport {
  @override
  String get label => 'noop';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async =>
      null;
  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('底座芯片可以从菜单切换', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(id: 'c1', updatedAt: 1, turns: []),
    );
    controller.selectConversation('c1');
    controller.backends = const [
      BackendInfo(id: 'codex', name: 'codex'),
      BackendInfo(id: 'pi', name: 'pi', model: 'intern/Sage-S2.1-Flash'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // 没选择时优先展示能报出模型的底座（pi），而不是「默认模型」。
    expect(controller.activeBackend, 'pi');
    await tester.tap(find.text('intern/Sage-S2.1-Flash'));
    await tester.pumpAndSettle();

    // 打开后：芯片 + 菜单项各一个。
    expect(find.text('intern/Sage-S2.1-Flash'), findsNWidgets(2));
    // 没报出模型的底座（codex）不占菜单位。
    expect(find.text('codex'), findsNothing);
    await tester.tap(find.text('intern/Sage-S2.1-Flash').last);
    await tester.pumpAndSettle();

    expect(controller.activeBackend, 'pi');
    expect(controller.activeModelLabel, 'intern/Sage-S2.1-Flash');
  });

  test('每个会话记住自己的模型选择', () {
    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.addAll([
      Conversation(id: 'c1', updatedAt: 1, turns: []),
      Conversation(id: 'c2', updatedAt: 2, turns: []),
    ]);
    controller.selectConversation('c1');
    controller.selectBackend('pi', model: 'polymas/polymas');
    expect(controller.activeModelLabel, 'polymas/polymas');

    controller.selectConversation('c2');
    expect(controller.selectedBackend, isNull);
    expect(controller.selectedModel, isNull);

    controller.selectConversation('c1');
    expect(controller.selectedBackend, 'pi');
    expect(controller.selectedModel, 'polymas/polymas');
  });

  testWidgets('底座上报 models 时逐个列出并记住选择', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(id: 'c1', updatedAt: 1, turns: []),
    );
    controller.selectConversation('c1');
    controller.backends = const [
      BackendInfo(
        id: 'pi',
        name: 'pi',
        model: 'intern/Sage-S2.1-Flash',
        models: ['intern/Sage-S2.1-Flash', 'polymas/polymas'],
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(controller.activeModelLabel, 'intern/Sage-S2.1-Flash');
    await tester.tap(find.text('intern/Sage-S2.1-Flash').first);
    await tester.pumpAndSettle();
    expect(find.text('polymas/polymas'), findsOneWidget);

    await tester.tap(find.text('polymas/polymas'));
    await tester.pumpAndSettle();
    expect(controller.selectedBackend, 'pi');
    expect(controller.selectedModel, 'polymas/polymas');
    expect(controller.activeModelLabel, 'polymas/polymas');
  });

  testWidgets('打开模型菜单会重新拉取后端模型', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final transport = _Backends();
    final controller = AppController(transport);
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(id: 'c1', updatedAt: 1, turns: []),
    );
    controller.selectConversation('c1');
    controller.backends = const [
      BackendInfo(
        id: 'pi',
        name: 'pi',
        model: 'old/model',
        models: ['old/model'],
      ),
    ];
    transport.payload = [
      {
        'id': 'pi',
        'model': 'new/model',
        'models': ['new/model'],
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('old/model').first);
    await tester.pumpAndSettle();

    expect(find.text('new/model'), findsNWidgets(2));
    expect(find.text('old/model'), findsNothing);
  });
}

class _Backends implements Ru41Transport {
  List<dynamic> payload = const [];

  @override
  String get label => 'backends';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    if (method == 'backends.list') return payload;
    return null;
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}
