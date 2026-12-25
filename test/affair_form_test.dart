import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/affairs/affair_form_page.dart';

class _Fake implements Ru41Transport {
  final calls = <String, List<Map<String, dynamic>?>>{};
  Map<String, dynamic>? reply;

  @override
  String get label => 'fake';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    calls.putIfAbsent(method, () => []).add(params);
    return reply ?? {'ok': true, 'message': '申请已提交'};
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

AffairFormSchema _schema() => AffairFormSchema.fromJson({
  'title': '二级学院代申请政审',
  'description': '请如实填写',
  'fields': [
    {'key': 'name', 'label': '姓名', 'type': 'text', 'required': true},
    {'key': 'reason', 'label': '申请理由', 'type': 'textarea', 'required': true},
    {
      'key': 'kind',
      'label': '类型',
      'type': 'select',
      'options': [
        {'value': 'a', 'label': '在读'},
        {'value': 'b', 'label': '往届'},
      ],
    },
    {'key': 'agree', 'label': '承诺', 'type': 'checkbox', 'required': true},
    {'key': 'date', 'label': '日期', 'type': 'date'},
  ],
});

void main() {
  testWidgets('必填校验、原生控件与提交载荷', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final transport = _Fake();
    final controller = AppController(transport);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AffairFormPage(
          controller: controller,
          cardId: 'evt-1',
          schema: _schema(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('二级学院代申请政审'), findsOneWidget);
    expect(find.text('请如实填写'), findsOneWidget);
    expect(find.text('在读'), findsOneWidget); // select 默认值

    // 空提交 → 必填提示
    await tester.tap(find.byKey(const ValueKey('affair-submit')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('必填'), findsNWidgets(2)); // 姓名 + 理由

    // 填两个必填 + 勾承诺
    await tester.enterText(find.byKey(const ValueKey('affair-name')), '张三');
    tester
            .widget<TextField>(find.byKey(const ValueKey('affair-reason')))
            .controller!
            .text =
        '参加政审';
    await tester.ensureVisible(find.byKey(const ValueKey('affair-agree')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('affair-agree')));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.ensureVisible(find.byKey(const ValueKey('affair-submit')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('affair-submit')));
    await tester.pump(const Duration(milliseconds: 300));

    final call = transport.calls['affairs.submit']!.single!;
    expect(call['id'], 'evt-1');
    final values = call['values'] as Map<String, dynamic>;
    expect(values['name'], '张三');
    expect(values['reason'], '参加政审');
    expect(values['kind'], 'a');
    expect(values['agree'], true);
    expect(find.text('申请已提交'), findsWidgets);
  });

  testWidgets('后端返回字段错误时标在对应字段上', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final transport = _Fake()
      ..reply = {
        'ok': false,
        'errors': {'name': '学号不在籍'},
      };
    final controller = AppController(transport);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AffairFormPage(
          controller: controller,
          cardId: 'evt-2',
          schema: _schema(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(find.byKey(const ValueKey('affair-name')), '张三');
    await tester.enterText(find.byKey(const ValueKey('affair-reason')), '理由');
    await tester.ensureVisible(find.byKey(const ValueKey('affair-agree')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('affair-agree')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.ensureVisible(find.byKey(const ValueKey('affair-submit')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('affair-submit')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('学号不在籍'), findsOneWidget);
  });
}
