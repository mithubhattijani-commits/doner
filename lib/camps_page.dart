/// Doner v1.0.9 — blood camps / drives section.
///
/// List + detail + RSVP button + local reminder (stored in
/// SharedPreferences — the existing tracker pattern, no new plugin).
/// Worker: GET/POST /api/camps, POST /api/camps/:id/rsvp,
/// GET /api/camps/:id/rsvps (admin). Admins create a camp from this
/// page after entering their session-only PIN.
library;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services/api_service.dart';
import 'services/auth_service.dart';
import 'services/doner_v109.dart';
import 'services/remote_config_service.dart';

class CampsPage extends StatefulWidget {
  const CampsPage({super.key});

  @override
  State<CampsPage> createState() => _CampsPageState();
}

class _CampsPageState extends State<CampsPage> {
  List<Camp> _camps = [];
  bool _loading = false;
  String? _error;
  String? _rsvpBusyId;
  Set<String> _reminders = <String>{};
  String? _adminPin;

  @override
  void initState() {
    super.initState();
    _loadReminders();
    _load();
  }

  Future<void> _loadReminders() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Set<String> keys = prefs
          .getKeys()
          .where((String k) => k.startsWith('doner_camp_reminder_'))
          .toSet();
      if (!mounted) return;
      setState(() {
        _reminders = keys
            .map((String k) => k.substring('doner_camp_reminder_'.length))
            .toSet();
      });
    } catch (_) {
      // Silent: reminders are best-effort.
    }
  }

  Future<void> _toggleReminder(Camp camp) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String key = campReminderKey(camp.id);
      final bool on = !_reminders.contains(camp.id);
      if (on) {
        await prefs.setInt(key, camp.dateMs);
      } else {
        await prefs.remove(key);
      }
      if (!mounted) return;
      setState(() {
        if (on) {
          _reminders.add(camp.id);
        } else {
          _reminders.remove(camp.id);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(on
                ? 'یاددہانی لگ گئی — کیمپ سے پہلے آپ کو یہیں یاد دلایا جائے گا۔'
                : 'یاددہانی ہٹا دی گئی۔')),
      );
    } catch (_) {
      // Silent.
    }
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final ApiResult<List<Camp>> r = await ApiService.fetchCamps();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.ok) {
        _camps = r.data ?? [];
      } else {
        _error = r.error;
      }
    });
  }

  Future<void> _rsvp(Camp camp) async {
    if (!await AuthService.isLoggedIn()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('RSVP کے لیے پہلے لاگ اِن کریں')),
      );
      return;
    }
    setState(() => _rsvpBusyId = camp.id);
    final ApiResult<void> r = await ApiService.rsvpCamp(camp.id);
    if (!mounted) return;
    setState(() => _rsvpBusyId = null);
    if (r.ok) {
      setState(() {
        _camps = _camps
            .map((Camp c) => c.id == camp.id
                ? c.copyWith(rsvped: true, rsvpCount: c.rsvpCount + 1)
                : c)
            .toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('شکریہ! آپ کی RSVP درج ہو گئی۔')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(r.error ?? 'RSVP نہیں ہو سکی')),
      );
    }
  }

  Future<void> _openCreateCamp() async {
    final String? pin = _adminPin ?? await _askPin();
    if (pin == null || pin.isEmpty) return;
    if (!mounted) return;
    final bool? created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CreateCampSheet(pin: pin),
    );
    if (created == true) {
      setState(() => _adminPin = pin);
      _load();
    }
  }

  Future<String?> _askPin() async {
    final TextEditingController pin = TextEditingController();
    return showDialog<String>(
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
  }

  @override
  Widget build(BuildContext context) {
    final RemoteConfig cfg = remoteConfigService.config;
    return Scaffold(
      appBar: AppBar(
        title:
            Text(cfg.text('camps_title', '🩸 بلڈ کیمپ')),
        backgroundColor: const Color(0xFFC8102E),
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'دوبارہ لوڈ کریں',
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateCamp,
        backgroundColor: const Color(0xFFC8102E),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('نیا کیمپ'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            cfg.text('camps_subtitle',
                'سوسائٹی کے بلڈ کیمپ — شرکت کے لیے RSVP کریں اور یاددہانی لگائیں۔'),
            style: const TextStyle(color: Colors.black54),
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
          else if (_camps.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'ابھی کوئی کیمپ اعلان نہیں ہوا۔ نیا کیمپ آتے ہی یہاں نظر آئے گا۔',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
            )
          else
            ..._camps.map((Camp camp) {
              final bool reminded = _reminders.contains(camp.id);
              final bool busy = _rsvpBusyId == camp.id;
              return Card(
                color: camp.isUpcoming ? null : const Color(0xFFF5F5F5),
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(camp.title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 17)),
                      const SizedBox(height: 4),
                      Text('📅 ${camp.dateText}'),
                      if (camp.venue.isNotEmpty) Text('📍 ${camp.venue}'),
                      if (camp.district.isNotEmpty)
                        Text('🏙️ ضلع: ${camp.district}'),
                      if (camp.notes.isNotEmpty)
                        Text(camp.notes,
                            style: const TextStyle(color: Colors.black54)),
                      const SizedBox(height: 4),
                      Text(
                          '👥 ${camp.rsvpCount} افراد نے شرکت کی تصدیق کی'
                          '${camp.rsvped ? ' — آپ بھی شامل ہیں ✅' : ''}',
                          style: const TextStyle(color: Colors.black54)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            onPressed: busy || camp.rsvped || !camp.isUpcoming
                                ? null
                                : () => _rsvp(camp),
                            icon: const Icon(Icons.how_to_reg, size: 18),
                            label: Text(camp.rsvped
                                ? 'RSVP ہو گئی ✅'
                                : 'RSVP کریں'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFC8102E),
                              foregroundColor: Colors.white,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _toggleReminder(camp),
                            icon: Icon(
                                reminded
                                    ? Icons.notifications_active
                                    : Icons.notifications_none,
                                size: 18),
                            label: Text(reminded
                                ? 'یاددہانی لگی ہوئی ہے'
                                : 'یاددہانی لگائیں'),
                          ),
                        ],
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

/// Admin camp-creation sheet (session-only PIN, never stored).
class _CreateCampSheet extends StatefulWidget {
  const _CreateCampSheet({required this.pin});

  final String pin;

  @override
  State<_CreateCampSheet> createState() => _CreateCampSheetState();
}

class _CreateCampSheetState extends State<_CreateCampSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _title = TextEditingController();
  final TextEditingController _time = TextEditingController();
  final TextEditingController _venue = TextEditingController();
  final TextEditingController _district = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  DateTime? _date;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _time.dispose();
    _venue.dispose();
    _district.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🩸 نیا بلڈ کیمپ',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(
                    labelText: 'کیمپ کا نام *', border: OutlineInputBorder()),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'نام ضروری ہے' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.calendar_today, size: 18),
                      label: Text(_date == null
                          ? 'تاریخ منتخب کریں *'
                          : '${_date!.day}/${_date!.month}/${_date!.year}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _time,
                      decoration: const InputDecoration(
                          labelText: 'وقت (مثلاً صبح 9 بجے)',
                          border: OutlineInputBorder()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _venue,
                decoration: const InputDecoration(
                    labelText: 'جگہ *', border: OutlineInputBorder()),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'جگہ ضروری ہے' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _district,
                decoration: const InputDecoration(
                    labelText: 'ضلع *', border: OutlineInputBorder()),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'ضلع ضروری ہے' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: 'تفصیل', border: OutlineInputBorder()),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!,
                      style: const TextStyle(
                          color: Colors.red, fontWeight: FontWeight.w700)),
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          if (_date == null) {
                            setState(
                                () => _error = 'کیمپ کی تاریخ منتخب کریں');
                            return;
                          }
                          if (!(_formKey.currentState?.validate() ??
                              false)) {
                            return;
                          }
                          setState(() {
                            _busy = true;
                            _error = null;
                          });
                          final ApiResult<void> r =
                              await ApiService.createCamp(
                            pin: widget.pin,
                            title: _title.text.trim(),
                            dateMs: _date!.millisecondsSinceEpoch,
                            time: _time.text.trim(),
                            venue: _venue.text.trim(),
                            district: _district.text.trim(),
                            notes: _notes.text.trim(),
                          );
                          if (!mounted) return;
                          setState(() => _busy = false);
                          if (r.ok) {
                            if (!context.mounted) return;
                            Navigator.pop(context, true);
                          } else {
                            setState(() => _error = r.error);
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC8102E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(_busy ? 'بنایا جا رہا ہے…' : 'کیمپ بنائیں'),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
