import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/common.dart';

class BackupSettingsPage extends StatelessWidget {
  const BackupSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final days = c.tracker.length;

    Future<void> importText(String text) async {
      try {
        await c.importJson(text);
        if (context.mounted) toast(context, 'Backup restored');
      } on FormatException catch (e) {
        if (context.mounted) toast(context, e.message);
      } catch (_) {
        if (context.mounted) toast(context, 'This file could not be read as a Salat Tracker backup.');
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & restore')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          AppCard(
            child: Row(children: [
              Icon(Icons.inventory_2_outlined, color: cs.primary, size: 32),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'A backup contains all settings, alarms, ${c.mosques.length} mosque(s), $days tracked day(s), qada counts, '
                  'the Sawm log and tasbih totals, as one plain JSON file. Save a copy before switching devices.',
                  style: TextStyle(color: cs.onSurfaceVariant, height: 1.4),
                ),
              ),
            ]),
          ),
          SettingsGroup(title: 'File (this device)', children: [
            SettingTile(
              icon: Icons.file_upload_outlined,
              title: 'Export to file',
              subtitle: c.backupFileName,
              onTap: () async {
                final ok = await c.exportToFile();
                if (context.mounted) toast(context, ok ? 'Backup saved' : 'Export cancelled');
              },
            ),
            SettingTile(
              icon: Icons.file_download_outlined,
              title: 'Import from file',
              subtitle: 'Replaces current data with the backup',
              onTap: () async {
                if (!await confirm(context, 'Restore backup?', 'Your current settings, mosques and tracker history will be replaced.', ok: 'Choose file')) return;
                try {
                  final ok = await c.importFromFile();
                  if (context.mounted) toast(context, ok ? 'Backup restored' : 'Import cancelled');
                } on FormatException catch (e) {
                  if (context.mounted) toast(context, e.message);
                } catch (_) {
                  if (context.mounted) toast(context, 'This file could not be read as a Salat Tracker backup.');
                }
              },
            ),
          ]),
          SettingsGroup(title: 'Clipboard', children: [
            SettingTile(
              icon: Icons.copy_rounded,
              title: 'Copy backup to clipboard',
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: c.exportJson()));
                if (context.mounted) toast(context, 'Backup copied');
              },
            ),
            SettingTile(
              icon: Icons.paste_rounded,
              title: 'Restore from clipboard',
              onTap: () async {
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                final text = data?.text ?? '';
                if (text.isEmpty) {
                  if (context.mounted) toast(context, 'Clipboard is empty');
                  return;
                }
                if (context.mounted && await confirm(context, 'Restore backup?', 'Current data will be replaced.', ok: 'Restore')) {
                  await importText(text);
                }
              },
            ),
          ]),
          SettingsGroup(title: 'Danger zone', children: [
            SettingTile(
              icon: Icons.delete_forever_outlined,
              iconColor: cs.error,
              title: 'Reset everything',
              subtitle: 'Erase all data and start fresh',
              onTap: () async {
                if (await confirm(context, 'Reset Salat Tracker?', 'All settings, mosques, tracker history and alarms will be deleted. Export a backup first if unsure.',
                    ok: 'Reset', destructive: true)) {
                  await c.resetAll();
                  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                }
              },
            ),
          ]),
        ],
      ),
    );
  }
}
