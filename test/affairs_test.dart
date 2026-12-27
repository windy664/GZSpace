import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/affairs/affairs_page.dart';

class _NoAffairs implements Ru41Transport {
  @override
  String get label => 'fake';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    throw const TransportException('unknown_method', 'not implemented');
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

class _LiveAffairs implements Ru41Transport {
  final calls = <String, List<Map<String, dynamic>?>>{};

  @override
  String get label => 'live';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    calls.putIfAbsent(method, () => []).add(params);
    if (method == 'affairs.tabs') {
      return [
        {'id': 'bsdt', 'name': '办事大厅'},
        {'id': 'zzfw', 'name': '自助服务'},
      ];
    }
    if (method == 'affairs.list') {
      return {
        'total': 1,
        'items': [
          {
            'id': 'real-1',
            'name': '真实表单卡片',
            'department': '学生处',
            'tab': 'bsdt',
            'category': '一网通办类',
            'kind': 'form',
            'url': 'https://ehall.gzus.edu.cn/bpm/r?x=1',
            'heat': 92,
            'collected': false,
          },
        ],
      };
    }
    if (method == 'affairs.launch') {
      return {
        'url': 'https://ehall.gzus.edu.cn/shiro-cas?ticket=ST-1',
        'target': 'https://ehall.gzus.edu.cn/bpm/r?x=1',
        'expires_at': 1798180000,
      };
    }
    return const {};
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

class _SlowForm implements Ru41Transport {
  final form = Completer<dynamic>();

  @override
  String get label => 'slow';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    if (method == 'affairs.tabs') {
      return [
        {'id': 'bsdt', 'name': '办事大厅'},
      ];
    }
    if (method == 'affairs.list') {
      return {
        'total': 1,
        'items': [
          {
            'id': 'slow-1',
            'name': '慢表单',
            'department': '学生处',
            'tab': 'bsdt',
            'kind': 'form',
            'heat': 1,
            'collected': false,
          },
        ],
      };
    }
    if (method == 'affairs.form') return form.future;
    return const {};
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(_NoAffairs());
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(home: AffairsPage(controller: controller)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('办事页：分类、卡片与演示标记', (tester) async {
    await _pump(tester);

    expect(find.text('办事'), findsOneWidget);
    expect(find.text('演示数据'), findsOneWidget);
    for (final label in ['全部', '办事大厅', '应用中心', '学工事务']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('29'), findsOneWidget);
    expect(find.text('校园卡密码修改'), findsOneWidget);
    expect(find.text('表单'), findsWidgets);
    expect(find.text('链接'), findsWidgets);
  });

  testWidgets('切换页签只看该分类', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('应用中心'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('智慧树AI教学中心'), findsOneWidget);
    expect(find.text('校园卡密码修改'), findsNothing);

    await tester.tap(find.text('学工事务'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('勤工助学'), findsOneWidget);
    expect(find.text('智慧树AI教学中心'), findsNothing);
  });

  testWidgets('搜索按名称/部门过滤', (tester) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField), '政审');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('二级学院代申请政审'), findsOneWidget);
    expect(find.text('校园卡密码修改'), findsNothing);
  });

  testWidgets('后端上线后切真实数据：页签来自 affairs.tabs，列表取自 items', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final transport = _LiveAffairs();
    final controller = AppController(transport);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: AffairsPage(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // 不再显示演示角标
    expect(find.text('演示数据'), findsNothing);
    // 后端页签替换了兜底项
    expect(find.text('自助服务'), findsOneWidget);
    expect(find.text('办事大厅'), findsOneWidget);
    // 卡片来自 items
    expect(find.text('真实表单卡片'), findsOneWidget);
    expect(find.text('学生处'), findsOneWidget);
    // 请求参数：page/size，且未硬编码 tab
    final listCall = transport.calls['affairs.list']!.first!;
    expect(listCall['page'], 1);
    expect(listCall['size'], 500);
    expect(listCall.containsKey('tab'), isFalse);
    // 页签计数用 size=1 的总数请求补齐
    expect(
      transport.calls['affairs.list']!.any(
        (call) => call?['size'] == 1 && call?['tab'] == 'bsdt',
      ),
      isTrue,
    );
  });

  testWidgets('表单加载中显示转圈缓冲，加载完再进表单', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final transport = _SlowForm();
    final controller = AppController(transport);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: AffairsPage(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('慢表单'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('打开'));
    await tester.pump();

    expect(find.byKey(const ValueKey('affairs-launching')), findsOneWidget);
    expect(find.text('正在加载表单…'), findsOneWidget);

    transport.form.complete({
      'title': '表单已就绪',
      'fields': [
        {'key': 'a', 'label': '甲', 'type': 'text'},
      ],
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('affairs-launching')), findsNothing);
    expect(find.text('表单已就绪'), findsOneWidget);
  });

  testWidgets('点表单卡片说明传导链', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('校园卡密码修改'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('字段'), findsWidgets);
    expect(find.textContaining('不跳转网页'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('关闭'), findsNothing);
  });
}
