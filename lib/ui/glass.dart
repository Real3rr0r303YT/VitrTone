import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../models.dart';
import '../services/player.dart';
import '../services/settings.dart';

/// Frosted, translucent panel: the core of the liquid glass look.
/// [blur] 0 skips the backdrop blur: list rows use that, since dozens of
/// blurs over the animated background make scrolling stutter.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 24, this.padding = EdgeInsets.zero, this.blur = 24});

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double blur;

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
      // background is soft already, so the panels stay plain there.
      child: blur > 0 && !Platform.isAndroid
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
class GlassBackground extends StatefulWidget {
  const GlassBackground({super.key});

  @override
  State<GlassBackground> createState() => _GlassBackgroundState();
}

class _GlassBackgroundState extends State<GlassBackground> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 24))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Settings.instance, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder(
      stream: Player.instance.audio.sequenceStateStream,
      builder: (context, _) => Settings.instance.seeThrough && Player.instance.current != null
          ? _CoverBackdrop(track: Player.instance.current!, dark: dark)
          : _blobs(dark),
    );
  }

  Widget _blobs(bool dark) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final a = _c.value * 2 * pi;
        Widget blob(Color color, double dx, double dy, double size) => Align(
          alignment: Alignment(dx, dy),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
            ),
          ),
        );
        return Container(
          color: dark ? const Color(0xFF0B0B16) : const Color(0xFFEFF1FA),
          child: Stack(
            fit: StackFit.expand,
            children: [
              blob(
                const Color(0xFF7C4DFF).withValues(alpha: dark ? 0.55 : 0.35),
                cos(a) * 0.8,
                -0.7 + sin(a) * 0.2,
                520,
              ),
              blob(
                const Color(0xFF00BFA5).withValues(alpha: dark ? 0.40 : 0.30),
                -0.8 + sin(a) * 0.3,
                0.3 + cos(a) * 0.4,
                460,
              ),
              blob(const Color(0xFFFF4081).withValues(alpha: dark ? 0.35 : 0.25), 0.7 - cos(a) * 0.3, 0.9, 400),
            ],
          ),
        );
      },
    );
  }
}

/// The current song's cover, heavily blurred and dimmed, fills the window
/// so the glass panels look see-through (like Spicetify's transparent themes).
class _CoverBackdrop extends StatelessWidget {
  const _CoverBackdrop({required this.track, required this.dark});

  final Track track;
  final bool dark;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: dark ? const Color(0xFF0B0B16) : const Color(0xFFEFF1FA)),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          child: CoverGlow(key: ValueKey(track.id), track: track),
        ),
        ColoredBox(color: dark ? const Color(0x80000000) : const Color(0x99FFFFFF)),
      ],
    ),
  );
}

/// The cover blown up from a few pixels: looks heavily blurred, but costs
/// nothing per frame (a real 60px blur over the whole screen made phones stutter).
class CoverGlow extends StatelessWidget {
  const CoverGlow({super.key, required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.cover,
    clipBehavior: Clip.hardEdge,
    child: Cover(track: track, size: 6, radius: 0),
  );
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
