/// Doner v1.0.9 — unit tests for PushService.sync (fake token
/// provider; no Firebase needed — the real provider is wired by
/// FirebasePush.init). Run: flutter test (TMPDIR=~/tmp-flutter).
library;

import 'package:doner/services/push_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PushService.sync', () {
    test('no-op when not configured', () async {
      expect(PushService.isConfigured, isFalse);
      var called = false;
      await PushService.sync(
        groups: const <String>['O+'],
        districts: const <String>['Lahore'],
        register: (_) async {
          called = true;
        },
      );
      expect(called, isFalse);
    });

    test('registers the token once configured', () async {
      PushService.configure(() async => 'fake-fcm-token');
      expect(PushService.isConfigured, isTrue);
      String? seen;
      await PushService.sync(
        groups: const <String>['O+'],
        districts: const <String>['Lahore'],
        register: (String token) async {
          seen = token;
        },
      );
      expect(seen, 'fake-fcm-token');
    });

    test('no-op when the provider returns null', () async {
      PushService.configure(() async => null);
      var called = false;
      await PushService.sync(
        groups: const <String>['O+'],
        districts: const <String>['Lahore'],
        register: (_) async {
          called = true;
        },
      );
      expect(called, isFalse);
    });
  });
}
