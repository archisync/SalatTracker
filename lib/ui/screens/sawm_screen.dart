import 'package:flutter/material.dart';

import '../../core/hijri.dart';
import '../../core/prayer_models.dart';
import '../../data/models.dart';
import '../../services/app_controller.dart';
import '../widgets/common.dart';
import 'settings/alerts_settings.dart';
import 'today_screen.dart';

/// Why a date is special for fasting, if it is.
String? fastHint(HijriDate h, DateTime date) {
  if (h.isRamadan) return 'Ramadan ${h.day}';
  if ((h.month == 10 && h.day == 1) || (h.month == 12 && h.day >= 10 && h.day <= 13)) {
    return 'Eid / days of Tashreeq — no fasting';
  }
  if (h.month == 12 && h.day == 9) return 'Day of Arafah — sunnah fast';
  if (h.month == 1 && (h.day == 9 || h.day == 10)) return "'Ashura — sunnah fast";
  if (h.day >= 13 && h.day <= 15) return 'White day — sunnah fast';
  if (date.weekday == DateTime.monday || date.weekday == DateTime.thursday) {
    return '${TimeFmt.weekdays[date.weekday - 1]} — sunnah fast';
  }
  if (h.month == 10) return 'Shawwal — six sunnah fasts this month';
  return null;
}

/// Sawm (fasting): today's Sehri and Iftar, their reminders, and a log of
/// fasts by date.
class SawmScreen extends StatefulWidget {
  const SawmScreen({super.key});
  @override
  State<SawmScreen> createState() => _SawmScreenState();
}

class _SawmScreenState extends State<SawmScreen> {
  DateTime? _month;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final today = c.tzh.today();
    final day = c.today;
    final month = _month ?? DateTime(today.year, today.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;

    var keptThisMonth = 0;
    for (var i = 1; i <= daysInMonth; i++) {
      if (c.fast(DateTime(month.year, month.month, i)).kept) keptThisMonth++;
    }
    final keptThisYear = c.sawm.entries.where((e) => e.key.startsWith('${today.year}-') && e.value.kept).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Sawm · fasting')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, scrollBottomPadding(context)),
        children: [
          if (day != null) FastingCard(day: day),
          const SizedBox(height: 12),
          _TodayFast(date: today),
          const SectionHeader('Reminders', icon: Icons.notifications_active_outlined),
          const _Reminders(),
          SectionHeader(
            'Fasting log',
            icon: Icons.calendar_month_outlined,
            trailing: month.year == today.year && month.month == today.month
                ? null
                : TextButton(onPressed: () => setState(() => _month = null), child: const Text('This month')),
          ),
          _MonthCard(
            month: month,
            today: today,
            onPrevious: () => setState(() => _month = DateTime(month.year, month.month - 1)),
            onNext: () => setState(() => _month = DateTime(month.year, month.month + 1)),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 12, runSpacing: 6, children: [
            for (final s in FastStatus.values)
              if (s != FastStatus.none)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(s.icon, size: 14, color: s.color),
                  const SizedBox(width: 4),
                  Text(s.label, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                ]),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _Stat(value: '$keptThisMonth', label: 'Fasts in ${TimeFmt.months[month.month - 1]}')),
            const SizedBox(width: 10),
            Expanded(child: _Stat(value: '$keptThisYear', label: 'Fasts in ${today.year}')),
            const SizedBox(width: 10),
            Expanded(child: _Stat(value: '${c.fastsOwed}', label: 'To make up', color: c.fastsOwed > 0 ? const Color(0xFFEF4444) : null)),
          ]),
          const SectionHeader('Fasts to make up (qada)', icon: Icons.replay_circle_filled_outlined),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('Owed from before this log', style: TextStyle(fontWeight: FontWeight.w500))),
                Stepper2(
                  value: c.sawmOwedExtra,
                  min: 0,
                  max: 3000,
                  signed: false,
                  suffix: '',
                  onChanged: c.setSawmOwedExtra,
                ),
              ]),
              const SizedBox(height: 8),
              Text(
                'A Ramadan fast marked "Missed" or "Excused" is added to the count automatically, and each '
                '"make-up (qada)" fast takes one off.',
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// Today's fast and a button to mark it.
class _TodayFast extends StatelessWidget {
  const _TodayFast({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final status = c.fast(date);
    final hint = fastHint(HijriDate.fromGregorian(date, adjustDays: c.settings.hijriAdjust), date);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      onTap: () => showFastSheet(context, date),
      child: Row(children: [
        Icon(status.icon, color: status.color, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Today · ${TimeFmt.dateShort(date)}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            Text(status == FastStatus.none ? 'Are you fasting today?' : status.label,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            if (hint != null) Text(hint, style: TextStyle(fontSize: 12, color: cs.primary)),
          ]),
        ),
        FilledButton.tonal(
          onPressed: () => showFastSheet(context, date),
          child: Text(status == FastStatus.none ? 'Mark' : 'Change'),
        ),
      ]),
    );
  }
}

/// Sehri and Iftar-preparation reminders. They are the same alerts as in
/// Settings → Alarms & notifications, so sound and style are set there.
class _Reminders extends StatelessWidget {
  const _Reminders();

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final day = c.today;
    String? at(DateTime? t) => t == null ? null : TimeFmt.hm(c.tzh.local(t), h24: s.use24h);
    return SettingsGroup(children: [
      _ReminderOption(
        alertKey: AlertKey.suhoor,
        icon: Icons.free_breakfast_rounded,
        title: 'Sehri reminder',
        offHint: 'Wake up in time for Sehri',
        unit: 'before Sehri ends',
        today: at(day?.imsak),
      ),
      _ReminderOption(
        alertKey: AlertKey.iftar,
        icon: Icons.restaurant_rounded,
        title: 'Iftar preparation reminder',
        offHint: 'A heads-up to get Iftar ready',
        unit: 'before Iftar',
        today: at(day?[Prayer.maghrib]),
      ),
      SwitchTile(
        icon: Icons.event_available_outlined,
        title: 'Only on fasting days',
        subtitle: s.suhoorOnlyRamadan
            ? 'Rings in Ramadan and on the days you mark as fasting'
            : 'Rings every day',
        value: s.suhoorOnlyRamadan,
        onChanged: (v) => c.updateSettings((x) => x.copyWith(suhoorOnlyRamadan: v)),
      ),
      SettingTile(
        icon: Icons.timelapse_rounded,
        title: 'Sehri ends',
        subtitle: s.imsakMinutes == 0 ? 'At Fajr' : '${s.imsakMinutes} min before Fajr',
        trailing: Stepper2(
          value: s.imsakMinutes,
          min: 0,
          max: 30,
          signed: false,
          onChanged: (v) => c.updateSettings((x) => x.copyWith(imsakMinutes: v)),
        ),
      ),
    ]);
  }
}

class _ReminderOption extends StatelessWidget {
  const _ReminderOption({
    required this.alertKey,
    required this.icon,
    required this.title,
    required this.offHint,
    required this.unit,
    required this.today,
  });
  final AlertKey alertKey;
  final IconData icon;
  final String title;
  final String offHint;

  /// What the minutes count back from, e.g. "before Iftar".
  final String unit;

  /// Today's Sehri / Iftar time, already formatted.
  final String? today;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final a = c.settings.alert(alertKey);
    Future<void> set(AlertConfig v) => c.updateSettings((s) => s.withAlert(alertKey, v));
    // Turning it back on restores the default style when it had none.
    final onStyle = AlertConfig.defaultFor(alertKey).style == AlertStyle.off ? AlertStyle.notification : AlertConfig.defaultFor(alertKey).style;

    return Column(mainAxisSize: MainAxisSize.min, children: [
      SwitchTile(
        icon: icon,
        title: title,
        subtitle: !a.enabled
            ? offHint
            : [
                a.preMinutes > 0 ? '${a.preMinutes} min $unit' : 'At the time itself',
                if (today != null) 'today $today',
                a.style.label,
              ].join(' · '),
        value: a.enabled,
        onChanged: (v) => set(a.copyWith(style: v ? onStyle : AlertStyle.off)),
      ),
      if (a.enabled)
        Padding(
          padding: const EdgeInsets.fromLTRB(72, 0, 8, 10),
          child: Row(children: [
            Expanded(child: Text('Minutes $unit', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant))),
            Stepper2(value: a.preMinutes, min: 0, max: 180, signed: false, onChanged: (v) => set(a.copyWith(preMinutes: v))),
            IconButton(
              tooltip: 'Sound, style and message',
              icon: const Icon(Icons.tune_rounded, size: 20),
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => AlertDetailPage(alertKey: alertKey))),
            ),
          ]),
        ),
    ]);
  }
}

/// One month of the fasting log; tap a day to mark it.
class _MonthCard extends StatelessWidget {
  const _MonthCard({required this.month, required this.today, required this.onPrevious, required this.onNext});
  final DateTime month;
  final DateTime today;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final count = DateTime(month.year, month.month + 1, 0).day;
    // Monday-first grid: blanks before the 1st, then the days.
    final cells = <DateTime?>[
      for (var i = 1; i < DateTime(month.year, month.month, 1).weekday; i++) null,
      for (var i = 1; i <= count; i++) DateTime(month.year, month.month, i),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    HijriDate hijri(DateTime d) => HijriDate.fromGregorian(d, adjustDays: c.settings.hijriAdjust);
    final hFirst = hijri(DateTime(month.year, month.month, 1));
    final hLast = hijri(DateTime(month.year, month.month, count));

    Widget cell(DateTime? d) {
      if (d == null) return const Expanded(child: SizedBox(height: 56));
      final status = c.fast(d);
      final h = hijri(d);
      final isToday = d == today;
      final marked = status != FastStatus.none;
      // Unmarked days worth fasting (Ramadan, sunnah days) get a soft tint.
      final suggested = !marked && fastHint(h, d) != null && !fastHint(h, d)!.contains('no fasting');
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => showFastSheet(context, d),
            child: Container(
              // A minimum, so larger text sizes can grow the row.
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(vertical: 2),
              decoration: BoxDecoration(
                color: marked
                    ? status.color.withValues(alpha: 0.2)
                    : (suggested ? cs.primary.withValues(alpha: h.isRamadan ? 0.12 : 0.06) : null),
                borderRadius: BorderRadius.circular(12),
                border: isToday ? Border.all(color: cs.primary, width: 1.5) : null,
              ),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${d.day}', style: TextStyle(fontSize: 14, fontWeight: isToday || marked ? FontWeight.w700 : FontWeight.w500)),
                Text('${h.day}', style: TextStyle(fontSize: 9.5, color: cs.onSurfaceVariant)),
                if (marked) Icon(status.icon, size: 12, color: status.color) else const SizedBox(height: 12),
              ]),
            ),
          ),
        ),
      );
    }

    return AppCard(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      child: Column(children: [
        Row(children: [
          IconButton(tooltip: 'Previous month', onPressed: onPrevious, icon: const Icon(Icons.chevron_left_rounded)),
          Expanded(
            child: Column(children: [
              Text('${TimeFmt.months[month.month - 1]} ${month.year}', style: Theme.of(context).textTheme.titleMedium),
              Text(
                hFirst.month == hLast.month
                    ? '${hFirst.monthName} ${hFirst.year} AH'
                    : '${hFirst.monthName} – ${hLast.monthName} ${hLast.year} AH',
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
              ),
            ]),
          ),
          IconButton(tooltip: 'Next month', onPressed: onNext, icon: const Icon(Icons.chevron_right_rounded)),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          for (final w in TimeFmt.weekdaysShort)
            Expanded(
              child: Text(w,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
            ),
        ]),
        const SizedBox(height: 4),
        for (var r = 0; r < cells.length; r += 7) Row(children: [for (final d in cells.sublist(r, r + 7)) cell(d)]),
        const SizedBox(height: 6),
        Text('Tap a day to mark it. The small number is the Hijri date; tinted days are Ramadan or sunnah fasts.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.color});
  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: color)),
          Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      );
}

/// Bottom sheet for marking the fast of [date]. Future days can only be
/// planned; "Missed" and "Excused" are offered for Ramadan days, a make-up
/// fast for the other days.
Future<void> showFastSheet(BuildContext context, DateTime date) async {
  final AppController c = AppScope.read(context);
  final today = c.tzh.today();
  final current = c.fast(date);
  final ramadan = c.isRamadan(date);
  final options = <FastStatus>[
    if (!date.isBefore(today)) FastStatus.planned,
    if (!date.isAfter(today)) ...[
      FastStatus.fasted,
      if (ramadan) ...[FastStatus.missed, FastStatus.excused] else FastStatus.qada,
    ],
    FastStatus.none,
  ];
  final hint = fastHint(HijriDate.fromGregorian(date, adjustDays: c.settings.hijriAdjust), date);

  final r = await showModalBottomSheet<FastStatus>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Fast · ${TimeFmt.dateShort(date)}', style: Theme.of(ctx).textTheme.titleLarge),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(hint, style: TextStyle(color: Theme.of(ctx).colorScheme.primary, fontSize: 12.5)),
            ),
          const SizedBox(height: 8),
          for (final s in options)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(s.icon, color: s.color),
              title: Text(s == FastStatus.none ? 'Clear' : s.label),
              trailing: s == current ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.pop(ctx, s),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    ),
  );
  if (r != null && context.mounted) {
    haptic(context, true);
    await c.setFast(date, r);
  }
}
