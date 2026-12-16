import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/material.dart';

import '../models.dart';
import '../services/player.dart';
import '../services/settings.dart';

/// Frosted, translucent panel: the core of the liquid glass look.
/// [blur] 0 skips the backdrop blur: list rows use that, since dozens of
/// blurs over the animated background make scrolling stutter.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 24, this.padding = EdgeInsets.zero, this.blur = 24, this.floating = false});

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double blur;

  /// Floats over other content (bars, sheets): blurred on every platform, so text behind it never shows through.
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final r = BorderRadius.circular(radius);
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.08 : 0.55)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              // Smoky dark glass: the blurred cover behind stays visible, white text stays crisp.
              ? [Colors.black.withValues(alpha: 0.30), Colors.black.withValues(alpha: 0.18)]
              : [Colors.white.withValues(alpha: 0.65), Colors.white.withValues(alpha: 0.30)],
        ),
      ),
      // Light catching the top edge: what makes the glass look liquid.
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: const Alignment(0, -0.1),
            colors: [
              Colors.white.withValues(alpha: dark ? 0.06 : 0.35),
              Colors.white.withValues(alpha: 0),
            ],
          ),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
    return ClipRRect(
      borderRadius: r,
      // Android GPUs re-blur every card on every frame while scrolling; the
      // background is soft already, so the cards stay plain there. The few
      // floating panels always blur.
      child: blur > 0 && (floating || !Platform.isAndroid)
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: panel,
            )
          : panel,
    );
  }
}

/// Shrinks its child a little while pressed, for quick tactile feedback.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child});

  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down ? 0.97 : 1,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

/// Fades and slides a list row in the first time it appears.
class FadeIn extends StatelessWidget {
  const FadeIn({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    // Rows further down start a moment later; capped so long lists stay fast.
    duration: Duration(milliseconds: 140 + 15 * index.clamp(0, 6)),
    curve: Curves.easeOutCubic,
    builder: (_, v, c) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: c),
    ),
    child: child,
  );
}

/// Three bouncing bars marking the song that is playing.
class PlayingBars extends StatefulWidget {
  const PlayingBars({super.key, this.playing = true, this.size = 16});

  final bool playing;
  final double size;

  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<PlayingBars> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(PlayingBars old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_c.isAnimating) _c.repeat();
    if (!widget.playing) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: widget.size / 5,
                height: widget.size * (0.3 + 0.7 * (0.5 + 0.5 * sin(_c.value * 2 * pi + i * 2.1)).abs()),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Slowly drifting color blobs behind the glass panels.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: Settings.instance,
      builder: (context, _) => StreamBuilder(
        stream: Player.instance.audio.sequenceStateStream,
        builder: (context, _) {
          final track = Player.instance.current;
          return RepaintBoundary(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Plain, calm base: shown alone while nothing plays.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: dark
                          ? const [Color(0xFF1A1A22), Color(0xFF0A0A0D)]
                          : const [Color(0xFFF4F4F8), Color(0xFFE6E6EE)],
                    ),
                  ),
                ),
                if (Settings.instance.seeThrough && track != null) ...[
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 600),
                    child: CoverGlow(key: ValueKey(track.id), track: track),
                  ),
                  // Keeps white text readable on bright covers.
                  ColoredBox(color: dark ? const Color(0x59000000) : const Color(0x80FFFFFF)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The cover of [track], blurred heavily once per song (on a 64 px copy) and
/// then stretched over the screen: looks like a full-screen blur but costs
/// nothing per frame, so scrolling stays smooth on phones.
class CoverGlow extends StatefulWidget {
  const CoverGlow({super.key, required this.track});

  final Track track;

  @override
  State<CoverGlow> createState() => _CoverGlowState();
}

class _CoverGlowState extends State<CoverGlow> {
  // shortcut: one cached glow per song, never evicted; fine for a few hundred songs.
  static final _cache = <String, Future<ui.Image?>>{};
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _cache.putIfAbsent(widget.track.id, () => _render(widget.track)).then((i) {
      if (mounted) setState(() => _image = i);
    });
  }

  // Saturation 1.7 (luminance-preserving color matrix).
  static const _saturate = <double>[
    1.5512, -0.5006, -0.0505, 0, 0, //
    -0.1488, 1.1994, -0.0505, 0, 0,
    -0.1488, -0.5006, 1.6495, 0, 0,
    0, 0, 0, 1, 0,
  ];

  static Future<ui.Image?> _render(Track t) async {
    final uri = t.artUri;
    if (uri == null) return null;
    final ImageProvider base = uri.isScheme('file') ? FileImage(File(uri.toFilePath())) : NetworkImage(uri.toString());
    final done = Completer<ui.Image?>();
    final stream = ResizeImage(base, width: 64, height: 64).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      if (!done.isCompleted) done.complete(info.image);
      stream.removeListener(listener);
    }, onError: (_, _) {
      if (!done.isCompleted) done.complete(null);
      stream.removeListener(listener);
    });
    stream.addListener(listener);
    final src = await done.future;
    if (src == null) return null;
    final rec = ui.PictureRecorder();
    // Zoomed in a little so the soft, darker edges of the blur stay off screen.
    Canvas(rec).drawImageRect(
      src,
      const Rect.fromLTWH(0, 0, 64, 64),
      const Rect.fromLTWH(-8, -8, 80, 80),
      Paint()
        ..imageFilter = ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5, tileMode: TileMode.clamp)
        // Blurring mixes colors to grey; more saturation keeps them vivid like Spotify's.
        ..colorFilter = const ColorFilter.matrix(_saturate),
    );
    return rec.endRecording().toImage(64, 64);
  }

  @override
  Widget build(BuildContext context) => _image == null
      ? const SizedBox.expand()
      // Expanded: AnimatedSwitcher lays its children out loosely, which would
      // leave the 64 px image at 64 px.
      : SizedBox.expand(child: RawImage(image: _image, fit: BoxFit.cover, filterQuality: FilterQuality.medium));
}

/// Cover art of a track, with a gradient placeholder.
/// The image is decoded at the size shown, not at full resolution.
class Cover extends StatelessWidget {
  const Cover({super.key, required this.track, this.size = 48, this.radius = 12});

  final Track? track;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final art = track?.art;
    final px = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    final placeholder = Container(
      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF7C4DFF), Color(0xFF00BFA5)])),
      child: size < 24 ? null : Icon(Icons.music_note_rounded, color: Colors.white, size: size * 0.45),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: art == null
            ? placeholder
            : art.startsWith('http')
            ? Image.network(art, fit: BoxFit.cover, cacheWidth: px, errorBuilder: (_, _, _) => placeholder)
            : Image.file(File(art), fit: BoxFit.cover, cacheWidth: px, errorBuilder: (_, _, _) => placeholder),
      ),
    );
  }
}

/// Page heading with optional actions, used at the top of every tab.
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.actions = const []});

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
        ),
        ...actions,
      ],
    ),
  );
}

String formatDuration(Duration d) {
  final s = d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
