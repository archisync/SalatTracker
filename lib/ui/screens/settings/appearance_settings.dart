import 'package:flutter/material.dart';

import '../../../data/models.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final cs = Theme.of(context).colorScheme;
    void set(AppSettings Function(AppSettings) f) => c.updateSettings(f, reschedule: false);

    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          const SectionHeader('Theme'),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded), label: Text('System')),
              ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded), label: Text('Light')),
              ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded), label: Text('Dark')),
            ],
            selected: {s.themeMode},
            onSelectionChanged: (v) => set((x) => x.copyWith(themeMode: v.first)),
          ),
          const SectionHeader('Colour'),
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (final p in AppPalette.values)
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => set((x) => x.copyWith(palette: p)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 96,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: s.palette == p ? cs.primary : cs.outlineVariant, width: s.palette == p ? 2 : 1),
                  ),
                  child: Column(children: [
                    Container(
                      height: 48,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: LinearGradient(colors: Sky.brand(p)),
                      ),
                      child: s.palette == p ? const Icon(Icons.check_rounded, color: Colors.white) : null,
                    ),
                    const SizedBox(height: 6),
                    Text(p.label, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13)),
                  ]),
                ),
              ),
          ]),
          SettingsGroup(title: 'Display', children: [
            SwitchTile(
              icon: Icons.contrast_rounded,
              title: 'Pure black (AMOLED)',
              subtitle: 'Darkest background in dark mode, saves battery',
              value: s.pureBlack,
              onChanged: (v) => set((x) => x.copyWith(pureBlack: v)),
            ),
            SwitchTile(
              icon: Icons.gradient_rounded,
              title: 'Dynamic sky',
              subtitle: 'Header colours follow the time of day',
              value: s.dynamicSky,
              onChanged: (v) => set((x) => x.copyWith(dynamicSky: v)),
            ),
            SwitchTile(
              icon: Icons.schedule_rounded,
              title: '24-hour clock',
              value: s.use24h,
              onChanged: (v) => c.updateSettings((x) => x.copyWith(use24h: v)),
            ),
            SwitchTile(
              icon: Icons.timer_outlined,
              title: 'Show seconds in countdown',
              value: s.showSeconds,
              onChanged: (v) => set((x) => x.copyWith(showSeconds: v)),
            ),
            SwitchTile(
              icon: Icons.translate_rounded,
              title: 'Show Arabic names',
              subtitle: 'الفجر · الظهر · العصر · المغرب · العشاء',
              value: s.showArabic,
              onChanged: (v) => set((x) => x.copyWith(showArabic: v)),
            ),
            SwitchTile(
              icon: Icons.vibration_rounded,
              title: 'Haptic feedback',
              value: s.haptics,
              onChanged: (v) => set((x) => x.copyWith(haptics: v)),
            ),
          ]),
        ],
      ),
    );
  }
}
