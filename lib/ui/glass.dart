import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../models.dart';

/// Frosted, translucent panel: the core of the liquid glass look.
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
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: r,
            border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.14 : 0.55)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? [Colors.white.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0.04)]
                  : [Colors.white.withValues(alpha: 0.65), Colors.white.withValues(alpha: 0.30)],
            ),
          ),
          child: child,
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
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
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
          child: Stack(fit: StackFit.expand, children: [
            blob(const Color(0xFF7C4DFF).withValues(alpha: dark ? 0.55 : 0.35), cos(a) * 0.8, -0.7 + sin(a) * 0.2, 520),
            blob(const Color(0xFF00BFA5).withValues(alpha: dark ? 0.40 : 0.30), -0.8 + sin(a) * 0.3, 0.3 + cos(a) * 0.4, 460),
            blob(const Color(0xFFFF4081).withValues(alpha: dark ? 0.35 : 0.25), 0.7 - cos(a) * 0.3, 0.9, 400),
          ]),
        );
      },
    );
  }
}

/// Cover art of a track, with a gradient placeholder.
class Cover extends StatelessWidget {
  const Cover({super.key, required this.track, this.size = 48, this.radius = 12});

  final Track? track;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final art = track?.art;
    final placeholder = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xFF7C4DFF), Color(0xFF00BFA5)]),
      ),
      child: Icon(Icons.music_note_rounded, color: Colors.white, size: size * 0.45),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: art == null
            ? placeholder
            : art.startsWith('http')
                ? Image.network(art, fit: BoxFit.cover, errorBuilder: (_, _, _) => placeholder)
                : Image.file(File(art), fit: BoxFit.cover, errorBuilder: (_, _, _) => placeholder),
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
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700))),
          ...actions,
        ]),
      );
}

String formatDuration(Duration d) {
  final s = d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
