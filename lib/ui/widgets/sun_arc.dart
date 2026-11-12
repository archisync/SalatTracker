import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/prayer_models.dart';
import 'common.dart';

/// Sunrise, zawal and sunset, optionally with the sun's path between them:
/// the three prohibited windows highlighted and the sun's current position.
class SunArcCard extends StatelessWidget {
  const SunArcCard({super.key, this.showArc = true, this.trailing});

  /// Draw the arc above the three times.
  final bool showArc;

  /// Optional action at the end of the header (e.g. the sunrise alert).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final day = c.today;
    if (day == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final h24 = c.settings.use24h;
    String f(DateTime t) => TimeFmt.hm(c.tzh.local(t), h24: h24);
    final sunrise = day[Prayer.sunrise];
    final sunset = day.sunset;

    return AppCard(
      padding: EdgeInsets.fromLTRB(18, trailing == null ? 16 : 8, trailing == null ? 18 : 8, 14),
      child: Column(children: [
        Row(children: [
          Icon(Icons.wb_sunny_outlined, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(showArc ? 'Sun path' : 'Sunrise & sunset',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
          ),
          Text('Daylight ${TimeFmt.humanDuration(sunset.difference(sunrise))}',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
          ?trailing,
        ]),
        if (showArc) ...[
          const SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.only(right: trailing == null ? 0 : 10),
            child: ValueListenableBuilder<DateTime>(
              valueListenable: c.clock,
              builder: (context, now, _) => SizedBox(
                height: 120,
                width: double.infinity,
                child: CustomPaint(
                  painter: _ArcPainter(
                    day: day,
                    now: now,
                    primary: cs.primary,
                    track: cs.outlineVariant,
                    danger: const Color(0xFFEF4444),
                    sun: const Color(0xFFFFB020),
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Padding(
          padding: EdgeInsets.only(right: trailing == null ? 0 : 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Label(title: 'Sunrise', time: f(sunrise), note: 'Fajr ends'),
            _Label(title: 'Zawal', time: f(day.solarNoon), note: 'Dhuhr follows', center: true),
            _Label(title: 'Sunset', time: f(sunset), note: 'Maghrib', end: true),
          ]),
        ),
      ]),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.title, required this.time, required this.note, this.center = false, this.end = false});
  final String title;
  final String time;
  final String note;
  final bool center;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: center ? CrossAxisAlignment.center : (end ? CrossAxisAlignment.end : CrossAxisAlignment.start),
        children: [
          Text(title, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
          Text(time, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, fontFeatures: [FontFeature.tabularFigures()])),
          Text(note, style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({required this.day, required this.now, required this.primary, required this.track, required this.danger, required this.sun});
  final PrayerDay day;
  final DateTime now;
  final Color primary;
  final Color track;
  final Color danger;
  final Color sun;

  @override
  void paint(Canvas canvas, Size size) {
    final sunrise = day[Prayer.sunrise];
    final total = day.sunset.difference(sunrise).inSeconds.toDouble();
    double frac(DateTime t) => (t.difference(sunrise).inSeconds / total).clamp(0.0, 1.0);

    final w = size.width - 16;
    final h = size.height - 18;
    final base = size.height - 8;
    Offset at(double t) => Offset(8 + w * t, base - h * math.sin(math.pi * t));

    // Horizon.
    canvas.drawLine(Offset(0, base), Offset(size.width, base),
        Paint()..color = track..strokeWidth = 1.2);

    Path seg(double a, double b) {
      final p = Path();
      const steps = 60;
      for (var i = 0; i <= steps; i++) {
        final o = at(a + (b - a) * i / steps);
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      return p;
    }

    // Full arc (dashed look via alpha).
    canvas.drawPath(seg(0, 1), Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round);

    // Elapsed portion.
    final tNow = frac(now);
    final daytime = now.isAfter(sunrise) && now.isBefore(day.sunset);
    if (now.isAfter(sunrise)) {
      canvas.drawPath(seg(0, tNow), Paint()
        ..shader = LinearGradient(colors: [primary.withValues(alpha: 0.4), primary]).createShader(Offset.zero & size)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round);
    }

    // Prohibited windows.
    final dangerPaint = Paint()
      ..color = danger.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    for (final win in day.forbidden) {
      final a = frac(win.start), b = frac(win.end);
      if (b > a) canvas.drawPath(seg(a, b), dangerPaint);
    }

    // Zawal marker.
    final z = at(frac(day.solarNoon));
    canvas.drawLine(Offset(z.dx, base), z, Paint()..color = track..strokeWidth = 1);

    // Sun.
    if (daytime) {
      final s = at(tNow);
      canvas.drawCircle(s, 16, Paint()..color = sun.withValues(alpha: 0.25));
      canvas.drawCircle(s, 9, Paint()..color = sun);
    } else {
      final s = at(now.isBefore(sunrise) ? 0 : 1);
      canvas.drawCircle(s, 7, Paint()..color = track);
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.now.minute != now.minute || old.day != day || old.primary != primary;
}
