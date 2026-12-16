import 'package:smtc_windows/smtc_windows.dart';

import 'player.dart';

/// Connects the player to Windows' media controls, so play/pause/skip from
/// headphones (AirPods, Bluetooth, media keys) and the volume flyout work.
/// Android and iOS get this from just_audio_background.
Future<void> startWindowsMediaControls() async {
  await SMTCWindows.initialize();
  final player = Player.instance;
  final audio = player.audio;
  final smtc = SMTCWindows(
    config: const SMTCConfig(
      playEnabled: true,
      pauseEnabled: true,
      stopEnabled: true,
      nextEnabled: true,
      prevEnabled: true,
      fastForwardEnabled: false,
      rewindEnabled: false,
    ),
  );
  smtc.buttonPressStream.listen((button) {
    switch (button) {
      case PressedButton.play:
        audio.play();
      case PressedButton.pause:
        audio.pause();
      case PressedButton.next:
        audio.seekToNext();
      case PressedButton.previous:
        audio.seekToPrevious();
      case PressedButton.stop:
        audio.stop();
      default:
    }
  });
  audio.playingStream.listen(
    (playing) => smtc.setPlaybackStatus(playing ? PlaybackStatus.playing : PlaybackStatus.paused),
  );
  audio.sequenceStateStream.listen((_) {
    final t = player.current;
    if (t == null) return;
    smtc.updateMetadata(MusicMetadata(title: t.title, artist: t.artist, album: t.album, thumbnail: t.art));
  });
}
