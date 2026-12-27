import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:gzspace/core/http_transport.dart';

void main() {
  test('附件上传走 multipart/form-data，带 field_key 与 Bearer', () async {
    final dir = await Directory.systemTemp.createTemp('gzspace_upload');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/材料.pdf');
    await file.writeAsBytes([1, 2, 3, 4]);

    late http.Request seen;
    final client = MockClient((request) async {
      seen = request;
      return http.Response(
        '{"ok":true,"attachment_id":"att_9","name":"材料.pdf","size":4}',
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final transport = HttpTransport(
      baseUrl: 'http://127.0.0.1:4141',
      token: 'x' * 24,
      client: client,
    );
    addTearDown(transport.dispose);

    final result = await transport.uploadAffairAttachment(
      affairId: 'ev t/1',
      fieldKey: '__file_file1',
      filePath: file.path,
      fileName: '材料.pdf',
    );

    expect(seen.method, 'POST');
    expect(seen.url.path, '/api/v1/affairs/ev%20t%2F1/attachments');
    expect(seen.headers['authorization'], 'Bearer ${'x' * 24}');
    expect(seen.headers['content-type'], contains('multipart/form-data'));
    expect(seen.body, contains('name="field_key"'));
    expect(seen.body, contains('__file_file1'));
    expect(seen.body, contains('filename="材料.pdf"'));
    expect(result['attachment_id'], 'att_9');
  });

  test('附件上传的 4xx 转成 TransportException', () async {
    final dir = await Directory.systemTemp.createTemp('gzspace_upload_err');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/a.pdf');
    await file.writeAsBytes([1]);

    final client = MockClient(
      (request) async => http.Response(
        '{"error":{"code":"upload_too_large","message":"文件超过 10MB","retryable":false}}',
        413,
        headers: {'content-type': 'application/json'},
      ),
    );
    final transport = HttpTransport(
      baseUrl: 'http://127.0.0.1:4141',
      client: client,
    );
    addTearDown(transport.dispose);

    await expectLater(
      transport.uploadAffairAttachment(
        affairId: '1',
        fieldKey: '__file_file1',
        filePath: file.path,
        fileName: 'a.pdf',
      ),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'text',
          contains('upload_too_large'),
        ),
      ),
    );
  });
}
