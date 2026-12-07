import 'package:flutter/material.dart';

import '../../core/prayer_models.dart';
import '../../data/models.dart';
import '../../services/app_controller.dart';
import 'common.dart';

/// Short description of a [MosqueChoice] ("Mosque 2", "No mosque", "Custom 1:30 PM").
String mosqueChoiceLabel(AppController c, MosqueChoice choice) {
  final minutes = choice.customMinutes;
  if (minutes != null) return 'Custom ${minutesToHm(minutes, h24: c.settings.use24h)}';
  if (choice.isNone) return 'No mosque';
  return c.mosqueById(choice.mosqueId)?.name ?? c.activeMosque?.name ?? 'No mosque';
}

/// The usual place for [p]: its own mosque, or the default one.
String usualMosqueLabel(AppController c, Prayer p) {
  final choice = c.settings.prayerMosques[p];
  if (choice != null) return mosqueChoiceLabel(c, choice);
  final d = c.activeMosque;
  return d == null ? 'No mosque' : '${d.name} (default)';
}

/// Where Jumu'ah is prayed on Fridays.
String jumuahMosqueLabel(AppController c) {
  final choice = c.settings.jumuahMosque;
  if (choice == null) return 'Same as Dhuhr · ${usualMosqueLabel(c, Prayer.dhuhr)}';
  final minutes = choice.customMinutes;
  if (minutes != null) return 'Custom jamat ${minutesToHm(minutes, h24: c.settings.use24h)} every Friday';
  return mosqueChoiceLabel(c, choice);
}

/// Lets the user choose where Jumu'ah is prayed every Friday: the usual Dhuhr
/// mosque, another mosque, a custom jamat time, or no mosque.
Future<void> showJumuahChoiceSheet(BuildContext context) async {
  final c = AppScope.read(context);
  final h24 = c.settings.use24h;
  final friday = c.dayFor(c.nextFriday);
  final current = c.settings.jumuahMosque;
  final currentCustom = current?.customMinutes;

  String? jamatAt(Mosque m) {
    if (friday == null) return null;
    final t = c.iqamahFor(friday, Prayer.dhuhr, m);
    return t == null ? null : 'Jamat ${TimeFmt.hm(c.tzh.local(t), h24: h24)}';
  }

  final picked = await showModalBottomSheet<_Pick>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      Widget option({required IconData icon, required String title, String? subtitle, required bool selected, required _Pick value, Color? color}) =>
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: Icon(icon, color: color ?? cs.primary),
            title: Text(title),
            subtitle: subtitle == null ? null : Text(subtitle),
            trailing: selected ? Icon(Icons.check_circle_rounded, color: cs.primary) : null,
            onTap: () => Navigator.pop(ctx, value),
          );
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 2),
              child: Text("Jumu'ah · every Friday", style: Theme.of(ctx).textTheme.titleLarge, textAlign: TextAlign.center),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'A choice made for one particular Friday still wins over this.',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
              ),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                option(
                  icon: Icons.event_repeat_rounded,
                  title: 'Same as Dhuhr',
                  subtitle: usualMosqueLabel(c, Prayer.dhuhr),
                  selected: current == null,
                  value: const _Pick(null),
                ),
                for (final m in c.mosques)
                  option(
                    icon: Icons.mosque_rounded,
                    title: m.name,
                    subtitle: jamatAt(m) ?? (m.address.isEmpty ? null : m.address),
                    selected: current?.mosqueId == m.id,
                    value: _Pick(MosqueChoice.mosque(m.id)),
                  ),
                option(
                  icon: Icons.schedule_rounded,
                  title: 'Custom jamat time…',
                  subtitle: currentCustom != null
                      ? 'Every Friday at ${minutesToHm(currentCustom, h24: h24)}'
                      : 'Your own Jumu\'ah time, used every Friday',
                  selected: currentCustom != null,
                  value: const _Pick(null, customTime: true),
                ),
                option(
                  icon: Icons.home_outlined,
                  title: 'No mosque',
                  subtitle: 'No jamat time; alerts follow the azan',
                  selected: current != null && current.isNone,
                  value: const _Pick(MosqueChoice.none()),
                  color: cs.onSurfaceVariant,
                ),
              ]),
            ),
            const SizedBox(height: 12),
          ]),
        ),
      );
    },
  );
  if (picked == null || !context.mounted) return;
  var choice = picked.choice;
  if (picked.customTime) {
    var initial = currentCustom;
    if (initial == null && friday != null) {
      final t = c.tzh.local(c.jamaahFor(friday, Prayer.dhuhr)?.at ?? friday[Prayer.dhuhr]);
      initial = t.hour * 60 + t.minute;
    }
    final minutes = await pickTimeOfDay(context, initial ?? 13 * 60 + 30, h24: h24);
    if (minutes == null) return;
    choice = MosqueChoice.time(minutes);
  }
  await c.updateSettings((s) => choice == null ? s.copyWith(clearJumuahMosque: true) : s.copyWith(jumuahMosque: choice));
}

class _Pick {
  const _Pick(this.choice, {this.customTime = false});
  final MosqueChoice? choice;
  final bool customTime;
}

/// Lets the user choose where [prayer] (every prayer when null) is prayed:
/// the usual mosque when [date] is null, otherwise for that date only.
Future<void> showMosqueChoiceSheet(BuildContext context, {Prayer? prayer, DateTime? date}) async {
  final c = AppScope.read(context);
  final h24 = c.settings.use24h;
  final day = date == null ? c.today : c.dayFor(date);
  final dayKey = date == null ? null : TimeFmt.key(date);
  final current = prayer == null
      ? null
      : (dayKey == null ? c.settings.prayerMosques[prayer] : c.settings.dayMosques[dayKey]?[prayer]);
  final currentCustom = current?.customMinutes;
  final what = prayer == null ? 'All prayers' : prayer.labelOn(date ?? DateTime(2000, 1, 3));
  final when = date == null ? 'every day' : TimeFmt.dateShort(date);

  String? iqamahAt(Mosque m) {
    if (day == null || prayer == null) return null;
    final t = c.iqamahFor(day, prayer, m);
    return t == null ? null : 'Jamat ${TimeFmt.hm(c.tzh.local(t), h24: h24)}';
  }

  final picked = await showModalBottomSheet<_Pick>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      Widget option({
        required IconData icon,
        required String title,
        String? subtitle,
        required bool selected,
        required _Pick value,
        Color? color,
      }) =>
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: Icon(icon, color: color ?? cs.primary),
            title: Text(title),
            subtitle: subtitle == null ? null : Text(subtitle),
            trailing: selected ? Icon(Icons.check_circle_rounded, color: cs.primary) : null,
            onTap: () => Navigator.pop(ctx, value),
          );

      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 2),
              child: Text('$what · $when', style: Theme.of(ctx).textTheme.titleLarge, textAlign: TextAlign.center),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                date == null
                    ? 'Used every day, unless you choose something else for a particular date.'
                    : 'Only for this date. Other days are not changed.',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
              ),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                if (date == null)
                  option(
                    icon: Icons.star_outline_rounded,
                    title: 'Default mosque',
                    subtitle: c.activeMosque?.name ?? 'None set',
                    selected: prayer != null && current == null,
                    value: const _Pick(null),
                  )
                else
                  option(
                    icon: Icons.event_repeat_rounded,
                    title: 'As usual',
                    subtitle: prayer == null ? 'Remove the choices for this date' : usualMosqueLabel(c, prayer),
                    selected: prayer != null && current == null,
                    value: const _Pick(null),
                  ),
                for (final m in c.mosques)
                  option(
                    icon: Icons.mosque_rounded,
                    title: m.name,
                    subtitle: iqamahAt(m) ?? (m.address.isEmpty ? null : m.address),
                    selected: current?.mosqueId == m.id,
                    value: _Pick(MosqueChoice.mosque(m.id)),
                  ),
                if (date != null && prayer != null)
                  option(
                    icon: Icons.schedule_rounded,
                    title: 'Custom time…',
                    subtitle: currentCustom != null
                        ? 'Jamat at ${minutesToHm(currentCustom, h24: h24)}'
                        : 'A one-off jamat time for this date',
                    selected: currentCustom != null,
                    value: const _Pick(null, customTime: true),
                  ),
                option(
                  icon: Icons.home_outlined,
                  title: 'No mosque',
                  subtitle: 'No jamat time; alerts follow the azan',
                  selected: current != null && current.isNone,
                  value: const _Pick(MosqueChoice.none()),
                  color: cs.onSurfaceVariant,
                ),
              ]),
            ),
            const SizedBox(height: 12),
          ]),
        ),
      );
    },
  );
  if (picked == null || !context.mounted) return;

  var choice = picked.choice;
  if (picked.customTime && prayer != null) {
    // Start from the current custom time, else the planned jamat, else the azan.
    var initial = currentCustom;
    if (initial == null && day != null) {
      final t = c.tzh.local(c.jamaahFor(day, prayer)?.at ?? day[prayer]);
      initial = t.hour * 60 + t.minute;
    }
    final minutes = await pickTimeOfDay(context, initial ?? 13 * 60, h24: h24);
    if (minutes == null) return;
    choice = MosqueChoice.time(minutes);
  }
  await c.setMosqueChoice(prayer: prayer, date: date, choice: choice);
}
