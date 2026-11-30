/// Doner v1.0.9 — push-notification (FCM) client, compile-safe.
///
/// Firebase is NOT configured in this build: `firebase_core` /
/// `firebase_messaging` are not in pubspec and `google-services.json`
/// does not exist (the user must provide a Firebase project for
/// `com.doner.app` + `google-services.json` + an FCM service-account
/// key for the Worker). Adding the Firebase plugins without
/// `google-services.json` would break the Android build, so this
/// service is a deliberate no-op until Firebase lands:
///
///   * [configure] accepts a token provider (wired by the Firebase
///     bootstrap when it exists). Until then no token is ever produced
///     and [sync] does nothing.
///   * When a token IS available, [sync] registers it with the Worker
///     (`POST /api/push-tokens {token, groups, districts}`) so urgent
///     SOS / new camps can alert matching donors.
///
/// What is still needed from the user (see the v1.0.9 report):
///   1. A Firebase project for package `com.doner.app`.
///   2. `google-services.json` for that project.
///   3. An FCM service-account key (or access) so the Worker can send.
/// Without these three, push cannot go live — everything else in
/// v1.0.9 is unaffected. Fallback that needs no setup: the WhatsApp
/// alert sheet (blood-request alerts to Samiullah + Nigraan).
library;

import 'dart:async';

/// Produces the current FCM device token, or null when Firebase is
/// not configured / the token is not ready yet. Wired by the Firebase
/// bootstrap once it exists; until then it stays null.
typedef PushTokenProvider = Future<String?> Function();

class PushService {
  static PushTokenProvider? _tokenProvider;
  static bool _syncing = false;

  /// Firebase is configured in this build. False until the Firebase
  /// bootstrap calls [configure] with a real token provider.
  static bool get isConfigured => _tokenProvider != null;

  /// Called once by the Firebase bootstrap (when it lands) with a
  /// provider that returns the FCM token. No-op until then.
  static void configure(PushTokenProvider provider) {
    _tokenProvider = provider;
  }

  /// Registers the device token with the Worker for the given blood
  /// groups / districts (matching scope for SOS + camp alerts).
  /// No-op when Firebase is not configured or no token is available.
  /// Never throws. [register] is the transport, injected so this file
  /// stays free of the HTTP client (the real one posts to the Worker).
  static Future<void> sync({
    required List<String> groups,
    required List<String> districts,
    required Future<void> Function(String token) register,
  }) async {
    if (_tokenProvider == null || _syncing) return;
    _syncing = true;
    try {
      final String? token = await _tokenProvider!().timeout(
        const Duration(seconds: 10),
        onTimeout: () => null,
      );
      if (token == null || token.isEmpty) return;
      await register(token);
    } catch (_) {
      // Silent: push registration must never break login / startup.
    } finally {
      _syncing = false;
    }
  }
}
