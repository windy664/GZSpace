import 'package:flutter_test/flutter_test.dart';
import 'package:gzspace/core/avatar_proxy.dart';

void main() {
  test('学习通白名单域名走代理并带 Authorization', () {
    const raw =
        'https://photo.chaoxing.com/p/473292060_120?flag=1&psize=120_120c&ext=jpg&t=1';
    final resolved = resolveMessageAvatar(
      raw,
      baseUrl: 'http://192.168.50.1:4141/',
      token: 'secret',
    );
    expect(
      resolved.url,
      startsWith('http://192.168.50.1:4141/api/v1/messages/avatar?'),
    );
    expect(Uri.parse(resolved.url).queryParameters['url'], raw);
    expect(resolved.headers, {'Authorization': 'Bearer secret'});
    expect(needsChaoxingAvatarProxy(raw), isTrue);
  });

  test('智慧树直连，不代理', () {
    const raw = 'https://image.zhihuishu.com/zhs/user/weixin/202609/abc.jpg';
    final resolved = resolveMessageAvatar(
      raw,
      baseUrl: 'http://192.168.50.1:4141',
      token: 'secret',
    );
    expect(resolved.url, raw);
    expect(resolved.headers, isNull);
    expect(needsChaoxingAvatarProxy(raw), isFalse);
  });

  test('cldisk 也走代理', () {
    expect(
      needsChaoxingAvatarProxy(
        'https://p.cldisk.com/star3/120_120c/fd255762f9ab2a14a0974b7d99b4513e.jpg',
      ),
      isTrue,
    );
  });
}
