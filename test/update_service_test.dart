/// Doner v1.0.9 — unit tests for the updater's pure logic
/// (lib/services/update_service.dart): manifest parsing, the
/// launch-prompt decision, and download-progress math. The
/// network / MethodChannel parts are intentionally NOT tested here
/// (they need a device); these pure functions are the decision
/// points the Jaani-parity launch flow depends on.
/// Run: flutter test test/update_service_test.dart (TMPDIR=~/tmp-flutter).
library;

import 'package:doner/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('updateInfoFromManifest', () {
    test('valid universal manifest -> UpdateInfo with all fields', () {
      final UpdateInfo? info = UpdateService.updateInfoFromManifest({
        'versionCode': 10,
        'versionName': '1.0.9',
        'url': 'https://example.com/doner-v1.0.9.apk',
        'notes': 'Naya version',
      });
      expect(info, isNotNull);
      expect(info!.versionCode, 10);
      expect(info.versionName, '1.0.9');
      expect(info.url, 'https://example.com/doner-v1.0.9.apk');
      expect(info.notes, 'Naya version');
    });

    test('missing versionName / notes -> defaults, not null', () {
      final UpdateInfo? info = UpdateService.updateInfoFromManifest({
        'versionCode': 10,
        'url': 'https://example.com/doner.apk',
      });
      expect(info, isNotNull);
      expect(info!.versionName, 'v10');
      expect(info.notes, '');
    });

    test('missing url -> null (manifest unusable)', () {
      expect(
        UpdateService.updateInfoFromManifest({'versionCode': 10}),
        isNull,
      );
      expect(
        UpdateService.updateInfoFromManifest(
            {'versionCode': 10, 'url': ''}),
        isNull,
      );
    });

    test('non-int versionCode -> null', () {
      expect(
        UpdateService.updateInfoFromManifest(
            {'versionCode': '10', 'url': 'https://example.com/d.apk'}),
        isNull,
      );
    });
  });

  group('shouldPromptForUpdate (launch-prompt decision)', () {
    test('newer version, never dismissed -> prompt', () {
      expect(
        UpdateService.shouldPromptForUpdate(
          remoteCode: 10,
          installedCode: 9,
          dismissedCode: null,
        ),
        isTrue,
      );
    });

    test('newer version, an OLDER version dismissed -> prompt again', () {
      expect(
        UpdateService.shouldPromptForUpdate(
          remoteCode: 11,
          installedCode: 9,
          dismissedCode: 10,
        ),
        isTrue,
      );
    });

    test('same version as installed -> no prompt', () {
      expect(
        UpdateService.shouldPromptForUpdate(
          remoteCode: 9,
          installedCode: 9,
          dismissedCode: null,
        ),
        isFalse,
      );
    });

    test('older version than installed -> no prompt', () {
      expect(
        UpdateService.shouldPromptForUpdate(
          remoteCode: 8,
          installedCode: 9,
          dismissedCode: null,
        ),
        isFalse,
      );
    });

    test('newer version but THIS version dismissed -> no prompt', () {
      expect(
        UpdateService.shouldPromptForUpdate(
          remoteCode: 10,
          installedCode: 9,
          dismissedCode: 10,
        ),
        isFalse,
      );
    });
  });

  group('UpdateDownloadProgress math (banner)', () {
    test('known total -> percent done / left / MB line', () {
      const p = UpdateDownloadProgress(
        received: 2500000,
        total: 10000000,
      );
      expect(p.known, isTrue);
      expect(p.percentDone, 25);
      expect(p.percentLeft, 75);
      expect(p.fraction, 0.25);
      expect(p.mbLine, '2.5 MB / 10.0 MB');
    });

    test('unknown total (-1) -> no fake percent', () {
      const p = UpdateDownloadProgress(received: 500000, total: -1);
      expect(p.known, isFalse);
      expect(p.percentDone, 0);
      expect(p.mbLine, '');
    });
  });
}
