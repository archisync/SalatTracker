import 'package:flutter/material.dart';

import '../../core/prayer_models.dart';
import '../../data/models.dart';
import '../../services/alarm_planner.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/mosque_choice.dart';
import '../widgets/sky_hero.dart';
import '../widgets/sun_arc.dart';
import 'calendar_screen.dart';
import 'mosques_screen.dart';
import 'settings/alerts_settings.dart';
import 'settings/location_settings.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final day = c.today;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            if (c.settings.autoLocation) await c.useDeviceLocation(silent: true);
            await c.syncOnline(force: true);
          },
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: SkyHero(
                    onLocationTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LocationSettingsPage())),
                  ),
                ),
              ),
              if (day != null) ...[
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.list(children: [
                    if (c.syncError != null && c.settings.source == DataSource.api)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: _InfoBanner(icon: Icons.cloud_off_rounded, text: c.syncError!),
                      ),
                    _OccasionBanner(day: day),
                    const _PrayedPrompt(),
                    // Sehri & Iftar lead the page in Ramadan and follow the prayers otherwise.
                    if (c.settings.showFasting && day.hijri.isRamadan)
                      Padding(padding: const EdgeInsets.only(top: 12), child: FastingCard(day: day)),
                    SectionHeader(
                      day.isFriday ? "Today's prayers · Jumu'ah" : "Today's prayers",
                      trailing: TextButton.icon(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CalendarScreen())),
                        icon: const Icon(Icons.calendar_month_rounded, size: 18),
                        label: const Text('Month'),
                      ),
                    ),
                    _PrayerList(day: day),
                    if (c.settings.showFasting && !day.hijri.isRamadan) ...[
                      const SizedBox(height: 6),
                      FastingCard(day: day),
                    ],
                    // Sunrise and sunset are not prayer times, so they live
                    // here rather than in the list above.
                    const SizedBox(height: 14),
                    SunArcCard(showArc: c.settings.showSunPath, trailing: const _SunriseAlertButton()),
                    if (c.settings.showProhibited) ...[
                      const SectionHeader('Prohibited prayer times', icon: Icons.do_not_disturb_on_outlined),
                      _ForbiddenCard(day: day),
                    ],
                    if (c.settings.showExtraTimes) ...[
                      const SectionHeader('More times', icon: Icons.auto_awesome_outlined),
                      _ExtraTimesCard(day: day),
                    ],
                    const SizedBox(height: 14),
                    _SourceFooter(day: day),
                    SizedBox(height: scrollBottomPadding(context)),
                  ]),
                ),
              ] else
                const SliverFillRemaining(hasScrollBody: false, child: _NoLocation()),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoLocation extends StatelessWidget {
  const _NoLocation();
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LocationSettingsPage())),
            icon: const Icon(Icons.my_location_rounded),
            label: const Text('Choose location'),
          ),
        ),
      );
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.icon, required this.text, this.color});
  final IconData icon;
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = color ?? cs.tertiary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(icon, color: c, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: cs.onSurface))),
      ]),
    );
  }
}

class _OccasionBanner extends StatelessWidget {
  const _OccasionBanner({required this.day});
  final PrayerDay day;
  @override
  Widget build(BuildContext context) {
    final o = day.hijri.occasion;
    final friday = day.isFriday;
    if (o == null && !friday) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _InfoBanner(
        icon: friday && o == null ? Icons.menu_book_rounded : Icons.star_rounded,
        color: Theme.of(context).colorScheme.primary,
        text: o ?? "Jumu'ah Mubarak — read Surah al-Kahf and send abundant salawat.",
      ),
    );
  }
}

/// "Did you pray …?" card for the most recent prayer that is still unmarked.
class _PrayedPrompt extends StatelessWidget {
  const _PrayedPrompt();

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    if (!c.settings.askAfterPrayer) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<DateTime>(
      valueListenable: c.clock,
      builder: (context, now, _) {
        final ask = c.pendingPrompt(now);
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: ask == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: AppCard(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    color: cs.primaryContainer.withValues(alpha: 0.45),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Icon(ask.prayer.icon, size: 20, color: cs.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Did you pray ${ask.prayer.labelOn(ask.date)}?',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                          ),
                        ),
                        IconButton(
                          tooltip: 'More options',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.more_horiz_rounded),
                          onPressed: () => showStatusSheet(context, ask.date, ask.prayer),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final s in const [PrayerStatus.jamaah, PrayerStatus.onTime, PrayerStatus.late])
                          ActionChip(
                            avatar: Icon(s.icon, size: 18, color: s.color),
                            label: Text(s.label),
                            onPressed: () {
                              haptic(context, true);
                              c.setStatus(ask.date, ask.prayer, s);
                            },
                          ),
                      ]),
                    ]),
                  ),
                ),
        );
      },
    );
  }
}

/// Sehri (end of suhoor) and Iftar, taken from the same source as the prayer
/// times: Iftar is Maghrib, Sehri ends the configured margin before Fajr.
class FastingCard extends StatelessWidget {
  const FastingCard({super.key, required this.day});
  final PrayerDay day;
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final h24 = c.settings.use24h;
    final margin = c.settings.imsakMinutes;
    Widget col(String t, DateTime at, IconData i, String note) => Expanded(
          child: Column(children: [
            Icon(i, color: Colors.white, size: 22),
            const SizedBox(height: 4),
            Text(t, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12)),
            Text(TimeFmt.hm(c.tzh.local(at), h24: h24),
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w600, fontSize: 18, fontFeatures: [FontFeature.tabularFigures()])),
            Text(note, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11)),
          ]),
        );
    return ValueListenableBuilder<DateTime>(
      valueListenable: c.clock,
      builder: (context, now, _) {
        final iftar = day[Prayer.maghrib];
        // After Iftar the next Sehri is tomorrow's.
        final nextDay = !now.isBefore(iftar) && c.tomorrow != null ? c.tomorrow! : day;
        final sehri = nextDay.imsak;
        final String next;
        if (now.isBefore(sehri)) {
          next = 'Sehri ends in ${TimeFmt.countdown(sehri.difference(now), seconds: false)}';
        } else if (now.isBefore(iftar)) {
          next = 'Iftar in ${TimeFmt.countdown(iftar.difference(now), seconds: false)}';
        } else {
          next = 'Iftar time has begun';
        }
        return AppCard(
          gradient: const LinearGradient(colors: [Color(0xFF3949AB), Color(0xFF1E88E5)]),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: Text(day.hijri.isRamadan ? 'Ramadan ${day.hijri.day} · Sehri & Iftar' : 'Sehri & Iftar',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              ),
              Text(next, style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              col(identical(nextDay, day) ? 'Sehri ends' : 'Sehri ends (tomorrow)', sehri, Icons.free_breakfast_rounded,
                  margin == 0 ? 'At Fajr' : '$margin min before Fajr'),
              col('Iftar', iftar, Icons.restaurant_rounded, 'At Maghrib'),
            ]),
          ]),
        );
      },
    );
  }
}

/// Bell in the sun card: the "Fajr is ending" / sunrise alert.
class _SunriseAlertButton extends StatelessWidget {
  const _SunriseAlertButton();
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final alert = c.settings.alert(AlertKey.sunrise);
    return IconButton(
      visualDensity: VisualDensity.compact,
      tooltip: 'Sunrise alert: ${alert.style.label}',
      icon: Icon(alert.style.icon, size: 20, color: alert.enabled ? cs.primary : cs.onSurfaceVariant),
      onPressed: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => const AlertDetailPage(alertKey: AlertKey.sunrise))),
    );
  }
}

class _PrayerList extends StatelessWidget {
  const _PrayerList({required this.day});
  final PrayerDay day;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return ValueListenableBuilder<DateTime>(
      valueListenable: c.clock,
      builder: (context, now, _) {
        final m = c.momentAt(now);
        return Column(children: [
          for (final p in Prayer.fard)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _PrayerTile(
                day: day,
                prayer: p,
                isCurrent: m?.current == p && (m?.currentStart == day[p]),
                isNext: m?.next == p && m?.nextAt == day[p],
                passed: !day[p].isAfter(now),
              ),
            ),
        ]);
      },
    );
  }
}

class _PrayerTile extends StatelessWidget {
  const _PrayerTile({required this.day, required this.prayer, required this.isCurrent, required this.isNext, required this.passed});
  final PrayerDay day;
  final Prayer prayer;
  final bool isCurrent;
  final bool isNext;
  final bool passed;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final h24 = c.settings.use24h;
    String f(DateTime t) => TimeFmt.hm(c.tzh.local(t), h24: h24);
    final jamaah = c.jamaahFor(day, prayer);
    // On Fridays Dhuhr may use the separate Jumu'ah alert.
    final key = c.settings.alertKeyFor(prayer, day.date);
    final alert = c.settings.alert(key);
    // Every time an alert rings for this prayer.
    final alarms = [for (final a in c.alertsFor(day, prayer)) a.at];
    // The jamat is the main time; without a mosque, the azan.
    final mainTime = jamaah?.at ?? day[prayer];
    final alarmLine = alarms.isEmpty
        ? null
        : 'Alarm – ${alarms.take(3).map(f).join(', ')}${alarms.length > 3 ? ' +${alarms.length - 3}' : ''}'
            '${jamaah != null ? ' · ${jamaah.place}' : ''}';
    final status = c.record(day.date).status(prayer);
    final highlight = isCurrent || isNext;
    final fg = isCurrent ? Colors.white : cs.onSurface;
    final sub = isCurrent ? Colors.white.withValues(alpha: 0.85) : cs.onSurfaceVariant;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      gradient: isCurrent ? LinearGradient(colors: Sky.brand(c.settings.palette).reversed.toList()) : null,
      color: isNext ? cs.primaryContainer.withValues(alpha: 0.45) : null,
      onTap: () => showStatusSheet(context, day.date, prayer, day: day),
      child: Opacity(
        opacity: passed && !highlight ? 0.72 : 1,
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isCurrent ? Colors.white.withValues(alpha: 0.2) : cs.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(prayer.icon, color: isCurrent ? Colors.white : cs.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(prayer.labelOn(day.date),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: fg)),
                ),
                if (c.settings.showArabic) ...[
                  const SizedBox(width: 8),
                  Text(prayer.arabicOn(day.date), style: TextStyle(fontFamily: AppTheme.arabicFont, fontSize: 15, color: sub)),
                ],
                if (isCurrent) ...[const SizedBox(width: 8), const Pill(label: 'NOW', onDark: true)],
                if (isNext && !isCurrent) ...[const SizedBox(width: 8), const Pill(label: 'NEXT')],
              ]),
              if (jamaah != null)
                Text('Azan ${f(jamaah.azan)}${jamaah.dayOnly ? ' · today only' : ''}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: sub)),
              if (alarmLine != null)
                Text(alarmLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: sub)),
            ]),
          ),
          const SizedBox(width: 6),
          Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            Text(f(mainTime),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: fg, fontFeatures: const [FontFeature.tabularFigures()])),
            Text(jamaah != null ? 'Jamat' : 'Azan', style: TextStyle(fontSize: 10.5, color: sub, letterSpacing: 0.3)),
          ]),
          IconButton(
            tooltip: 'Alert: ${alert.style.label}',
            icon: Icon(alert.style.icon, color: isCurrent ? Colors.white : (alert.enabled ? cs.primary : cs.onSurfaceVariant)),
            onPressed: () {
              haptic(context);
              final next = AlertStyle.values[(alert.style.index + 1) % AlertStyle.values.length];
              c.updateSettings((s) => s.withAlert(key, alert.copyWith(style: next)));
              toast(context, '${prayer.labelOn(day.date)} alert: ${next.label} · long-press for options');
            },
            onLongPress: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AlertDetailPage(alertKey: key))),
          ),
          Icon(status.icon, size: 22, color: isCurrent && status == PrayerStatus.none ? Colors.white70 : status.color),
          const SizedBox(width: 6),
        ]),
      ),
    );
  }
}

class _ForbiddenCard extends StatelessWidget {
  const _ForbiddenCard({required this.day});
  final PrayerDay day;
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final h24 = c.settings.use24h;
    String f(DateTime t) => TimeFmt.hm(c.tzh.local(t), h24: h24);
    const red = Color(0xFFEF4444);
    const amber = Color(0xFFF59E0B);

    Widget row(TimeWindow w, Color color, bool active) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              margin: const EdgeInsets.only(top: 3),
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(w.title, style: const TextStyle(fontWeight: FontWeight.w600))),
                  if (active) const Pill(label: 'NOW', color: red),
                  const SizedBox(width: 6),
                  Text('${f(w.start)} – ${f(w.end)}',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                ]),
                const SizedBox(height: 2),
                Text(w.detail, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ]),
            ),
          ]),
        );

    return ValueListenableBuilder<DateTime>(
      valueListenable: c.clock,
      builder: (context, now, _) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final w in day.forbidden) row(w, red, w.contains(now)),
          if (c.settings.showNaflMakruh) ...[
            const Divider(height: 20),
            Text('Voluntary (nafl) prayers disliked',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
            for (final w in day.makruhNafl) row(w, amber, w.contains(now)),
          ],
          const SizedBox(height: 4),
          Text(
            'Based on the hadith of \'Uqbah ibn \'Amir (Sahih Muslim 831) and Abu Sa\'id al-Khudri (Sahih al-Bukhari 586). '
            'Window lengths can be changed in Settings → Prohibited times.',
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontStyle: FontStyle.italic),
          ),
        ]),
      ),
    );
  }
}

class _ExtraTimesCard extends StatelessWidget {
  const _ExtraTimesCard({required this.day});
  final PrayerDay day;
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final h24 = c.settings.use24h;
    String f(DateTime t) => TimeFmt.hm(c.tzh.local(t), h24: h24);
    final items = <(IconData, String, String, String)>[
      (Icons.free_breakfast_rounded, 'Imsak (Sehri ends)', f(day.imsak), '${c.settings.imsakMinutes} min before Fajr'),
      (Icons.light_mode_rounded, 'Ishraq / Duha begins', f(day.ishraq), 'After the sunrise prohibition'),
      (Icons.wb_sunny_outlined, 'Best time for Duha', f(day.duhaBest), 'A quarter of the day has passed'),
      (Icons.timelapse_rounded, 'Duha ends', f(day.duhaEnd), 'Before zawal'),
      (Icons.nightlight_round, 'Islamic midnight', f(day.midnight), 'Preferred end of Isha'),
      (Icons.dark_mode_outlined, 'First third of night', f(day.firstThird), 'Ends'),
      (Icons.auto_awesome_rounded, 'Last third (Tahajjud)', f(day.lastThird), 'Best time for night prayer'),
    ];
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Column(children: [
        for (final it in items)
          ListTile(
            dense: true,
            leading: Icon(it.$1, color: cs.primary),
            title: Text(it.$2, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14)),
            subtitle: Text(it.$4, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
            trailing: Text(it.$3, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          ),
      ]),
    );
  }
}

class _SourceFooter extends StatelessWidget {
  const _SourceFooter({required this.day});
  final PrayerDay day;
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final s = c.settings;
    return Text(
      '${day.fromApi ? 'Aladhan API' : 'Offline calculation'} · ${s.method.name} · ${s.madhab.label} Asr'
      '${c.lastSync != null && day.fromApi ? '\nSynced ${TimeFmt.dateShort(c.lastSync!)}' : ''}',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
    );
  }
}

enum _PrayerAction { mosque, alert }

/// Bottom sheet for marking a prayer's status (shared with the tracker).
///
/// With [day] (the Today screen) it also shows where the prayer is planned
/// and when its alerts ring, with shortcuts to change the mosque for that
/// day and to open the alert settings.
Future<void> showStatusSheet(BuildContext context, DateTime date, Prayer p, {PrayerDay? day}) async {
  final c = AppScope.read(context);
  final canMark = c.canMark(date, p);
  if (!canMark && day == null) {
    toast(context, "${p.labelOn(date)} hasn't started yet");
    return;
  }
  final current = c.record(date).status(p);
  final h24 = c.settings.use24h;
  String f(DateTime t) => TimeFmt.hm(c.tzh.local(t), h24: h24);
  final jamaah = day == null ? null : c.jamaahFor(day, p);
  final alertKey = c.settings.alertKeyFor(p, date);
  final alert = c.settings.alert(alertKey);
  final alerts = day == null ? const <PrayerAlert>[] : c.alertsFor(day, p);

  final r = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      return SafeArea(
        // Scrollable: the options do not fit on short screens or large fonts.
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${p.labelOn(date)} · ${TimeFmt.dateShort(date)}', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (day != null) ...[
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Icon(Icons.mosque_outlined, color: cs.primary),
                title: Text(jamaah == null
                    ? 'No mosque for this prayer'
                    : 'Jamat ${f(jamaah.at)} · azan ${f(jamaah.azan)} · ${jamaah.place}'),
                subtitle: Text(c.mosques.isEmpty ? 'Add a mosque to see jamat times' : 'Change the mosque for this day'),
                trailing: Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
                onTap: () => Navigator.pop(ctx, _PrayerAction.mosque),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Icon(alert.style.icon, color: alert.enabled ? cs.primary : cs.onSurfaceVariant),
                title: Text(!alert.enabled
                    ? 'Alert off'
                    : alerts.isEmpty
                        ? '${alert.style.label} · no time chosen'
                        : '${alert.style.label} at ${alerts.map((a) => f(a.at)).join(', ')}'),
                subtitle: const Text('When to ring, mosque, sound and message'),
                trailing: Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
                onTap: () => Navigator.pop(ctx, _PrayerAction.alert),
              ),
              const Divider(height: 16, indent: 24, endIndent: 24),
            ],
            if (canMark) ...[
              for (final s in PrayerStatus.values)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: Icon(s.icon, color: s.color),
                  title: Text(s == PrayerStatus.none ? 'Clear' : s.label),
                  trailing: s == current ? const Icon(Icons.check_rounded) : null,
                  onTap: () => Navigator.pop(ctx, s),
                ),
            ] else
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                child: Text('You can mark ${p.labelOn(date)} once its time has begun.',
                    textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
              ),
            const SizedBox(height: 8),
          ]),
        ),
      );
    },
  );
  if (r == null || !context.mounted) return;
  if (r is PrayerStatus) {
    haptic(context, true);
    await c.setStatus(date, p, r);
  } else if (r == _PrayerAction.mosque) {
    if (c.mosques.isEmpty) {
      await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const MosqueEditor()));
    } else {
      await showMosqueChoiceSheet(context, prayer: p, date: date);
    }
  } else if (r == _PrayerAction.alert) {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => AlertDetailPage(alertKey: alertKey)));
  }
}
