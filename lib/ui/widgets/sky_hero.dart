import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/prayer_models.dart';
import '../../services/alarm_planner.dart';
import '../../services/app_controller.dart';
import '../theme.dart';
import 'common.dart';

SkyPhase skyPhaseFor(AppController c, DateTime now) {
  final t = c.today;
  if (t == null) return SkyPhase.noon;
  if (now.isBefore(t[Prayer.fajr])) return SkyPhase.night;
  if (now.isBefore(t[Prayer.sunrise].add(const Duration(minutes: 40)))) return SkyPhase.dawn;
  if (now.isBefore(t[Prayer.dhuhr].subtract(const Duration(minutes: 60)))) return SkyPhase.morning;
  if (now.isBefore(t[Prayer.asr])) return SkyPhase.noon;
  if (now.isBefore(t.sunset.subtract(const Duration(minutes: 40)))) return SkyPhase.afternoon;
  if (now.isBefore(t[Prayer.isha].add(const Duration(minutes: 20)))) return SkyPhase.dusk;
  return SkyPhase.night;
}

class SkyHero extends StatelessWidget {
  const SkyHero({super.key, required this.onLocationTap});
  final VoidCallback onLocationTap;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ValueListenableBuilder<DateTime>(
      valueListenable: c.clock,
      builder: (context, now, _) {
        final m = c.momentAt(now);
        final phase = c.settings.dynamicSky ? skyPhaseFor(c, now) : null;
        // The whole card turns red while prayer is prohibited.
        final prohibited = m?.forbidden != null;
        final colors = prohibited
            ? Sky.prohibited(dark: dark)
            : (phase == null ? Sky.brand(c.settings.palette) : Sky.colors(phase, dark: dark));
        final night = !prohibited && (phase == SkyPhase.night || phase == SkyPhase.dusk || phase == SkyPhase.dawn);
        final loc = c.settings.location;
        final h24 = c.settings.use24h;
        final localNow = c.tzh.local(now);
        final hijri = c.hijriNow;

        return ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 600),
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
            ),
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _SkyDecor(night: night, seed: localNow.day))),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: onLocationTap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(children: [
                            const Icon(Icons.location_on_rounded, color: Colors.white, size: 18),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(loc?.display ?? 'Set location',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
                            ),
                            const Icon(Icons.expand_more_rounded, color: Colors.white70, size: 18),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (c.syncing)
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    else ...[
                      // The moon sits in the row, next to the clock, so the
                      // two can never overlap.
                      if (night) ...[
                        Icon(Icons.nightlight_round, size: 16, color: Colors.white.withValues(alpha: 0.9)),
                        const SizedBox(width: 6),
                      ],
                      Text(TimeFmt.hm(localNow, h24: h24),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
                    ],
                  ]),
                  const SizedBox(height: 2),
                  Text(
                    '${TimeFmt.dateShort(localNow)}  ·  ${hijri.day} ${hijri.monthName} ${hijri.year}',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5),
                  ),
                  const SizedBox(height: 18),
                  if (m == null)
                    const Text('Set your location to see prayer times', style: TextStyle(color: Colors.white, fontSize: 18))
                  else
                    _Body(m: m, now: now),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.m, required this.now});
  final PrayerMoment m;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final h24 = c.settings.use24h;
    final left = m.nextAt.difference(now);
    final nextName = m.next.labelOn(m.nextDay.date);
    final current = m.current;
    final forbidden = m.forbidden;
    String f(DateTime t) => TimeFmt.hm(c.tzh.local(t), h24: h24);
    // Between sunrise and Dhuhr no obligatory prayer is current: show the
    // prohibited window by name while it lasts, otherwise the Duha period.
    final currentLabel = current == null
        ? (forbidden == null ? 'Duha time' : forbidden.title.split(' (').first)
        : current.labelOn(c.tzh.local(m.currentStart ?? now));
    final jamaah = c.jamaahFor(m.nextDay, m.next);
    // The next alert for the coming prayer other than its adhan.
    DateTime? reminder;
    for (final a in c.alertsFor(m.nextDay, m.next)) {
      if (a.kind != PrayerAlertKind.adhan && a.at.isAfter(now)) {
        reminder = a.at;
        break;
      }
    }
    String? endsNote;
    if (current == Prayer.fajr) {
      endsNote = 'Fajr ends at sunrise ${TimeFmt.hm(c.tzh.local(m.currentEnd!), h24: h24)}';
    } else if (current == Prayer.isha && c.today != null) {
      // Before Fajr the Isha in progress is last night's, whose midnight
      // belongs to yesterday's record.
      final lastNight = c.yesterday != null && now.isBefore(c.today![Prayer.fajr]);
      final mid = lastNight ? c.yesterday!.midnight : c.today!.midnight;
      endsNote = now.isBefore(mid)
          ? 'Best before midnight ${TimeFmt.hm(c.tzh.local(mid), h24: h24)}'
          : 'Past midnight · pray before Fajr';
    } else if (current == null && c.today != null) {
      final t = c.today!;
      endsNote = now.isBefore(t.ishraq)
          ? 'Ishraq from ${f(t.ishraq)}'
          : now.isBefore(t.duhaEnd)
              ? 'Duha may be prayed until ${f(t.duhaEnd)}'
              : 'Dhuhr begins at ${f(t[Prayer.dhuhr])}';
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(forbidden == null ? 'NOW' : 'NOW · PRAYER PROHIBITED',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: forbidden == null ? 0.75 : 0.95),
                    fontSize: 11,
                    letterSpacing: forbidden == null ? 1.6 : 1.1,
                    fontWeight: FontWeight.w600)),
            Text(currentLabel,
                style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w600, height: 1.15)),
            if (c.settings.showArabic && current != null)
              Text(current.arabicOn(c.tzh.local(m.currentStart ?? now)),
                  style: TextStyle(fontFamily: AppTheme.arabicFont, color: Colors.white.withValues(alpha: 0.9), fontSize: 20, height: 1.3)),
            if (endsNote != null) ...[
              const SizedBox(height: 6),
              Text(endsNote, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5)),
            ],
          ]),
        ),
        const SizedBox(width: 12),
        _CountdownRing(
          progress: m.progress,
          label: TimeFmt.countdown(left, seconds: c.settings.showSeconds),
          caption: '$nextName in',
        ),
      ]),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        Pill(
          onDark: true,
          icon: m.next.icon,
          label: 'Next · $nextName ${TimeFmt.hm(c.tzh.local(m.nextAt), h24: h24)}',
        ),
        if (jamaah != null) Pill(onDark: true, icon: Icons.groups_rounded, label: 'Iqamah ${f(jamaah.at)} · ${jamaah.place}'),
        if (reminder != null) Pill(onDark: true, icon: Icons.notifications_active_outlined, label: 'Reminder ${f(reminder)}'),
        if (forbidden != null)
          Pill(
            onDark: true,
            icon: Icons.do_not_disturb_on_rounded,
            label: 'Prohibited until ${f(forbidden.end)}',
          ),
      ]),
    ]);
  }
}

class _CountdownRing extends StatelessWidget {
  const _CountdownRing({required this.progress, required this.label, required this.caption});
  final double progress;
  final String label;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 132,
      height: 132,
      child: CustomPaint(
        painter: _RingPainter(progress),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11.5)),
              FittedBox(
                child: Text(label,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 24, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 6;
    final track = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8;
    canvas.drawCircle(c, r, track);
    final rect = Rect.fromCircle(center: c, radius: r);
    final arc = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: [Colors.white.withValues(alpha: 0.55), Colors.white],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 8;
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress.clamp(0.001, 1.0), false, arc);
    final a = -math.pi / 2 + 2 * math.pi * progress;
    canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * r, 6, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

class _SkyDecor extends CustomPainter {
  _SkyDecor({required this.night, required this.seed});
  final bool night;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    if (night) {
      final star = Paint()..color = Colors.white;
      for (var i = 0; i < 40; i++) {
        final o = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height * 0.8);
        star.color = Colors.white.withValues(alpha: 0.25 + rnd.nextDouble() * 0.6);
        canvas.drawCircle(o, rnd.nextDouble() * 1.3 + 0.3, star);
      }
    } else {
      final sun = Offset(size.width - 40, 30);
      canvas.drawCircle(
        sun,
        120,
        Paint()
          ..shader = RadialGradient(colors: [Colors.white.withValues(alpha: 0.35), Colors.white.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: sun, radius: 120)),
      );
    }
    // Soft hills at the bottom for depth.
    final hill = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height - 26)
      ..quadraticBezierTo(size.width * 0.25, size.height - 52, size.width * 0.55, size.height - 30)
      ..quadraticBezierTo(size.width * 0.8, size.height - 12, size.width, size.height - 36)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(hill, Paint()..color = Colors.white.withValues(alpha: 0.06));
  }

  @override
  bool shouldRepaint(_SkyDecor old) => old.night != night || old.seed != seed;
}
