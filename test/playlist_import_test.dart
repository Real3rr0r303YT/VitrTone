import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vitrtone/models.dart';
import 'package:vitrtone/services/online.dart';
import 'package:vitrtone/services/playlist_import.dart';

void main() {
  test('CSV parser handles quotes, escaped quotes and CRLF', () {
    final rows = PlaylistImport.parseCsv('a,"b, c","say ""hi"""\r\n1,2,3\n');
    expect(rows, [
      ['a', 'b, c', 'say "hi"'],
      ['1', '2', '3'],
    ]);
  });

  test('Exportify CSV keeps the first artist', () {
    const csv = '"Track URI","Track Name","Artist Name(s)"\n'
        '"spotify:track:1","Song A","Artist 1,Artist 2"\n'
        '"spotify:track:2","Song B","Solo"\n';
    final (_, songs) = PlaylistImport.fromFile('list.csv', csv);
    expect(songs, [(title: 'Song A', artist: 'Artist 1'), (title: 'Song B', artist: 'Solo')]);
  });

  test('account-data JSON export', () {
    final json = jsonEncode({
      'playlists': [
        {
          'name': 'Road Trip',
          'items': [
            {'track': {'trackName': 'X', 'artistName': 'Y'}},
            {'track': null},
          ],
        },
      ],
    });
    final (name, songs) = PlaylistImport.fromFile('Playlist1.json', json);
    expect(name, 'Road Trip');
    expect(songs, [(title: 'X', artist: 'Y')]);
  });

  test('embed page data', () {
    final data = jsonEncode({
      'props': {
        'pageProps': {
          'state': {
            'data': {
              'entity': {
                'name': 'Mix',
                'trackList': [
                  {'title': 'T1', 'subtitle': 'A1, A2'},
                ],
              },
            },
          },
        },
      },
    });
    final (name, songs) = PlaylistImport.parseEmbedPage('<script id="__NEXT_DATA__" type="application/json">$data</script>');
    expect(name, 'Mix');
    expect(songs, [(title: 'T1', artist: 'A1')]);
  });

  test('recognises YouTube and YouTube Music links', () {
    expect(Online.isYouTubeLink('https://youtu.be/dQw4w9WgXcQ?si=x'), isTrue);
    expect(Online.isYouTubeLink('https://music.youtube.com/watch?v=dQw4w9WgXcQ&list=RDAMVM'), isTrue);
    expect(Online.isYouTubeLink('https://music.youtube.com/playlist?list=PL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i'), isTrue);
    expect(Online.isYouTubeLink('Believer123'), isFalse);
    expect(Online.isYouTubeLink('https://open.spotify.com/playlist/28HB53Z1LnkfAhEyl2b4UU'), isFalse);
  });

  test('parses YouTube Music song results and picks the closest version', () {
    Map<String, Object> row(String id, String title, String meta) => {
          'musicResponsiveListItemRenderer': {
            'playlistItemData': {'videoId': id},
            'flexColumns': [
              for (final text in [title, meta])
                {
                  'musicResponsiveListItemFlexColumnRenderer': {
                    'text': {
                      'runs': [
                        {'text': text},
                      ],
                    },
                  },
                },
            ],
          },
        };
    final songs = Online.parseMusicSearch({
      'contents': [
        row('slowed00001', '#BrooklynBloodPop! (Slowed & Reverb)', 'SyKo • BBP • 3:15'),
        row('spedup00001', '#BrooklynBloodPop! (Sped Up)', 'SyKo • BBP • 1:58'),
      ],
    });
    expect(songs.length, 2);
    expect(songs.first.artist, 'SyKo');
    expect(songs.first.album, 'BBP');
    expect(songs.first.durationMs, 195000);
    final best = Online.bestMatch((title: '#BrooklynBloodPop! - Sped Up Edit', artist: 'SyKo'), songs);
    expect(best.ytId, 'spedup00001');
  });

  test('playlists keep their source links and offline flag; 1.0.2 saves still load', () {
    final p = Playlist(
      id: 'p',
      name: 'Peak',
      trackIds: ['yt:a'],
      sources: ['https://open.spotify.com/playlist/x', 'https://youtube.com/playlist?list=PLx'],
      offline: true,
    );
    final back = Playlist.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(back.sources, p.sources);
    expect(back.offline, isTrue);
    final old = Playlist.fromJson({'id': 'o', 'name': 'Old', 'trackIds': <String>[], 'source': 'https://open.spotify.com/playlist/y'});
    expect(old.sources, ['https://open.spotify.com/playlist/y']);
    expect(Playlist.fromJson({'id': 'n', 'name': 'New', 'trackIds': <String>[]}).sources, isEmpty);
    expect(old.offline, isFalse);

    const t = Track(id: 'yt:a', title: 'A', ytId: 'a', art: 'https://i.ytimg.com/vi/a/hqdefault.jpg');
    expect(t.isDownloaded, isFalse);
    final d = t.copyWith(path: '/music/yt_a.m4a');
    expect(d.isDownloaded, isTrue);
    expect(d.art, t.art);
  });

  test('song links of other services are recognised', () {
    for (final l in [
      'https://www.tiktok.com/@scout2015/video/6718335390845095173',
      'https://vm.tiktok.com/ZMabc123/',
      'https://soundcloud.com/forss/flickermood',
      'https://music.apple.com/us/album/bohemian-rhapsody/1440806041?i=1440806768',
      'https://music.apple.com/us/song/bohemian-rhapsody/1440806768',
      'https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC?si=x',
      'https://open.spotify.com/intl-de/track/4uLU6hMCjMI75M1A2tKUQC',
    ]) {
      expect(PlaylistImport.isSongLink(l), isTrue, reason: l);
    }
    expect(PlaylistImport.isSongLink('https://open.spotify.com/playlist/28HB53Z1LnkfAhEyl2b4UU'), isFalse);
    expect(PlaylistImport.isSongLink('https://music.apple.com/us/album/a-night-at-the-opera/1440806041'), isFalse);
    expect(PlaylistImport.isSongLink('bohemian rhapsody'), isFalse);
  });

  test('TikTok page: the sound is read from the video data', () {
    // Excerpt of a real video page (2026-12).
    const html = r'<script>{"itemStruct":{"music":{"id":"6689804660171082501","title":"original sound",'
        r'"playUrl":"https://v45.tiktokcdn-eu.com/f71e/?mime_type=audio_mpeg&rc=am4%3D",'
        r'"coverLarge":"https://p16.tiktokcdn-eu.com/c.jpeg","authorName":"tiff","original":true}}}</script>';
    final s = PlaylistImport.parseTikTok(html)!;
    expect(s.id, '6689804660171082501');
    expect(s.title, 'original sound');
    expect(s.artist, 'tiff');
    expect(s.audio, 'https://v45.tiktokcdn-eu.com/f71e/?mime_type=audio_mpeg&rc=am4%3D');
    expect(s.cover, 'https://p16.tiktokcdn-eu.com/c.jpeg');
    expect(PlaylistImport.parseTikTok('<html>login</html>'), isNull);
  });

  test('a blocked or offline site is told apart from other errors', () {
    expect(Online.isLookupFailure(Exception("ClientException with SocketException: Failed host lookup: 'www.tiktok.com'")), isTrue);
    expect(Online.isLookupFailure(Exception('HTTP 500')), isFalse);
  });
}
