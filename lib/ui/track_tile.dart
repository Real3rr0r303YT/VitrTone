import 'package:flutter/material.dart';

import '../models.dart';
import '../services/library.dart';
import '../services/player.dart';
import '../services/settings.dart';
import 'glass.dart';

/// One song row with a menu for queue and playlist actions.
class TrackTile extends StatelessWidget {
  const TrackTile({super.key, required this.track, required this.onTap, this.playlist});

  final Track track;
  final VoidCallback onTap;

  /// Set when the tile is shown inside a playlist (enables "remove").
  final Playlist? playlist;

  @override
  Widget build(BuildContext context) {
    final d = Duration(milliseconds: track.durationMs);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Glass(
        radius: 18,
        blur: 12,
        child: ListTile(
          onTap: onTap,
          leading: Cover(track: track),
          title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            [track.artist, if (track.durationMs > 0) formatDuration(d)].where((s) => s.isNotEmpty).join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: PopupMenuButton<String>(
            onSelected: (v) => _act(context, v),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'queue', child: Text(t('addToQueue'))),
              PopupMenuItem(value: 'playlist', child: Text(t('addToPlaylist'))),
              if (playlist != null) PopupMenuItem(value: 'remove', child: Text(t('removeFromPlaylist'))),
              if (playlist == null && !track.isOnline) PopupMenuItem(value: 'delete', child: Text(t('delete'))),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _act(BuildContext context, String action) async {
    switch (action) {
      case 'queue':
        await Player.instance.addToQueue(track);
      case 'playlist':
        await pickPlaylistAndAdd(context, track);
      case 'remove':
        await Library.instance.removeFromPlaylist(playlist!, track);
      case 'delete':
        await Library.instance.deleteTrack(track);
    }
  }
}

/// Asks for a playlist (or a new one) and adds [track] to it.
Future<void> pickPlaylistAndAdd(BuildContext context, Track track) async {
  final lib = Library.instance;
  final choice = await showModalBottomSheet<Object>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(12),
      child: Glass(
        child: ListView(shrinkWrap: true, children: [
          ListTile(leading: const Icon(Icons.add_rounded), title: Text(t('newPlaylist')), onTap: () => Navigator.pop(ctx, 'new')),
          for (final p in lib.playlists)
            ListTile(leading: const Icon(Icons.queue_music_rounded), title: Text(p.name), onTap: () => Navigator.pop(ctx, p)),
        ]),
      ),
    ),
  );
  if (!context.mounted) return;
  var playlist = choice is Playlist ? choice : null;
  if (choice == 'new') {
    final name = await askText(context, t('newPlaylist'), t('playlistName'));
    if (name == null) return;
    playlist = await lib.createPlaylist(name);
  }
  if (playlist != null) await lib.addToPlaylist(playlist, track);
}

/// Simple text prompt; returns null when cancelled or empty.
Future<String?> askText(BuildContext context, String title, String hint) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: hint), onSubmitted: (v) => Navigator.pop(ctx, v.trim().isEmpty ? null : v.trim())),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim().isEmpty ? null : c.text.trim()), child: Text(t('ok'))),
      ],
    ),
  );
}

void toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
