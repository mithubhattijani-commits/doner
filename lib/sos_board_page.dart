/// Doner v1.0.9 — server SOS board ("Urgent requests").
/// Lists the Worker's live SOS board (GET /api/sos), newest first,
/// with filters by blood group + district. Each entry shows the
/// requester's location (tap → open Google Maps). Owners can delete
/// their own entry (login); an admin PIN in this session deletes any
/// entry. The local 72h copy on the Home tab is untouched.
library;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data.dart';
import 'services/api_service.dart';
import 'services/auth_service.dart';
import 'services/doner_v109.dart';
import 'services/remote_config_service.dart';

class SosBoardPage extends StatefulWidget {
  const SosBoardPage({super.key});

  @override
  State<SosBoardPage> createState() => _SosBoardPageState();
}

class _SosBoardPageState extends State<SosBoardPage> {
  List<SosBoardEntry> _entries = [];
  bool _loading = false;
  String? _error;
  String? _groupFilter;
  String _districtFilter = '';
  String _myName = '';
  String? _adminPin;
  String? _deletingId;

  @override
  void initState() {
    super.initState();
    AuthService.currentUser().then((AuthUser? u) {
      if (mounted) setState(() => _myName = u?.name ?? '');
    });
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final ApiResult<List<SosBoardEntry>> r = await ApiService.fetchSosBoard(
      group: _groupFilter,
      district: _districtFilter.trim().isEmpty ? null : _districtFilter.trim(),
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.ok) {
        _entries = r.data ?? [];
      } else {
        _error = r.error;
      }
    });
  }

  Future<void> _askAdminPin() async {
    final TextEditingController pin = TextEditingController();
    final String? value = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('ایڈمن PIN'),
        content: TextField(
          controller: pin,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              labelText: 'ایڈمن PIN', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('منسوخ کریں'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(pin.text.trim()),
            child: const Text('ٹھیک ہے'),
          ),
        ],
      ),
    );
    if (value != null && value.isNotEmpty && mounted) {
      setState(() => _adminPin = value);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ایڈمن موڈ اس سیشن کے لیے فعال ہے')),
      );
    }
  }

  Future<void> _delete(SosBoardEntry e) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('درخواست حذف کریں؟'),
        content: const Text('یہ فوری درخواست بورڈ سے ہٹا دی جائے گی۔'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('رہنے دیں'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('حذف کریں'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _deletingId = e.id);
    final ApiResult<void> r =
        await ApiService.deleteSos(e.id, adminPin: _adminPin);
    if (!mounted) return;
    setState(() => _deletingId = null);
    if (r.ok) {
      setState(() => _entries.removeWhere((x) => x.id == e.id));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(r.error ?? 'حذف نہیں ہو سکی')),
      );
    }
  }

  Future<void> _openMaps(SosBoardEntry e) async {
    final String link = e.location.mapsLink;
    if (link.isEmpty) return;
    final Uri uri = Uri.parse(link);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final RemoteConfig cfg = remoteConfigService.config;
    final String sosTitle =
        cfg.text('sos_title', '🚨 فوری درخواستیں');
    final String sosSubtitle = cfg.text(
        'sos_subtitle',
        'پورے پاکستان کی فوری خون کی درخواستیں — گروپ یا ضلع سے فلٹر کریں۔');
    return Scaffold(
      appBar: AppBar(
        title: Text(sosTitle),
        backgroundColor: const Color(0xFFC8102E),
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'دوبارہ لوڈ کریں',
            onPressed: _load,
          ),
          IconButton(
            icon: Icon(_adminPin == null
                ? Icons.admin_panel_settings_outlined
                : Icons.admin_panel_settings),
            tooltip: 'ایڈمن PIN',
            onPressed: _askAdminPin,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            sosSubtitle,
            style: const TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('سب گروپس'),
                selected: _groupFilter == null,
                onSelected: (_) {
                  setState(() => _groupFilter = null);
                  _load();
                },
              ),
              for (final String g in bloodGroups)
                ChoiceChip(
                  label: Text(g),
                  selected: _groupFilter == g,
                  onSelected: (_) {
                    setState(() => _groupFilter = _groupFilter == g ? null : g);
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              hintText: 'ضلع سے فلٹر کریں (مثلاً لاہور)',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.search),
            ),
            onSubmitted: (String v) {
              setState(() => _districtFilter = v);
              _load();
            },
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_error!),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _load,
                      child: const Text('دوبارہ کوشش کریں'),
                    ),
                  ],
                ),
              ),
            )
          else if (_entries.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'ابھی کوئی فوری درخواست نہیں ہے۔',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
            )
          else
            ..._entries.map((SosBoardEntry e) {
              final bool active = e.isActive;
              final bool canDelete = canDeleteFeedItem(
                authorName: e.name,
                myName: _myName,
                adminPinActive: _adminPin != null,
              );
              return Card(
                color: active ? const Color(0xFFFFF0F0) : null,
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: active
                                  ? const Color(0xFFC8102E)
                                  : Colors.black45,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              e.group,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${e.hospital} — ${e.city}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800),
                            ),
                          ),
                          Chip(
                            label: Text(
                              active ? 'فعال' : 'ختم شدہ',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                          '🧧 ${e.units} یونٹس • 👤 ${e.patient.isNotEmpty ? e.patient : e.name}'
                          '${e.district.isNotEmpty ? ' • 📍 ${e.district}' : ''}'
                          '${e.area.isNotEmpty ? '، ${e.area}' : ''}'),
                      if (e.urgency.isNotEmpty)
                        Text('⏰ ${e.urgency}',
                            style: const TextStyle(color: Colors.black54)),
                      if (e.location.hasCoords)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: () => _openMaps(e),
                            icon: const Icon(Icons.location_on, size: 18),
                            label: Text(
                                'لوکیشن دیکھیں — ${e.location.lat!.toStringAsFixed(4)}, '
                                '${e.location.lng!.toStringAsFixed(4)}'),
                          ),
                        )
                      else if (e.location.addressText.isNotEmpty)
                        Text('🏠 ${e.location.addressText}',
                            style: const TextStyle(color: Colors.black54)),
                      if (canDelete)
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton.icon(
                            onPressed: _deletingId == e.id
                                ? null
                                : () => _delete(e),
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.red),
                            label: const Text('حذف کریں',
                                style: TextStyle(color: Colors.red)),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
