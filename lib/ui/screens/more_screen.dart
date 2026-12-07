import 'package:flutter/material.dart';

import '../../services/platform_bridge.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'about_screen.dart';
import 'calendar_screen.dart';
import 'qibla_screen.dart';
import 'settings/settings_screen.dart';
import 'tasbih_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final tiles = <(IconData, String, String, Widget)>[
      (Icons.calendar_month_rounded, 'Timetable', 'Monthly prayer times', const CalendarScreen()),
      if (AndroidBridge.compassAvailable) (Icons.explore_rounded, 'Qibla', 'Direction to the Kaaba', const QiblaScreen()),
      (Icons.radio_button_checked_rounded, 'Tasbih', 'Digital dhikr counter', const TasbihScreen()),
      (Icons.settings_rounded, 'Settings', 'Everything, your way', const SettingsScreen()),
      (Icons.menu_book_rounded, 'Guide', 'Madhabs, times & sources', const AboutScreen()),
    ];
    final colors = Sky.brand(c.settings.palette);
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth > 700 ? 3 : 2;
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(16, 4, 16, scrollBottomPadding(context)),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.15),
          itemCount: tiles.length,
          itemBuilder: (context, i) {
            final t = tiles[i];
            return AppCard(
              onTap: () => go(t.$4),
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    gradient: LinearGradient(colors: [colors[1], colors[2]]),
                  ),
                  child: Icon(t.$1, color: Colors.white),
                ),
                const Spacer(),
                Text(t.$2, style: Theme.of(context).textTheme.titleMedium),
                Text(t.$3, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ]),
            );
          },
        );
      }),
    );
  }
}
