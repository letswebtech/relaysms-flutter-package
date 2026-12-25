# relaysms

Dart and Flutter client for the [RelaySMS](https://relaysms.in) API. Send OTP and
transactional SMS through your own paired Android phone.

- Pure Dart. No Flutter dependency. Works on a server, a CLI, or inside a Flutter app.
- Three calls cover the common case: `sendMessage`, `sendOtp`, `getMessage`.
- Typed results and typed errors with stable RelaySMS error codes.
- Sync and async send, optional `Idempotency-Key`, and a polling helper.

## Before you start

1. Create an account at [relaysms.in](https://relaysms.in).
2. Install the Android relay app from [relaysms.in/install](https://relaysms.in/install)
   and pair your phone. The app ships as an APK, not through Google Play.
3. Create an API key at [relaysms.in/app/keys](https://relaysms.in/app/keys).
   The key is shown once. Store it as a secret.

> **Keep the API key on your server.** Do not put it in a mobile or web app that
> end users can inspect. A shipped key can be extracted and used to spend your SMS
> quota and read your message statuses. A Flutter app should call your backend, and
> your backend calls RelaySMS with this package.

## Install

```bash
dart pub add relaysms
```

or, for a Flutter app:

```bash
flutter pub add relaysms
```

## Quick start

```dart
import 'package:relaysms/relaysms.dart';

final client = RelaySmsClient(
  apiKey: 'rsms_live_...',            // from your secret store
  // baseUrl: 'https://relaysms.in', // default; set it for a self-hosted server
);

try {
  final message = await client.sendOtp(
    to: '+919876543210',
    code: '4281',
    idempotencyKey: 'otp-$userId-4281',
  );
  print('${message.id}: ${message.status.name}');
} on RelaySmsException catch (error) {
  print('${error.code}: ${error.message}');
} finally {
  client.close();
}
```

`sendOtp` fills the `otp_login` template with the `code` variable. Create that
template in the dashboard, or pass another name with `template: 'my_template'`.
RelaySMS only delivers the text. Create and check the code in your own system.

### Free text or your own template

```dart
// Free text, up to 640 characters.
await client.sendMessage(to: '+919876543210', message: 'Your order is ready.');

// Stored template. Every {{name}} is replaced from variables.
// An unfilled variable is an error; it is never sent as literal text.
await client.sendMessage(
  to: '+919876543210',
  template: 'order_ready',
  variables: {'name': 'Asha', 'order': 1234},
);
```

## Sync and async

- **Sync** (default): the server waits up to 20 seconds for the phone. The result
  is `sent` when the phone handed the SMS to Android, or queued if the phone was
  slow. If the phone did not answer in time, the call throws `GATEWAY_TIMEOUT`.
- **Async** (`async: true`): the server answers at once with `queued`. Use
  `waitFor` or a signed webhook to get the final status.

```dart
final queued = await client.sendOtp(to: '+919876543210', code: '4281', async: true);
if (!queued.isFinal) {
  final settled = await client.waitFor(queued.id); // polls getMessage
  print(settled.status.name); // sent, delivered, failed or expired
}
```

Status meanings, in plain words:

| Status | Meaning |
|---|---|
| `queued` | Waiting for the phone to pick it up. |
| `sent` | Android accepted the message for the SIM. Not a delivery proof. |
| `delivered` | The phone reported a carrier delivery event. |
| `failed` | The phone could not send it. Check `errorCode`. |
| `expired` | The phone did not pick it up in time. |

## Idempotency

Pass the same `idempotencyKey` when you retry. The server keeps the key for 24
hours and returns the first message with `duplicate: true`. No second SMS is sent.
The client sends it as the `Idempotency-Key` header.

## Errors

Every API failure throws `RelaySmsException`:

```dart
try {
  await client.sendOtp(to: phone, code: code);
} on RelaySmsException catch (error) {
  switch (error.code) {
    case RelaySmsErrorCodes.noActiveDevice:
      // Ask the user to pair a phone.
    case RelaySmsErrorCodes.quotaExceeded:
      // Daily limit reached. Stop sending for today.
    case RelaySmsErrorCodes.rateLimited:
      // Too many requests. Back off and retry later.
    case RelaySmsErrorCodes.templateNotFound:
      // Create the template in the dashboard first.
    case RelaySmsErrorCodes.gatewayTimeout:
      // Phone was offline. Retry with the same idempotencyKey.
    default:
      // error.code, error.message, error.statusCode
  }
}
```

Codes come from the API and are stable. The client also uses three local codes:
`NETWORK_ERROR` (request did not reach the server), `TIMEOUT` (client timeout)
and `UNEXPECTED_RESPONSE` (body is not a RelaySMS reply). Do not retry other 4xx
errors.

## Account and health

```dart
final account = await client.me();
print('${account.plan}, ${account.devices.length} phone(s)');
print('${account.limits.smsPerDevicePerDay} SMS/day per phone');

final health = await client.health(); // GET /health, no API key
print('up: ${health.ok}, uptime: ${health.uptime}s');
```

## Using it from a Flutter app

Keep the architecture simple:

```
Flutter app  ->  your backend (holds the API key)  ->  RelaySMS
```

Your Flutter app asks your backend to send the code. Your backend calls this
package, stores the code hash, and checks the code when the user types it. The
phone with the SIM only needs to be online; the user's app never talks to
RelaySMS with a key.

## Limits and rules

- The free plan allows 1 relay phone, 2 API keys, 20 templates, 100 SMS per phone
  per day, 500 SMS per account per day, and 60 send requests per minute.
- The paired phone must be online and charged. Messages wait in a queue while it
  is offline.
- Do not use this for bulk or promotional SMS. You are responsible for local
  rules. Commercial and OTP traffic to Indian numbers normally needs TRAI DLT
  registration.
- `sent` does not mean delivered, and neither means a person read the message.
- The relay Android app is distributed as an APK. Google Play does not allow
  apps that send SMS on the user's behalf, so there is no Play Store listing.

Full API reference: [relaysms.in/docs](https://relaysms.in/docs),
[OpenAPI 3.1](https://relaysms.in/openapi.json).

## Development

```bash
dart pub get
dart analyze
dart test

# Contract check against the live OpenAPI document (needs network):
RELAYSMS_LIVE=1 dart test test/contract_test.dart

# Example (needs a real API key and a paired phone):
RELAYSMS_KEY=rsms_live_... dart run example/relaysms_example.dart +919876543210 4281
```

## License

MIT. See [LICENSE](LICENSE).
# relaysms-flutter-package
