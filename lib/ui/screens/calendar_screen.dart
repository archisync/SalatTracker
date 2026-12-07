import 'package:flutter/material.dart';

import '../../core/prayer_models.dart';
import '../../data/models.dart';
import '../widgets/common.dart';

// Sunrise / sunset columns are yellow, Sehri / Iftar columns blue; the five
// prayers keep the normal text colour.
const _sunYellow = Color(0xFFFACC15);
const _fastingBlue = Color(0xFF38BDF8);

DateTime _timeOf(PrayerDay d, TimetableColumn col) => switch (col) {
      TimetableColumn.sehri => d.imsak,
      TimetableColumn.fajr => d[Prayer.fajr],
      TimetableColumn.sunrise => d[Prayer.sunrise],
      TimetableColumn.dhuhr => d[Prayer.dhuhr],
      TimetableColumn.asr => d[Prayer.asr],
      TimetableColumn.sunset => d.sunset,
      TimetableColumn.iftar => d[Prayer.maghrib],
      TimetableColumn.maghrib => d[Prayer.maghrib],
      TimetableColumn.isha => d[Prayer.isha],
    };

/// Background tint of a column's cells (null for the prayer columns).
Color? _tint(TimetableColumn col, bool dark) {
  if (col.isSun) return _sunYellow.withValues(alpha: dark ? 0.2 : 0.3);
  if (col.isFasting) return _fastingBlue.withValues(alpha: dark ? 0.2 : 0.22);
  return null;
}

/// Text colour of a column's cells (null for the prayer columns).
Color? _ink(TimetableColumn col, bool dark) {
  if (col.isSun) return dark ? const Color(0xFFFDE047) : const Color(0xFF854D0E);
  if (col.isFasting) return dark ? const Color(0xFF7DD3FC) : const Color(0xFF075985);
  return null;
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime? _month;

  void _chooseColumns() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ColumnsSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final today = c.tzh.today();
    final month = _month ??= DateTime(today.year, today.month);
    final count = DateTime(month.year, month.month + 1, 0).day;
    final days = c.daysFrom(month, count);
    final h24 = c.settings.use24h;
    // Always in the enum's order: Sehri, Fajr, Rise, Dhuhr, Asr, Set, Iftar, Maghrib, Isha.
    final cols = [
      for (final col in TimetableColumn.values)
        if (c.settings.timetableColumns.contains(col)) col,
    ];
    final hFirst = days.isEmpty ? null : days.first.hijri;
    final hLast = days.isEmpty ? null : days.last.hijri;

    return Scaffold(
      appBar: AppBar(title: const Text('Monthly timetable'), actions: [
        if (month.year != today.year || month.month != today.month)
          TextButton.icon(
            onPressed: () => setState(() => _month = DateTime(today.year, today.month)),
            icon: const Icon(Icons.today_rounded, size: 18),
            label: const Text('This month'),
          ),
        IconButton(
          tooltip: 'Choose columns',
          icon: const Icon(Icons.settings_outlined),
          onPressed: _chooseColumns,
        ),
        const SizedBox(width: 4),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            IconButton.filledTonal(
              tooltip: 'Previous month',
              onPressed: () => setState(() => _month = DateTime(month.year, month.month - 1)),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Column(children: [
                Text('${TimeFmt.months[month.month - 1]} ${month.year}', style: Theme.of(context).textTheme.titleLarge),
                if (hFirst != null && hLast != null)
                  Text(
                    hFirst.month == hLast.month
                        ? '${hFirst.monthName} ${hFirst.year} AH'
                        : '${hFirst.monthName} – ${hLast.monthName} ${hLast.year} AH',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                  ),
              ]),
            ),
            IconButton.filledTonal(
              tooltip: 'Next month',
              onPressed: () => setState(() => _month = DateTime(month.year, month.month + 1)),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            SizedBox(width: 52, child: Text('Date', style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w600, fontSize: 12))),
            for (final col in cols)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                  decoration: BoxDecoration(
                    // Solid chips so the colours also read on the blue header.
                    color: col.isSun ? _sunYellow : (col.isFasting ? const Color(0xFFBAE6FD) : null),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      col.short,
                      maxLines: 1,
                      style: TextStyle(
                        color: col.isSun
                            ? const Color(0xFF422006)
                            : (col.isFasting ? const Color(0xFF0C4A6E) : cs.onPrimary),
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
            itemCount: days.length,
            itemBuilder: (context, i) {
              final d = days[i];
              final isToday = d.date == today;
              final friday = d.isFriday;
              return Container(
                margin: const EdgeInsets.only(bottom: 4),
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                decoration: BoxDecoration(
                  color: isToday ? cs.primaryContainer : (i.isEven ? cs.surfaceContainerLow : Colors.transparent),
                  borderRadius: BorderRadius.circular(12),
                  border: isToday ? Border.all(color: cs.primary, width: 1.5) : null,
                ),
                child: Row(children: [
                  SizedBox(
                    width: 52,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${d.date.day} ${TimeFmt.weekdaysShort[d.date.weekday - 1]}',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: friday ? cs.primary : null)),
                      Text('${d.hijri.day} ${d.hijri.monthName.split(' ').first.substring(0, 3)}',
                          style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant)),
                    ]),
                  ),
                  for (final col in cols)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                        decoration: BoxDecoration(color: _tint(col, dark), borderRadius: BorderRadius.circular(6)),
                        // Scales down instead of wrapping when many columns are shown.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            TimeFmt.hmShort(c.tzh.local(_timeOf(d, col)), h24: h24),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 13,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: _ink(col, dark),
                              fontWeight: isToday || col.isSun || col.isFasting ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    ),
                ]),
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// Bottom sheet for choosing which timetable columns are shown.
class _ColumnsSheet extends StatelessWidget {
  const _ColumnsSheet();

  @override
  Widget build(BuildContext context) {
    // Rebuilds as boxes are ticked, since it depends on the controller.
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shown = c.settings.timetableColumns;

    void set(Set<TimetableColumn> columns) =>
        c.updateSettings((s) => s.copyWith(timetableColumns: columns), reschedule: false);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 12, 4),
            child: Row(children: [
              Expanded(child: Text('Timetable columns', style: Theme.of(context).textTheme.titleLarge)),
              TextButton(onPressed: () => set(TimetableColumn.defaults), child: const Text('Reset')),
            ]),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final col in TimetableColumn.values)
                CheckboxListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  dense: true,
                  secondary: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: col.isSun ? _sunYellow : (col.isFasting ? _fastingBlue : cs.onSurfaceVariant.withValues(alpha: 0.35)),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  title: Text(col.label, style: TextStyle(fontWeight: FontWeight.w500, color: _ink(col, dark))),
                  subtitle: switch (col) {
                    TimetableColumn.sehri =>
                      Text(c.settings.imsakMinutes == 0 ? 'Same time as Fajr' : '${c.settings.imsakMinutes} min before Fajr'),
                    TimetableColumn.iftar => const Text('Same time as Maghrib'),
                    _ => null,
                  },
                  value: shown.contains(col),
                  // At least one column always stays.
                  onChanged: shown.contains(col) && shown.length == 1
                      ? null
                      : (v) => set(v == true ? {...shown, col} : ({...shown}..remove(col))),
                ),
            ]),
          ),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }
}
