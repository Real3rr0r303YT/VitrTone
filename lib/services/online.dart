// StreamAudioSource is the only just_audio API for lazily resolved streams.
// ignore_for_file: experimental_member_use

import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../models.dart';

/// Online search and audio-stream resolution via public YouTube endpoints.
/// Only regular, non-DRM audio streams are used.
class Online {
  Online._();
  static final instance = Online._();

  final _yt = YoutubeExplode();

  /// Last search, kept so the Search tab survives tab switches.
  String lastQuery = '';
  List<Track> lastResults = [];

  Future<List<Track>> search(String query) async {
    final videos = await _yt.search.search(query);
    lastQuery = query;
    return lastResults = [
      for (final v in videos)
        Track(
          id: 'yt:${v.id.value}',
          title: v.title,
          artist: v.author.replaceAll(RegExp(r' - Topic$'), ''),
          ytId: v.id.value,
          art: v.thumbnails.highResUrl,
          durationMs: v.duration?.inMilliseconds ?? 0,
        ),
    ];
  }

  /// Best match for an imported title/artist pair, or null.
  Future<Track?> match(SongRef ref) async {
    final videos = await _yt.search.search('${ref.title} ${ref.artist} audio');
    if (videos.isEmpty) return null;
    final v = videos.first;
    return Track(
      id: 'yt:${v.id.value}',
      title: ref.title,
      artist: ref.artist,
      ytId: v.id.value,
      art: v.thumbnails.highResUrl,
      durationMs: v.duration?.inMilliseconds ?? 0,
    );
  }

  /// Highest-bitrate audio-only stream; MP4/AAC is preferred because every
  /// platform player (including iOS) can decode it.
  Future<AudioOnlyStreamInfo> audioStream(String videoId) async {
    final manifest = await _yt.videos.streamsClient.getManifest(videoId);
    final mp4 = manifest.audioOnly.where((s) => s.container == StreamContainer.mp4);
    return (mp4.isEmpty ? manifest.audioOnly : mp4).withHighestBitrate();
  }
}

/// Audio source that resolves the stream URL only when playback starts,
/// because stream URLs expire after a few hours.
class OnlineAudioSource extends StreamAudioSource {
  OnlineAudioSource(this.videoId, {super.tag});

  final String videoId;
  AudioOnlyStreamInfo? _info;
  static final _client = http.Client();

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final info = _info ??= await Online.instance.audioStream(videoId);
    final length = info.size.totalBytes;
    start ??= 0;
    end ??= length;
    final req = http.Request('GET', info.url)..headers['Range'] = 'bytes=$start-${end - 1}';
    final res = await _client.send(req);
    if (res.statusCode >= 400) {
      _info = null; // URL expired or rejected: resolve again next time.
      throw Exception('Stream request failed (${res.statusCode})');
    }
    return StreamAudioResponse(
      sourceLength: length,
      contentLength: end - start,
      offset: start,
      stream: res.stream,
      contentType: info.codec.mimeType,
    );
  }
}
