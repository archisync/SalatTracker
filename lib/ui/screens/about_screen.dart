import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/common.dart';

const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');
const repoUrl = String.fromEnvironment('REPO_URL', defaultValue: 'https://github.com/');

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget section(String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(body, style: TextStyle(color: cs.onSurfaceVariant, height: 1.5)),
            ]),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('About & guide')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          const SizedBox(height: 8),
          Center(child: ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.asset('assets/branding/logo.png', width: 104, height: 104))),
          const SizedBox(height: 12),
          Center(child: Text('Salat Tracker', style: Theme.of(context).textTheme.headlineSmall)),
          Center(
            child: GestureDetector(
              onLongPress: () => Clipboard.setData(const ClipboardData(text: appVersion)),
              child: Text('Version $appVersion', style: TextStyle(color: cs.onSurfaceVariant)),
            ),
          ),
          const SizedBox(height: 20),
          section(
            'Madhab differences',
            '• Asr: Hanafi scholars start Asr when a shadow is twice an object\'s length (plus its noon shadow). '
                'The Shafi\'i, Maliki and Hanbali schools and Ahl al-Hadith start it at one shadow length, based on the hadith '
                'of Jibril leading the Prophet ﷺ (Abu Dawud 393, Tirmidhi 149). This is the only difference the app calculates.\n'
                '• Isha: Abu Hanifa held that Isha begins after the white twilight (shafaq abyad) disappears; the majority after the '
                'red twilight (shafaq ahmar). In practice this is reflected by the twilight angle of the calculation method (e.g. 18°).\n'
                '• Fajr: Hanafis consider it preferable to pray Fajr when it has become light (isfar); others prefer early darkness (taghlis). '
                'The start time is the same.\n'
                '• Ja\'fari (Shia) practice delays Maghrib until the eastern redness disappears (about 4° below the horizon) and '
                'computes midnight from sunset to Fajr.',
          ),
          section(
            'How times are calculated',
            'Fajr and Isha use the sun\'s depression angle below the horizon (or a fixed interval after Maghrib), defined by the '
                'chosen method. Sunrise and sunset use 0.833° for atmospheric refraction. Dhuhr is just after the sun passes its '
                'zenith (zawal). Online mode downloads official tables from the free Aladhan API and caches them for offline use; '
                'offline mode computes everything on your device with the same astronomical formulas.',
          ),
          section(
            'Prohibited times',
            'Three times when no prayer may begin (Sahih Muslim 831): while the sun rises until it is a spear\'s length high '
                '(~15 min), at the zenith until it declines, and while it sets. Voluntary prayers are also disliked after Fajr '
                'until sunrise and after Asr until sunset (Bukhari 586), though missed obligatory prayers may be made up.',
          ),
          section(
            'Free data sources',
            'Prayer times: Aladhan (aladhan.com)\nCity search & time zones: Open-Meteo (open-meteo.com)\n'
                'Reverse geocoding: BigDataCloud, OpenStreetMap Nominatim\nIP location fallback: ipwho.is\n'
                'Fonts: Poppins & Amiri (SIL Open Font License)',
          ),
          section(
            'Privacy',
            'Everything stays on your device. Only your coordinates (rounded) are sent to the prayer-time and geocoding services '
                'listed above. No accounts, no analytics, no ads.',
          ),
          Center(
            child: TextButton.icon(
              onPressed: () {
                Clipboard.setData(const ClipboardData(text: repoUrl));
                toast(context, 'Project link copied');
              },
              icon: const Icon(Icons.code_rounded),
              label: const Text('Open-source on GitHub'),
            ),
          ),
          Center(
            child: TextButton(
              onPressed: () => showLicensePage(context: context, applicationName: 'Salat Tracker', applicationVersion: appVersion),
              child: const Text('Open-source licences'),
            ),
          ),
        ],
      ),
    );
  }
}
