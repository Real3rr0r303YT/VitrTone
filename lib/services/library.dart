import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' show PlaylistId;

import '../models.dart';
import 'online.dart';
import 'settings.dart';
import 'playlist_import.dart';

/// Persistent store for tracks and playlists. Imported audio files are
/// copied into the app's own storage so the library works fully offline.
class Library extends ChangeNotifier {
  Library._();
  static final instance = Library._();

  static const extensions = ['mp3', 'flac', 'wav', 'ogg', 'm4a'];

  final Map<String, Track> tracks = {};
  final List<Playlist> playlists = [];
  late Directory _dir;

  /// Playlist id -> (done, total) while that playlist's songs download.
  final Map<String, (int, int)> downloads = {};

  File get _db => File('${_dir.path}/library.json');

  List<Track> get localTracks =>
      tracks.values.where((t) => !t.isOnline).toList()..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  Future<void> load() async {
    _dir = await getApplicationSupportDirectory();
    await Directory('${_dir.path}/music').create(recursive: true);
    await Directory('${_dir.path}/art').create(recursive: true);
    if (!await _db.exists()) return;
    try {
      final j = jsonDecode(await _db.readAsString());
      for (final t in j['tracks'] as List) {
        final track = Track.fromJson(t);
        tracks[track.id] = track;
      }
      playlists.addAll([for (final p in j['playlists'] as List) Playlist.fromJson(p)]);
    } catch (e) {
      // Keep the unreadable file instead of overwriting the user's library.
      await _db.copy('${_db.path}.broken');
      debugPrint('library.json unreadable: $e');
    }
  }

  Future<void> _saving = Future.value();

  /// Saves are chained so two writers never share the temp file.
  Future<void> _save() => _saving = _saving.then((_) => _write()).catchError((Object e) => debugPrint('Save failed: $e'));

  Future<void> _write() async {
    final tmp = File('${_db.path}.tmp');
    await tmp.writeAsString(jsonEncode({
      'tracks': [for (final t in tracks.values) t.toJson()],
      'playlists': [for (final p in playlists) p.toJson()],
    }));
    await tmp.rename(_db.path); // atomic replace, no half-written library
    notifyListeners();
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  /// Lets the user pick audio files, copies them and reads their tags.
  /// Returns the number of imported tracks.
  Future<int> importFiles() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: extensions);
    var count = 0;
    for (final f in files) {
      final src = f.path;
      if (src == null) continue;
      final id = _newId();
      final ext = src.split('.').last.toLowerCase();
      if (!extensions.contains(ext)) continue;
      final dest = await File(src).copy('${_dir.path}/music/$id.$ext');
      tracks[id] = await _readTags(id, dest, f.name);
      count++;
    }
    if (count > 0) await _save();
    return count;
  }

  Future<Track> _readTags(String id, File file, String fileName) async {
    final fallback = fileName.replaceAll(RegExp(r'\.[^.]+$'), '');
    try {
      final m = readMetadata(file, getImage: true);
      String? art;
      if (m.pictures.isNotEmpty) {
        art = '${_dir.path}/art/$id.img';
        await File(art).writeAsBytes(m.pictures.first.bytes);
      }
      return Track(
        id: id,
        title: (m.title?.trim().isNotEmpty ?? false) ? m.title!.trim() : fallback,
        artist: m.artist ?? '',
        album: m.album ?? '',
        path: file.path,
        art: art,
        durationMs: m.duration?.inMilliseconds ?? 0,
      );
    } catch (_) {
      // Untagged or unsupported tags: keep the file, name it after the file.
      return Track(id: id, title: fallback, path: file.path);
    }
  }

  Future<void> deleteTrack(Track t) async {
    tracks.remove(t.id);
    for (final p in playlists) {
      p.trackIds.remove(t.id);
    }
    await _deleteFiles(t);
    await _save();
  }

  static const favoritesId = 'favorites';

  /// The built-in "Favorites" playlist, created on first use at the top.
  Playlist get favorites => playlists.firstWhere((p) => p.id == favoritesId, orElse: () {
        final p = Playlist(id: favoritesId, name: 'Favorites');
        playlists.insert(0, p);
        return p;
      });

  bool isFavorite(Track t) => playlists.any((p) => p.id == favoritesId && p.trackIds.contains(t.id));

  Future<void> toggleFavorite(Track t) => isFavorite(t) ? removeFromPlaylist(favorites, t) : addToPlaylist(favorites, t);

  List<Track> tracksOf(Playlist p) => [for (final id in p.trackIds) ?tracks[id]];

  Future<Playlist> createPlaylist(String name) async {
    final p = Playlist(id: _newId(), name: name);
    await _save();
    unawaited(downloadMissing(p));
    return p;
  }

  Playlist _newPlaylist(String name) {
    final p = Playlist(id: _newId(), name: name);
    playlists.add(p);
    return p;
  }

  Playlist _target(String name, String? source, Playlist? into) {
    final p = into ?? _newPlaylist(name);
    if (source != null && !p.sources.contains(source)) p.sources.add(source);
    return p;
  }

  Future<void> deletePlaylist(Playlist p) async {
    playlists.remove(p);
    // Online tracks only live in playlists: drop the ones no playlist uses anymore.
    final used = {for (final pl in playlists) ...pl.trackIds};
    for (final t in tracks.values.where((t) => t.isOnline && !used.contains(t.id)).toList()) {
      tracks.remove(t.id);
      await _deleteFiles(t);
    }
    await _save();
  }

  Future<void> _deleteFiles(Track t) async {
    for (final path in [t.path, t.art]) {
      if (path != null && !path.startsWith('http')) {
        final f = File(path);
        if (await f.exists()) await f.delete();
      }
    }
  }

  /// Turns offline mode of [p] on (downloads its songs) or off (frees the
  /// space, except songs another offline playlist still needs).
  Future<void> setOffline(Playlist p, bool on) async {
    p.offline = on;
    await _save();
    if (on) return downloadMissing(p);
    final kept = {for (final pl in playlists.where((pl) => pl.offline)) ...pl.trackIds};
    for (final t in tracksOf(p).where((t) => t.isDownloaded && !kept.contains(t.id))) {
      final f = File(t.path!);
      if (await f.exists()) await f.delete();
      tracks[t.id] = Track(id: t.id, title: t.title, artist: t.artist, album: t.album, ytId: t.ytId, art: t.art, durationMs: t.durationMs);
    }
    await _save();
  }

  /// Downloads every song of an offline playlist that is not stored yet.
  Future<void> downloadMissing(Playlist p) async {
    if (!p.offline || downloads.containsKey(p.id)) return;
    final todo = tracksOf(p).where((t) => t.isOnline && t.path == null).toList();
    if (todo.isEmpty) return;
    downloads[p.id] = (0, todo.length);
    notifyListeners();
    for (var i = 0; i < todo.length && p.offline; i++) {
      final t = todo[i];
      // 'yt:abc' -> 'yt_abc': ':' is not allowed in Windows file names.
      final name = t.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      try {
        final path = await Online.instance.download(t.ytId!, '${_dir.path}/music/$name');
        var art = t.art;
        if (art != null && art.startsWith('http')) {
          try {
            final r = await http.get(Uri.parse(art));
            if (r.statusCode == 200) {
              art = '${_dir.path}/art/$name.jpg';
              await File(art).writeAsBytes(r.bodyBytes);
            }
          } catch (_) {
            art = t.art; // the cover stays online; the song still plays offline
          }
        }
        tracks[t.id] = (tracks[t.id] ?? t).copyWith(path: path, art: art);
        await _save();
      } catch (e) {
        await Online.log('Download of ${t.ytId} failed: $e');
      }
      downloads[p.id] = (i + 1, todo.length);
      notifyListeners();
    }
    downloads.remove(p.id);
    notifyListeners();
  }

  /// Re-reads [p]'s source link and appends songs that are new there.
  /// Songs already in the playlist are kept as they are. Returns the count added.
  Future<int> sync(Playlist p) async {
    final fresh = <Track>[];
    for (final src in p.sources) {
      if (Online.isYouTubeLink(src)) {
        fresh.addAll((await Online.instance.playlist(PlaylistId.parsePlaylistId(src)!)).$2);
        continue;
      }
      final (_, refs) = await PlaylistImport.fromLink(src);
      String key(String title, String artist) => '${title.toLowerCase()}|${artist.toLowerCase()}';
      final known = {for (final t in tracksOf(p)) key(t.title, t.artist)};
      for (final r in refs.where((r) => !known.contains(key(r.title, r.artist)))) {
        try {
          final t = await Online.instance.match(r);
          if (t != null) fresh.add(t);
        } catch (_) {} // tried again on the next sync
      }
    }
    var added = 0;
    for (final t in fresh) {
      if (p.trackIds.contains(t.id)) continue;
      tracks.putIfAbsent(t.id, () => t);
      p.trackIds.add(t.id);
      added++;
    }
    if (added > 0) await _save();
    return added;
  }

  /// Run at start: picks up new songs of imported playlists and downloads
  /// what offline playlists are missing. Without internet it does nothing.
  Future<void> refreshAll() async {
    for (final p in [...playlists]) {
      try {
        await sync(p);
      } catch (e) {
        await Online.log('Sync of ${p.name} failed: $e');
      }
      await downloadMissing(p);
    }
  }

  Future<void> addToPlaylist(Playlist p, Track t) async {
    tracks.putIfAbsent(t.id, () => t);
    if (!p.trackIds.contains(t.id)) p.trackIds.add(t.id);
    await _save();
    unawaited(downloadMissing(p)); // songs added to an offline playlist get downloaded
  }

  /// Saves the sound of a TikTok video as a song in the library (it is
  /// downloaded right away, so it always plays offline).
  Future<Track> importTikTok(String link) async {
    final page = await http.get(Uri.parse(link.trim()), headers: PlaylistImport.browser);
    final s = PlaylistImport.parseTikTok(page.body);
    if (s == null) throw const LinkException('linkPrivate');
    final id = 'tt:${s.id}';
    final known = tracks[id];
    if (known?.path != null && File(known!.path!).existsSync()) return known;
    final name = id.replaceAll(':', '_');
    // The MP3 link is signed and expires, so the sound is stored now.
    final audio = await http.get(Uri.parse(s.audio), headers: {...PlaylistImport.browser, 'Referer': 'https://www.tiktok.com/'});
    if (audio.statusCode != 200 || audio.bodyBytes.isEmpty) throw Exception('TikTok audio HTTP ${audio.statusCode}');
    final path = '${_dir.path}/music/$name.mp3';
    await File(path).writeAsBytes(audio.bodyBytes);
    String? art;
    if (s.cover != null) {
      try {
        final r = await http.get(Uri.parse(s.cover!));
        if (r.statusCode == 200) await File(art = '${_dir.path}/art/$name.jpg').writeAsBytes(r.bodyBytes);
      } catch (_) {} // the song works without its cover
    }
    final t = Track(id: id, title: s.title, artist: s.artist, album: 'TikTok', path: path, art: art);
    tracks[id] = t;
    await _save();
    return t;
  }

  Future<void> removeFromPlaylist(Playlist p, Track t) async {
    p.trackIds.remove(t.id);
    await _save();
  }

  /// Matches every song online and stores the hits in a new playlist.
  /// [onProgress] gets (done, total). Returns (playlist, matched count).
  /// Saves already resolved online tracks (e.g. a YouTube playlist) as a new playlist.
  /// With [into] the songs are merged into that playlist instead of a new one.
  Future<Playlist> importTracks(String name, List<Track> list, {String? source, Playlist? into}) async {
    final p = _target(name, source, into);
    for (final t in list) {
      tracks.putIfAbsent(t.id, () => t);
      if (!p.trackIds.contains(t.id)) p.trackIds.add(t.id);
    }
    playlists.add(p);
    await _save();
    return p;
  }

  Future<(Playlist, int)> importSongs(String name, List<SongRef> songs, void Function(int, int) onProgress,
      {String? source, Playlist? into}) async {
    final p = _target(name, source, into);
    var matched = 0;
    for (var i = 0; i < songs.length; i++) {
      onProgress(i, songs.length);
      try {
        final t = await Online.instance.match(songs[i]);
        if (t != null) {
          tracks.putIfAbsent(t.id, () => t);
          if (!p.trackIds.contains(t.id)) p.trackIds.add(t.id);
          matched++;
        }
      } catch (e) {
        debugPrint('No match for ${songs[i]}: $e');
      }
    }
    await _save();
    unawaited(downloadMissing(p));
    return (p, matched);
  }
}

/// Playlist name as shown; the built-in favorites follow the app language.
String playlistName(Playlist p) => p.id == Library.favoritesId ? t('favorites') : p.name;
