import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../models.dart';
import 'online.dart' show LinkException;

/// Reads public streaming-service playlists (by link) and exported CSV/JSON
/// files into plain title/artist pairs.
class PlaylistImport {
  /// Loads a public playlist or album from its share link through the public embed page.
  /// shortcut: the embed page lists at most ~100 tracks; use a CSV export for longer playlists.
  static Future<(String, List<SongRef>)> fromLink(String link) async {
    if (link.contains('music.apple.com')) return _appleAlbum(link);
    final m = RegExp(r'(playlist|album)[/:]([A-Za-z0-9]+)').firstMatch(link);
    if (m == null) throw const LinkException('badLink');
    final res = await http.get(Uri.parse('https://open.spotify.com/embed/${m[1]}/${m[2]}'),
        headers: {'User-Agent': 'Mozilla/5.0'});
    if (res.statusCode == 404) throw const LinkException('linkPrivate');
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    return parseEmbedPage(res.body);
  }

  static const browser = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  static bool isTikTok(String link) => RegExp(r'tiktok\.com/', caseSensitive: false).hasMatch(link);

  /// A link to one song on TikTok, SoundCloud, Apple Music or Spotify.
  static bool isSongLink(String link) =>
      isTikTok(link) ||
      RegExp(r'soundcloud\.com/|music\.apple\.com/.*([?&]i=|/song/)|open\.spotify\.com/(intl-\w+/)?track/',
              caseSensitive: false)
          .hasMatch(link);

  /// Title and artist of a single song from its SoundCloud, Apple Music or Spotify link.
  static Future<SongRef> songFromLink(String link) async {
    if (link.contains('soundcloud.com')) {
      final res = await http.get(Uri.https('soundcloud.com', '/oembed', {'format': 'json', 'url': link}));
      if (res.statusCode != 200) throw const LinkException('linkPrivate');
      // "Flickermood by Forss"
      final title = jsonDecode(res.body)['title'] as String;
      final by = title.lastIndexOf(' by ');
      return by < 0 ? (title: title, artist: '') : (title: title.substring(0, by), artist: title.substring(by + 4));
    }
    if (link.contains('music.apple.com')) {
      final id = (RegExp(r'[?&]i=(\d+)').firstMatch(link) ?? RegExp(r'/song/[^/]+/(\d+)').firstMatch(link))?[1];
      if (id == null) throw const LinkException('badLink');
      final r = (await _itunes(link, id)).firstOrNull;
      if (r == null) throw const LinkException('linkPrivate');
      return (title: r['trackName'] as String, artist: r['artistName'] as String);
    }
    final m = RegExp(r'track[/:]([A-Za-z0-9]+)').firstMatch(link);
    if (m == null) throw const LinkException('badLink');
    final res = await http.get(Uri.parse('https://open.spotify.com/embed/track/${m[1]}'), headers: browser);
    if (res.statusCode != 200) throw const LinkException('linkPrivate');
    final e = _nextData(res.body);
    final artists = e['artists'] as List?;
    return (
      title: (e['name'] ?? e['title']) as String,
      artist: artists == null || artists.isEmpty ? '' : artists.first['name'] as String,
    );
  }

  /// Apple's public lookup API: the song itself, or with `entity=song` an album's songs.
  static Future<List<Map<String, dynamic>>> _itunes(String link, String id, {bool album = false}) async {
    // Some songs exist only in the store the link points to (music.apple.com/de/…).
    final country = RegExp(r'music\.apple\.com/([a-z]{2})/').firstMatch(link)?[1];
    final res = await http.get(Uri.https('itunes.apple.com', '/lookup', {
      'id': id,
      if (album) 'entity': 'song',
      if (country != null) 'country': country,
    }));
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    return [
      for (final r in jsonDecode(res.body)['results'] as List)
        if (r['wrapperType'] == 'track') r as Map<String, dynamic>,
    ];
  }

  /// shortcut: Apple Music playlists (pl.…) have no public API; only albums import.
  static Future<(String, List<SongRef>)> _appleAlbum(String link) async {
    final id = RegExp(r'/album/(?:[^/]+/)?(\d+)').firstMatch(link)?[1];
    if (id == null) throw const LinkException('badLink');
    final songs = await _itunes(link, id, album: true);
    if (songs.isEmpty) throw const LinkException('linkPrivate');
    return (
      songs.first['collectionName'] as String? ?? 'Apple Music',
      [for (final s in songs) (title: s['trackName'] as String, artist: s['artistName'] as String)],
    );
  }

  /// The sound of a TikTok video page: its id, name, creator, MP3 link and cover.
  static ({String id, String title, String artist, String audio, String? cover})? parseTikTok(String html) {
    final i = html.indexOf('"music":{');
    if (i < 0) return null;
    final block = html.substring(i, min(html.length, i + 4000));
    String? field(String key) {
      final m = RegExp('"$key":"((?:[^"\\\\]|\\\\.)*)"').firstMatch(block);
      return m == null ? null : jsonDecode('"${m[1]}"') as String;
    }

    final audio = field('playUrl');
    final id = field('id');
    if (audio == null || audio.isEmpty || id == null) return null;
    return (
      id: id,
      title: field('title') ?? 'TikTok',
      artist: field('authorName') ?? '',
      audio: audio,
      cover: field('coverLarge') ?? field('coverMedium'),
    );
  }

  static Map<String, dynamic> _nextData(String html) {
    final m = RegExp(r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>', dotAll: true)
        .firstMatch(html);
    if (m == null) throw const FormatException('Playlist data not found');
    return jsonDecode(m.group(1)!)['props']['pageProps']['state']['data']['entity'] as Map<String, dynamic>;
  }

  static (String, List<SongRef>) parseEmbedPage(String html) {
    final entity = _nextData(html);
    return (
      entity['name'] as String? ?? 'Imported',
      [
        for (final t in entity['trackList'] as List)
          (title: t['title'] as String, artist: _clean(t['subtitle'] as String? ?? '')),
      ],
    );
  }

  /// Parses an exported playlist file. Supports CSV with a track-name column
  /// and an artist column (e.g. Exportify), the account-data JSON export
  /// (`playlists[].items[].track`) and a plain `[{title, artist}]` list.
  static (String?, List<SongRef>) fromFile(String name, String text) {
    if (name.toLowerCase().endsWith('.json')) return _json(jsonDecode(text));
    final rows = parseCsv(text);
    if (rows.isEmpty) return (null, []);
    final head = rows.first.map((h) => h.toLowerCase().trim()).toList();
    final ti = head.indexWhere((h) => h == 'track name' || h == 'title' || h == 'name');
    final ai = head.indexWhere((h) => h.startsWith('artist'));
    if (ti < 0) throw const FormatException('No title column found');
    return (
      null,
      [
        for (final r in rows.skip(1))
          if (r.length > ti && r[ti].trim().isNotEmpty)
            (title: r[ti].trim(), artist: ai >= 0 && r.length > ai ? _clean(r[ai]) : ''),
      ],
    );
  }

  static (String?, List<SongRef>) _json(dynamic data) {
    if (data is Map && data['playlists'] is List) {
      final p = (data['playlists'] as List).first;
      return (
        p['name'] as String?,
        [
          for (final i in p['items'] as List)
            if (i['track'] != null)
              (title: i['track']['trackName'] as String, artist: i['track']['artistName'] as String? ?? ''),
        ],
      );
    }
    if (data is List) {
      return (
        null,
        [for (final i in data) (title: i['title'] as String, artist: i['artist'] as String? ?? '')],
      );
    }
    throw const FormatException('Unknown JSON format');
  }

  // Several artists may be separated by commas or semicolons; the first one is enough to search.
  static String _clean(String artists) => artists.split(RegExp(r'[,;]')).first.replaceAll(' ', ' ').trim();

  /// Minimal RFC 4180 CSV parser (quoted fields, escaped quotes, CRLF).
  static List<List<String>> parseCsv(String text) {
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (quoted) {
        if (c == '"' && i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else if (c == '"') {
          quoted = false;
        } else {
          field.write(c);
        }
      } else if (c == '"') {
        quoted = true;
      } else if (c == ',') {
        row.add(field.toString());
        field.clear();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        row.add(field.toString());
        field.clear();
        if (row.any((f) => f.isNotEmpty)) rows.add(row);
        row = <String>[];
      } else {
        field.write(c);
      }
    }
    row.add(field.toString());
    if (row.any((f) => f.isNotEmpty)) rows.add(row);
    return rows;
  }
}
