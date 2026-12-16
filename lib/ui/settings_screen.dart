import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/player.dart';
import '../services/settings.dart';
import 'glass.dart';
import 'screens.dart' show bottomInset;

const appVersion = '1.0.0';
const supportUrl = 'https://buymeacoffee.com/3rr0r303YT';
const creatorUrl = 'https://www.tiktok.com/@3rr0r303yt';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Settings.instance;
    Widget section(String title, List<Widget> children) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Glass(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              ...children,
            ]),
          ),
        );

    return ListView(padding: bottomInset, children: [
      PageHeader(t('settings')),
      section(t('theme'), [
        SegmentedButton<ThemeMode>(
          segments: [
            ButtonSegment(value: ThemeMode.system, label: Text(t('themeSystem')), icon: const Icon(Icons.brightness_auto_rounded)),
            ButtonSegment(value: ThemeMode.light, label: Text(t('themeLight')), icon: const Icon(Icons.light_mode_rounded)),
            ButtonSegment(value: ThemeMode.dark, label: Text(t('themeDark')), icon: const Icon(Icons.dark_mode_rounded)),
          ],
          selected: {s.themeMode},
          onSelectionChanged: (v) => s.setTheme(v.first),
        ),
      ]),
      section(t('language'), [
        DropdownButton<String>(
          value: s.language,
          isExpanded: true,
          items: [for (final e in Settings.languages.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => v == null ? null : s.setLanguage(v),
        ),
      ]),
      section(t('equalizer'), [const _Equalizer()]),
      section(t('about'), [
        Row(children: [
          const Icon(Icons.graphic_eq_rounded, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('VitrTone', style: Theme.of(context).textTheme.titleLarge),
              Text('${t('version')} $appVersion'),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        InkWell(
          onTap: () => launchUrl(Uri.parse(creatorUrl), mode: LaunchMode.externalApplication),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(t('madeBy'))),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFDD00), foregroundColor: Colors.black),
            icon: const Icon(Icons.local_cafe_rounded),
            label: Text(t('support')),
            onPressed: () => launchUrl(Uri.parse(supportUrl), mode: LaunchMode.externalApplication),
          ),
        ),
      ]),
    ]);
  }
}

/// Band sliders for the Android system equalizer.
class _Equalizer extends StatelessWidget {
  const _Equalizer();

  @override
  Widget build(BuildContext context) {
    final eq = Player.instance.equalizer;
    if (eq == null) return Text(t('eqUnsupported'));
    return FutureBuilder<AndroidEqualizerParameters>(
      future: eq.parameters,
      builder: (context, snap) {
        final p = snap.data;
        return Column(children: [
          StreamBuilder<bool>(
            stream: eq.enabledStream,
            builder: (_, e) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('enabled')),
              value: e.data ?? false,
              onChanged: eq.setEnabled,
            ),
          ),
          if (p == null)
            Text(t('eqStartPlayback'))
          else
            for (final band in p.bands)
              StreamBuilder<double>(
                stream: band.gainStream,
                builder: (_, g) => Row(children: [
                  SizedBox(
                    width: 64,
                    child: Text(band.centerFrequency >= 1000
                        ? '${(band.centerFrequency / 1000).toStringAsFixed(1)} kHz'
                        : '${band.centerFrequency.round()} Hz'),
                  ),
                  Expanded(
                    child: Slider(
                      min: p.minDecibels,
                      max: p.maxDecibels,
                      value: (g.data ?? band.gain).clamp(p.minDecibels, p.maxDecibels),
                      onChanged: band.setGain,
                    ),
                  ),
                ]),
              ),
        ]);
      },
    );
  }
}
