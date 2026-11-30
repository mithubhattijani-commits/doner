/// Doner v1.0.9 — admin manual area add.
///
/// Admin adds an area in any city + sets that area's in-charge (name +
/// Drive public photo link pasted by the admin — the app holds no Drive
/// write credentials). Writes go through the Worker
/// (POST /api/admin/areas, X-Admin-Key). The added area + photo show
/// in the Directory once the Worker returns them via GET /api/areas.
library;

import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'services/api_service.dart';

class AdminAreaSheet extends StatefulWidget {
  const AdminAreaSheet({super.key, required this.pin});

  /// Session-only admin PIN (never stored).
  final String pin;

  @override
  State<AdminAreaSheet> createState() => _AdminAreaSheetState();
}

class _AdminAreaSheetState extends State<AdminAreaSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _area = TextEditingController();
  final TextEditingController _incharge = TextEditingController();
  final TextEditingController _photoUrl = TextEditingController();
  String _province = districts.keys.first;
  String _district = districts.values.first.first;
  String _city = '';
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _city = _district;
  }

  @override
  void dispose() {
    _area.dispose();
    _incharge.dispose();
    _photoUrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<String> districtList = districts[_province]!;
    if (!districtList.contains(_district)) {
      _district = districtList.first;
    }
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
              const Text('🏘️ نیا علاقہ شامل کریں',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              const Text(
                'کسی بھی شہر میں علاقہ شامل کریں اور اس علاقے کے انچارج کا نام + تصویر (Drive پبلک لنک) لگائیں۔',
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _province,
                decoration: const InputDecoration(
                    labelText: 'صوبہ *', border: OutlineInputBorder()),
                items: districts.keys
                    .map((String p) =>
                        DropdownMenuItem(value: p, child: Text(p)))
                    .toList(),
                onChanged: (String? v) => setState(() {
                  _province = v!;
                  _district = districts[_province]!.first;
                  _city = _district;
                }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _district,
                decoration: const InputDecoration(
                    labelText: 'ضلع / شہر *', border: OutlineInputBorder()),
                items: districtList
                    .map((String d) =>
                        DropdownMenuItem(value: d, child: Text(d)))
                    .toList(),
                onChanged: (String? v) => setState(() {
                  _district = v!;
                  _city = v;
                }),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: _city,
                decoration: const InputDecoration(
                    labelText: 'شہر (ضلع سے مختلف ہو تو بدلیں)',
                    border: OutlineInputBorder()),
                onChanged: (String v) => _city = v,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _area,
                decoration: const InputDecoration(
                    labelText: 'علاقے کا نام *',
                    border: OutlineInputBorder()),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'علاقہ ضروری ہے' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _incharge,
                decoration: const InputDecoration(
                    labelText: 'علاقے کے انچارج / صدر کا نام *',
                    border: OutlineInputBorder()),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'نام ضروری ہے' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _photoUrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                    labelText: 'انچارج کی تصویر — Drive پبلک لنک',
                    hintText: 'https://drive.google.com/...',
                    border: OutlineInputBorder()),
                validator: (String? v) {
                  final String t = (v ?? '').trim();
                  if (t.isEmpty) return null;
                  if (!t.startsWith('http')) return 'درست لنک لکھیں';
                  return null;
                },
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
                          if (!(_formKey.currentState?.validate() ??
                              false)) {
                            return;
                          }
                          setState(() {
                            _busy = true;
                            _error = null;
                          });
                          final ApiResult<void> r =
                              await ApiService.adminAddArea(
                            pin: widget.pin,
                            district: _district,
                            city: _city.trim().isEmpty ? _district : _city.trim(),
                            area: _area.text.trim(),
                            inchargeName: _incharge.text.trim(),
                            photoUrl: _photoUrl.text.trim(),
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
                  child: Text(_busy ? 'شامل کیا جا رہا ہے…' : 'علاقہ شامل کریں'),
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
