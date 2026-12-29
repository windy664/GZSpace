import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/http_transport.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/core/zhihuishu_login.dart';
import 'package:gzspace/ui/zhihuishu_login_dialog.dart';

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8'
    '/x8AAusB9Y9Zl9sAAAAASUVORK5CYII=';

class _Fake implements Ru41Transport {
  bool loggedIn = false;
  final polls = <ZhihuishuQrStatus>[];
  final calls = <String>[];

  @override
  String get label => 'fake';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    calls.add(method);
    switch (method) {
      case 'zhihuishu.login.status':
        return {
          'logged_in': loggedIn,
          'method': 'cookies',
          'checked_at': '2026-12-29T14:20:00+08:00',
        };
      case 'zhihuishu.login.qr':
        return {
          'session_id': 'qr_8f2c',
          'method': 'qrcode',
          'status': 'pending',
          'qr_link': 'https://t.g2s.cn/l8O5?token=x',
          'qr_image_base64': _png,
          'expires_at': DateTime.now()
              .add(const Duration(minutes: 3))
              .toIso8601String(),
        };
      case 'zhihuishu.login.qr.status':
        final status = polls.isEmpty
            ? ZhihuishuQrStatus.pending
            : polls.removeAt(0);
        if (status == ZhihuishuQrStatus.confirmed) loggedIn = true;
        return {
          'session_id': 'qr_8f2c',
          'status': status.name,
          'message': null,
          'outcome': null,
        };
      case 'zhihuishu.login.qr.cancel':
        return null;
    }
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

Future<AppController> _pumpTile(WidgetTester tester, _Fake fake) async {
  tester.view.physicalSize = const Size(1000, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(fake);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 420,
            child: ZhihuishuLoginTile(controller: controller),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return controller;
}

void main() {
  test('二维码状态解析', () {
    expect(ZhihuishuQrStatus.parse('scanned'), ZhihuishuQrStatus.scanned);
    expect(ZhihuishuQrStatus.parse('confirmed'), ZhihuishuQrStatus.confirmed);
    expect(ZhihuishuQrStatus.parse('???'), ZhihuishuQrStatus.unknown);
  });

  test('HTTP 路径与契约一致', () async {
    final seen = <String>[];
    final client = MockClient((request) async {
      seen.add('${request.method} ${request.url.path}');
      if (request.url.path.endsWith('/status')) {
        return http.Response(
          '{"logged_in":false,"method":"cookies","checked_at":null}',
          200,
        );
      }
      if (request.url.path.endsWith('/qr')) {
        return http.Response(
          '{"session_id":"qr_1","method":"qrcode","status":"pending",'
          '"qr_link":"https://t.g2s.cn/x","qr_image_base64":"$_png",'
          '"expires_at":"2026-12-29T14:23:00+08:00"}',
          201,
        );
      }
      if (request.url.path.endsWith('/cancel')) {
        return http.Response('', 204);
      }
      return http.Response(
        '{"session_id":"qr_1","status":"pending","message":null,"outcome":null}',
        200,
      );
    });
    final transport = HttpTransport(
      baseUrl: 'http://127.0.0.1:4141',
      client: client,
    );
    addTearDown(transport.dispose);
    final service = ZhihuishuLoginService(transport);

    await service.status();
    await service.start();
    await service.poll('qr_1');
    await service.cancel('qr_1');

    expect(seen, [
      'GET /api/v1/zhihuishu/login/status',
      'POST /api/v1/zhihuishu/login/qr',
      'GET /api/v1/zhihuishu/login/qr/qr_1',
      'POST /api/v1/zhihuishu/login/qr/qr_1/cancel',
    ]);
  });

  testWidgets('未登录时显示扫码入口，确认后关闭并刷新登录态', (tester) async {
    final fake = _Fake();
    fake.polls.addAll([ZhihuishuQrStatus.scanned, ZhihuishuQrStatus.confirmed]);
    await _pumpTile(tester, fake);

    expect(find.text('未登录 · cookies 需要续期'), findsOneWidget);
    await tester.tap(find.text('登录/续期'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('请用知到 App 扫码'), findsOneWidget);
    expect(find.textContaining('不要用浏览器打开下面的短链'), findsOneWidget);
    expect(find.textContaining('有效期剩余'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('已扫描，请在手机上确认'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('智慧树登录'), findsNothing);
    expect(find.text('已登录 · cookies'), findsOneWidget);
  });

  testWidgets('二维码过期时显示刷新按钮', (tester) async {
    final fake = _Fake();
    fake.polls.add(ZhihuishuQrStatus.expired);
    await _pumpTile(tester, fake);

    await tester.tap(find.text('登录/续期'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('二维码已失效'), findsOneWidget);
    expect(find.text('刷新二维码'), findsOneWidget);
  });

  testWidgets('已登录时直接提示有效', (tester) async {
    final fake = _Fake()..loggedIn = true;
    await _pumpTile(tester, fake);

    expect(find.text('已登录 · cookies'), findsOneWidget);
    await tester.tap(find.text('查看状态'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('智慧树已登录'), findsOneWidget);
    expect(find.textContaining('当前 cookies 有效'), findsOneWidget);

    await tester.tap(find.text('重新扫码'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('请用知到 App 扫码'), findsOneWidget);
  });
}
