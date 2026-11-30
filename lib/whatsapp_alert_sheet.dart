/// Doner v1.0.9 — WhatsApp alert sheet for a blood request / SOS.
///
/// After a blood request or SOS is submitted (and SAVED — the request
/// never depends on this sheet), the user sees the prefilled alert
/// message (blood group, patient, place/hospital, district/area,
/// units, urgency, CURRENT LOCATION: GPS coords + Google Maps link)
/// with two buttons — "Send to Samiullah" (wa.me/923004927940) and
/// "Send to Nigraan" (wa.me/923090808180) — opening WhatsApp with the
/// prefilled text (url_launcher, external). Skipping the sheet never
/// loses the request. Server-side WhatsApp via Cloud API is a future
/// step gated on credentials the user has not provided.
library;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Samiullah Bhatti — Doner chairman (public central contact).
const String alertSamiullahWa = '923004927940';

/// Nigraan / Jaani Bhatti (public contact).
const String alertNigraanWa = '923090808180';

class BloodRequestAlertSheet extends StatelessWidget {
  const BloodRequestAlertSheet({super.key, required this.message});

  /// Prefilled alert text (see buildBloodRequestAlert in
  /// services/doner_v109.dart).
  final String message;

  Future<void> _send(BuildContext context, String wa) async {
    final Uri uri = Uri.parse(
        'https://wa.me/$wa?text=${Uri.encodeComponent(message)}');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Silent: the request is already saved; WhatsApp is best-effort.
    }
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '🚨 الرٹ بھیجیں',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            const Text(
              'درخواست محفوظ ہو گئی ہے۔ اب یہ الرٹ WhatsApp پر بھیجیں تاکہ خون فوری مل سکے — چھوڑ دینے سے درخواست ختم نہیں ہوتی۔',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 12),
            Card(
              color: const Color(0xFFFFF0F0),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(message),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _send(context, alertSamiullahWa),
                icon: const Icon(Icons.chat),
                label: const Text('سمیع اللہ کو بھیجیں (0300 4927940)'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF25D366),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _send(context, alertNigraanWa),
                icon: const Icon(Icons.chat),
                label: const Text('نِگران کو بھیجیں (03090808180)'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFC8102E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('ابھی نہیں'),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
