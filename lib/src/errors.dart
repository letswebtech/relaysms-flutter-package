/// Stable error codes returned by the RelaySMS API.
abstract final class RelaySmsErrorCodes {
  static const String invalidRequest = 'INVALID_REQUEST';
  static const String unauthorized = 'UNAUTHORIZED';
  static const String accountDisabled = 'ACCOUNT_DISABLED';
  static const String featureDisabled = 'FEATURE_DISABLED';
  static const String notFound = 'NOT_FOUND';
  static const String noActiveDevice = 'NO_ACTIVE_DEVICE';
  static const String rateLimited = 'RATE_LIMITED';
  static const String quotaExceeded = 'QUOTA_EXCEEDED';
  static const String templateNotFound = 'TEMPLATE_NOT_FOUND';
  static const String gatewayTimeout = 'GATEWAY_TIMEOUT';
  static const String duplicateRequest = 'DUPLICATE_REQUEST';

  /// The device token limit was reached.
  static const String deviceLimit = 'DEVICE_LIMIT';

  /// The request did not reach the server.
  static const String networkError = 'NETWORK_ERROR';

  /// The client stopped waiting for a reply.
  static const String timeout = 'TIMEOUT';

  /// The server answered with a body that is not a RelaySMS response.
  static const String unexpectedResponse = 'UNEXPECTED_RESPONSE';
}

/// An error from the RelaySMS API or from the client itself.
///
/// Compare [code] with the constants in [RelaySmsErrorCodes].
class RelaySmsException implements Exception {
  RelaySmsException(this.code, this.message, {this.statusCode});

  /// Stable machine code, for example `QUOTA_EXCEEDED`.
  final String code;

  /// Human message from the server.
  final String message;

  /// HTTP status, or null when the request failed before a reply.
  final int? statusCode;

  @override
  String toString() {
    final status = statusCode == null ? '' : ' (HTTP $statusCode)';
    return 'RelaySmsException($code$status): $message';
  }
}
