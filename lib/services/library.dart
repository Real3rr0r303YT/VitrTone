import 'dart:convert';
import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models.dart';
import 'online.dart';

/// Persistent store for tracks and playlists. Imported audio files are
/// copied into the app's own storage so the library works fully offline.
class Library extends ChangeNotifier {
  Library._();
  static final instance = Library._();

  static const extensions = ['mp3', 'flac', 'wav', 'ogg', 'm4a'];

  final Map<String, Track> tracks = {};
  final List<Playlist> playlists = [];
  late Directory _dir;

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

  Future<void> _save() async {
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
    for (final path in [t.path, t.art]) {
      if (path != null && !path.startsWith('http')) {
        final f = File(path);
        if (await f.exists()) await f.delete();
      }
    }
    await _save();
  }

  List<Track> tracksOf(Playlist p) => [for (final id in p.trackIds) ?tracks[id]];

  Future<Playlist> createPlaylist(String name) async {
    final p = Playlist(id: _newId(), name: name);
    playlists.add(p);
    await _save();
    return p;
  }

  Future<void> deletePlaylist(Playlist p) async {
    playlists.remove(p);
    // Online tracks only live in playlists: drop the ones no playlist uses anymore.
    final used = {for (final pl in playlists) ...pl.trackIds};
    tracks.removeWhere((id, t) => t.isOnline && !used.contains(id));
    await _save();
  }

  Future<void> addToPlaylist(Playlist p, Track t) async {
    tracks.putIfAbsent(t.id, () => t);
    if (!p.trackIds.contains(t.id)) p.trackIds.add(t.id);
    await _save();
  }

  Future<void> removeFromPlaylist(Playlist p, Track t) async {
    p.trackIds.remove(t.id);
    await _save();
  }

  /// Matches every song online and stores the hits in a new playlist.
  /// [onProgress] gets (done, total). Returns (playlist, matched count).
  /// Saves already resolved online tracks (e.g. a YouTube playlist) as a new playlist.
  Future<Playlist> importTracks(String name, List<Track> list) async {
    final p = Playlist(id: _newId(), name: name);
    for (final t in list) {
      tracks.putIfAbsent(t.id, () => t);
      if (!p.trackIds.contains(t.id)) p.trackIds.add(t.id);
    }
    playlists.add(p);
    await _save();
    return p;
  }

  Future<(Playlist, int)> importSongs(String name, List<SongRef> songs, void Function(int, int) onProgress) async {
    final p = Playlist(id: _newId(), name: name);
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
    playlists.add(p);
    await _save();
    return (p, matched);
  }
}
