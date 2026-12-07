import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/qibla.dart';
import '../../services/platform_bridge.dart';
import '../widgets/common.dart';

class QiblaScreen extends StatefulWidget {
  const QiblaScreen({super.key});
  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> with WidgetsBindingObserver {
  StreamSubscription<(double, int)>? _sub;
  double? _heading;
  double _smoothed = 0;
  int _accuracy = 3;
  bool _hasSensor = false;
  bool _wasAligned = false;
  bool _tabActive = true;
  bool _foreground = true;
  (double, double)? _coords;
  (double, double)? _listeningFor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid) {
      AndroidBridge.hasCompass().then((v) {
        if (!mounted) return;
        setState(() => _hasSensor = v);
        _syncSensor();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabActive = TabActive.of(context);
    final loc = AppScope.of(context).settings.location;
    _coords = loc == null ? null : (loc.latitude, loc.longitude);
    _syncSensor();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncSensor();
  }

  /// The compass only runs while this screen is actually visible; otherwise
  /// the sensor would drain the battery for as long as the app is open.
  void _syncSensor() {
    final want = Platform.isAndroid && _hasSensor && _tabActive && _foreground && _coords != null;
    if (!want) {
      _sub?.cancel();
      _sub = null;
      _listeningFor = null;
      return;
    }
    if (_sub != null && _listeningFor == _coords) return;
    _sub?.cancel();
    _listeningFor = _coords;
    _heading = null;
    _sub = AndroidBridge.compass(latitude: _coords!.$1, longitude: _coords!.$2).listen((e) {
      final h = e.$1;
      // Shortest-path low-pass filter so the dial never spins the long way round.
      if (_heading == null) {
        _smoothed = h;
      } else {
        var d = h - _smoothed;
        while (d > 180) {
          d -= 360;
        }
        while (d < -180) {
          d += 360;
        }
        _smoothed += d * 0.18;
      }
      if (mounted) {
        setState(() {
          _heading = h;
          _accuracy = e.$2;
        });
      }
    }, onError: (_) {
      _sub?.cancel();
      _sub = null;
      if (mounted) setState(() => _hasSensor = false);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final loc = c.settings.location;
    if (loc == null) {
      return Scaffold(appBar: AppBar(title: const Text('Qibla')), body: const Center(child: Text('Set your location first.')));
    }
    final bearing = Qibla.bearing(loc.latitude, loc.longitude);
    final distance = Qibla.distanceKm(loc.latitude, loc.longitude);
    final live = _heading != null;
    final heading = live ? _smoothed : 0.0;
    // Use the smoothed heading so the text agrees with the dial.
    var diff = (bearing - heading) % 360;
    if (diff > 180) diff -= 360;
    final aligned = live && diff.abs() < 4;
    if (aligned && !_wasAligned && c.settings.haptics) HapticFeedback.heavyImpact();
    _wasAligned = aligned;

    return Scaffold(
      appBar: AppBar(title: const Text('Qibla direction')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, scrollBottomPadding(context)),
        children: [
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 22),
            child: Column(children: [
              Text(
                live
                    ? (aligned ? 'You are facing the Qibla' : (diff > 0 ? 'Turn right ${diff.abs().round()}°' : 'Turn left ${diff.abs().round()}°'))
                    : 'Qibla is ${bearing.toStringAsFixed(1)}° from North',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: aligned ? const Color(0xFF16A34A) : null),
              ),
              const SizedBox(height: 18),
              LayoutBuilder(builder: (context, box) {
                final size = math.min(box.maxWidth, 340.0);
                return SizedBox(
                  width: size,
                  height: size,
                  child: Transform.rotate(
                    angle: -heading * math.pi / 180,
                    child: CustomPaint(
                      painter: _CompassPainter(
                        qibla: bearing,
                        primary: cs.primary,
                        surface: cs.surfaceContainer,
                        onSurface: cs.onSurface,
                        muted: cs.onSurfaceVariant,
                        aligned: aligned,
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 18),
              if (Platform.isAndroid && !_hasSensor)
                Text('No compass sensor found. Use the bearing above with a physical compass.',
                    textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant))
              else if (!Platform.isAndroid)
                Text('Desktop computers have no compass. Face ${Qibla.compassPoint(bearing)} (${bearing.toStringAsFixed(1)}° clockwise from true north).',
                    textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant))
              else if (_accuracy < 2)
                const Pill(label: 'Low accuracy — move your phone in a figure-8 to calibrate', icon: Icons.screen_rotation_rounded, color: Color(0xFFF59E0B)),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _Info(label: 'Bearing', value: '${bearing.toStringAsFixed(1)}° ${Qibla.compassPoint(bearing)}')),
            const SizedBox(width: 10),
            Expanded(child: _Info(label: 'Distance to Makkah', value: '${distance.round()} km')),
          ]),
          const SizedBox(height: 12),
          Text('Tip: hold the phone flat and away from metal objects, magnets and electronics.',
              textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text(value, style: Theme.of(context).textTheme.titleMedium),
        ]),
      );
}

class _CompassPainter extends CustomPainter {
  _CompassPainter({required this.qibla, required this.primary, required this.surface, required this.onSurface, required this.muted, required this.aligned});
  final double qibla;
  final Color primary;
  final Color surface;
  final Color onSurface;
  final Color muted;
  final bool aligned;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = surface);
    canvas.drawCircle(c, r - 2, Paint()
      ..color = primary.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);

    // Ticks
    for (var i = 0; i < 72; i++) {
      final a = i * 5 * math.pi / 180 - math.pi / 2;
      final major = i % 6 == 0;
      final p1 = c + Offset(math.cos(a), math.sin(a)) * (r - 8);
      final p2 = c + Offset(math.cos(a), math.sin(a)) * (r - (major ? 22 : 14));
      canvas.drawLine(p1, p2, Paint()
        ..color = major ? onSurface : muted.withValues(alpha: 0.5)
        ..strokeWidth = major ? 2 : 1);
    }
    // Cardinal letters
    const labels = ['N', 'E', 'S', 'W'];
    for (var i = 0; i < 4; i++) {
      final a = i * math.pi / 2 - math.pi / 2;
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(fontFamily: 'Poppins', fontSize: 18, fontWeight: FontWeight.w700, color: i == 0 ? const Color(0xFFEF4444) : onSurface),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pos = c + Offset(math.cos(a), math.sin(a)) * (r - 58);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(i * math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }

    // Qibla needle
    final qa = qibla * math.pi / 180 - math.pi / 2;
    final dir = Offset(math.cos(qa), math.sin(qa));
    final perp = Offset(-dir.dy, dir.dx);
    final tip = c + dir * (r - 76);
    final color = aligned ? const Color(0xFF16A34A) : primary;
    final needle = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo((c + perp * 12).dx, (c + perp * 12).dy)
      ..lineTo((c - dir * 26).dx, (c - dir * 26).dy)
      ..lineTo((c - perp * 12).dx, (c - perp * 12).dy)
      ..close();
    canvas.drawPath(needle, Paint()..color = color);
    canvas.drawCircle(c, 8, Paint()..color = Colors.white);
    canvas.drawCircle(c, 4, Paint()..color = color);

    // Kaaba marker
    final k = c + dir * (r - 30);
    final rect = Rect.fromCenter(center: k, width: 22, height: 22);
    canvas.save();
    canvas.translate(k.dx, k.dy);
    canvas.rotate(qa + math.pi / 2);
    canvas.translate(-k.dx, -k.dy);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)), Paint()..color = const Color(0xFF111827));
    canvas.drawRect(Rect.fromLTWH(rect.left, rect.top + 5, rect.width, 3), Paint()..color = const Color(0xFFEAB308));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CompassPainter old) => old.qibla != qibla || old.aligned != aligned || old.primary != primary;
}
