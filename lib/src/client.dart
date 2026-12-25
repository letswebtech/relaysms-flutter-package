import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'errors.dart';
import 'models.dart';

/// Default RelaySMS service address.
const String defaultBaseUrl = 'https://relaysms.in';

/// Client for the RelaySMS public API.
///
/// The API key belongs on your server. Do not put it in a mobile or web app
/// that end users can inspect: anyone who extracts it can spend your SMS quota
/// and read your message statuses.
class RelaySmsClient {
  RelaySmsClient({
    required String apiKey,
    String baseUrl = defaultBaseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 30),
  })  : _apiKey = _checkApiKey(apiKey),
        baseUrl = _normalizeBaseUrl(baseUrl),
        _http = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  final String _apiKey;
  final http.Client _http;
  final bool _ownsClient;

  /// Service address, without a trailing slash.
  final String baseUrl;

  /// Timeout for one HTTP request. Sync sends wait up to 20 seconds on the
  /// server, so keep this above 20 seconds.
  final Duration timeout;

  static String _checkApiKey(String apiKey) {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(apiKey, 'apiKey', 'An API key is required.');
    }
    if (trimmed.contains(' ')) {
      throw ArgumentError.value(apiKey, 'apiKey', 'The API key has spaces.');
    }
    return trimmed;
  }

  static String _normalizeBaseUrl(String baseUrl) {
    final trimmed = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) {
      throw ArgumentError.value(
          baseUrl, 'baseUrl', 'A server address is required.');
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError.value(
        baseUrl,
        'baseUrl',
        'Use a full address such as https://relaysms.in.',
      );
    }
    return trimmed;
  }

  Map<String, String> _headers({String? idempotencyKey}) {
    return {
      'authorization': 'Bearer $_apiKey',
      'accept': 'application/json',
      'user-agent': 'relaysms-dart/0.1.0',
      if (idempotencyKey != null) 'idempotency-key': idempotencyKey,
    };
  }

  /// Send one SMS.
  ///
  /// Give [to] and either [message] or [template]. With a [template], every
  /// `{{name}}` placeholder is filled from [variables]. An unfilled variable
  /// is an error and is never sent as literal text.
  ///
  /// Without [async] the server waits up to 20 seconds for the phone and
  /// returns a message with status `sent`, or throws `GATEWAY_TIMEOUT`. With
  /// [async] the server answers at once with status `queued`; use [waitFor]
  /// or a webhook to get the final status.
  ///
  /// Pass an [idempotencyKey] so a retried call does not send a second SMS.
  /// The server keeps the key for 24 hours.
  Future<Message> sendMessage({
    required String to,
    String? message,
    String? template,
    Map<String, Object?>? variables,
    bool async = false,
    String? idempotencyKey,
  }) async {
    final recipient = to.trim();
    if (recipient.isEmpty) {
      throw ArgumentError.value(
          to, 'to', 'A recipient phone number is required.');
    }
    final hasMessage = message != null && message.trim().isNotEmpty;
    final hasTemplate = template != null && template.trim().isNotEmpty;
    if (!hasMessage && !hasTemplate) {
      throw ArgumentError('Give a message or a template.');
    }
    if (idempotencyKey != null && idempotencyKey.trim().isEmpty) {
      throw ArgumentError.value(
        idempotencyKey,
        'idempotencyKey',
        'Use a non-empty key, or null.',
      );
    }

    final json = await _request(
      'POST',
      '/v1/messages',
      body: {
        'to': recipient,
        if (hasTemplate) 'template': template.trim(),
        if (hasMessage) 'message': message.trim(),
        if (variables != null && variables.isNotEmpty) 'variables': variables,
        if (async) 'async': true,
      },
      idempotencyKey: idempotencyKey?.trim(),
    );
    return Message.fromJson(json);
  }

  /// Send a one-time code with the `otp_login` template.
  ///
  /// This is a short helper over [sendMessage]. You still create and verify
  /// the code in your own system; RelaySMS only delivers the text.
  Future<Message> sendOtp({
    required String to,
    required String code,
    String template = 'otp_login',
    bool async = false,
    String? idempotencyKey,
  }) {
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(code, 'code', 'An OTP code is required.');
    }
    return sendMessage(
      to: to,
      template: template,
      variables: {'code': trimmed},
      async: async,
      idempotencyKey: idempotencyKey,
    );
  }

  /// Get the current status of one message.
  Future<Message> getMessage(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(id, 'id', 'A message id is required.');
    }
    final json =
        await _request('GET', '/v1/messages/${Uri.encodeComponent(trimmed)}');
    return Message.fromJson(json);
  }

  /// Wait until a message reaches a final status, or until [timeout] passes.
  ///
  /// Polls [getMessage] every [interval]. Use this after an async send. On
  /// timeout it throws `GATEWAY_TIMEOUT`.
  Future<Message> waitFor(
    String id, {
    Duration timeout = const Duration(seconds: 30),
    Duration interval = const Duration(seconds: 1),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final message = await getMessage(id);
      if (message.isFinal) return message;
      if (!DateTime.now().isBefore(deadline)) {
        throw RelaySmsException(
          RelaySmsErrorCodes.gatewayTimeout,
          'Message $id is still ${message.status.name} after '
          '${timeout.inSeconds} seconds.',
        );
      }
      await Future<void>.delayed(interval);
    }
  }

  /// Account details, paired devices and limits for this API key.
  Future<Account> me() async {
    final json = await _request('GET', '/v1/me');
    return Account.fromJson(json);
  }

  /// Check that the service is up.
  Future<Health> health() async {
    final json = await _request('GET', '/health', authenticated: false);
    return Health.fromJson(json);
  }

  /// Close the HTTP client, if this client created it.
  void close() {
    if (_ownsClient) _http.close();
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
    String? idempotencyKey,
    bool authenticated = true,
  }) async {
    final headers = _headers(idempotencyKey: idempotencyKey);
    if (body != null) headers['content-type'] = 'application/json';
    if (!authenticated) headers.remove('authorization');

    final uri = Uri.parse('$baseUrl$path');
    final request = http.Request(method, uri)..headers.addAll(headers);
    if (body != null) request.body = jsonEncode(body);

    final http.Response response;
    try {
      final streamed = await _http.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw RelaySmsException(
        RelaySmsErrorCodes.timeout,
        'The request to $uri did not finish in ${timeout.inSeconds} seconds.',
      );
    } on http.ClientException catch (error) {
      throw RelaySmsException(RelaySmsErrorCodes.networkError, error.message);
    }

    final Object? decoded;
    try {
      decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    } on FormatException {
      throw RelaySmsException(
        RelaySmsErrorCodes.unexpectedResponse,
        'The server returned a body that is not JSON.',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (decoded is Map<String, dynamic>) return decoded;
      throw RelaySmsException(
        RelaySmsErrorCodes.unexpectedResponse,
        'The server returned an unexpected body.',
        statusCode: response.statusCode,
      );
    }

    if (decoded is Map<String, dynamic>) {
      final error = decoded['error'];
      if (error is Map<String, dynamic>) {
        throw RelaySmsException(
          error['code'] as String? ?? RelaySmsErrorCodes.unexpectedResponse,
          error['message'] as String? ?? 'The request failed.',
          statusCode: response.statusCode,
        );
      }
    }
    throw RelaySmsException(
      RelaySmsErrorCodes.unexpectedResponse,
      'The server answered HTTP ${response.statusCode}.',
      statusCode: response.statusCode,
    );
  }
}
