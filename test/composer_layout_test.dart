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

Future<AppController> _pump(
  WidgetTester tester, {
  bool sidebarCollapsed = false,
}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(_Noop());
  addTearDown(controller.dispose);
  controller.sidebarCollapsed = sidebarCollapsed;
  controller.backends = const [
    BackendInfo(
      id: 'pi',
      name: 'pi',
      model: 'intern/Sage-S2.1-Flash',
      models: ['intern/Sage-S2.1-Flash', 'polymas/polymas'],
      supportsAccessModes: true,
      accessModes: [
        AccessModeOption(id: 'read_only', label: '只读工具', native: 'tools=read'),
        AccessModeOption(id: 'standard', label: '标准工具', native: 'tools=all'),
      ],
    ),
  ];
  controller.conversations.add(Conversation(id: 'c1', updatedAt: 1, turns: []));
  controller.selectConversation('c1');
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: ChatView(controller: controller)),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('工作区/权限/模型在顶栏，输入区只剩加号和发送', (tester) async {
    await _pump(tester);

    expect(find.text('默认'), findsOneWidget);
    expect(find.text('权限'), findsOneWidget);
    expect(find.text('intern/Sage-S2.1-Flash'), findsOneWidget);
    expect(find.text('默认模型'), findsNothing);
    expect(find.byIcon(Icons.attach_file), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);
  });

  testWidgets('空输入框更窄，点进去后拉宽', (tester) async {
    await _pump(tester);
    final idle = tester.getSize(find.byKey(const ValueKey('composer')));

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    final focused = tester.getSize(find.byKey(const ValueKey('composer')));

    expect(idle.width, lessThan(500));
    expect(focused.width, greaterThan(idle.width + 150));
  });

  testWidgets('输入超过一行后输入框才变高', (tester) async {
    await _pump(tester);
    final before = tester
        .getSize(find.byKey(const ValueKey('composer')))
        .height;

    await tester.enterText(find.byType(TextField), '第一行\n第二行\n第三行');
    await tester.pumpAndSettle();
    final after = tester.getSize(find.byKey(const ValueKey('composer'))).height;

    expect(after, greaterThan(before + 20));
  });
  testWidgets('侧栏可见时顶栏不再重复收起按钮，收起后才出现展开入口', (tester) async {
    await _pump(tester);
    expect(find.byTooltip('收起侧栏'), findsNothing);
    expect(find.byTooltip('展开侧栏'), findsNothing);

    await _pump(tester, sidebarCollapsed: true);
    expect(find.byTooltip('展开侧栏'), findsOneWidget);
  });

  testWidgets('工作区名称只是展示，不弹下拉菜单', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('默认'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('app-menu')), findsNothing);
  });
}
