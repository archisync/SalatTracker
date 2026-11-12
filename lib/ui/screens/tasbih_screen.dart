import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';

class Dhikr {
  final String arabic;
  final String latin;
  final String meaning;
  const Dhikr(this.arabic, this.latin, this.meaning);

  static const all = [
    Dhikr('سُبْحَانَ ٱللَّٰهِ', 'SubhanAllah', 'Glory be to Allah'),
    Dhikr('ٱلْحَمْدُ لِلَّٰهِ', 'Alhamdulillah', 'All praise is for Allah'),
    Dhikr('ٱللَّٰهُ أَكْبَرُ', 'Allahu Akbar', 'Allah is the Greatest'),
    Dhikr('لَا إِلَٰهَ إِلَّا ٱللَّٰهُ', 'La ilaha illallah', 'There is no god but Allah'),
    Dhikr('أَسْتَغْفِرُ ٱللَّٰهَ', 'Astaghfirullah', 'I seek forgiveness from Allah'),
    Dhikr('سُبْحَانَ ٱللَّٰهِ وَبِحَمْدِهِ', 'SubhanAllahi wa bihamdihi', 'Glory and praise be to Allah'),
    Dhikr('لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِٱللَّٰهِ', 'La hawla wa la quwwata illa billah', 'There is no power nor strength except through Allah'),
    Dhikr('ٱللَّٰهُمَّ صَلِّ عَلَىٰ مُحَمَّدٍ', 'Allahumma salli ala Muhammad', 'O Allah, send blessings upon Muhammad ﷺ'),
  ];
}

class TasbihScreen extends StatelessWidget {
  const TasbihScreen({super.key});

  // After-prayer tasbih: 33 SubhanAllah, 33 Alhamdulillah, 34 Allahu Akbar.
  static const _afterPrayer = [(0, 33), (1, 33), (2, 34)];

  void _tap(BuildContext context, AppController c) {
    final t = c.tasbih;
    var next = t.copyWith(count: t.count + 1, lifetime: t.lifetime + 1);
    final reached = t.target > 0 && next.count >= t.target;
    if (reached) {
      if (c.settings.haptics) HapticFeedback.heavyImpact();
      if (t.afterPrayerMode) {
        final idx = _afterPrayer.indexWhere((e) => e.$1 == t.dhikr);
        if (idx >= 0 && idx < _afterPrayer.length - 1) {
          final n = _afterPrayer[idx + 1];
          next = next.copyWith(count: 0, dhikr: n.$1, target: n.$2);
        } else {
          toast(context, 'Tasbih complete — may Allah accept it.');
          next = next.copyWith(count: 0, dhikr: 0, target: 33);
        }
      } else {
        toast(context, 'Target of ${t.target} reached');
        next = next.copyWith(count: 0);
      }
    } else if (c.settings.haptics) {
      HapticFeedback.lightImpact();
    }
    c.updateTasbih(next);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final t = c.tasbih;
    final d = Dhikr.all[t.dhikr.clamp(0, Dhikr.all.length - 1)];
    final progress = t.target > 0 ? t.count / t.target : 0.0;

    return Scaffold(
      appBar: AppBar(title: const Text('Tasbih'), actions: [
        IconButton(
          tooltip: 'Undo last count',
          icon: const Icon(Icons.undo_rounded),
          onPressed: t.count == 0
              ? null
              : () => c.updateTasbih(t.copyWith(count: t.count - 1, lifetime: t.lifetime > 0 ? t.lifetime - 1 : 0)),
        ),
        IconButton(
          tooltip: 'Reset',
          icon: const Icon(Icons.restart_alt_rounded),
          onPressed: () => c.updateTasbih(t.copyWith(count: 0)),
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          SizedBox(
            height: 46,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: Dhikr.all.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) => ChoiceChip(
                label: Text(Dhikr.all[i].latin),
                selected: t.dhikr == i,
                onSelected: (_) => c.updateTasbih(t.copyWith(dhikr: i, count: 0, afterPrayerMode: false)),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(d.arabic, textAlign: TextAlign.center, style: TextStyle(fontFamily: AppTheme.arabicFont, fontSize: 34, color: cs.primary, height: 1.6)),
          Text(d.latin, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          Text(d.meaning, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 24),
          Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _tap(context, c),
              child: SizedBox(
                width: 260,
                height: 260,
                child: CustomPaint(
                  painter: _BeadRing(progress: progress, color: cs.primary, track: cs.surfaceContainerHigh),
                  child: Center(
                    child: Container(
                      width: 190,
                      height: 190,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: Sky.brand(c.settings.palette), begin: Alignment.topLeft, end: Alignment.bottomRight),
                        boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 12))],
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text('${t.count}',
                            style: const TextStyle(color: Colors.white, fontSize: 56, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                        Text(t.target > 0 ? 'of ${t.target}' : 'Tap to count', style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 33, label: Text('33')),
                ButtonSegment(value: 34, label: Text('34')),
                ButtonSegment(value: 99, label: Text('99')),
                ButtonSegment(value: 100, label: Text('100')),
                ButtonSegment(value: 0, label: Text('∞')),
              ],
              selected: {t.target},
              onSelectionChanged: (s) => c.updateTasbih(t.copyWith(target: s.first, count: 0, afterPrayerMode: false)),
            ),
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            value: t.afterPrayerMode,
            onChanged: (v) => c.updateTasbih(t.copyWith(afterPrayerMode: v, dhikr: 0, target: 33, count: 0)),
            title: const Text('After-prayer tasbih'),
            subtitle: const Text('33 SubhanAllah · 33 Alhamdulillah · 34 Allahu Akbar, switching automatically'),
          ),
          const SizedBox(height: 8),
          Center(child: Text('Lifetime count: ${t.lifetime}', style: TextStyle(color: cs.onSurfaceVariant))),
        ],
      ),
    );
  }
}

class _BeadRing extends CustomPainter {
  _BeadRing({required this.progress, required this.color, required this.track});
  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 8;
    const n = 33;
    final lit = (progress * n).floor();
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / n;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * r, 6, Paint()..color = i < lit ? color : track);
    }
  }

  @override
  bool shouldRepaint(_BeadRing old) => old.progress != progress || old.color != color;
}
