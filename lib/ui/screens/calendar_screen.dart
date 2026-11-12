import 'package:flutter/material.dart';

import '../../core/prayer_models.dart';
import '../widgets/common.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime? _month;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final today = c.tzh.today();
    final month = _month ??= DateTime(today.year, today.month);
    final count = DateTime(month.year, month.month + 1, 0).day;
    final days = c.daysFrom(month, count);
    final h24 = c.settings.use24h;
    final cols = [Prayer.fajr, Prayer.sunrise, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha];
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
        const SizedBox(width: 8),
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
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            SizedBox(width: 52, child: Text('Date', style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w600, fontSize: 12))),
            for (final p in cols)
              Expanded(
                child: Text(p == Prayer.sunrise ? 'Rise' : p.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w600, fontSize: 12)),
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
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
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
                  for (final p in cols)
                    Expanded(
                      child: Text(
                        TimeFmt.hmShort(c.tzh.local(d[p]), h24: h24),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: p == Prayer.sunrise ? cs.onSurfaceVariant : null,
                          fontWeight: isToday ? FontWeight.w600 : FontWeight.w400,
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
