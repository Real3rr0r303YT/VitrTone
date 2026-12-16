import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:just_audio/just_audio.dart' show PlayerException;
import 'package:just_audio_background/just_audio_background.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';

import 'services/library.dart';
import 'services/online.dart';
import 'services/player.dart';
import 'services/windows_media.dart';
import 'services/settings.dart';
import 'ui/glass.dart';
import 'ui/now_playing.dart';
import 'ui/screens.dart';
import 'ui/settings_screen.dart';
import 'ui/track_tile.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    // Many phones run apps at 60 Hz unless they ask for more.
    try {
      await FlutterDisplayMode.setHighRefreshRate();
    } catch (_) {}
  }
  if (Platform.isWindows || Platform.isLinux) {
    JustAudioMediaKit.ensureInitialized();
  } else {
    // Notification + lock-screen controls and background playback.
    await JustAudioBackground.init(
      androidNotificationChannelId: 'app.vitrtone.playback',
      androidNotificationChannelName: 'Playback',
      androidNotificationOngoing: true,
    );
  }
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());
  await Settings.instance.load();
  await Library.instance.load();
  runApp(const VitrToneApp());
  // New songs of imported playlists and missing offline downloads, in the background.
  unawaited(Library.instance.refreshAll());
  if (Platform.isWindows) {
    // Headphone and media-key controls; playback works without them.
    startWindowsMediaControls().catchError((Object e) => Online.log('Media controls failed: $e'));
  }
}

class VitrToneApp extends StatelessWidget {
  const VitrToneApp({super.key});

  ThemeData _theme(Brightness b) => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF7C4DFF), brightness: b),
        scaffoldBackgroundColor: Colors.transparent,
        listTileTheme: const ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18)))),
        dialogTheme: DialogThemeData(
          backgroundColor: b == Brightness.dark ? const Color(0xE61A1A2E) : const Color(0xF2FFFFFF),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        ),
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        }),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Settings.instance,
        builder: (_, _) => MaterialApp(
          title: 'VitrTone',
          debugShowCheckedModeBanner: false,
          themeMode: Settings.instance.themeMode,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          home: const HomeShell(),
        ),
      );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  static const _pages = [LibraryScreen(), SearchScreen(), PlaylistsScreen(), SettingsScreen()];

  late final StreamSubscription<PlayerException> _playErrors;

  @override
  void initState() {
    super.initState();
    // The player skips a song that fails to load; tell the user why it skipped.
    _playErrors = Player.instance.audio.errorStream.listen((_) {
      if (mounted) toast(context, t('playFailed'));
    });
  }

  @override
  void dispose() {
    _playErrors.cancel();
    super.dispose();
  }

  // HomeShell is const, so a language change must redraw it from here.
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Settings.instance, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final tabs = [
      (Icons.library_music_rounded, t('library')),
      (Icons.search_rounded, t('search')),
      (Icons.queue_music_rounded, t('playlists')),
      (Icons.settings_rounded, t('settings')),
    ];
    return Scaffold(
      body: Stack(children: [
        const GlassBackground(),
        SafeArea(
          bottom: false,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: ScaleTransition(scale: Tween(begin: 0.98, end: 1.0).animate(a), child: child),
            ),
            child: KeyedSubtree(key: ValueKey(_tab), child: _pages[_tab]),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const NowPlayingBar(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Glass(
                      floating: true,
                      radius: 28,
                      child: NavigationBar(
                        backgroundColor: Colors.transparent,
                        elevation: 0,
                        height: 68,
                        selectedIndex: _tab,
                        onDestinationSelected: (i) => setState(() => _tab = i),
                        destinations: [for (final (icon, label) in tabs) NavigationDestination(icon: Icon(icon), label: label)],
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
