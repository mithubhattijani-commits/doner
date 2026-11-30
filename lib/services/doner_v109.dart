/// Doner v1.0.9 — pure logic for the new features (no Flutter imports,
/// so it is unit-testable with plain `flutter test`).
///
/// Covers: donor availability (90-day rule), areas/president merge +
/// fallback, SOS payload incl. location, WhatsApp alert message,
/// feed-delete affordance rules, ad-frequency defaults, camp RSVP
/// reminder keys. The Worker contract for every endpoint used here is
/// in ~/workspace/doner-research/DONER-V109-IMPLEMENTATION-PLAN.md §2.
library;

/// Blood-donation cooldown: a donor is ineligible for 90 days after a
/// donation (same rule as the local tracker in main.dart).
const int donorCooldownDays = 90;

/// Availability of one donor, derived from `lastDonation` (epoch ms,
/// null when never recorded).
enum DonorAvailability { available, recentlyDonated, onBreak }

/// Derives availability from an optional last-donation timestamp.
/// [onBreak] is set by the caller when the donor paused deliberately
/// (e.g. the RegisterTab "available" toggle); it wins over the date.
DonorAvailability donorAvailability({
  required int? lastDonationMs,
  required bool onBreak,
  required DateTime now,
}) {
  if (onBreak) return DonorAvailability.onBreak;
  if (lastDonationMs == null || lastDonationMs <= 0) {
    return DonorAvailability.available;
  }
  final DateTime last =
      DateTime.fromMillisecondsSinceEpoch(lastDonationMs);
  final int days = now.difference(last).inDays;
  if (days < donorCooldownDays) return DonorAvailability.recentlyDonated;
  return DonorAvailability.available;
}

/// True when the donor may NOT be contacted for a donation right now
/// (donated < 90 days ago, or on a break).
bool donorIsIneligible({
  required int? lastDonationMs,
  required bool onBreak,
  required DateTime now,
}) =>
    donorAvailability(
      lastDonationMs: lastDonationMs,
      onBreak: onBreak,
      now: now,
    ) !=
    DonorAvailability.available;

/// Days until the donor becomes eligible again (0 when already
/// eligible). Only meaningful for [DonorAvailability.recentlyDonated].
int daysUntilEligible({required int? lastDonationMs, required DateTime now}) {
  if (lastDonationMs == null || lastDonationMs <= 0) return 0;
  final DateTime last =
      DateTime.fromMillisecondsSinceEpoch(lastDonationMs);
  final DateTime eligible = last.add(const Duration(days: donorCooldownDays));
  final int left = eligible.difference(now).inDays + 1;
  return left < 0 ? 0 : left;
}

/// One level of the president hierarchy: Division → District → City →
/// Area. Each level has its own president (name + photo URL). Photos
/// are Drive public direct URLs (see plan §2.1).
class AreaNode {
  const AreaNode({
    required this.level,
    required this.name,
    this.parentName = '',
    this.presidentName = '',
    this.presidentPhotoUrl = '',
    this.presidentTitle = '',
  });

  /// 'division' | 'district' | 'city' | 'area'.
  final String level;
  final String name;

  /// Parent level name (district for a city, city/district for an area).
  final String parentName;
  final String presidentName;
  final String presidentPhotoUrl;
  final String presidentTitle;

  bool get hasPresident => presidentName.trim().isNotEmpty;

  factory AreaNode.fromJson(Map<String, dynamic> j) => AreaNode(
        level: (j['level'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        parentName: (j['parent'] ?? j['parentName'] ?? '').toString(),
        presidentName:
            (j['president'] ?? j['presidentName'] ?? j['incharge'] ?? '')
                .toString(),
        presidentPhotoUrl:
            (j['presidentPhoto'] ?? j['presidentPhotoUrl'] ?? j['photo'] ?? '')
                .toString(),
        presidentTitle:
            (j['presidentTitle'] ?? j['title'] ?? j['designation'] ?? '')
                .toString(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'level': level,
        'name': name,
        'parent': parentName,
        'president': presidentName,
        'presidentPhoto': presidentPhotoUrl,
        'presidentTitle': presidentTitle,
      };
}

/// Merges the server area list with the bundled fallback list: server
/// names win, bundled names fill the gaps (order preserved, no dupes).
/// When the server returns nothing, the bundled list is used as-is.
List<String> mergeAreaNames({
  required List<String> serverAreas,
  required List<String> bundledAreas,
}) {
  final List<String> out = <String>[];
  for (final String a in serverAreas) {
    final String t = a.trim();
    if (t.isNotEmpty && !out.contains(t)) out.add(t);
  }
  for (final String a in bundledAreas) {
    final String t = a.trim();
    if (t.isNotEmpty && !out.contains(t)) out.add(t);
  }
  return out;
}

/// Finds the president node for a level name (district/city/area) in a
/// server node list; null when the server knows no president there
/// (the UI then falls back to the district in-charge card / nothing).
AreaNode? presidentFor(List<AreaNode> nodes, String level, String name) {
  for (final AreaNode n in nodes) {
    if (n.level == level && n.name == name) return n;
  }
  return null;
}

/// Requester's current location, attached to every SOS / blood-request
/// payload when available. [addressText] is the manual fallback the
/// user typed when GPS was denied — the request must never get stuck
/// without a location, so one of the two is always present.
class RequestLocation {
  const RequestLocation({this.lat, this.lng, this.addressText = ''});

  final double? lat;
  final double? lng;
  final String addressText;

  bool get hasCoords => lat != null && lng != null;

  /// `https://maps.google.com/?q=<lat>,<lng>` — empty when no coords.
  String get mapsLink => hasCoords
      ? 'https://maps.google.com/?q=${lat!.toStringAsFixed(6)},'
          '${lng!.toStringAsFixed(6)}'
      : '';

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (hasCoords) 'lat': lat,
        if (hasCoords) 'lng': lng,
        if (mapsLink.isNotEmpty) 'mapsLink': mapsLink,
        if (addressText.trim().isNotEmpty) 'address': addressText.trim(),
      };

  factory RequestLocation.fromJson(Map<String, dynamic> j) {
    final Object? lat = j['lat'];
    final Object? lng = j['lng'];
    return RequestLocation(
      lat: lat is num ? lat.toDouble() : double.tryParse('$lat'),
      lng: lng is num ? lng.toDouble() : double.tryParse('$lng'),
      addressText: (j['address'] ?? j['addressText'] ?? '').toString(),
    );
  }
}

/// Builds the SOS / blood-request payload sent to the Worker
/// (`POST /api/sos`). Location is included whenever available; the
/// manual address is always included so the request is never
/// location-less.
Map<String, dynamic> buildSosPayload({
  required String group,
  required String hospital,
  required String city,
  required String district,
  required String area,
  required int units,
  required String name,
  required String patient,
  required String urgency,
  required RequestLocation location,
  required int createdAtMs,
}) =>
    <String, dynamic>{
      'group': group,
      'hospital': hospital,
      'city': city,
      'district': district,
      'area': area,
      'units': units,
      'name': name,
      'patient': patient,
      'urgency': urgency,
      'createdAtMs': createdAtMs,
      ...location.toJson(),
    };

/// WhatsApp alert message for a blood request / SOS. Sent (by the user,
/// via wa.me) to BOTH Samiullah Bhatti (0300 4927940) and Nigraan
/// (03090808180) with full details: group, patient, place, district /
/// area, units, urgency and the requester's CURRENT LOCATION (GPS
/// coords + Google Maps link, or the typed address when GPS was denied).
String buildBloodRequestAlert({
  required String group,
  required String patient,
  required String place,
  required String district,
  required String area,
  required int units,
  required String urgency,
  required String requesterName,
  required RequestLocation location,
}) {
  final StringBuffer b = StringBuffer()
    ..writeln('🚨 *فوری خون کی ضرورت ہے* 🚨')
    ..writeln('🩸 بلڈ گروپ: $group')
    ..writeln('👤 مریض: $patient')
    ..writeln('🏥 جگہ / اسپتال: $place')
    ..writeln('📍 ضلع: $district'
        '${area.trim().isNotEmpty ? ' — علاقہ: $area' : ''}')
    ..writeln('🧧 یونٹس: $units')
    ..writeln('⏰ ایمرجنسی: $urgency')
    ..writeln('📞 رابطہ: $requesterName');
  if (location.hasCoords) {
    b
      ..writeln(
          '📍 موجودہ لوکیشن: ${location.lat!.toStringAsFixed(6)}, '
          '${location.lng!.toStringAsFixed(6)}')
      ..writeln('🗺️ گوگل میپس: ${location.mapsLink}');
  }
  if (location.addressText.trim().isNotEmpty) {
    b.writeln('🏠 پتہ: ${location.addressText.trim()}');
  }
  b.writeln('📲 ڈونر ایپ کے ذریعے بھیجی گئی — Aman Blood Donor Society');
  return b.toString();
}

/// Feed-delete affordance rules (Facebook-style): the delete button
/// shows when the viewer is the post/comment author (name match — the
/// server stores only the author name on old posts) or when the admin
/// PIN is active in this session. The server is the final judge
/// (owner via Bearer author match, or X-Admin-Key).
bool canDeleteFeedItem({
  required String authorName,
  required String myName,
  required bool adminPinActive,
}) {
  if (adminPinActive) return true;
  final String a = authorName.trim();
  final String m = myName.trim();
  return a.isNotEmpty && m.isNotEmpty && a == m;
}

/// Ad-frequency defaults (v1.0.9, user-confirmed 2026-11-30):
/// app-open interstitial on EVERY app open (no free opens, no 3rd-open
/// rule, no 12h/24h window) and a rewarded video after EVERY blood
/// request sent. Both stay remote-configurable so they can be tuned
/// without a build — these are the defaults when the remote config
/// has no value for the key.
class AdFrequencyDefaults {
  static const bool appOpenInterstitialEveryOpen = true;
  static const int appOpenInterstitialMinGapMinutes = 0;
  static const bool bloodRequestRewarded = true;
}

/// Local camp-reminder storage keys (SharedPreferences, same pattern
/// as the donation tracker — no new plugin).
String campReminderKey(String campId) => 'doner_camp_reminder_$campId';
