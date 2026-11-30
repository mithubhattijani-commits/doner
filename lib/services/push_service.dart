/// Doner v1.0.9 — push-notification (FCM) client, Firebase-backed.
///
/// Firebase project `doner-8c2c1` (free Spark plan) for package
/// `com.doner.app`; `google-services.json` ships in
/// `android/app/` and the Worker holds the FCM service-account key
/// (secret `FCM_SERVICE_ACCOUNT`) so it can send. The app side only
/// registers the device token:
///
///   * [FirebasePush.init] (called once from `main()`, after
///     `runApp()`) initialises Firebase, asks for the notification
///     permission (Android 13+ system prompt) and wires the token
///     provider into [PushService]. Best-effort, never throws, never
///     blocks startup — if Firebase is unavailable, push stays off
///     and the rest of the app works exactly as before.
///   * When a token IS available, [PushService.sync] registers it
///     with the Worker (`POST /api/push-tokens {token, groups,
///     districts}`) so urgent SOS / new camps can alert matching
///     donors. Token rotations are picked up by the next sync (the
///     Info tab re-syncs on every user load).
///
/// What the Worker does NOT do yet: FCM *sending* on SOS is not
/// wired — tokens are stored only and the push-tokens endpoint
/// reports `fcm:"configured"` once the service-account secret is
/// set. Fallback that needs no setup: the WhatsApp alert sheet
/// (blood-request alerts to Samiullah + Nigraan).
library;

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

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

  /// Called once by the Firebase bootstrap with a provider that
  /// returns the FCM token.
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
      // Plain timeout (no onTimeout): a TimeoutException is caught
      // below and treated as "no token". An onTimeout returning null
      // would be a runtime type error when the provider's future is
      // Future<String> (its type argument is reified, and Null is
      // not a FutureOr<String>) — the exception would be swallowed
      // here and the token never registered.
      final String? token = await _tokenProvider!().timeout(
        const Duration(seconds: 10),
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

/// Firebase bootstrap for push. Call once from `main()` after
/// `runApp()`; best-effort — never throws, never blocks startup.
///
/// Device target, firebase_messaging 17+: the Firebase Installation
/// ID (FID), delivered by `onRegistered` after `register()`. The FCM
/// v1 API accepts the FID as the message target, and the Worker
/// stores it under `token` (`POST /api/push-tokens`). `onRegistered`
/// is a broadcast stream with no replay, so this subscribes BEFORE
/// `register()` and BEFORE the permission prompt (registration can
/// complete while the dialog is open). The subscription lives for the
/// app's lifetime, so an FID rotation re-configures the provider and
/// the next sync picks it up.
///
/// Fallback: if the registration event never arrives (e.g. auto-init
/// already registered the instance before we subscribed), the legacy
/// `getToken()` fetch is used — deprecated in 17.x but still returns
/// a usable FCM registration token, which the v1 API also accepts as
/// the message target.
class FirebasePush {
  static bool _started = false;

  static Future<void> init() async {
    if (_started) return;
    _started = true;
    try {
      await Firebase.initializeApp().timeout(
        const Duration(seconds: 10),
      );
      FirebaseMessaging.instance.onRegistered.listen((String fid) {
        if (fid.isNotEmpty) PushService.configure(() async => fid);
      });
      final Future<String> firstRegistration =
          FirebaseMessaging.instance.onRegistered.first;
      // Android 13+: shows the system notification-permission prompt.
      // A denial just means no push until the user enables
      // notifications in system settings; the app is unaffected.
      await FirebaseMessaging.instance
          .requestPermission(alert: true, badge: true, sound: true)
          .timeout(const Duration(seconds: 10));
      String? target;
      try {
        await FirebaseMessaging.instance.register().timeout(
          const Duration(seconds: 10),
        );
        target = await firstRegistration.timeout(
          const Duration(seconds: 10),
        );
      } catch (_) {
        // Registration event never arrived — fall through to the
        // legacy token fetch below.
      }
      if (target == null || target.isEmpty) {
        target = await FirebaseMessaging.instance
            // ignore: deprecated_member_use
            .getToken()
            // Plain timeout: a TimeoutException is caught below and
            // treated as "no token" (see PushService.sync for why no
            // onTimeout returning null is used).
            .timeout(const Duration(seconds: 10));
      }
      if (target != null && target.isNotEmpty) {
        PushService.configure(() async => target);
      }
    } catch (_) {
      // Silent: push must never break startup.
    }
  }
}
