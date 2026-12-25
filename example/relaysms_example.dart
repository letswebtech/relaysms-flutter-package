import 'dart:io';

import 'package:relaysms/relaysms.dart';

/// Sends one OTP and prints the result.
///
/// Run on your server, not inside a shipped app:
///   RELAYSMS_KEY=rsms_live_... dart run example/relaysms_example.dart +919876543210 4281
Future<void> main(List<String> args) async {
  final apiKey = Platform.environment['RELAYSMS_KEY'];
  if (apiKey == null || apiKey.isEmpty) {
    stderr.writeln(
        'Set RELAYSMS_KEY to an API key from https://relaysms.in/app/keys');
    exitCode = 64;
    return;
  }
  if (args.length < 2) {
    stderr
        .writeln('Usage: dart run example/relaysms_example.dart <phone> <otp>');
    exitCode = 64;
    return;
  }

  final client = RelaySmsClient(apiKey: apiKey);
  try {
    final message = await client.sendOtp(
      to: args[0],
      code: args[1],
      idempotencyKey:
          'otp-${args[0]}-${DateTime.now().millisecondsSinceEpoch ~/ 60000}',
    );
    stdout.writeln('Message ${message.id}: ${message.status.name}');

    if (!message.isFinal) {
      final settled = await client.waitFor(message.id);
      stdout.writeln('Final status: ${settled.status.name}');
    }
  } on RelaySmsException catch (error) {
    switch (error.code) {
      case RelaySmsErrorCodes.noActiveDevice:
        stderr.writeln('Pair a phone first: https://relaysms.in/app/devices');
      case RelaySmsErrorCodes.quotaExceeded:
        stderr.writeln('Daily quota reached. Stop sending for today.');
      case RelaySmsErrorCodes.rateLimited:
        stderr.writeln('Too many requests. Slow down and retry later.');
      default:
        stderr.writeln(error);
    }
    exitCode = 1;
  } finally {
    client.close();
  }
}
