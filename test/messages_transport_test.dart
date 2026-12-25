import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:gzspace/core/http_transport.dart';

void main() {
  test('消息接口路径/参数映射（platform、conversation、message）', () async {
    final seen = <String>[];
    final bodies = <String>[];
    final client = MockClient((request) async {
      seen.add('${request.method} ${request.url.path}?${request.url.query}');
      bodies.add(request.body);
      return http.Response(
        '[]',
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

    await transport.call('messages.platforms');
    await transport.call('messages.conversations', {'platform': 'chaoxing'});
    await transport.call('messages.members', {
      'platform': 'chaoxing',
      'conversation_id': 'c 1',
    });
    await transport.call('messages.history', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'limit': 50,
    });
    await transport.call('messages.history', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'before_id': 'h1',
      'limit': 50,
    });
    await transport.call('messages.history', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'days': 1,
      'limit': 50,
    });
    await transport.call('messages.send', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'text': '你好',
    });
    await transport.call('messages.recall', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'message_id': 'm/1',
    });
    await transport.call('messages.create', {
      'platform': 'chaoxing',
      'name': '自建测试群',
    });
    await transport.call('messages.rename', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'name': '新名字',
    });
    await transport.call('messages.dissolve', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
    });
    await transport.call('messages.addMembers', {
      'platform': 'zhihuishu',
      'conversation_id': 'z1',
      'member_ids': ['a', 'b'],
    });
    await transport.call('messages.removeMember', {
      'platform': 'zhihuishu',
      'conversation_id': 'z1',
      'member_id': 'a',
    });

    expect(seen[0], contains('/api/v1/messages/platforms'));
    expect(seen[1], contains('/api/v1/messages/chaoxing/conversations'));
    expect(
      seen[2],
      contains('/api/v1/messages/chaoxing/conversations/c%201/members'),
    );
    expect(seen[3], contains('limit=50'));
    expect(seen[3].contains('days='), isFalse);
    expect(seen[4], contains('before_id=h1'));
    expect(seen[4], contains('limit=50'));
    expect(seen[5], contains('days=1'));
    expect(seen[5], contains('limit=50'));
    expect(seen[6], contains('/conversations/c1/messages'));
    expect(jsonDecode(bodies[6]), {'text': '你好'});
    expect(seen[7], contains('/messages/m%2F1/recall'));
    expect(seen[8], contains('/api/v1/messages/chaoxing/conversations'));
    expect(jsonDecode(bodies[8]), {'name': '自建测试群'});
    expect(seen[9], contains('/conversations/c1/rename'));
    expect(jsonDecode(bodies[9]), {'name': '新名字'});
    expect(seen[10], contains('/conversations/c1/dissolve'));
    expect(seen[11], contains('/zhihuishu/conversations/z1/members/add'));
    expect(jsonDecode(bodies[11]), {
      'member_ids': ['a', 'b'],
    });
    expect(seen[12], contains('/zhihuishu/conversations/z1/members/remove'));
    expect(jsonDecode(bodies[12]), {'member_id': 'a'});
  });
}
