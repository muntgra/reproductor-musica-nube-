import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/models/track.dart';
import 'package:reproductor/services/duplicates.dart';

Track _t(String path, String title, String artist, int? ms) => Track(
      path: path,
      title: title,
      artist: artist,
      album: 'X',
      albumArtist: artist,
      durationMs: ms,
      size: 1,
      modified: 0,
    );

void main() {
  test('mismo tema en MP3 y FLAC, y con "(Remastered)", cuenta como repetido', () {
    final g = findDuplicates([
      _t('/a.mp3', 'Bohemian Rhapsody', 'Queen', 354000),
      _t('/b.flac', 'Bohemian Rhapsody (Remastered 2011)', 'Queen', 355000),
      _t('/c.mp3', 'Bohemian Rhapsody - Live', 'Queen', 420000), // en vivo: dura distinto
      _t('/d.mp3', 'Otra', 'Queen', 200000),
    ]);
    expect(g.length, 1);
    expect(g.first.map((t) => t.path).toSet(), {'/a.mp3', '/b.flac'});
  });

  test('sin artista o con artistas distintos, no es repetida', () {
    expect(
        findDuplicates([
          _t('/1.mp3', '01 Pista sin etiquetas', 'Artista desconocido', 70000),
          _t('/2.mp3', '02 Pista sin etiquetas', 'Artista desconocido', 70000),
          _t('/3.mp3', 'Hello', 'Adele', 295000),
          _t('/4.mp3', 'Hello', 'Lionel Richie', 245000),
        ]),
        isEmpty);
  });
}
