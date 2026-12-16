import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../models.dart';
import 'online.dart';

/// The single app-wide audio player with its queue.
/// Lock-screen and notification controls come from just_audio_background
/// on Android and iOS.
class Player {
  Player._();
  static final instance = Player._();

  final AudioPlayer audio = AudioPlayer();

  /// When the sleep timer pauses playback; null while it is off.
  final sleepAt = ValueNotifier<DateTime?>(null);
  Timer? _sleep;

  void setSleepTimer(Duration? after) {
    _sleep?.cancel();
    sleepAt.value = after == null ? null : DateTime.now().add(after);
    if (after != null) {
      _sleep = Timer(after, () {
        audio.pause();
        sleepAt.value = null;
      });
    }
  }

  /// Tracks in queue order, parallel to the player's sequence.
  final List<Track> queue = [];

  Track? get current {
    // currentIndex updates one event after sequenceStateStream; read the state itself.
    final i = audio.sequenceState.currentIndex;
    return i == null || i >= queue.length ? null : queue[i];
  }

  AudioSource _source(Track t) {
    final tag = MediaItem(
      id: t.id,
      title: t.title,
      artist: t.artist,
      album: t.album,
      artUri: t.artUri,
      duration: t.durationMs > 0 ? Duration(milliseconds: t.durationMs) : null,
    );
    // A downloaded online track plays from its file, so it works offline.
    final path = t.path;
    return path != null && (!t.isOnline || File(path).existsSync())
        ? AudioSource.file(path, tag: tag)
        : OnlineAudioSource(t.ytId!, tag: tag);
  }

  Future<void> playAll(List<Track> tracks, {int index = 0, bool shuffle = false}) async {
    if (tracks.isEmpty) return;
    queue
      ..clear()
      ..addAll(tracks);
    await audio.setShuffleModeEnabled(shuffle);
    await audio.setAudioSources([for (final t in tracks) _source(t)], initialIndex: index);
    await audio.play();
  }

  Future<void> addToQueue(Track t) async {
    if (queue.isEmpty) return playAll([t]);
    queue.add(t);
    await audio.addAudioSource(_source(t));
  }

  Future<void> removeFromQueue(int index) async {
    queue.removeAt(index);
    await audio.removeAudioSourceAt(index);
  }

  Future<void> moveInQueue(int from, int to) async {
    queue.insert(to, queue.removeAt(from));
    await audio.moveAudioSource(from, to);
  }

  Future<void> toggle() => audio.playing ? audio.pause() : audio.play();

  Future<void> cycleRepeat() => audio.setLoopMode(
        LoopMode.values[(audio.loopMode.index + 1) % LoopMode.values.length],
      );
}
