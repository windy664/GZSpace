import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/models.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/chat_view.dart';

class _Recording implements Ru41Transport {
  final calls = <String, List<Map<String, dynamic>?>>{};

  @override
  String get label => 'rec';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    calls.putIfAbsent(method, () => []).add(params);
    if (method == 'tasks.enqueue') {
      return {'id': 1, 'backend': 'codex', 'status': 'queued', 'summary': null};
    }
    if (method == 'tasks.list') return const [];
    if (method == 'interactions.list') return const [];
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

void main() {
  testWidgets('后端声明了原生权限项才显示菜单，选中后随任务发送', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final transport = _Recording();
    final controller = AppController(transport);
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(id: 'c1', updatedAt: 1, turns: []),
    );
    controller.selectConversation('c1');
    controller.selectBackend('codex');
    controller.backends = const [
      BackendInfo(
        id: 'codex',
        name: 'codex',
        supportsAccessModes: true,
        accessModes: [
          AccessModeOption(
            id: 'read_only',
            label: '只读',
            native: 'sandbox=read-only',
          ),
          AccessModeOption(
            id: 'workspace_write',
            label: '可写工作区',
            native: 'sandbox=workspace-write',
          ),
        ],
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('权限'), findsOneWidget);
    await tester.tap(find.text('权限'));
    await tester.pumpAndSettle();
    expect(find.text('默认权限'), findsNothing);
    expect(find.text('只读'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.text('只读')));
    await tester.pumpAndSettle();
    expect(controller.selectedAccessMode, 'read_only');

    await controller.sendChat('测试权限');
    final params = transport.calls['tasks.enqueue']!.last!;
    expect(params['access_mode'], 'read_only');
  });

  testWidgets('pi 没有声明选项时不显示权限菜单', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_Recording());
    addTearDown(controller.dispose);
    controller.conversations.add(
      Conversation(id: 'c1', updatedAt: 1, turns: []),
    );
    controller.selectConversation('c1');
    controller.backends = const [
      BackendInfo(id: 'pi', name: 'pi', supportsAccessModes: false),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatView(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('默认权限'), findsNothing);
    expect(find.text('权限'), findsNothing);
  });
}
