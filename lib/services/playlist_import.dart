import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';
import 'online.dart' show LinkException;

/// Reads public streaming-service playlists (by link) and exported CSV/JSON
/// files into plain title/artist pairs.
class PlaylistImport {
  /// Loads a public playlist or album from its share link through the public embed page.
  /// shortcut: the embed page lists at most ~100 tracks; use a CSV export for longer playlists.
  static Future<(String, List<SongRef>)> fromLink(String link) async {
    final m = RegExp(r'(playlist|album)[/:]([A-Za-z0-9]+)').firstMatch(link);
    if (m == null) throw const LinkException('badLink');
    final res = await http.get(Uri.parse('https://open.spotify.com/embed/${m[1]}/${m[2]}'),
        headers: {'User-Agent': 'Mozilla/5.0'});
    if (res.statusCode == 404) throw const LinkException('linkPrivate');
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    return parseEmbedPage(res.body);
  }

  static (String, List<SongRef>) parseEmbedPage(String html) {
    final m = RegExp(r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>', dotAll: true)
        .firstMatch(html);
    if (m == null) throw const FormatException('Playlist data not found');
    final entity = jsonDecode(m.group(1)!)['props']['pageProps']['state']['data']['entity'];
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
