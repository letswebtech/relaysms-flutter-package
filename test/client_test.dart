import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:relaysms/relaysms.dart';
import 'package:test/test.dart';

const _key = 'rsms_live_test_key_1234567890abcdef';

Map<String, dynamic> _messageJson({
  String status = 'sent',
  bool duplicate = false,
  String? errorCode,
}) {
  return {
    'id': 'msg_1',
    'status': status,
    'to': '+919876543210',
    'segments': 1,
    'device_id': 'dev_1',
    'error_code': errorCode,
    'created_at': '2026-12-23T10:00:00.000Z',
    'sent_at': status == 'sent' ? '2026-12-23T10:00:01.000Z' : null,
    'delivered_at': null,
    'failed_at': null,
    'duplicate': duplicate,
  };
}

http.Response _json(Object body, {int status = 200}) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );
}

void main() {
  group('constructor', () {
    test('rejects an empty API key', () {
      expect(() => RelaySmsClient(apiKey: '  '), throwsArgumentError);
    });

    test('rejects an API key with spaces', () {
      expect(() => RelaySmsClient(apiKey: 'rsms live'), throwsArgumentError);
    });

    test('trims a trailing slash from the base URL', () {
      final client =
          RelaySmsClient(apiKey: _key, baseUrl: 'https://relaysms.in/');
      expect(client.baseUrl, 'https://relaysms.in');
    });

    test('rejects a base URL without a scheme', () {
      expect(() => RelaySmsClient(apiKey: _key, baseUrl: 'relaysms.in'),
          throwsArgumentError);
    });
  });

  group('sendMessage', () {
    test('posts a free-text message with auth and returns a typed Message',
        () async {
      late http.Request seen;
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient((request) async {
          seen = request;
          return _json(_messageJson());
        }),
      );

      final message =
          await client.sendMessage(to: ' +919876543210 ', message: ' Hello ');

      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'https://relaysms.in/v1/messages');
      expect(seen.headers['authorization'], 'Bearer $_key');
      expect(seen.headers['content-type'], startsWith('application/json'));
      expect(seen.headers.containsKey('idempotency-key'), isFalse);

      expect(
          jsonDecode(seen.body), {'to': '+919876543210', 'message': 'Hello'});

      expect(message.id, 'msg_1');
      expect(message.status, MessageStatus.sent);
      expect(message.to, '+919876543210');
      expect(message.segments, 1);
      expect(message.deviceId, 'dev_1');
      expect(message.duplicate, isFalse);
      expect(message.isFinal, isTrue);
      expect(message.createdAt.toUtc().toIso8601String(),
          '2026-12-23T10:00:00.000Z');
      expect(message.sentAt, isNotNull);
      expect(message.deliveredAt, isNull);
    });

    test('sends a template with variables and an Idempotency-Key', () async {
      late http.Request seen;
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient((request) async {
          seen = request;
          return _json(_messageJson(duplicate: true), status: 202);
        }),
      );

      final message = await client.sendMessage(
        to: '+919876543210',
        template: 'otp_login',
        variables: {'code': '4281'},
        async: true,
        idempotencyKey: 'order-42',
      );

      expect(seen.headers['idempotency-key'], 'order-42');
      expect(jsonDecode(seen.body), {
        'to': '+919876543210',
        'template': 'otp_login',
        'variables': {'code': '4281'},
        'async': true,
      });
      expect(message.status, MessageStatus.sent);
      expect(message.duplicate, isTrue);
    });

    test('sendOtp uses the otp_login template with the code variable',
        () async {
      late http.Request seen;
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient((request) async {
          seen = request;
          return _json(_messageJson(status: 'queued'), status: 202);
        }),
      );

      final message = await client.sendOtp(
          to: '+919876543210', code: ' 4281 ', async: true);

      expect(jsonDecode(seen.body), {
        'to': '+919876543210',
        'template': 'otp_login',
        'variables': {'code': '4281'},
        'async': true,
      });
      expect(message.status, MessageStatus.queued);
      expect(message.isFinal, isFalse);
    });

    test('rejects an empty recipient, no body, and an empty code', () {
      final client = RelaySmsClient(
          apiKey: _key, httpClient: MockClient((_) async => _json({})));
      expect(() => client.sendMessage(to: ' ', message: 'hi'),
          throwsArgumentError);
      expect(
          () => client.sendMessage(to: '+919876543210'), throwsArgumentError);
      expect(() => client.sendOtp(to: '+919876543210', code: ' '),
          throwsArgumentError);
    });
  });

  group('errors', () {
    test('maps an error body to RelaySmsException with the stable code',
        () async {
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient((_) async => _json({
              'error': {
                'code': 'NO_ACTIVE_DEVICE',
                'message': 'No active relay device. Pair a phone first.',
              },
            }, status: 409)),
      );

      await expectLater(
        client.sendMessage(to: '+919876543210', message: 'hi'),
        throwsA(
          isA<RelaySmsException>()
              .having((e) => e.code, 'code', RelaySmsErrorCodes.noActiveDevice)
              .having((e) => e.statusCode, 'statusCode', 409)
              .having((e) => e.message, 'message', contains('Pair a phone')),
        ),
      );
    });

    test('maps GATEWAY_TIMEOUT from a sync send', () async {
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient((_) async => _json({
              'error': {
                'code': 'GATEWAY_TIMEOUT',
                'message': 'The phone did not pick the message up in time.'
              },
            }, status: 504)),
      );

      await expectLater(
        client.sendMessage(to: '+919876543210', message: 'hi'),
        throwsA(isA<RelaySmsException>()
            .having((e) => e.code, 'code', RelaySmsErrorCodes.gatewayTimeout)),
      );
    });

    test('maps a non-JSON error body', () async {
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient(
            (_) async => http.Response('<html>bad gateway</html>', 502)),
      );

      await expectLater(
        client.sendMessage(to: '+919876543210', message: 'hi'),
        throwsA(isA<RelaySmsException>()
            .having(
                (e) => e.code, 'code', RelaySmsErrorCodes.unexpectedResponse)
            .having((e) => e.statusCode, 'statusCode', 502)),
      );
    });

    test('maps a network failure to NETWORK_ERROR', () async {
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient(
            (_) async => throw http.ClientException('Connection refused')),
      );

      await expectLater(
        client.sendMessage(to: '+919876543210', message: 'hi'),
        throwsA(isA<RelaySmsException>()
            .having((e) => e.code, 'code', RelaySmsErrorCodes.networkError)
            .having((e) => e.statusCode, 'statusCode', isNull)),
      );
    });

    test('maps a slow server to TIMEOUT', () async {
      final client = RelaySmsClient(
        apiKey: _key,
        timeout: const Duration(milliseconds: 50),
        httpClient: MockClient((_) async {
          await Future<void>.delayed(const Duration(seconds: 2));
          return _json(_messageJson());
        }),
      );

      await expectLater(
        client.sendMessage(to: '+919876543210', message: 'hi'),
        throwsA(isA<RelaySmsException>()
            .having((e) => e.code, 'code', RelaySmsErrorCodes.timeout)),
      );
    });
  });

  group('getMessage and waitFor', () {
    test('encodes the message id in the path', () async {
      late http.Request seen;
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient((request) async {
          seen = request;
          return _json(_messageJson(status: 'delivered'));
        }),
      );

      final message = await client.getMessage('msg/with space');

      expect(seen.method, 'GET');
      expect(seen.url.toString(),
          'https://relaysms.in/v1/messages/msg%2Fwith%20space');
      expect(message.status, MessageStatus.delivered);
    });

    test('waitFor polls until the message is final', () async {
      var calls = 0;
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient((_) async {
          calls++;
          return _json(
              _messageJson(status: calls < 3 ? 'queued' : 'delivered'));
        }),
      );

      final message = await client.waitFor(
        'msg_1',
        timeout: const Duration(seconds: 5),
        interval: const Duration(milliseconds: 1),
      );

      expect(calls, 3);
      expect(message.status, MessageStatus.delivered);
    });

    test('waitFor throws GATEWAY_TIMEOUT when the message stays queued',
        () async {
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient(
            (_) async => _json(_messageJson(status: 'queued'), status: 202)),
      );

      await expectLater(
        client.waitFor(
          'msg_1',
          timeout: const Duration(milliseconds: 20),
          interval: const Duration(milliseconds: 5),
        ),
        throwsA(isA<RelaySmsException>()
            .having((e) => e.code, 'code', RelaySmsErrorCodes.gatewayTimeout)),
      );
    });
  });

  group('me and health', () {
    test('me parses account, devices and limits', () async {
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient((request) async {
          expect(request.url.path, '/v1/me');
          expect(request.headers['authorization'], 'Bearer $_key');
          return _json({
            'id': 'usr_1',
            'email': 'dev@example.com',
            'plan': 'free',
            'devices': [
              {
                'id': 'dev_1',
                'name': 'Pixel 8',
                'phone': '+919876543210',
                'last_seen_at': '2026-12-23T09:55:00.000Z',
              },
            ],
            'limits': {
              'sms_per_device_per_day': 100,
              'sms_per_account_per_day': 500,
              'templates': 20,
            },
          });
        }),
      );

      final account = await client.me();

      expect(account.id, 'usr_1');
      expect(account.email, 'dev@example.com');
      expect(account.plan, 'free');
      expect(account.devices, hasLength(1));
      expect(account.devices.single.name, 'Pixel 8');
      expect(account.devices.single.lastSeenAt, isNotNull);
      expect(account.limits.smsPerDevicePerDay, 100);
      expect(account.limits.smsPerAccountPerDay, 500);
      expect(account.limits.templates, 20);
    });

    test('health does not send the API key', () async {
      late http.Request seen;
      final client = RelaySmsClient(
        apiKey: _key,
        httpClient: MockClient((request) async {
          seen = request;
          return _json({'ok': true, 'uptime': 42});
        }),
      );

      final health = await client.health();

      expect(seen.url.path, '/health');
      expect(seen.headers.containsKey('authorization'), isFalse);
      expect(health.ok, isTrue);
      expect(health.uptime, 42);
    });
  });
}
