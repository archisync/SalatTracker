import 'package:flutter/material.dart';

import '../../../core/calc_methods.dart';
import '../../../core/prayer_models.dart';
import '../../../data/models.dart';
import '../../widgets/common.dart';

class MadhabSelector extends StatelessWidget {
  const MadhabSelector({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final s = c.settings;
    return Column(children: [
      for (final m in Madhab.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: const EdgeInsets.all(14),
            color: s.madhab == m ? cs.primaryContainer.withValues(alpha: 0.5) : null,
            onTap: () {
              haptic(context);
              c.updateSettings((x) => x.copyWith(
                    madhab: m,
                    // Ja'fari users almost always want the Ja'fari method & midnight.
                    methodId: m == Madhab.jafari ? 0 : (x.madhab == Madhab.jafari && x.methodId == 0 ? 3 : null),
                    midnightMode: m == Madhab.jafari ? MidnightMode.jafari : (x.madhab == Madhab.jafari ? MidnightMode.standard : null),
                  ));
            },
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(s.madhab == m ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: cs.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text(m.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                        Text(m.arabic, style: TextStyle(fontFamily: 'Amiri', color: cs.onSurfaceVariant)),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    Pill(label: m.asrShadowFactor == 2 ? 'Asr ×2' : 'Asr ×1'),
                  ]),
                  const SizedBox(height: 4),
                  Text(m.description, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }
}

class CalculationSettingsPage extends StatelessWidget {
  const CalculationSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Calculation & madhab')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          const SectionHeader('Data source'),
          for (final d in DataSource.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                padding: const EdgeInsets.all(14),
                color: s.source == d ? cs.primaryContainer.withValues(alpha: 0.5) : null,
                onTap: () => c.updateSettings((x) => x.copyWith(source: d)),
                child: Row(children: [
                  Icon(d == DataSource.api ? Icons.cloud_done_outlined : Icons.offline_bolt_outlined, color: cs.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(d.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(d.detail, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                    ]),
                  ),
                  if (s.source == d) Icon(Icons.check_circle_rounded, color: cs.primary),
                ]),
              ),
            ),
          if (s.source == DataSource.api)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  await c.clearCacheAndResync();
                  if (context.mounted) toast(context, c.syncError ?? 'Prayer times refreshed');
                },
                icon: const Icon(Icons.sync_rounded),
                label: const Text('Clear cache & re-download'),
              ),
            ),
          const SectionHeader('Madhab (school) — affects Asr'),
          const MadhabSelector(),
          SettingsGroup(title: 'Method', children: [
            SwitchTile(
              icon: Icons.auto_mode_rounded,
              title: 'Choose method automatically',
              subtitle: 'Based on your country',
              value: s.autoMethod,
              onChanged: (v) => c.updateSettings((x) => x.copyWith(
                    autoMethod: v,
                    methodId: v && x.location != null ? CalcMethod.suggestForCountry(x.location!.countryCode) : null,
                  )),
            ),
            SettingTile(
              icon: Icons.public_rounded,
              title: s.method.name,
              subtitle: '${s.method.region}\n${s.method.summary}',
              onTap: () async {
                final m = await pickOption<CalcMethod>(
                  context,
                  title: 'Calculation method',
                  options: CalcMethod.all,
                  selected: s.method,
                  label: (m) => m.name,
                  subtitle: (m) => '${m.region} · ${m.summary}',
                );
                if (m != null) await c.updateSettings((x) => x.copyWith(methodId: m.id, autoMethod: false));
              },
            ),
          ]),
          SettingsGroup(title: 'Advanced', children: [
            SettingTile(
              icon: Icons.landscape_outlined,
              title: 'High-latitude rule',
              subtitle: s.highLatRule.label,
              onTap: () async {
                final r = await pickOption<HighLatitudeRule>(
                  context,
                  title: 'High-latitude rule',
                  options: HighLatitudeRule.values,
                  selected: s.highLatRule,
                  label: (r) => r.label,
                  subtitle: (r) => switch (r) {
                    HighLatitudeRule.none => 'Pure astronomical (may fail above ~48°)',
                    HighLatitudeRule.middleOfNight => 'Fajr/Isha no further than half the night',
                    HighLatitudeRule.oneSeventh => 'Fajr/Isha within the last/first seventh',
                    HighLatitudeRule.angleBased => 'Portion of the night proportional to the angle',
                  },
                );
                if (r != null) await c.updateSettings((x) => x.copyWith(highLatRule: r));
              },
            ),
            SettingTile(
              icon: Icons.nightlight_outlined,
              title: 'Midnight',
              subtitle: s.midnightMode.label,
              onTap: () async {
                final r = await pickOption<MidnightMode>(
                  context,
                  title: 'Islamic midnight',
                  options: MidnightMode.values,
                  selected: s.midnightMode,
                  label: (r) => r.label,
                );
                if (r != null) await c.updateSettings((x) => x.copyWith(midnightMode: r));
              },
            ),
            SettingTile(
              icon: Icons.free_breakfast_outlined,
              title: 'Sehri ends (Imsak)',
              subtitle: s.imsakMinutes == 0 ? 'At Fajr' : '${s.imsakMinutes} minutes before Fajr',
              trailing: Stepper2(
                value: s.imsakMinutes,
                min: 0,
                max: 30,
                signed: false,
                onChanged: (v) => c.updateSettings((x) => x.copyWith(imsakMinutes: v)),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

class AdjustmentsPage extends StatelessWidget {
  const AdjustmentsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final day = c.today;
    return Scaffold(
      appBar: AppBar(title: const Text('Manual adjustments'), actions: [
        TextButton(onPressed: () => c.updateSettings((x) => x.copyWith(adjustments: {})), child: const Text('Reset')),
      ]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          Text('Shift any time by a few minutes to match your local mosque or official timetable.',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              for (final p in Prayer.values)
                SettingTile(
                  icon: p.icon,
                  title: p.label,
                  subtitle: day == null ? null : TimeFmt.hm(c.tzh.local(day[p]), h24: s.use24h),
                  trailing: Stepper2(
                    value: s.adjust(p),
                    min: -30,
                    max: 30,
                    onChanged: (v) => c.updateSettings((x) => x.withAdjust(p, v)),
                  ),
                ),
            ]),
          ),
        ],
      ),
    );
  }
}

class ProhibitedSettingsPage extends StatelessWidget {
  const ProhibitedSettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Prohibited times')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          AppCard(
            child: Text(
              'The Prophet ﷺ forbade praying at three times: when the sun is rising until it is fully up, '
              'when it is at its zenith until it passes, and when it is setting until it has set '
              '(Sahih Muslim 831). Scholars commonly estimate the sunrise and sunset windows at 10–20 minutes '
              'and the zenith (zawal) at a few minutes; many timetables use 15 minutes as a safe margin.',
              style: TextStyle(color: cs.onSurfaceVariant, height: 1.45),
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              SettingTile(
                icon: Icons.wb_twilight_rounded,
                title: 'After sunrise',
                trailing: Stepper2(value: s.forbiddenSunrise, min: 5, max: 30, signed: false,
                    onChanged: (v) => c.updateSettings((x) => x.copyWith(forbiddenSunrise: v))),
              ),
              SettingTile(
                icon: Icons.light_mode_rounded,
                title: 'Before zawal',
                trailing: Stepper2(value: s.forbiddenZawal, min: 1, max: 30, signed: false,
                    onChanged: (v) => c.updateSettings((x) => x.copyWith(forbiddenZawal: v))),
              ),
              SettingTile(
                icon: Icons.wb_twilight,
                title: 'Before sunset',
                trailing: Stepper2(value: s.forbiddenSunset, min: 5, max: 30, signed: false,
                    onChanged: (v) => c.updateSettings((x) => x.copyWith(forbiddenSunset: v))),
              ),
              SwitchTile(
                icon: Icons.info_outline_rounded,
                title: 'Show nafl-disliked periods',
                subtitle: 'After Fajr until sunrise, after Asr until sunset',
                value: s.showNaflMakruh,
                onChanged: (v) => c.updateSettings((x) => x.copyWith(showNaflMakruh: v), reschedule: false),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class HijriSettingsPage extends StatelessWidget {
  const HijriSettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final h = c.hijriNow;
    return Scaffold(
      appBar: AppBar(title: const Text('Hijri date')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          AppCard(
            child: Column(children: [
              Text('${h.day} ${h.monthName} ${h.year} AH', style: Theme.of(context).textTheme.titleLarge),
              Text('${h.day} ${h.monthNameAr} ${h.year} هـ', style: const TextStyle(fontFamily: 'Amiri', fontSize: 20)),
            ]),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              SettingTile(
                icon: Icons.exposure_rounded,
                title: 'Adjust days',
                subtitle: 'Match your local moon sighting',
                trailing: Stepper2(value: s.hijriAdjust, min: -3, max: 3, suffix: 'd',
                    onChanged: (v) => c.updateSettings((x) => x.copyWith(hijriAdjust: v))),
              ),
              SwitchTile(
                icon: Icons.wb_twilight,
                title: 'New day starts at Maghrib',
                subtitle: 'The Islamic day begins at sunset',
                value: s.hijriAfterMaghrib,
                onChanged: (v) => c.updateSettings((x) => x.copyWith(hijriAfterMaghrib: v), reschedule: false),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}
