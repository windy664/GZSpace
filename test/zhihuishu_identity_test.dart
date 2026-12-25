import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/zhihuishu_identity.dart';

void main() {
  test('从 AI-POLY-UINFO 解析智慧树头像与姓名', () async {
    final dir = await Directory.systemTemp.createTemp('gzspace-zhs-');
    addTearDown(() => dir.delete(recursive: true));
    final info = {
      'avatar': 'https://image.zhihuishu.com/me.jpg',
      'headPicUrl': 'https://image.zhihuishu.com/me.jpg',
      'realName': '蔡承峰',
      'userName': '蔡承峰',
      'nid': 'rHSwcfWYnt',
      'uuid': 'dDxN0yex',
    };
    final encoded = Uri.encodeComponent(jsonEncode(info));
    await File('${dir.path}/cookies.json')
        .writeAsString(jsonEncode({'AI-POLY-UINFO': encoded}));

    final identity = await loadZhihuishuIdentity(
      cookiePath: '${dir.path}/cookies.json',
    );
    expect(identity?.name, '蔡承峰');
    expect(identity?.avatarUrl, 'https://image.zhihuishu.com/me.jpg');
    expect(identity?.nid, 'rHSwcfWYnt');
  });

  test('cookie 缺失时返回 null', () async {
    final identity = await loadZhihuishuIdentity(
      cookiePath: '/tmp/gzspace-missing-cookies.json',
    );
    expect(identity, isNull);
  });
}
