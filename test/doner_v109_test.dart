/// Doner v1.0.9 — unit tests for the new pure logic
/// (lib/services/doner_v109.dart). Run: flutter test (TMPDIR=~/tmp-flutter).
library;

import 'package:doner/services/doner_v109.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime now = DateTime(2026, 11, 30, 18, 0);

  group('donor availability (90-day rule)', () {
    test('never donated -> available', () {
      expect(
          donorAvailability(
              lastDonationMs: null, onBreak: false, now: now),
          DonorAvailability.available);
    });

    test('donated 10 days ago -> recently donated, ineligible', () {
      final int ms =
          now.subtract(const Duration(days: 10)).millisecondsSinceEpoch;
      expect(
          donorAvailability(
              lastDonationMs: ms, onBreak: false, now: now),
          DonorAvailability.recentlyDonated);
      expect(
          donorIsIneligible(
              lastDonationMs: ms, onBreak: false, now: now),
          isTrue);
      expect(daysUntilEligible(lastDonationMs: ms, now: now), 81);
    });

    test('donated 100 days ago -> available again', () {
      final int ms =
          now.subtract(const Duration(days: 100)).millisecondsSinceEpoch;
      expect(
          donorAvailability(
              lastDonationMs: ms, onBreak: false, now: now),
          DonorAvailability.available);
      expect(daysUntilEligible(lastDonationMs: ms, now: now), 0);
    });

    test('on-break wins over the date', () {
      final int ms =
          now.subtract(const Duration(days: 200)).millisecondsSinceEpoch;
      expect(
          donorAvailability(
              lastDonationMs: ms, onBreak: true, now: now),
          DonorAvailability.onBreak);
      expect(
          donorIsIneligible(
              lastDonationMs: ms, onBreak: true, now: now),
          isTrue);
    });
  });

  group('areas merge / presidents', () {
    test('server names win, bundled fills gaps, no dupes', () {
      expect(
          mergeAreaNames(
            serverAreas: ['شاہدرہ', 'گلبرگ'],
            bundledAreas: ['گلبرگ', 'ماڈل ٹاؤن'],
          ),
          ['شاہدرہ', 'گلبرگ', 'ماڈل ٹاؤن']);
    });

    test('empty server list -> bundled as-is', () {
      expect(
          mergeAreaNames(serverAreas: [], bundledAreas: ['نوا کوٹ']),
          ['نوا کوٹ']);
    });

    test('president lookup by level + name', () {
      final List<AreaNode> nodes = [
        const AreaNode(
            level: 'district',
            name: 'لاہور',
            presidentName: 'لاہور صدر',
            presidentPhotoUrl: 'https://example.com/p.jpg'),
        const AreaNode(
            level: 'area',
            name: 'شاہدرہ',
            parentName: 'لاہور',
            presidentName: 'شاہدرہ صدر'),
      ];
      expect(presidentFor(nodes, 'district', 'لاہور')?.presidentName,
          'لاہور صدر');
      expect(presidentFor(nodes, 'area', 'شاہدرہ')?.hasPresident, isTrue);
      expect(presidentFor(nodes, 'area', 'گلبرگ'), isNull);
    });
  });

  group('SOS payload + location', () {
    test('payload carries GPS coords + Maps link', () {
      final Map<String, dynamic> p = buildSosPayload(
        group: 'O+',
        hospital: 'جناح اسپتال',
        city: 'لاہور',
        district: 'لاہور',
        area: 'شاہدرہ',
        units: 2,
        name: 'احمد',
        patient: 'مریض',
        urgency: 'فوری',
        location:
            const RequestLocation(lat: 31.5204, lng: 74.3587),
        createdAtMs: 1,
      );
      expect(p['lat'], 31.5204);
      expect(p['lng'], 74.3587);
      expect(p['mapsLink'],
          'https://maps.google.com/?q=31.520400,74.358700');
    });

    test('no GPS -> typed address still present, no maps link', () {
      final Map<String, dynamic> p = buildSosPayload(
        group: 'A+',
        hospital: 'ہسپتال',
        city: 'لاہور',
        district: 'لاہور',
        area: '',
        units: 1,
        name: 'احمد',
        patient: '',
        urgency: 'فوری',
        location: const RequestLocation(addressText: 'شاہدرہ، لاہور'),
        createdAtMs: 1,
      );
      expect(p.containsKey('lat'), isFalse);
      expect(p['address'], 'شاہدرہ، لاہور');
    });
  });

  group('WhatsApp alert message', () {
    test('contains group, patient, place, location + Maps link', () {
      final String msg = buildBloodRequestAlert(
        group: 'B+',
        patient: 'مریض احمد',
        place: 'جناح اسپتال',
        district: 'لاہور',
        area: 'شاہدرہ',
        units: 2,
        urgency: 'بہت فوری',
        requesterName: 'علی',
        location:
            const RequestLocation(lat: 31.5204, lng: 74.3587),
      );
      expect(msg, contains('B+'));
      expect(msg, contains('مریض احمد'));
      expect(msg, contains('جناح اسپتال'));
      expect(msg, contains('لاہور'));
      expect(msg, contains('شاہدرہ'));
      expect(msg, contains('2'));
      expect(msg, contains('بہت فوری'));
      expect(msg, contains('31.520400, 74.358700'));
      expect(msg, contains('https://maps.google.com/?q=31.520400,74.358700'));
    });
  });

  group('feed-delete affordance rules', () {
    test('owner can delete, stranger cannot', () {
      expect(
          canDeleteFeedItem(
              authorName: 'احمد', myName: 'احمد', adminPinActive: false),
          isTrue);
      expect(
          canDeleteFeedItem(
              authorName: 'احمد', myName: 'علی', adminPinActive: false),
          isFalse);
    });

    test('admin PIN deletes anything; empty names never match', () {
      expect(
          canDeleteFeedItem(
              authorName: 'احمد', myName: 'علی', adminPinActive: true),
          isTrue);
      expect(
          canDeleteFeedItem(
              authorName: '', myName: '', adminPinActive: false),
          isFalse);
    });
  });

  group('ad-frequency defaults (user-confirmed)', () {
    test('app-open interstitial every open; rewarded after every request',
        () {
      expect(AdFrequencyDefaults.appOpenInterstitialEveryOpen, isTrue);
      expect(AdFrequencyDefaults.appOpenInterstitialMinGapMinutes, 0);
      expect(AdFrequencyDefaults.bloodRequestRewarded, isTrue);
    });
  });
}
