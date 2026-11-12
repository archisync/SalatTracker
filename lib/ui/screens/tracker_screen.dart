import 'package:flutter/material.dart';

import '../../core/prayer_models.dart';
import '../../data/models.dart';
import '../widgets/common.dart';
import 'today_screen.dart';

class TrackerScreen extends StatefulWidget {
  const TrackerScreen({super.key});
  @override
  State<TrackerScreen> createState() => _TrackerScreenState();
}

class _TrackerScreenState extends State<TrackerScreen> {
  DateTime? _selected;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final today = c.tzh.today();
    final sel = _selected ?? today;
    final rec = c.record(sel);

    // Last 30 days stats.
    final last30 = [for (var i = 29; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
    final counts = <PrayerStatus, int>{};
    var prayed7 = 0;
    for (var i = 0; i < last30.length; i++) {
      final r = c.record(last30[i]);
      for (final p in Prayer.fard) {
        final s = r.status(p);
        counts[s] = (counts[s] ?? 0) + 1;
        if (i >= 23 && s.prayed) prayed7++;
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Prayer tracker'), actions: [
        if (sel != today)
          TextButton(onPressed: () => setState(() => _selected = null), child: const Text('Today')),
        IconButton(
          tooltip: 'Pick a date',
          icon: const Icon(Icons.event_rounded),
          onPressed: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: sel,
              firstDate: DateTime(today.year - 5),
              lastDate: today,
            );
            if (d != null && mounted) setState(() => _selected = DateTime(d.year, d.month, d.day));
          },
        ),
        const SizedBox(width: 4),
      ]),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, scrollBottomPadding(context)),
        children: [
          _WeekStrip(selected: sel, today: today, onSelect: (d) => setState(() => _selected = d == today ? null : d)),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(sel == today ? 'Today' : TimeFmt.date(sel), style: Theme.of(context).textTheme.titleMedium),
                ),
                Pill(label: '${rec.prayedCount}/5 prayed', icon: Icons.check_circle_rounded),
              ]),
              const SizedBox(height: 6),
              for (final p in Prayer.fard)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(p.icon, color: cs.primary),
                  title: Text(p.labelOn(sel), style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(rec.status(p).label, style: TextStyle(color: rec.status(p).color, fontSize: 12.5)),
                  trailing: Wrap(spacing: 2, children: [
                    for (final s in [PrayerStatus.jamaah, PrayerStatus.onTime, PrayerStatus.late, PrayerStatus.missed])
                      IconButton(
                        tooltip: s.label,
                        visualDensity: VisualDensity.compact,
                        isSelected: rec.status(p) == s,
                        style: IconButton.styleFrom(
                          backgroundColor: rec.status(p) == s ? s.color.withValues(alpha: 0.16) : null,
                        ),
                        icon: Icon(s.icon, color: rec.status(p) == s ? s.color : cs.outline),
                        onPressed: !c.canMark(sel, p)
                            ? null
                            : () {
                                haptic(context);
                                c.setStatus(sel, p, rec.status(p) == s ? PrayerStatus.none : s);
                              },
                      ),
                  ]),
                  onTap: () => showStatusSheet(context, sel, p),
                  onLongPress: () => showStatusSheet(context, sel, p),
                ),
              if (Prayer.fard.any((p) => rec.status(p) == PrayerStatus.none && c.canMark(sel, p)))
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    icon: const Icon(Icons.done_all_rounded, size: 18),
                    label: const Text('Mark the rest as prayed'),
                    onPressed: () async {
                      haptic(context, true);
                      final n = await c.markAllPrayed(sel, PrayerStatus.onTime);
                      if (context.mounted && n > 0) toast(context, '$n prayer${n == 1 ? '' : 's'} marked on time');
                    },
                  ),
                ),
            ]),
          ),
          if (c.settings.trackExtras) ...[
            const SectionHeader('Extra good deeds'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in ExtraDeed.values)
                FilterChip(
                  label: Text(e.label),
                  selected: rec.extras.contains(e),
                  onSelected: (_) {
                    haptic(context);
                    c.toggleExtra(sel, e);
                  },
                ),
            ]),
          ],
          const SectionHeader('Your progress'),
          Row(children: [
            Expanded(child: _Stat(value: '${c.streak}', label: 'Day streak', icon: Icons.local_fire_department_rounded, color: const Color(0xFFF97316))),
            const SizedBox(width: 10),
            Expanded(child: _Stat(value: '${c.bestStreak}', label: 'Best streak', icon: Icons.emoji_events_rounded, color: const Color(0xFFEAB308))),
            const SizedBox(width: 10),
            Expanded(child: _Stat(value: '${(prayed7 / 35 * 100).round()}%', label: 'Last 7 days', icon: Icons.insights_rounded, color: cs.primary)),
          ]),
          const SizedBox(height: 12),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Last 30 days', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 14),
              SizedBox(height: 120, child: _Bars(days: last30)),
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 6, children: [
                for (final s in PrayerStatus.values.where((s) => s != PrayerStatus.none))
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 5),
                    Text('${s.label} ${counts[s] ?? 0}', style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                  ]),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Per-prayer consistency (30 days)', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 10),
              for (final p in Prayer.fard)
                Builder(builder: (_) {
                  final n = last30.where((d) => c.record(d).status(p).prayed).length;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      SizedBox(width: 70, child: Text(p.label, style: const TextStyle(fontWeight: FontWeight.w500))),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(value: n / 30, minHeight: 10, backgroundColor: cs.surfaceContainerHigh),
                        ),
                      ),
                      SizedBox(width: 46, child: Text('$n/30', textAlign: TextAlign.end, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12))),
                    ]),
                  );
                }),
            ]),
          ),
          SectionHeader('Qada (missed prayers to make up)', icon: Icons.replay_rounded,
              trailing: Text('${c.qada.values.fold<int>(0, (a, b) => a + b)} total', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12))),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(children: [
              for (final p in Prayer.fard)
                Row(children: [
                  Icon(p.icon, size: 20, color: cs.primary),
                  const SizedBox(width: 10),
                  Expanded(child: Text(p.label, style: const TextStyle(fontWeight: FontWeight.w500))),
                  Stepper2(
                    value: c.qada[p] ?? 0,
                    min: 0,
                    max: 100000,
                    signed: false,
                    suffix: '',
                    onChanged: (v) {
                      haptic(context);
                      c.setQada(p, v);
                    },
                  ),
                ]),
              const SizedBox(height: 4),
              Text('Marking a prayer as "Missed" adds it here automatically. Tap − after making one up, or tap a prayer above for "Made up (qada)".',
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
              const SizedBox(height: 4),
            ]),
          ),
        ],
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.selected, required this.today, required this.onSelect});
  final DateTime selected;
  final DateTime today;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final days = [for (var i = 13; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        reverse: true,
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final d = days[days.length - 1 - i];
          final sel = d == selected;
          final n = c.record(d).prayedCount;
          return InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => onSelect(d),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 56,
              decoration: BoxDecoration(
                color: sel ? cs.primary : cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: sel ? cs.primary : cs.outlineVariant),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(TimeFmt.weekdaysShort[d.weekday - 1], style: TextStyle(fontSize: 11.5, color: sel ? cs.onPrimary.withValues(alpha: 0.75) : cs.onSurfaceVariant)),
                Text('${d.day}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: sel ? cs.onPrimary : cs.onSurface)),
                const SizedBox(height: 4),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var k = 0; k < 5; k++)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: k < n ? (sel ? cs.onPrimary : const Color(0xFF22C55E)) : (sel ? cs.onPrimary.withValues(alpha: 0.3) : cs.outlineVariant),
                      ),
                    ),
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.icon, required this.color});
  final String value;
  final String label;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color),
          const SizedBox(height: 8),
          Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      );
}

class _Bars extends StatelessWidget {
  const _Bars({required this.days});
  final List<DateTime> days;
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    const order = [PrayerStatus.jamaah, PrayerStatus.onTime, PrayerStatus.late, PrayerStatus.qada, PrayerStatus.missed];
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final d in days)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1.5),
            child: LayoutBuilder(builder: (context, box) {
              final r = c.record(d);
              final seg = box.maxHeight / 5;
              return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (r.isEmpty)
                  Container(height: 3, decoration: BoxDecoration(color: cs.outlineVariant, borderRadius: BorderRadius.circular(2))),
                for (final s in order)
                  for (final p in Prayer.fard)
                    if (r.status(p) == s)
                      Container(
                        height: seg - 1,
                        margin: const EdgeInsets.only(top: 1),
                        decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(2)),
                      ),
              ]);
            }),
          ),
        ),
    ]);
  }
}
