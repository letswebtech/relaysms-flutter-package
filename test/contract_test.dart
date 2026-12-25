import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:relaysms/relaysms.dart';
import 'package:test/test.dart';

/// Contract check against the live OpenAPI document.
///
/// Skipped by default because it needs the network. Run it before a release:
///   RELAYSMS_LIVE=1 dart test test/contract_test.dart
void main() {
  final live = Platform.environment['RELAYSMS_LIVE'] == '1';
  final baseUrl = Platform.environment['RELAYSMS_BASE_URL'] ?? defaultBaseUrl;

  test(
    'package paths and fields match the live OpenAPI document',
    () async {
      final response = await http.get(Uri.parse('$baseUrl/openapi.json'));
      expect(response.statusCode, 200, reason: 'GET $baseUrl/openapi.json');

      final spec = jsonDecode(response.body) as Map<String, dynamic>;
      final paths = (spec['paths'] as Map<String, dynamic>).keys.toSet();
      for (final path in [
        '/v1/messages',
        '/v1/messages/{id}',
        '/v1/me',
        '/health'
      ]) {
        expect(paths, contains(path), reason: 'OpenAPI path $path is missing');
      }

      final schemas = (spec['components'] as Map<String, dynamic>)['schemas']
          as Map<String, dynamic>;

      final messageFields = ((schemas['Message']
              as Map<String, dynamic>)['properties'] as Map<String, dynamic>)
          .keys
          .toSet();
      for (final field in [
        'id',
        'status',
        'to',
        'segments',
        'device_id',
        'error_code',
        'created_at',
        'sent_at',
        'delivered_at',
        'failed_at',
        'duplicate',
      ]) {
        expect(messageFields, contains(field),
            reason: 'Message.$field is missing');
      }
      const knownStatuses = {
        'queued',
        'sent',
        'delivered',
        'failed',
        'expired'
      };
      final openApiStatuses =
          (((schemas['Message'] as Map<String, dynamic>)['properties']
                  as Map<String, dynamic>)['status']
              as Map<String, dynamic>)['enum'] as List<dynamic>;
      expect(openApiStatuses.toSet(), knownStatuses);

      final sendFields = ((schemas['SendMessage']
              as Map<String, dynamic>)['properties'] as Map<String, dynamic>)
          .keys
          .toSet();
      for (final field in ['to', 'template', 'message', 'variables', 'async']) {
        expect(sendFields, contains(field),
            reason: 'SendMessage.$field is missing');
      }

      final accountFields = ((schemas['Account']
              as Map<String, dynamic>)['properties'] as Map<String, dynamic>)
          .keys
          .toSet();
      for (final field in ['id', 'email', 'plan', 'devices', 'limits']) {
        expect(accountFields, contains(field),
            reason: 'Account.$field is missing');
      }
    },
    skip:
        live ? false : 'Set RELAYSMS_LIVE=1 to check against the live service.',
  );
}
