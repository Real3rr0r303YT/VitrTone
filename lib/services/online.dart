// StreamAudioSource is the only just_audio API for lazily resolved streams.
// ignore_for_file: experimental_member_use

import 'dart:convert';
import 'dart:io';

import 'package:flutter_js/flutter_js.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/js_challenge.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../models.dart';
import 'playlist_import.dart';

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
    if (PlaylistImport.isSongLink(query) && !PlaylistImport.isTikTok(query)) {
      final t = await match(await PlaylistImport.songFromLink(query.trim()));
      if (t == null) throw const LinkException('linkPrivate');
      results = [t];
    } else if (isYouTubeLink(query)) {
      final videoId = VideoId.parseVideoId(query.trim());
      results = videoId != null
          ? [await video(videoId)]
          : (await playlist(PlaylistId.parsePlaylistId(query.trim())!)).$2;
    } else {
      results = await _searchSongs(query);
    }
    lastQuery = query;
    return lastResults = results;
  }

  /// The device could not even look up the site's address: it is offline,
  /// or a VPN / DNS filter blocks the site (e.g. TikTok).
  static bool isLookupFailure(Object e) => e.toString().contains('Failed host lookup');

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
    final found = await _searchSongs('${ref.title} ${ref.artist}');
    if (found.isEmpty) return null;
    final t = bestMatch(ref, found);
    return Track(id: t.id, title: ref.title, artist: ref.artist, ytId: t.ytId, art: t.art, durationMs: t.durationMs);
  }

  /// Picks the top-5 result whose title shares the most words with the wanted
  /// title (so "Sped Up" does not match a "Slowed" version) and whose artist matches.
  static Track bestMatch(SongRef ref, List<Track> found) {
    Set<String> words(String s) =>
        s.toLowerCase().split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((w) => w.isNotEmpty).toSet();
    final want = words(ref.title);
    final artist = ref.artist.toLowerCase();
    int score(Track t) {
      final got = words(t.title);
      return got.intersection(want).length * 2 -
          got.difference(want).length -
          want.difference(got).length +
          (artist.isNotEmpty && t.artist.toLowerCase().contains(artist) ? 3 : 0);
    }

    return found.take(5).reduce((a, b) => score(b) > score(a) ? b : a);
  }

  /// Song search through the YouTube Music app API, which returns official
  /// songs and, unlike the web results page, is not blocked after a few quick
  /// searches. Falls back to the regular YouTube search.
  Future<List<Track>> _searchSongs(String query) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final res = await _client.post(
          Uri.parse('https://music.youtube.com/youtubei/v1/search?prettyPrint=false'),
          headers: {'Content-Type': 'application/json', 'User-Agent': 'Mozilla/5.0', 'Origin': 'https://music.youtube.com'},
          body: jsonEncode({
            'context': {
              'client': {'clientName': 'WEB_REMIX', 'clientVersion': '1.20241127.01.00', 'hl': 'en'},
            },
            'query': query,
            'params': 'EgWKAQIIAWoKEAoQAxAEEAkQBQ%3D%3D', // filter: songs
          }),
        );
        if (res.statusCode == 200) {
          final songs = parseMusicSearch(jsonDecode(utf8.decode(res.bodyBytes)));
          if (songs.isNotEmpty) return songs;
        }
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
    return [for (final v in await _yt.search.search(query)) _track(v)];
  }

  static final _client = http.Client();

  /// Songs from a YouTube Music search response (musicResponsiveListItemRenderer rows).
  static List<Track> parseMusicSearch(Object? json) {
    final out = <Track>[];
    void walk(Object? o) {
      if (o is List) {
        o.forEach(walk);
      } else if (o is Map) {
        final r = o['musicResponsiveListItemRenderer'];
        if (r is Map) {
          final id = r['playlistItemData']?['videoId'] as String?;
          final cols = [
            for (final c in r['flexColumns'] as List? ?? [])
              [for (final run in c['musicResponsiveListItemFlexColumnRenderer']?['text']?['runs'] as List? ?? []) run['text'] as String].join(),
          ];
          if (id != null && cols.isNotEmpty) {
            // Second column: "Artist • Album • 2:17"
            final meta = cols.length > 1 ? cols[1].split(' • ') : <String>[];
            final dur = meta.isEmpty ? null : RegExp(r'^(\d+):(\d\d)$').firstMatch(meta.last.trim());
            out.add(Track(
              id: 'yt:$id',
              title: cols[0],
              artist: meta.isEmpty ? '' : meta.first,
              album: meta.length > 2 ? meta[1] : '',
              ytId: id,
              art: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
              durationMs: dur == null ? 0 : (int.parse(dur[1]!) * 60 + int.parse(dur[2]!)) * 1000,
            ));
          }
          return;
        }
        o.values.forEach(walk);
      }
    }

    walk(json);
    return out;
  }

  /// Apple Vision Pro client: YouTube serves its media without a PO token or
  /// JS challenge, where the Android/iOS clients now get 403 on the stream.
  /// Mirrors yt-dlp's VISIONOS client (upstream youtube_explode_dart PR #391).
  static const _visionOs = YoutubeApiClient({
    'context': {
      'client': {
        'clientName': 'VISIONOS',
        'clientVersion': '1.02',
        'deviceMake': 'Apple',
        'deviceModel': 'RealityDevice17,1',
        'osName': 'visionOS',
        'osVersion': '26.5.23O471',
        'userAgent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
            '(KHTML, like Gecko) Version/26.0 Safari/605.1.15',
        'hl': 'en',
        'timeZone': 'UTC',
        'utcOffsetMinutes': 0,
      },
    },
  }, 'https://www.youtube.com/youtubei/v1/player?prettyPrint=false');

  /// YouTube clients tried in order; the later ones are fallbacks.
  static const _clients = [
    [_visionOs],
    [YoutubeApiClient.tv],
    [YoutubeApiClient.safari],
    [YoutubeApiClient.androidVr],
    [YoutubeApiClient.androidSdkless],
  ];

  /// Highest-bitrate audio-only stream; MP4/AAC is preferred because every
  /// platform player (including iOS) can decode it.
  Future<AudioOnlyStreamInfo> audioStream(String videoId) async {
    final errors = <String>[];
    for (final clients in _clients) {
      try {
        final name = clients.first.payload['context']['client']['clientName'];
        await log('Resolving $videoId with $name');
        final audio = (await _yt.videos.streamsClient
                .getManifest(videoId, ytClients: clients)
                .timeout(const Duration(seconds: 20)))
            .audioOnly;
        if (audio.isEmpty) {
          errors.add('${clients.first.payload['context']['client']['clientName']}: no audio streams');
          continue;
        }
        final mp4 = audio.where((s) => s.container == StreamContainer.mp4);
        final best = (mp4.isEmpty ? audio : mp4).withHighestBitrate();
        await log('Resolved $videoId with $name: ${best.codec.mimeType} ${best.size}');
        return best;
      } catch (e) {
        errors.add('${clients.first.payload['context']['client']['clientName']}: ${e.toString().split('\n').first}');
      }
    }
    await log('No stream for $videoId\n  ${errors.join('\n  ')}');
    throw Exception('No audio stream for $videoId');
  }

  /// Downloads the audio of [videoId] to `[base].m4a` (or `.webm`) and
  /// returns the file path. A partial file never replaces a finished one.
  Future<String> download(String videoId, String base) async {
    final info = await audioStream(videoId);
    final file = File('$base.${info.container == StreamContainer.mp4 ? 'm4a' : 'webm'}');
    final part = File('${file.path}.part');
    final sink = part.openWrite();
    try {
      await sink.addStream(_yt.videos.streamsClient.get(info));
    } finally {
      await sink.close();
    }
    if (await part.length() < info.size.totalBytes) {
      await part.delete();
      throw Exception('Incomplete download of $videoId');
    }
    await part.rename(file.path);
    return file.path;
  }

  /// Appends to vitrtone-log.txt in the app data folder, so playback problems
  /// on a user's device can be diagnosed.
  static Future<void> log(String message) async {
    try {
      final dir = await getApplicationSupportDirectory();
      await File('${dir.path}${Platform.pathSeparator}vitrtone-log.txt')
          .writeAsString('${DateTime.now().toIso8601String()} $message\n', mode: FileMode.append);
    } catch (_) {}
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
    await Online.log('Stream request $videoId bytes $start-$end');
    final info = _info ??= await Online.instance.audioStream(videoId);
    final length = info.size.totalBytes;
    start ??= 0;
    end ??= length;
    final req = http.Request('GET', info.url)..headers['Range'] = 'bytes=$start-${end - 1}';
    final res = await _client.send(req);
    if (res.statusCode >= 400) {
      await Online.log('Stream request for $videoId failed: ${res.statusCode}');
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
