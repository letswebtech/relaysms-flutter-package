/// Status of a message. The server can add new values later.
enum MessageStatus {
  queued,
  sent,
  delivered,
  failed,
  expired,
  unknown;

  static MessageStatus parse(Object? value) {
    return switch (value) {
      'queued' => MessageStatus.queued,
      'sent' => MessageStatus.sent,
      'delivered' => MessageStatus.delivered,
      'failed' => MessageStatus.failed,
      'expired' => MessageStatus.expired,
      _ => MessageStatus.unknown,
    };
  }
}

/// One SMS message on the account.
class Message {
  const Message({
    required this.id,
    required this.status,
    required this.to,
    required this.createdAt,
    this.segments = 1,
    this.deviceId,
    this.errorCode,
    this.sentAt,
    this.deliveredAt,
    this.failedAt,
    this.duplicate = false,
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'] as String,
      status: MessageStatus.parse(json['status']),
      to: json['to'] as String? ?? '',
      segments: (json['segments'] as num?)?.toInt() ?? 1,
      deviceId: json['device_id'] as String?,
      errorCode: json['error_code'] as String?,
      createdAt: _date(json['created_at']),
      sentAt: _optionalDate(json['sent_at']),
      deliveredAt: _optionalDate(json['delivered_at']),
      failedAt: _optionalDate(json['failed_at']),
      duplicate: json['duplicate'] as bool? ?? false,
    );
  }

  final String id;
  final MessageStatus status;

  /// Recipient in E.164 form.
  final String to;

  /// Number of SMS parts the message was split into.
  final int segments;
  final String? deviceId;
  final String? errorCode;
  final DateTime createdAt;
  final DateTime? sentAt;
  final DateTime? deliveredAt;
  final DateTime? failedAt;

  /// True when the server returned an earlier message for the same
  /// `Idempotency-Key`. No second SMS was sent.
  final bool duplicate;

  /// True when the message already reached a final status.
  bool get isFinal {
    return status == MessageStatus.sent ||
        status == MessageStatus.delivered ||
        status == MessageStatus.failed ||
        status == MessageStatus.expired;
  }
}

/// An Android relay phone paired to the account.
class Device {
  const Device({
    required this.id,
    required this.name,
    this.phone,
    this.lastSeenAt,
  });

  factory Device.fromJson(Map<String, dynamic> json) {
    return Device(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      phone: json['phone'] as String?,
      lastSeenAt: _optionalDate(json['last_seen_at']),
    );
  }

  final String id;
  final String name;
  final String? phone;
  final DateTime? lastSeenAt;
}

/// Daily and stored-item limits for the plan.
class Limits {
  const Limits({
    required this.smsPerDevicePerDay,
    required this.smsPerAccountPerDay,
    required this.templates,
  });

  factory Limits.fromJson(Map<String, dynamic> json) {
    return Limits(
      smsPerDevicePerDay:
          (json['sms_per_device_per_day'] as num?)?.toInt() ?? 0,
      smsPerAccountPerDay:
          (json['sms_per_account_per_day'] as num?)?.toInt() ?? 0,
      templates: (json['templates'] as num?)?.toInt() ?? 0,
    );
  }

  final int smsPerDevicePerDay;
  final int smsPerAccountPerDay;
  final int templates;
}

/// Account details for the API key.
class Account {
  const Account({
    required this.id,
    required this.plan,
    required this.devices,
    required this.limits,
    this.email,
  });

  factory Account.fromJson(Map<String, dynamic> json) {
    final devices = (json['devices'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Device.fromJson)
        .toList(growable: false);
    return Account(
      id: json['id'] as String,
      email: json['email'] as String?,
      plan: json['plan'] as String? ?? 'free',
      devices: devices,
      limits: Limits.fromJson(
        (json['limits'] as Map<String, dynamic>?) ?? const <String, dynamic>{},
      ),
    );
  }

  final String id;
  final String? email;
  final String plan;
  final List<Device> devices;
  final Limits limits;
}

/// Reply from `GET /health`.
class Health {
  const Health({required this.ok, required this.uptime});

  factory Health.fromJson(Map<String, dynamic> json) {
    return Health(
      ok: json['ok'] as bool? ?? false,
      uptime: (json['uptime'] as num?)?.toInt() ?? 0,
    );
  }

  final bool ok;

  /// Process uptime in seconds.
  final int uptime;
}

DateTime _date(Object? value) {
  if (value is String) return DateTime.parse(value);
  throw const FormatException('Expected an ISO date string.');
}

DateTime? _optionalDate(Object? value) {
  return value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;
}
