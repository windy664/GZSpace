import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/conversation_list.dart';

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
  testWidgets('搜索框可以过滤会话', (tester) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.addAll([
      Conversation(id: 'a', updatedAt: 2, turns: [], title: '期末复习'),
      Conversation(id: 'b', updatedAt: 1, turns: [], title: '电费充值'),
    ]);
    controller.selectConversation('a');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 280,
            height: 800,
            child: ConversationList(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('期末复习'), findsOneWidget);
    expect(find.text('电费充值'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.search).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '电费');
    await tester.pump();

    expect(find.text('期末复习'), findsNothing);
    expect(find.text('电费充值'), findsOneWidget);
  });

  test('重命名会话会持久化标题', () async {
    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(id: 'a', updatedAt: 1, turns: [], title: '旧标题'),
    );
    controller.renameConversation('a', '新标题');
    expect(controller.conversations.single.displayTitle, '新标题');
  });

  _pinGroup();

  test('默认工作区包含历史未归类会话', () {
    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.addAll([
      Conversation(id: 'unassigned', updatedAt: 2, turns: []),
      Conversation(
        id: 'default',
        updatedAt: 1,
        turns: [],
        workspaceId: 'default',
      ),
    ]);
    // 默认选中默认工作区：空串的历史数据也算在内
    expect(controller.workspaceId, 'default');
    expect(controller.visibleConversations, hasLength(2));
    // 只选默认工作区：空串的历史数据也要算进去
    controller.selectWorkspace('default');
    expect(controller.visibleConversations, hasLength(2));
  });

  test('删除工作区把会话退回未归类', () async {
    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.addWorkspace('课程');
    final workspaceId = controller.workspaces.last.id;
    controller.conversations.add(
      Conversation(id: 'c', updatedAt: 1, turns: [], workspaceId: workspaceId),
    );
    controller.deleteWorkspace(workspaceId);
    expect(controller.conversations.single.workspaceId, 'default');
    expect(
      controller.workspaces.any((item) => item.id == workspaceId),
      isFalse,
    );
  });
}

// 追加：置顶排序
void _pinGroup() {
  test('置顶会话排在前面', () {
    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.conversations.addAll([
      Conversation(id: 'old', updatedAt: 100, turns: []),
      Conversation(id: 'new', updatedAt: 200, turns: []),
    ]);
    controller.togglePin('old');
    expect(controller.visibleConversations.first.id, 'old');
    expect(controller.visibleConversations.first.pinned, isTrue);
  });
  testWidgets('顶部保留新对话并预留自动化/插件市场，不再有全部工作区', (tester) async {
    await _pumpSidebar(tester);

    expect(find.text('新对话'), findsOneWidget);
    expect(find.text('自动化'), findsOneWidget);
    expect(find.text('插件市场'), findsOneWidget);
    expect(find.text('工作区'), findsOneWidget);
    expect(find.text('全部工作区'), findsNothing);
    expect(find.text('新建工作区'), findsNothing);
  });

  testWidgets('工作区加号直接创建，并进入改名输入框', (tester) async {
    final controller = await _pumpSidebar(tester);
    final before = controller.workspaces.length;

    await tester.tap(find.byTooltip('新建工作区'));
    await tester.pumpAndSettle();

    expect(controller.workspaces, hasLength(before + 1));
    final created = controller.workspaces.last;
    expect(controller.workspaceId, created.id);
    expect(
      find.byKey(ValueKey('workspace-name-input-${created.id}')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(ValueKey('workspace-name-input-${created.id}')),
      '课程',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(controller.workspaces.last.name, '课程');
    expect(find.text('课程'), findsOneWidget);
    expect(
      find.byKey(ValueKey('workspace-name-input-${created.id}')),
      findsNothing,
    );
  });

  testWidgets('单击当前工作区名称变成输入框改名', (tester) async {
    final controller = await _pumpSidebar(tester);

    await tester.tap(find.byKey(const ValueKey('workspace-name-default')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('workspace-name-input-default')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('workspace-name-input-default')),
      '日常',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(controller.workspaces.first.name, '日常');
    expect(find.text('日常'), findsOneWidget);
  });

  testWidgets('工作区可折叠，折叠后会话隐藏', (tester) async {
    await _pumpSidebar(
      tester,
      conversations: [
        Conversation(id: 'a', updatedAt: 2, turns: [], title: '期末复习'),
      ],
    );
    expect(find.text('期末复习'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('workspace-toggle-default')));
    await tester.pumpAndSettle();
    expect(find.text('期末复习'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('workspace-toggle-default')));
    await tester.pumpAndSettle();
    expect(find.text('期末复习'), findsOneWidget);
  });

  testWidgets('工作区组标题也能整体折叠', (tester) async {
    await _pumpSidebar(
      tester,
      conversations: [
        Conversation(id: 'a', updatedAt: 2, turns: [], title: '期末复习'),
      ],
    );

    await tester.tap(find.byKey(const ValueKey('workspace-group-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('期末复习'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('workspace-group-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('期末复习'), findsOneWidget);
  });
}

Future<AppController> _pumpSidebar(
  WidgetTester tester, {
  List<Conversation> conversations = const [],
}) async {
  tester.view.physicalSize = const Size(1000, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(_Noop());
  addTearDown(controller.dispose);
  controller.conversations.addAll(conversations);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 280,
          height: 800,
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => ConversationList(controller: controller),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}
