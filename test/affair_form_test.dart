import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/affairs/affair_form_page.dart';

class _UploadFake extends _Fake implements AttachmentUploader {
  final uploads = <Map<String, dynamic>>[];
  Map<String, dynamic>? uploadReply;
  Completer<Map<String, dynamic>>? pendingUpload;

  @override
  Future<Map<String, dynamic>> uploadAffairAttachment({
    required String affairId,
    required String fieldKey,
    required String filePath,
    required String fileName,
  }) async {
    uploads.add({
      'affairId': affairId,
      'fieldKey': fieldKey,
      'filePath': filePath,
      'fileName': fileName,
    });
    if (pendingUpload != null) return pendingUpload!.future;
    return uploadReply ??
        {'ok': true, 'attachment_id': 'att_1', 'name': fileName, 'size': 2048};
  }
}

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

AffairFormSchema _uploadSchema({bool required = true}) =>
    AffairFormSchema.fromJson({
      'title': '带附件的表单',
      'fields': [
        {'key': 'name', 'label': '姓名', 'type': 'text', 'required': true},
        {
          'key': '__file_file1',
          'label': '附件',
          'type': 'upload',
          'required': required,
          'accept': ['pdf', 'jpg'],
          'max_size': 1024 * 1024,
          'multiple': true,
        },
      ],
    });

void main() {
  test('upload 字段解析 accept / max_size / multiple', () {
    final field = AffairField.fromJson({
      'key': '__file_file1',
      'label': '附件',
      'type': 'upload',
      'required': true,
      'accept': ['.PDF', 'jpg'],
      'max_size': 2048,
      'multiple': false,
    });
    expect(field.type, AffairFieldType.upload);
    expect(field.accept, ['pdf', 'jpg']);
    expect(field.maxSize, 2048);
    expect(field.multiple, isFalse);
  });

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

  testWidgets('选择附件后上传，并把 attachment id 放进提交载荷', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final transport = _UploadFake();
    final controller = AppController(transport);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AffairFormPage(
          controller: controller,
          cardId: 'evt-9',
          schema: _uploadSchema(),
          pickFiles: (_) async => const [
            AffairPickedFile(name: '材料.pdf', path: '/tmp/材料.pdf', size: 2048),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(find.byKey(const ValueKey('affair-name')), '张三');
    await tester.ensureVisible(
      find.byKey(const ValueKey('affair-__file_file1-pick')),
    );
    await tester.tap(find.byKey(const ValueKey('affair-__file_file1-pick')));
    await tester.pumpAndSettle();

    expect(transport.uploads.single['affairId'], 'evt-9');
    expect(transport.uploads.single['fieldKey'], '__file_file1');
    expect(transport.uploads.single['fileName'], '材料.pdf');
    expect(find.text('材料.pdf'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('affair-submit')));
    await tester.tap(find.byKey(const ValueKey('affair-submit')));
    await tester.pumpAndSettle();

    final values =
        transport.calls['affairs.submit']!.single!['values']
            as Map<String, dynamic>;
    expect(values['__file_file1'], ['att_1']);
    expect(find.text('申请已提交'), findsWidgets);
  });

  testWidgets('必填附件为空时阻止提交', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final transport = _UploadFake();
    final controller = AppController(transport);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: AffairFormPage(
          controller: controller,
          cardId: 'evt-10',
          schema: _uploadSchema(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(find.byKey(const ValueKey('affair-name')), '张三');
    await tester.ensureVisible(find.byKey(const ValueKey('affair-submit')));
    await tester.tap(find.byKey(const ValueKey('affair-submit')));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('请上传附件'), findsOneWidget);
    expect(transport.calls['affairs.submit'], isNull);
  });

  testWidgets('附件类型不在 accept 内时不发起上传', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final transport = _UploadFake();
    final controller = AppController(transport);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: AffairFormPage(
          controller: controller,
          cardId: 'evt-11',
          schema: _uploadSchema(),
          pickFiles: (_) async => const [
            AffairPickedFile(name: '木马.exe', path: '/tmp/木马.exe', size: 10),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.ensureVisible(
      find.byKey(const ValueKey('affair-__file_file1-pick')),
    );
    await tester.tap(find.byKey(const ValueKey('affair-__file_file1-pick')));
    await tester.pumpAndSettle();

    expect(find.text('木马.exe 类型不支持'), findsOneWidget);
    expect(transport.uploads, isEmpty);
  });

  testWidgets('上传中显示转圈并禁用提交', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final transport = _UploadFake()..pendingUpload = Completer();
    final controller = AppController(transport);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: AffairFormPage(
          controller: controller,
          cardId: 'evt-12',
          schema: _uploadSchema(required: false),
          pickFiles: (_) async => const [
            AffairPickedFile(name: '材料.pdf', path: '/tmp/材料.pdf', size: 10),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.ensureVisible(
      find.byKey(const ValueKey('affair-__file_file1-pick')),
    );
    await tester.tap(find.byKey(const ValueKey('affair-__file_file1-pick')));
    await tester.pump();

    expect(find.text('上传中…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    final submit = tester.widget<FilledButton>(
      find.byKey(const ValueKey('affair-submit')),
    );
    expect(submit.onPressed, isNull);
    expect(find.text('附件上传中…'), findsOneWidget);

    transport.pendingUpload!.complete({
      'ok': true,
      'attachment_id': 'att_2',
      'name': '材料.pdf',
      'size': 10,
    });
    await tester.pumpAndSettle();
    expect(find.text('材料.pdf'), findsOneWidget);
    expect(find.text('上传中…'), findsNothing);
  });
}
