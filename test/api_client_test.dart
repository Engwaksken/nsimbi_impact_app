import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/api/api_client.dart';

import 'fakes.dart';

void main() {
  late FakeBackend backend;
  late ApiClient api;

  setUp(() {
    backend = FakeBackend();
    api = ApiClient(endpoint: Uri.parse('https://test.invalid/api.php'), post: backend.post);
  });

  test('sends the action in the JSON body and the bearer token', () async {
    backend.handlers['whoami'] = (_) => FakeBackend.ok({'id': 1});
    api.token = 'abc';
    final res = await api.call('whoami', {'x': 1});
    expect(res['data'], {'id': 1});
    final req = backend.requests.single;
    expect(req.body, {'x': 1, 'action': 'whoami'});
    expect(req.headers['Authorization'], 'Bearer abc');
  });

  test('no Authorization header when signed out', () async {
    backend.handlers['login'] = (_) => FakeBackend.ok({});
    await api.call('login');
    expect(backend.requests.single.headers.containsKey('Authorization'), isFalse);
  });

  test('a body action cannot be overridden by the caller', () async {
    backend.handlers['whoami'] = (_) => FakeBackend.ok({});
    await api.call('whoami', {'action': 'officer_get_plan'});
    expect(backend.requests.single.action, 'whoami');
  });

  test('422 becomes ApiException with field errors', () async {
    backend.handlers['officer_add_travel_log'] = (_) => FakeBackend.json(422, {
          'status': 'error',
          'message': 'Please check the highlighted fields.',
          'code': 'validation',
          'errors': {'amount': 'Enter the amount', 'destination': 'Enter where you went.'},
        });
    await expectLater(
      api.call('officer_add_travel_log'),
      throwsA(isA<ApiException>()
          .having((e) => e.isValidation, 'isValidation', true)
          .having((e) => e.fieldErrors['amount'], 'amount error', 'Enter the amount')
          .having((e) => e.message, 'message', 'Please check the highlighted fields.')),
    );
  });

  test('409 keeps the data (existing plan id)', () async {
    backend.handlers['officer_save_plan'] = (_) => FakeBackend.json(409, {'status': 'error', 'message': 'You already have a plan', 'code': 'conflict', 'data': {'plan_id': 7}});
    await expectLater(
      api.call('officer_save_plan'),
      throwsA(isA<ApiException>().having((e) => e.isConflict, 'conflict', true).having((e) => e.data?['plan_id'], 'plan_id', 7)),
    );
  });

  test('401 and 403 are recognised', () async {
    backend.handlers['a'] = (_) => FakeBackend.json(401, {'status': 'error', 'message': 'Invalid or expired token'});
    backend.handlers['b'] = (_) => FakeBackend.json(403, {'status': 'error', 'message': 'This account cannot use this feature.'});
    await expectLater(api.call('a'), throwsA(isA<ApiException>().having((e) => e.isUnauthorized, '401', true)));
    await expectLater(api.call('b'), throwsA(isA<ApiException>().having((e) => e.isForbidden, '403', true)));
  });

  test('a 200 with status error is still an error', () async {
    backend.handlers['x'] = (_) => FakeBackend.json(200, {'status': 'error', 'message': 'Nope'});
    await expectLater(api.call('x'), throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Nope')));
  });

  test('an unreadable server answer is a clear error', () async {
    backend.handlers['x'] = (_) => const RawResponse(500, '<html>Fatal error</html>');
    await expectLater(api.call('x'), throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('server'))));
  });

  test('no connection becomes NetworkException', () async {
    backend.offline = true;
    await expectLater(api.call('whoami'), throwsA(isA<NetworkException>()));
  });

  test('a slow server becomes NetworkException', () async {
    final slow = ApiClient(
      endpoint: Uri.parse('https://test.invalid/api.php'),
      timeout: const Duration(milliseconds: 10),
      post: (u, h, b) => Completer<RawResponse>().future,
    );
    await expectLater(slow.call('whoami'), throwsA(isA<NetworkException>()));
  });

  test('a TLS failure becomes NetworkException', () async {
    final bad = ApiClient(endpoint: Uri.parse('https://test.invalid/api.php'), post: (u, h, b) => throw const HandshakeException('bad cert'));
    await expectLater(bad.call('whoami'), throwsA(isA<NetworkException>()));
  });

  test('numbers may arrive as strings or numbers', () {
    expect(asInt('5000'), 5000);
    expect(asInt(5000.0), 5000);
    expect(asInt(null, 3), 3);
    expect(asIntOrNull(''), isNull);
    expect(asString(100), '100');
  });
}
