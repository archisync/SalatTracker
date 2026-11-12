import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/prayer_models.dart';
import '../../data/models.dart';
import '../widgets/common.dart';
import '../widgets/mosque_choice.dart';

const mosqueColors = [
  Color(0xFF0EA5E9),
  Color(0xFF2563EB),
  Color(0xFF0891B2),
  Color(0xFF4F6BED),
  Color(0xFF0D9488),
  Color(0xFF7C3AED),
];

class MosquesScreen extends StatelessWidget {
  const MosquesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    // Inside the shell this page extends behind the bottom navigation bar;
    // the bar's real height (it grows with the system navigation area) is
    // reported as bottom padding, so lift the button by exactly that much.
    final barHeight = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      appBar: AppBar(title: const Text('My mosques')),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: barHeight),
        child: FloatingActionButton.extended(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MosqueEditor())),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add mosque'),
        ),
      ),
      body: c.mosques.isEmpty
          ? Center(
              child: Padding(
                padding: EdgeInsets.fromLTRB(32, 32, 32, 32 + barHeight + 72),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.mosque_rounded, size: 72, color: cs.primary.withValues(alpha: 0.5)),
                  const SizedBox(height: 16),
                  Text('Add the mosques you pray at', style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text(
                    'Save iqamah (jama\'ah) times for Mosque 1, Mosque 2, Mosque 3…, choose which one you attend for each prayer '
                    'or for a particular day, and get reminded before the congregation starts.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ]),
              ),
            )
          : ReorderableListView.builder(
              // Room for the floating button below the last card.
              padding: EdgeInsets.fromLTRB(16, 0, 16, barHeight + 96),
              header: const _PlanCard(),
              itemCount: c.mosques.length,
              onReorderItem: c.reorderMosques,
              itemBuilder: (context, i) {
                final m = c.mosques[i];
                return Padding(
                  key: ValueKey(m.id),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _MosqueCard(mosque: m, active: c.settings.activeMosqueId == m.id),
                );
              },
            ),
    );
  }
}

/// "Where you pray": the usual mosque for each prayer, and one-off choices
/// for a particular date.
class _PlanCard extends StatefulWidget {
  const _PlanCard();
  @override
  State<_PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<_PlanCard> {
  /// The date being planned; null edits the usual (every-day) choices.
  DateTime? _date;

  Future<void> _pickDate(DateTime today, DateTime? current) async {
    final d = await showDatePicker(
      context: context,
      initialDate: current ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
      helpText: 'Plan a day',
    );
    if (d != null && mounted) setState(() => _date = DateTime(d.year, d.month, d.day));
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final h24 = c.settings.use24h;
    final today = c.tzh.today();
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    // A planned date that has passed falls back to the usual plan.
    final date = _date != null && _date!.isBefore(today) ? null : _date;
    final dayKey = date == null ? null : TimeFmt.key(date);
    final day = date == null ? null : c.dayFor(date);
    final overrides = dayKey == null ? null : c.settings.dayMosques[dayKey];
    // Label of the date chip when a date other than today/tomorrow is planned.
    final otherDate = date != null && date != today && date != tomorrow ? TimeFmt.dateShort(date) : null;

    Widget chip(String label, bool selected, VoidCallback onTap, {IconData? icon}) => ChoiceChip(
          avatar: icon == null ? null : Icon(icon, size: 16),
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          onSelected: (_) => onTap(),
        );

    Widget row(Prayer p) {
      final dayChoice = overrides?[p];
      final label = dayChoice != null ? mosqueChoiceLabel(c, dayChoice) : usualMosqueLabel(c, p);
      final changed = date == null ? c.settings.prayerMosques.containsKey(p) : dayChoice != null;
      final at = day == null ? null : c.jamaahFor(day, p)?.at;
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showMosqueChoiceSheet(context, prayer: p, date: date),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: Row(children: [
            Icon(p.icon, size: 18, color: cs.primary),
            const SizedBox(width: 10),
            SizedBox(
              width: 76,
              child: Text(p.labelOn(date ?? DateTime(2000, 1, 3)),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: changed ? cs.primary : cs.onSurfaceVariant,
                  fontWeight: changed ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (at != null) ...[
              const SizedBox(width: 8),
              Text(TimeFmt.hm(c.tzh.local(at), h24: h24),
                  style: const TextStyle(fontSize: 12.5, fontFeatures: [FontFeature.tabularFigures()])),
            ],
            Icon(Icons.chevron_right_rounded, size: 20, color: cs.onSurfaceVariant),
          ]),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.route_rounded, size: 18, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text('Where you pray', style: Theme.of(context).textTheme.titleMedium)),
            if (date != null)
              TextButton(
                onPressed: () => showMosqueChoiceSheet(context, date: date),
                child: const Text('Whole day…'),
              )
            else if (c.settings.prayerMosques.isNotEmpty)
              TextButton(
                onPressed: () => c.setMosqueChoice(),
                child: const Text('Reset'),
              ),
          ]),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 4, children: [
            chip('Every day', date == null, () => setState(() => _date = null)),
            chip('Today', date == today, () => setState(() => _date = today)),
            chip('Tomorrow', date == tomorrow, () => setState(() => _date = tomorrow)),
            chip(otherDate ?? 'Pick a date', otherDate != null, () => _pickDate(today, date), icon: Icons.event_rounded),
          ]),
          const SizedBox(height: 6),
          for (final p in Prayer.fard) row(p),
          const SizedBox(height: 4),
          Text(
            date == null
                ? 'Tap a prayer to pray it at another mosque every day. The default mosque is used for the rest.'
                : 'Changes apply to ${TimeFmt.dateShort(date)} only — your usual plan stays as it is.',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ]),
      ),
    );
  }
}

class _MosqueCard extends StatelessWidget {
  const _MosqueCard({required this.mosque, required this.active});
  final Mosque mosque;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final day = c.today;
    final color = mosqueColors[mosque.colorIndex % mosqueColors.length];
    final loc = c.settings.location;
    String? distance;
    if (loc != null && mosque.hasLocation) {
      final km = Geolocator.distanceBetween(loc.latitude, loc.longitude, mosque.latitude!, mosque.longitude!) / 1000;
      distance = km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';
    }
    // The prayers planned at this mosque today.
    final here = <Prayer>{
      if (day != null)
        for (final p in Prayer.fard)
          if (c.jamaahFor(day, p)?.mosque?.id == mosque.id) p,
    };
    return AppCard(
      padding: const EdgeInsets.all(16),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MosqueEditor(mosque: mosque))),
      color: active ? cs.primaryContainer.withValues(alpha: 0.35) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.mosque_rounded, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(mosque.name, style: Theme.of(context).textTheme.titleMedium),
              if (mosque.address.isNotEmpty || distance != null)
                Text([mosque.address, ?distance].where((s) => s.isNotEmpty).join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
            ]),
          ),
          if (active)
            const Pill(label: 'DEFAULT', icon: Icons.star_rounded)
          else
            TextButton(onPressed: () => c.setActiveMosque(mosque.id), child: const Text('Set as default')),
        ]),
        if (day != null) ...[
          const SizedBox(height: 14),
          Row(children: [
            for (final p in Prayer.fard)
              Expanded(
                child: Column(children: [
                  Text(p.labelOn(day.date),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: here.contains(p) ? cs.primary : cs.onSurfaceVariant)),
                  const SizedBox(height: 2),
                  Text(
                    TimeFmt.hmShort(c.tzh.local(c.iqamahFor(day, p, mosque)!), h24: c.settings.use24h),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: here.contains(p) ? cs.primary : null,
                    ),
                  ),
                ]),
              ),
          ]),
          const SizedBox(height: 10),
          Text(
            here.isEmpty
                ? 'Not planned for any prayer today'
                : here.length == Prayer.fard.length
                    ? 'Planned for every prayer today'
                    : 'Planned today for ${here.map((p) => p.labelOn(day.date)).join(', ')}',
            style: TextStyle(fontSize: 12, color: here.isEmpty ? cs.onSurfaceVariant : cs.primary),
          ),
        ],
        if (mosque.jumuah.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text("Jumu'ah: ${mosque.jumuah.map((m) => minutesToHm(m, h24: c.settings.use24h)).join(', ')}",
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ],
      ]),
    );
  }
}

class MosqueEditor extends StatefulWidget {
  const MosqueEditor({super.key, this.mosque});
  final Mosque? mosque;
  @override
  State<MosqueEditor> createState() => _MosqueEditorState();
}

class _MosqueEditorState extends State<MosqueEditor> {
  late Mosque m;
  late final TextEditingController _name;
  late final TextEditingController _address;
  late final TextEditingController _notes;
  bool _locating = false;
  late final String _initial;

  Mosque get _edited => m.copyWith(name: _name.text.trim(), address: _address.text.trim(), notes: _notes.text.trim());
  bool get _dirty => jsonEncode(_edited.toJson()) != _initial;

  void _onText() => setState(() {});

  @override
  void initState() {
    super.initState();
    final c = AppScope.read(context);
    m = widget.mosque ??
        Mosque(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          name: c.nextMosqueName(),
          colorIndex: c.mosques.length % mosqueColors.length,
        );
    _name = TextEditingController(text: m.name);
    _address = TextEditingController(text: m.address);
    _notes = TextEditingController(text: m.notes);
    _initial = jsonEncode(_edited.toJson());
    for (final t in [_name, _address, _notes]) {
      t.addListener(_onText);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final c = AppScope.read(context);
    final name = _name.text.trim().isEmpty ? c.nextMosqueName() : _name.text.trim();
    await c.saveMosque(_edited.copyWith(name: name));
    if (mounted) {
      toast(context, 'Mosque saved');
      Navigator.pop(context);
    }
  }

  Future<void> _useHere() async {
    setState(() => _locating = true);
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      );
      if (!mounted) return;
      setState(() => m = m.copyWith(latitude: pos.latitude, longitude: pos.longitude));
    } catch (_) {
      if (!mounted) return;
      final loc = AppScope.read(context).settings.location;
      if (loc != null) setState(() => m = m.copyWith(latitude: loc.latitude, longitude: loc.longitude));
      if (mounted) toast(context, 'Could not get GPS fix — used your saved location instead.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final h24 = c.settings.use24h;
    final day = c.today;
    final existing = widget.mosque != null;

    return PopScope(
      // Leaving with unsaved edits asks first instead of silently dropping them.
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await confirm(context, 'Discard changes?', 'Your edits to this mosque have not been saved.', ok: 'Discard', destructive: true);
        if (discard && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(existing ? 'Edit mosque' : 'New mosque'),
        actions: [
          if (existing)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (await confirm(context, 'Delete ${m.name}?', 'Its iqamah times will be removed.', ok: 'Delete', destructive: true)) {
                  await c.deleteMosque(m.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name', prefixIcon: Icon(Icons.mosque_outlined))),
          const SizedBox(height: 12),
          TextField(controller: _address, decoration: const InputDecoration(labelText: 'Address (optional)', prefixIcon: Icon(Icons.place_outlined))),
          const SizedBox(height: 12),
          Wrap(spacing: 10, children: [
            for (var i = 0; i < mosqueColors.length; i++)
              GestureDetector(
                onTap: () => setState(() => m = m.copyWith(colorIndex: i)),
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: mosqueColors[i],
                  child: m.colorIndex == i ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                ),
              ),
          ]),
          const SectionHeader('Iqamah times'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(children: [
              for (final p in Prayer.fard) _IqamahRow(
                prayer: p,
                rule: m.rule(p),
                preview: day == null ? null : TimeFmt.hm(c.tzh.local(c.iqamahFor(day, p, m)!), h24: h24),
                defaultFixed: () {
                  if (day == null) return 13 * 60;
                  // Today's adhan plus the current offset, rounded up to 5 minutes.
                  final adhan = c.tzh.local(day[p]);
                  final mins = adhan.hour * 60 + adhan.minute + m.rule(p).offsetMinutes;
                  return (((mins + 4) ~/ 5) * 5) % (24 * 60);
                }(),
                h24: h24,
                onChanged: (r) => setState(() => m = m.copyWith(iqamah: {...m.iqamah, p: r})),
              ),
            ]),
          ),
          SectionHeader("Jumu'ah (Friday)",
              trailing: TextButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add time'),
                onPressed: () async {
                  final t = await pickTimeOfDay(context, 13 * 60 + 30, h24: h24);
                  if (t != null) setState(() => m = m.copyWith(jumuah: ([...m.jumuah, t]..sort())));
                },
              )),
          if (m.jumuah.isEmpty)
            Text("No Jumu'ah time set — the Dhuhr iqamah rule is used on Fridays.",
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5))
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in m.jumuah)
                InputChip(
                  label: Text(minutesToHm(t, h24: h24)),
                  onDeleted: () => setState(() => m = m.copyWith(jumuah: [...m.jumuah]..remove(t))),
                ),
            ]),
          const SectionHeader('Location'),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.hasLocation ? '${m.latitude!.toStringAsFixed(5)}, ${m.longitude!.toStringAsFixed(5)}' : 'Not set',
                  style: const TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: _locating ? null : _useHere,
                  icon: _locating
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.my_location_rounded, size: 18),
                  label: const Text("I'm at this mosque"),
                ),
                if (m.hasLocation)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await c.setLocation(LocationInfo(
                        name: _name.text.trim().isEmpty ? m.name : _name.text.trim(),
                        country: c.settings.location?.country ?? '',
                        countryCode: c.settings.location?.countryCode ?? '',
                        latitude: m.latitude!,
                        longitude: m.longitude!,
                        timezone: c.settings.location?.timezone ?? '',
                        source: LocationSource.mosque,
                      ));
                      if (context.mounted) toast(context, 'Prayer times now use this mosque\'s location');
                    },
                    icon: const Icon(Icons.place_rounded, size: 18),
                    label: const Text('Use for prayer times'),
                  ),
                if (m.hasLocation)
                  TextButton(onPressed: () => setState(() => m = m.copyWith(clearLocation: true)), child: const Text('Clear')),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _notes,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Notes (imam, parking, classes…)', alignLabelWithHint: true),
          ),
        ],
      ),
      ),
    );
  }
}

class _IqamahRow extends StatelessWidget {
  const _IqamahRow({required this.prayer, required this.rule, required this.preview, required this.defaultFixed, required this.h24, required this.onChanged});
  final Prayer prayer;
  final IqamahRule rule;
  final String? preview;

  /// Sensible first value when switching to a fixed time (minutes after midnight).
  final int defaultFixed;
  final bool h24;
  final ValueChanged<IqamahRule> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(prayer.icon, size: 20, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(prayer.label, style: const TextStyle(fontWeight: FontWeight.w600))),
          if (preview != null) Text('Today $preview', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          SegmentedButton<IqamahMode>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: IqamahMode.offset, label: Text('After adhan')),
              ButtonSegment(value: IqamahMode.fixed, label: Text('Fixed')),
            ],
            selected: {rule.mode},
            onSelectionChanged: (s) => onChanged(rule.copyWith(
              mode: s.first,
              // A fixed time left at 00:00 would silently fall back to the adhan.
              fixedMinutes: s.first == IqamahMode.fixed && rule.fixedMinutes == 0 ? defaultFixed : null,
            )),
          ),
          const Spacer(),
          if (rule.mode == IqamahMode.offset)
            Stepper2(value: rule.offsetMinutes, min: 0, max: 120, signed: false, onChanged: (v) => onChanged(rule.copyWith(offsetMinutes: v)))
          else
            OutlinedButton(
              onPressed: () async {
                final t = await pickTimeOfDay(context, rule.fixedMinutes == 0 ? defaultFixed : rule.fixedMinutes, h24: h24);
                if (t != null) onChanged(rule.copyWith(fixedMinutes: t));
              },
              child: Text(minutesToHm(rule.fixedMinutes, h24: h24)),
            ),
        ]),
      ]),
    );
  }
}
