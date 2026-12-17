import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../services/library.dart';
import '../services/player.dart';
import '../services/settings.dart';
import 'glass.dart';
import 'track_tile.dart';

final _player = Player.instance;

/// Floating mini player above the navigation bar.
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SequenceState?>(
      stream: _player.audio.sequenceStateStream,
      builder: (context, _) {
        final track = _player.current;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, a) => SizeTransition(
            sizeFactor: a,
            child: FadeTransition(opacity: a, child: child),
          ),
          child: track == null
              ? const SizedBox.shrink()
              : Padding(
                  key: ValueKey(track.id),
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Pressable(
                    child: GestureDetector(
                      onTap: () => showNowPlaying(context),
                      child: Glass(
                        floating: true,
                        radius: 22,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Row(
                                children: [
                                  Hero(
                                    tag: 'cover',
                                    child: Cover(track: track, size: 48),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          track.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                        ),
                                        Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                                      ],
                                    ),
                                  ),
                                  const _PlayButton(size: 32),
                                  IconButton(
                                    icon: const Icon(Icons.skip_next_rounded),
                                    onPressed: _player.audio.seekToNext,
                                  ),
                                ],
                              ),
                            ),
                            const _MiniProgress(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => StreamBuilder<PlayerState>(
    stream: _player.audio.playerStateStream,
    builder: (_, snap) {
      final s = snap.data;
      final loading = s?.processingState == ProcessingState.loading || s?.processingState == ProcessingState.buffering;
      if (loading && (s?.playing ?? false)) {
        return SizedBox.square(
          dimension: size + 16,
          child: const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2.5)),
        );
      }
      return IconButton(
        iconSize: size,
        icon: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Icon(
            (s?.playing ?? false) ? Icons.pause_rounded : Icons.play_arrow_rounded,
            key: ValueKey(s?.playing),
          ),
        ),
        onPressed: _player.toggle,
      );
    },
  );
}

/// Thin progress line along the bottom edge of the mini player.
class _MiniProgress extends StatelessWidget {
  const _MiniProgress();

  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
    stream: _player.audio.positionStream,
    builder: (context, snap) {
      final total = _player.audio.duration?.inMilliseconds ?? 0;
      final pos = snap.data?.inMilliseconds ?? 0;
      return LinearProgressIndicator(
        value: total > 0 ? (pos / total).clamp(0.0, 1.0) : 0,
        minHeight: 2.5,
        backgroundColor: Colors.transparent,
      );
    },
  );
}

void showNowPlaying(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  sheetAnimationStyle: const AnimationStyle(
    duration: Duration(milliseconds: 320),
    reverseDuration: Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
  ),
  builder: (_) => const _NowPlayingSheet(),
);

const sleepOptions = [5, 10, 15, 20, 25, 30, 35, 40, 45];

/// Sleep timer button: shows the minutes left while it runs.
class _SleepButton extends StatelessWidget {
  const _SleepButton();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DateTime?>(
    valueListenable: _player.sleepAt,
    builder: (context, at, _) => StreamBuilder<void>(
      // Refreshes the countdown while the timer runs.
      stream: at == null ? null : Stream<void>.periodic(const Duration(seconds: 10)),
      builder: (context, _) {
        final left = at?.difference(DateTime.now());
        return TextButton.icon(
          icon: Icon(at == null ? Icons.bedtime_outlined : Icons.bedtime_rounded),
          label: Text(left == null ? t('sleepTimer') : t('sleepIn', {'n': (left.inSeconds / 60).ceil()})),
          onPressed: () => _pickSleep(context, at != null),
        );
      },
    ),
  );

  Future<void> _pickSleep(BuildContext context, bool running) async {
    final minutes = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(12),
        child: Glass(
          floating: true,
          blur: 40,
          padding: const EdgeInsets.all(16),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('sleepTimer'), style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(t('sleepInfo')),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in sleepOptions)
                      ActionChip(label: Text(t('minutes', {'n': m})), onPressed: () => Navigator.pop(ctx, m)),
                    if (running)
                      ActionChip(
                        avatar: const Icon(Icons.close_rounded, size: 18),
                        label: Text(t('sleepOff')),
                        onPressed: () => Navigator.pop(ctx, 0),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (minutes == null) return;
    _player.setSleepTimer(minutes == 0 ? null : Duration(minutes: minutes));
    if (context.mounted) {
      toast(context, minutes == 0 ? t('sleepOff') : t('sleepSet', {'n': minutes}));
    }
  }
}

class _NowPlayingSheet extends StatelessWidget {
  const _NowPlayingSheet();

  @override
  Widget build(BuildContext context) {
    final audio = _player.audio;
    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 24),
      child: Glass(
        floating: true,
        radius: 32,
        blur: 40,
        child: StreamBuilder<SequenceState?>(
          stream: audio.sequenceStateStream,
          builder: (context, _) {
            final track = _player.current;
            if (track == null) return const SizedBox(height: 200);
            return Stack(
              children: [
                // The cover, heavily blurred, tints the whole sheet.
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 500),
                    child: Opacity(
                      key: ValueKey(track.id),
                      opacity: 0.45,
                      child: CoverGlow(track: track),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(color: Colors.grey, borderRadius: BorderRadius.circular(2)),
                        ),
                        const SizedBox(height: 24),
                        LayoutBuilder(
                          builder: (_, c) => Hero(
                            tag: 'cover',
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              transitionBuilder: (c, a) => FadeTransition(
                                opacity: a,
                                child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(a), child: c),
                              ),
                              child: Cover(
                                key: ValueKey(track.id),
                                track: track,
                                size: c.maxWidth.clamp(0, 360),
                                radius: 28,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          track.title,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(track.artist, textAlign: TextAlign.center),
                        ListenableBuilder(
                          listenable: Library.instance,
                          builder: (context, _) {
                            final fav = Library.instance.isFavorite(track);
                            return IconButton(
                              tooltip: t('favorites'),
                              onPressed: () => Library.instance.toggleFavorite(track),
                              icon: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                                child: Icon(
                                  fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                  key: ValueKey(fav),
                                  color: fav ? const Color(0xFFFF4081) : null,
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        StreamBuilder<Duration>(
                          stream: audio.positionStream,
                          builder: (_, snap) {
                            final total = audio.duration ?? Duration.zero;
                            final pos = (snap.data ?? Duration.zero) > total ? total : (snap.data ?? Duration.zero);
                            return Column(
                              children: [
                                Slider(
                                  max: total.inMilliseconds.toDouble().clamp(1, double.infinity),
                                  value: pos.inMilliseconds.toDouble(),
                                  onChanged: (v) => audio.seek(Duration(milliseconds: v.round())),
                                ),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [Text(formatDuration(pos)), Text(formatDuration(total))],
                                ),
                              ],
                            );
                          },
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            StreamBuilder<bool>(
                              stream: audio.shuffleModeEnabledStream,
                              builder: (_, s) => IconButton(
                                tooltip: t('shuffle'),
                                isSelected: s.data ?? false,
                                icon: const Icon(Icons.shuffle_rounded),
                                onPressed: () => audio.setShuffleModeEnabled(!(s.data ?? false)),
                              ),
                            ),
                            IconButton(
                              iconSize: 36,
                              icon: const Icon(Icons.skip_previous_rounded),
                              onPressed: audio.seekToPrevious,
                            ),
                            const _PlayButton(size: 56),
                            IconButton(
                              iconSize: 36,
                              icon: const Icon(Icons.skip_next_rounded),
                              onPressed: audio.seekToNext,
                            ),
                            StreamBuilder<LoopMode>(
                              stream: audio.loopModeStream,
                              builder: (_, s) => IconButton(
                                tooltip: t('repeat'),
                                isSelected: s.data != LoopMode.off,
                                icon: Icon(s.data == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded),
                                onPressed: _player.cycleRepeat,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          alignment: WrapAlignment.center,
                          children: [
                            TextButton.icon(
                              icon: const Icon(Icons.queue_music_rounded),
                              label: Text(t('queue')),
                              onPressed: () => _showQueue(context),
                            ),
                            const _SleepButton(),
                            StreamBuilder<double>(
                              stream: _player.audio.speedStream,
                              initialData: _player.audio.speed,
                              builder: (context, s) => TextButton.icon(
                                icon: const Icon(Icons.speed_rounded),
                                label: Text(speedLabel(s.data ?? 1.0)),
                                onPressed: _player.cycleSpeed,
                              ),
                            ),
                            TextButton.icon(
                              icon: const Icon(Icons.playlist_add_rounded),
                              label: Text(t('addToPlaylist')),
                              onPressed: () => pickPlaylistAndAdd(context, track),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showQueue(BuildContext context) => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (_, scroll) => Padding(
        padding: const EdgeInsets.all(12),
        child: Glass(
          floating: true,
          blur: 40,
          child: StreamBuilder<SequenceState?>(
            stream: _player.audio.sequenceStateStream,
            builder: (_, _) {
              final queue = _player.queue;
              return ReorderableListView.builder(
                scrollController: scroll,
                itemCount: queue.length,
                onReorderItem: _player.moveInQueue,
                itemBuilder: (_, i) => ListTile(
                  key: ValueKey('$i-${queue[i].id}'),
                  selected: i == _player.audio.currentIndex,
                  leading: Cover(track: queue[i], size: 40),
                  title: Text(queue[i].title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(queue[i].artist, maxLines: 1),
                  onTap: () => _player.audio.seek(Duration.zero, index: i),
                  trailing: IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => _player.removeFromQueue(i),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}
