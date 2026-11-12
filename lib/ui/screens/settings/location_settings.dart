import 'dart:async';

import 'package:flutter/material.dart';

import '../../../data/models.dart';
import '../../widgets/common.dart';

class LocationSettingsPage extends StatefulWidget {
  const LocationSettingsPage({super.key, this.onboarding = false});
  final bool onboarding;
  @override
  State<LocationSettingsPage> createState() => _LocationSettingsPageState();
}

class _LocationSettingsPageState extends State<LocationSettingsPage> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<LocationInfo> _results = [];
  bool _searching = false;
  bool _locating = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () => _search(q));
  }

  Future<void> _search(String q) async {
    if (q.trim().length < 2) {
      setState(() => _results = []);
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final r = await AppScope.read(context).api.searchPlaces(q);
      if (mounted) setState(() => _results = r);
    } catch (_) {
      if (mounted) setState(() => _error = 'Search failed. Check your internet connection.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _gps() async {
    setState(() {
      _locating = true;
      _error = null;
    });
    final err = await AppScope.read(context).useDeviceLocation();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _error = err;
    });
    if (err == null) _done();
  }

  Future<void> _pick(LocationInfo l) async {
    await AppScope.read(context).setLocation(l);
    _done();
  }

  void _done() {
    if (widget.onboarding) return;
    if (mounted) {
      toast(context, 'Location updated');
      Navigator.maybePop(context);
    }
  }

  Future<void> _manual() async {
    final lat = TextEditingController();
    final lng = TextEditingController();
    final name = TextEditingController(text: 'Custom location');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter coordinates'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
          const SizedBox(height: 10),
          TextField(controller: lat, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Latitude (e.g. 23.8103)')),
          const SizedBox(height: 10),
          TextField(controller: lng, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Longitude (e.g. 90.4125)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    final la = double.tryParse(lat.text.trim().replaceAll(',', '.'));
    final lo = double.tryParse(lng.text.trim().replaceAll(',', '.'));
    if (la == null || lo == null || la.abs() > 90 || lo.abs() > 180) {
      if (mounted) toast(context, 'Invalid coordinates');
      return;
    }
    await _pick(LocationInfo(
      name: name.text.trim().isEmpty ? 'Custom location' : name.text.trim(),
      country: '',
      countryCode: '',
      latitude: la,
      longitude: lo,
      timezone: '',
      source: LocationSource.manual,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final loc = c.settings.location;

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
      children: [
        if (loc != null)
          AppCard(
            child: Row(children: [
              Icon(Icons.location_on_rounded, color: cs.primary, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(loc.display, style: Theme.of(context).textTheme.titleMedium),
                  Text('${loc.coords} · ${loc.timezone.isEmpty ? c.deviceTimezone : loc.timezone}',
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
                ]),
              ),
            ]),
          ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _locating ? null : _gps,
          icon: _locating
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.my_location_rounded),
          label: Text(_locating ? 'Locating…' : 'Use my current location'),
        ),
        const SizedBox(height: 8),
        if (!widget.onboarding)
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            value: c.settings.autoLocation,
            onChanged: (v) => c.updateSettings((s) => s.copyWith(autoLocation: v), reschedule: false),
            title: const Text('Update automatically'),
            subtitle: const Text('Refresh GPS location each time the app opens (for travellers)'),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(_error!, style: TextStyle(color: cs.error)),
          ),
        const SectionHeader('Search for a city'),
        TextField(
          controller: _query,
          onChanged: _onQuery,
          onSubmitted: _search,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'e.g. Dhaka, London, Makkah…',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _searching ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))) : null,
          ),
        ),
        const SizedBox(height: 8),
        for (final r in _results)
          ListTile(
            leading: const Icon(Icons.place_outlined),
            title: Text(r.name),
            subtitle: Text('${r.country} · ${r.latitude.toStringAsFixed(2)}, ${r.longitude.toStringAsFixed(2)}'),
            onTap: () => _pick(r),
          ),
        const SizedBox(height: 8),
        TextButton.icon(onPressed: _manual, icon: const Icon(Icons.edit_location_alt_outlined), label: const Text('Enter coordinates manually')),
      ],
    );

    if (widget.onboarding) return body;
    return Scaffold(appBar: AppBar(title: const Text('Location')), body: body);
  }
}
