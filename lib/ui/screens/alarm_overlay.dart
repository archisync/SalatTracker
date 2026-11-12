import 'package:flutter/material.dart';

import '../../services/alarm_planner.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Full-window alarm shown on Windows when an alarm-style alert fires.
class AlarmOverlay extends StatefulWidget {
  const AlarmOverlay({super.key, required this.event});
  final AlarmEvent event;
  @override
  State<AlarmOverlay> createState() => _AlarmOverlayState();
}

class _AlarmOverlayState extends State<AlarmOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final e = widget.event;
    final lines = e.body.split('\n');
    return Material(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: Sky.colors(SkyPhase.night)),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              // Scrollable so a small window never clips the Stop button.
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, child) => Stack(alignment: Alignment.center, children: [
                      for (final k in [0.0, 0.5])
                        Opacity(
                          opacity: (1 - ((_pulse.value + k) % 1)).clamp(0, 1) * 0.5,
                          child: Container(
                            width: 120 + 90 * ((_pulse.value + k) % 1),
                            height: 120 + 90 * ((_pulse.value + k) % 1),
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                          ),
                        ),
                      child!,
                    ]),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(30),
                      child: Image.asset('assets/branding/logo.png', width: 110, height: 110),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(e.heading, style: const TextStyle(color: Colors.white, fontSize: 52, fontWeight: FontWeight.w600)),
                  Text(e.timeLabel, style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 26)),
                  const SizedBox(height: 18),
                  Text(e.title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  for (final l in lines)
                    Text(l, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 15, height: 1.4)),
                  const SizedBox(height: 36),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white70),
                          minimumSize: const Size.fromHeight(56),
                        ),
                        onPressed: c.snoozeAlarm,
                        icon: const Icon(Icons.snooze_rounded),
                        label: Text('Snooze ${c.settings.snoozeMinutes} min'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1548A8),
                          minimumSize: const Size.fromHeight(56),
                        ),
                        onPressed: c.stopAlarm,
                        icon: const Icon(Icons.stop_circle_rounded),
                        label: const Text('Stop'),
                      ),
                    ),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
