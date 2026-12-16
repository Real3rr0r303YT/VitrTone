import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' show PlaylistId, VideoId;

import '../models.dart';
import '../services/library.dart';
import '../services/online.dart';
import '../services/player.dart';
import '../services/playlist_import.dart';
import 'now_playing.dart';
import '../services/settings.dart';
import 'glass.dart';
import 'track_tile.dart';

/// Space at the bottom of lists so the floating bars never cover content.
const bottomInset = EdgeInsets.only(bottom: 180);

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = Library.instance;
    return ListenableBuilder(
      listenable: lib,
      builder: (context, _) {
        final tracks = lib.localTracks;
        return Column(children: [
          PageHeader(t('library'), actions: [
            if (tracks.isNotEmpty)
              IconButton(
                tooltip: t('shuffle'),
                icon: const Icon(Icons.shuffle_rounded),
                onPressed: () => Player.instance.playAll(tracks, shuffle: true),
              ),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.add_rounded),
              label: Text(t('importMusic')),
              onPressed: () async {
                final n = await lib.importFiles();
                if (context.mounted && n > 0) toast(context, t('importedFiles', {'n': n}));
              },
            ),
          ]),
          Expanded(
            child: tracks.isEmpty
                ? _Empty(icon: Icons.library_music_rounded, text: t('noTracks'))
                : ListView.builder(
                    padding: bottomInset,
                    itemCount: tracks.length,
                    itemBuilder: (_, i) => TrackTile(track: tracks[i], onTap: () => Player.instance.playAll(tracks, index: i)),
                  ),
          ),
        ]);
      },
    );
  }
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _online = Online.instance;
  late final _c = TextEditingController(text: _online.lastQuery);
  bool _loading = false;
  String? _error;

  Future<void> _search(String q) async {
    if (q.trim().isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _online.search(q.trim());
    } catch (e) {
      _error = e is LinkException ? t(e.key) : t('searchFailed');
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final results = _online.lastResults;
    return Column(children: [
      PageHeader(t('search')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Glass(
          radius: 20,
          child: TextField(
            controller: _c,
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: t('searchHint'),
              prefixIcon: const Icon(Icons.search_rounded),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? _Empty(icon: Icons.cloud_off_rounded, text: _error!)
                  : results.isEmpty
                      ? _Empty(icon: Icons.travel_explore_rounded, text: _online.lastQuery.isEmpty ? t('searchHint') : t('noResults'))
                      : ListView.builder(
                          padding: bottomInset,
                          itemCount: results.length,
                          itemBuilder: (_, i) => TrackTile(track: results[i], onTap: () => Player.instance.playAll(results, index: i)),
                        ),
        ),
      ),
    ]);
  }
}

class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = Library.instance;
    return ListenableBuilder(
      listenable: lib,
      builder: (context, _) => Column(children: [
        PageHeader(t('playlists'), actions: [
          IconButton(tooltip: t('importPlaylist'), icon: const Icon(Icons.download_rounded), onPressed: () => _import(context)),
          IconButton(
            tooltip: t('newPlaylist'),
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final name = await askText(context, t('newPlaylist'), t('playlistName'));
              if (name != null) await lib.createPlaylist(name);
            },
          ),
        ]),
        Expanded(
          child: lib.playlists.isEmpty
              ? _Empty(icon: Icons.queue_music_rounded, text: t('noPlaylists'))
              : ListView(padding: bottomInset, children: [
                  for (final p in lib.playlists)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      child: Glass(
                        radius: 18,
                        blur: 12,
                        child: ListTile(
                          leading: Cover(track: lib.tracksOf(p).firstOrNull),
                          title: Text(p.name),
                          subtitle: Text(t('trackCount', {'n': p.trackIds.length})),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlaylistScreen(playlist: p))),
                        ),
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }

  Future<void> _import(BuildContext context) async {
    // Prefill with a copied link so importing is just "copy, open, tap Import".
    final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
    final link = TextEditingController(text: _isLink(clip) ? clip : '');
    if (!context.mounted) return;
    final source = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('importPlaylist')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(t('importPlaylistInfo')),
          const SizedBox(height: 12),
          TextField(
            controller: link,
            autofocus: link.text.isEmpty,
            onSubmitted: (_) => Navigator.pop(ctx, 'link'),
            decoration: InputDecoration(
              hintText: t('playlistLinkHint'),
              suffixIcon: IconButton(
                tooltip: t('paste'),
                icon: const Icon(Icons.content_paste_rounded),
                onPressed: () async => link.text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '',
              ),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, 'file'), child: Text(t('importFromFile'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'link'), child: Text(t('importFromLink'))),
        ],
      ),
    );
    if (source == null || !context.mounted) return;

    final progress = ValueNotifier(t('loading'));
    var dialogOpen = false;
    void showProgress() {
      dialogOpen = true;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          content: Row(children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: ValueListenableBuilder(valueListenable: progress, builder: (_, v, _) => Text(v))),
          ]),
        ),
      );
    }

    void closeProgress() {
      if (dialogOpen && context.mounted) Navigator.pop(context);
      dialogOpen = false;
    }

    try {
      final text = link.text.trim();
      if (source == 'link' && Online.isYouTubeLink(text)) {
        final listId = PlaylistId.parsePlaylistId(text);
        showProgress();
        if (listId == null || (VideoId.parseVideoId(text) != null && listId.startsWith('RD'))) {
          // A single song (or an auto-generated mix): let the user pick a playlist for it.
          final track = await Online.instance.video(VideoId.parseVideoId(text)!);
          closeProgress();
          if (context.mounted) await pickPlaylistAndAdd(context, track);
          return;
        }
        final (name, tracks) = await Online.instance.playlist(listId);
        await Library.instance.importTracks(name, tracks);
        closeProgress();
        if (context.mounted) toast(context, t('importedFiles', {'n': tracks.length}));
        return;
      }

      String? name;
      List<SongRef> songs;
      if (source == 'link') {
        if (text.isEmpty) throw const LinkException('badLink');
        showProgress();
        (name, songs) = await PlaylistImport.fromLink(text);
      } else {
        final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'json']);
        final path = files.firstOrNull?.path;
        if (path == null) return;
        (name, songs) = PlaylistImport.fromFile(path, await File(path).readAsString());
        name ??= files.first.name.replaceAll(RegExp(r'\.[^.]+$'), '');
        showProgress();
      }
      if (songs.isEmpty) throw const LinkException('linkPrivate');
      final (_, matched) = await Library.instance.importSongs(
        name,
        songs,
        (done, total) => progress.value = t('importing', {'n': done + 1, 'total': total}),
      );
      closeProgress();
      if (context.mounted) toast(context, t('matched', {'n': matched, 'total': songs.length}));
    } catch (e) {
      closeProgress();
      if (!context.mounted) return;
      toast(context, switch (e) {
        LinkException(:final key) => t(key),
        FormatException() => t('badLink'),
        _ => t('importFailed'),
      });
    }
  }

  static bool _isLink(String text) => Online.isYouTubeLink(text) || text.contains('open.spotify.com/');
}

class PlaylistScreen extends StatelessWidget {
  const PlaylistScreen({super.key, required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context) {
    final lib = Library.instance;
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      // Keeps the mini player visible while browsing a playlist.
      bottomNavigationBar: const SafeArea(top: false, child: NowPlayingBar()),
      body: Stack(children: [
        const GlassBackground(),
        SafeArea(
          child: ListenableBuilder(
            listenable: lib,
            builder: (context, _) {
              final tracks = lib.tracksOf(playlist);
              return Column(children: [
                Row(children: [
                  const BackButton(),
                  Expanded(child: PageHeader(playlist.name)),
                  IconButton(
                    tooltip: t('delete'),
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () async {
                      await lib.deletePlaylist(playlist);
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                ]),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(t('play')),
                      onPressed: tracks.isEmpty ? null : () => Player.instance.playAll(tracks),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.shuffle_rounded),
                      label: Text(t('shuffle')),
                      onPressed: tracks.isEmpty ? null : () => Player.instance.playAll(tracks, shuffle: true),
                    ),
                  ]),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: tracks.length,
                    itemBuilder: (_, i) => TrackTile(
                      track: tracks[i],
                      playlist: playlist,
                      onTap: () => Player.instance.playAll(tracks, index: i),
                    ),
                  ),
                ),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ]),
        ),
      );
}
