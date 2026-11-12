import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_controller.dart';

/// Provides the [AppController] to the widget tree and rebuilds dependents
/// when it notifies.
class AppScope extends InheritedNotifier<AppController> {
  const AppScope({super.key, required AppController controller, required super.child}) : super(notifier: controller);

  static AppController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Access without subscribing to rebuilds.
  static AppController read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Tells a page inside the shell's [IndexedStack] whether it is the tab
/// currently on screen, so it can pause sensors and other background work.
class TabActive extends InheritedWidget {
  const TabActive({super.key, required this.active, required super.child});
  final bool active;

  /// True when there is no enclosing shell (e.g. the page was pushed as a route).
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TabActive>()?.active ?? true;

  @override
  bool updateShouldNotify(TabActive oldWidget) => oldWidget.active != active;
}

void haptic(BuildContext context, [bool strong = false]) {
  if (!AppScope.read(context).settings.haptics) return;
  strong ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick();
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.onTap, this.color, this.gradient});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(24);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: gradient == null ? (color ?? cs.surfaceContainerLow) : null,
        gradient: gradient,
        border: Border.all(color: cs.outlineVariant.withValues(alpha: dark ? 0.55 : 0.7)),
        boxShadow: dark
            ? null
            : [BoxShadow(color: const Color(0xFF0B5CAD).withValues(alpha: 0.05), blurRadius: 18, spreadRadius: -6, offset: const Offset(0, 6))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.icon});
  final String title;
  final Widget? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Row(
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: cs.primary), const SizedBox(width: 8)],
          Expanded(
            child: Text(title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                    )),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill({super.key, required this.label, this.icon, this.color, this.onDark = false});
  final String label;
  final IconData? icon;
  final Color? color;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = color ?? (onDark ? Colors.white : cs.primary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: onDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(999),
        border: onDark ? Border.all(color: Colors.white.withValues(alpha: 0.25)) : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: c), const SizedBox(width: 5)],
        Flexible(
          child: Text(label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c)),
        ),
      ]),
    );
  }
}

/// Rounded group of settings rows.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children, this.title});
  final List<Widget> children;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (i < children.length - 1) items.add(const Divider(height: 1, indent: 56, endIndent: 12));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (title != null) SectionHeader(title!),
      AppCard(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(children: items)),
    ]);
  }
}

class SettingTile extends StatelessWidget {
  const SettingTile({super.key, required this.icon, required this.title, this.subtitle, this.trailing, this.onTap, this.iconColor});
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: (iconColor ?? cs.primary).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)),
        child: Icon(icon, size: 20, color: iconColor ?? cs.primary),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
      subtitle: subtitle == null ? null : Text(subtitle!, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
      trailing: trailing ?? (onTap != null ? Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant) : null),
    );
  }
}

class SwitchTile extends StatelessWidget {
  const SwitchTile({super.key, required this.icon, required this.title, this.subtitle, required this.value, required this.onChanged});
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SettingTile(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: () => onChanged(!value),
        trailing: Switch(value: value, onChanged: onChanged),
      );
}

/// Space to leave below the last item of a scrolling page so it clears the
/// shell's navigation bar (the page extends behind it) and the system
/// navigation area, whatever their height on this device.
double scrollBottomPadding(BuildContext context, [double extra = 24]) => MediaQuery.paddingOf(context).bottom + extra;

/// − value + stepper used for minute adjustments. The buttons move one
/// [step] at a time; tapping the value lets the user type it.
class Stepper2 extends StatelessWidget {
  const Stepper2({super.key, required this.value, required this.onChanged, this.min = -60, this.max = 60, this.suffix = 'min', this.step = 1, this.signed = true});
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final int step;
  final String suffix;
  final bool signed;

  Future<void> _type(BuildContext context) async {
    final v = await showDialog<int>(
      context: context,
      builder: (_) => _NumberDialog(value: value, min: min, max: max, suffix: suffix),
    );
    if (v != null && v != value) onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final label = '${signed && value > 0 ? '+' : ''}$value${suffix.isEmpty ? '' : ' $suffix'}';
    return Container(
      decoration: BoxDecoration(color: cs.surfaceContainer, borderRadius: BorderRadius.circular(14)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.remove_rounded, size: 18),
          onPressed: value - step < min ? null : () => onChanged(value - step),
        ),
        Tooltip(
          message: 'Tap to type a value',
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _type(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 58, minHeight: 36),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    decoration: TextDecoration.underline,
                    decorationStyle: TextDecorationStyle.dotted,
                    decorationColor: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.add_rounded, size: 18),
          onPressed: value + step > max ? null : () => onChanged(value + step),
        ),
      ]),
    );
  }
}

/// Asks for a whole number between [min] and [max].
class _NumberDialog extends StatefulWidget {
  const _NumberDialog({required this.value, required this.min, required this.max, required this.suffix});
  final int value;
  final int min;
  final int max;
  final String suffix;

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final TextEditingController _text = TextEditingController(text: '${widget.value}');
  String? _error;

  @override
  void initState() {
    super.initState();
    _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _range => '${widget.min} – ${widget.max}${widget.suffix.isEmpty ? '' : ' ${widget.suffix}'}';

  void _submit() {
    final v = int.tryParse(_text.text.trim());
    if (v == null || v < widget.min || v > widget.max) {
      setState(() => _error = 'Enter a number from $_range');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final negative = widget.min < 0;
    // As many digits as the largest allowed value has.
    final maxDigits = '${widget.max.abs()}'.length > '${widget.min.abs()}'.length ? '${widget.max.abs()}'.length : '${widget.min.abs()}'.length;
    return AlertDialog(
      title: const Text('Enter a value'),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.numberWithOptions(signed: negative),
        textInputAction: TextInputAction.done,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('^${negative ? '-?' : ''}\\d{0,$maxDigits}')),
        ],
        decoration: InputDecoration(
          suffixText: widget.suffix.isEmpty ? null : widget.suffix,
          helperText: 'Allowed: $_range',
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Set')),
      ],
    );
  }
}

Future<T?> pickOption<T>(BuildContext context, {required String title, required List<T> options, required T selected, required String Function(T) label, String Function(T)? subtitle}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final o in options)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  title: Text(label(o)),
                  subtitle: subtitle == null ? null : Text(subtitle(o)),
                  trailing: o == selected ? Icon(Icons.check_circle_rounded, color: Theme.of(ctx).colorScheme.primary) : null,
                  onTap: () => Navigator.pop(ctx, o),
                ),
            ]),
          ),
          const SizedBox(height: 12),
        ]),
      ),
    ),
  );
}

Future<bool> confirm(BuildContext context, String title, String message, {String ok = 'Continue', bool destructive = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

String minutesToHm(int minutes, {bool h24 = false}) {
  final h = (minutes ~/ 60) % 24;
  final m = minutes % 60;
  if (h24) return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  final hh = h % 12 == 0 ? 12 : h % 12;
  return '$hh:${m.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
}

Future<int?> pickTimeOfDay(BuildContext context, int initialMinutes, {bool h24 = false}) async {
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: (initialMinutes ~/ 60) % 24, minute: initialMinutes % 60),
    builder: (ctx, child) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: h24),
      child: child!,
    ),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}
