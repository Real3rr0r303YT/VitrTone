// StreamAudioSource is the only just_audio API for lazily resolved streams.
// ignore_for_file: experimental_member_use

import 'package:flutter_js/flutter_js.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:youtube_explode_dart/js_challenge.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../models.dart';

/// A link the user pasted that could not be used.
class LinkException implements Exception {
  const LinkException(this.key);

  /// i18n key of the message to show.
  final String key;
}

/// Online search and audio-stream resolution via public YouTube endpoints.
/// Only regular, non-DRM audio streams are used.
class Online {
  Online._();
  static final instance = Online._();

  final _yt = YoutubeExplode(jsSolver: _EmbeddedJsSolver());

  /// Last search, kept so the Search tab survives tab switches.
  String lastQuery = '';
  List<Track> lastResults = [];

  /// Searches YouTube. A pasted YouTube song or playlist link shows that
  /// song or the playlist's songs instead.
  Future<List<Track>> search(String query) async {
    final List<Track> results;
    if (isYouTubeLink(query)) {
      final videoId = VideoId.parseVideoId(query.trim());
      results = videoId != null
          ? [await video(videoId)]
          : (await playlist(PlaylistId.parsePlaylistId(query.trim())!)).$2;
    } else {
      results = [for (final v in await _yt.search.search(query)) _track(v)];
    }
    lastQuery = query;
    return lastResults = results;
  }

  static bool isYouTubeLink(String text) =>
      RegExp(r'youtu\.?be', caseSensitive: false).hasMatch(text) &&
      (VideoId.parseVideoId(text.trim()) != null || PlaylistId.parsePlaylistId(text.trim()) != null);

  Future<Track> video(String id) async => _track(await _yt.videos.get(id));

  /// Name and songs of a public YouTube / YouTube Music playlist.
  Future<(String, List<Track>)> playlist(String id) async {
    // Liked songs (LM / LL) and Watch later need a login, which VitrTone never asks for.
    if (id == 'LM' || id == 'LL' || id == 'WL') throw const LinkException('linkPrivate');
    try {
      final p = await _yt.playlists.get(id);
      final videos = await _yt.playlists.getVideos(id).toList();
      if (videos.isEmpty) throw const LinkException('linkPrivate');
      return (p.title, [for (final v in videos) _track(v)]);
    } on LinkException {
      rethrow;
    } catch (_) {
      throw const LinkException('linkPrivate');
    }
  }

  Track _track(Video v) => Track(
        id: 'yt:${v.id.value}',
        title: v.title,
        artist: v.author.replaceAll(RegExp(r' - Topic$'), ''),
        ytId: v.id.value,
        art: v.thumbnails.highResUrl,
        durationMs: v.duration?.inMilliseconds ?? 0,
      );

  /// Best match for an imported title/artist pair, or null.
  Future<Track?> match(SongRef ref) async {
    final videos = await _yt.search.search('${ref.title} ${ref.artist} audio');
    if (videos.isEmpty) return null;
    final t = _track(videos.first);
    return Track(id: t.id, title: ref.title, artist: ref.artist, ytId: t.ytId, art: t.art, durationMs: t.durationMs);
  }

  /// YouTube clients tried in order. The TV/web clients need the embedded JS
  /// solver; the Android ones work without it for many (not all) videos.
  static const _clients = [
    [YoutubeApiClient.tv],
    [YoutubeApiClient.safari],
    [YoutubeApiClient.androidVr],
    [YoutubeApiClient.androidSdkless],
  ];

  /// Highest-bitrate audio-only stream; MP4/AAC is preferred because every
  /// platform player (including iOS) can decode it.
  Future<AudioOnlyStreamInfo> audioStream(String videoId) async {
    Object? last;
    for (final clients in _clients) {
      try {
        final audio = (await _yt.videos.streamsClient.getManifest(videoId, ytClients: clients)).audioOnly;
        if (audio.isEmpty) continue;
        final mp4 = audio.where((s) => s.container == StreamContainer.mp4);
        return (mp4.isEmpty ? audio : mp4).withHighestBitrate();
      } catch (e) {
        last = e;
      }
    }
    throw last ?? Exception('No audio stream for $videoId');
  }
}

/// Solves YouTube's JavaScript stream challenges inside the app with an
/// embedded engine (QuickJS on Android/Windows/Linux, JavaScriptCore on iOS),
/// so no external runtime is needed. The solver scripts are downloaded and
/// hash-checked by youtube_explode_dart.
class _EmbeddedJsSolver extends BaseEJSSolver {
  JavascriptRuntime? _runtime;

  @override
  Future<String> executeJavaScript(String jsCode) async {
    var rt = _runtime;
    if (rt == null) {
      final modules = await EJSBuilder.getJSModules();
      rt = getJavascriptRuntime(xhr: false);
      final init = rt.evaluate(modules);
      if (init.isError) throw Exception('JS solver init failed: ${init.stringResult}');
      _runtime = rt;
    }
    final r = rt.evaluate(jsCode);
    if (r.isError) throw Exception('JS challenge failed: ${r.stringResult}');
    return r.stringResult;
  }

  @override
  void dispose() => _runtime?.dispose();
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
