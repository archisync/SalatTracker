import 'package:flutter/material.dart';

import '../../core/prayer_models.dart';
import '../../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/sky_hero.dart';
import '../widgets/sun_arc.dart';
import 'calendar_screen.dart';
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
                    if (day.hijri.isRamadan || c.settings.alert(AlertKey.suhoor).enabled && !c.settings.suhoorOnlyRamadan)
                      Padding(padding: const EdgeInsets.only(top: 12), child: _FastingCard(day: day)),
                    SectionHeader(
                      day.isFriday ? "Today's prayers · Jumu'ah" : "Today's prayers",
                      trailing: TextButton.icon(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CalendarScreen())),
                        icon: const Icon(Icons.calendar_month_rounded, size: 18),
                        label: const Text('Month'),
                      ),
                    ),
                    _PrayerList(day: day),
                    if (c.settings.showSunPath) ...[
                      const SizedBox(height: 14),
                      const SunArcCard(),
                    ],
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
                    const SizedBox(height: 110),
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

class _FastingCard extends StatelessWidget {
  const _FastingCard({required this.day});
  final PrayerDay day;
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final h24 = c.settings.use24h;
    Widget col(String t, DateTime at, IconData i) => Expanded(
          child: Column(children: [
            Icon(i, color: Colors.white, size: 22),
            const SizedBox(height: 4),
            Text(t, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12)),
            Text(TimeFmt.hm(c.tzh.local(at), h24: h24),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 18)),
          ]),
        );
    return AppCard(
      gradient: const LinearGradient(colors: [Color(0xFF3949AB), Color(0xFF1E88E5)]),
      child: Column(children: [
        Text(day.hijri.isRamadan ? 'Ramadan ${day.hijri.day} · Fasting' : 'Fasting times',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Row(children: [
          col('Suhoor ends (Imsak)', day.imsak, Icons.free_breakfast_rounded),
          col('Iftar (Maghrib)', day[Prayer.maghrib], Icons.restaurant_rounded),
        ]),
      ]),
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
          for (final p in Prayer.values)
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

  AlertKey get _key => switch (prayer) {
        Prayer.fajr => AlertKey.fajr,
        Prayer.sunrise => AlertKey.sunrise,
        Prayer.dhuhr => AlertKey.dhuhr,
        Prayer.asr => AlertKey.asr,
        Prayer.maghrib => AlertKey.maghrib,
        Prayer.isha => AlertKey.isha,
      };

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final h24 = c.settings.use24h;
    final iq = c.iqamahFor(day, prayer);
    final alert = c.settings.alert(_key);
    final status = c.record(day.date).status(prayer);
    final highlight = isCurrent || isNext;
    final fg = isCurrent ? Colors.white : cs.onSurface;
    final sub = isCurrent ? Colors.white.withValues(alpha: 0.85) : cs.onSurfaceVariant;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      gradient: isCurrent ? LinearGradient(colors: Sky.brand(c.settings.palette).reversed.toList()) : null,
      color: isNext ? cs.primaryContainer.withValues(alpha: 0.45) : null,
      onTap: prayer.isFard ? () => showStatusSheet(context, day.date, prayer) : null,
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
              if (iq != null)
                Text('Iqamah ${TimeFmt.hm(c.tzh.local(iq), h24: h24)} · ${c.activeMosque!.name}',
                    overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: sub))
              else if (prayer == Prayer.sunrise)
                Text('End of Fajr time', style: TextStyle(fontSize: 12, color: sub)),
            ]),
          ),
          Text(TimeFmt.hm(c.tzh.local(day[prayer]), h24: h24),
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: fg, fontFeatures: const [FontFeature.tabularFigures()])),
          IconButton(
            tooltip: 'Alert: ${alert.style.label}',
            icon: Icon(alert.style.icon, color: isCurrent ? Colors.white : (alert.enabled ? cs.primary : cs.onSurfaceVariant)),
            onPressed: () {
              haptic(context);
              final next = AlertStyle.values[(alert.style.index + 1) % AlertStyle.values.length];
              c.updateSettings((s) => s.withAlert(_key, alert.copyWith(style: next)));
              toast(context, '${prayer.label} alert: ${next.label} · long-press for options');
            },
            onLongPress: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AlertDetailPage(alertKey: _key))),
          ),
          if (prayer.isFard)
            Icon(status.icon, size: 22, color: isCurrent && status == PrayerStatus.none ? Colors.white70 : status.color)
          else
            const SizedBox(width: 22),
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
      (Icons.free_breakfast_rounded, 'Imsak', f(day.imsak), '${c.settings.imsakMinutes} min before Fajr'),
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

/// Bottom sheet for marking a prayer's status (shared with the tracker).
Future<void> showStatusSheet(BuildContext context, DateTime date, Prayer p) async {
  final c = AppScope.read(context);
  if (!c.canMark(date, p)) {
    toast(context, "${p.labelOn(date)} hasn't started yet");
    return;
  }
  final current = c.record(date).status(p);
  final r = await showModalBottomSheet<PrayerStatus>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      // Scrollable: six options do not fit on short screens or large fonts.
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${p.labelOn(date)} · ${TimeFmt.dateShort(date)}', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final s in PrayerStatus.values)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(s.icon, color: s.color),
              title: Text(s == PrayerStatus.none ? 'Clear' : s.label),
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
    await c.setStatus(date, p, r);
  }
}
