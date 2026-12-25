/// Dart and Flutter client for the RelaySMS API.
///
/// Send OTP and transactional SMS through your own paired Android phone.
library;

export 'src/client.dart' show RelaySmsClient, defaultBaseUrl;
export 'src/errors.dart' show RelaySmsErrorCodes, RelaySmsException;
export 'src/models.dart'
    show Account, Device, Health, Limits, Message, MessageStatus;
