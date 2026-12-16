/// A song in VitrTone: either a local file (offline) or a streamed online track.
class Track {
  const Track({
    required this.id,
    required this.title,
    this.artist = '',
    this.album = '',
    this.path,
    this.ytId,
    this.art,
    this.durationMs = 0,
  });

  final String id;
  final String title;
  final String artist;
  final String album;

  /// Absolute path of the stored audio file: an imported file, or the
  /// offline download of an online track.
  final String? path;

  /// Video id of an online track; its stream URL is resolved on playback.
  final String? ytId;

  /// Cover art: a local file path or an http(s) URL.
  final String? art;
  final int durationMs;

  bool get isOnline => ytId != null;

  /// Online track that has been downloaded and plays without internet.
  bool get isDownloaded => isOnline && path != null;

  Track copyWith({String? path, String? art}) => Track(
        id: id,
        title: title,
        artist: artist,
        album: album,
        path: path ?? this.path,
        ytId: ytId,
        art: art ?? this.art,
        durationMs: durationMs,
      );

  Uri? get artUri {
    final a = art;
    if (a == null) return null;
    return a.startsWith('http') ? Uri.parse(a) : Uri.file(a);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'path': path,
        'ytId': ytId,
        'art': art,
        'durationMs': durationMs,
      };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        id: j['id'] as String,
        title: j['title'] as String,
        artist: j['artist'] as String? ?? '',
        album: j['album'] as String? ?? '',
        path: j['path'] as String?,
        ytId: j['ytId'] as String?,
        art: j['art'] as String?,
        durationMs: j['durationMs'] as int? ?? 0,
      );
}

class Playlist {
  Playlist({required this.id, required this.name, List<String>? trackIds, this.source, this.offline = false})
      : trackIds = trackIds ?? [];

  final String id;
  String name;
  final List<String> trackIds;

  /// Link the playlist was imported from; it is re-read to pick up new songs.
  final String? source;

  /// Whether the songs are kept downloaded for offline playback.
  bool offline;

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'trackIds': trackIds, 'source': source, 'offline': offline};

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        id: j['id'] as String,
        name: j['name'] as String,
        trackIds: (j['trackIds'] as List).cast<String>(),
        source: j['source'] as String?,
        offline: j['offline'] as bool? ?? false,
      );
}

/// A title/artist pair from an imported playlist, before it is matched.
typedef SongRef = ({String title, String artist});
