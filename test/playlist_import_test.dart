import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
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
}
