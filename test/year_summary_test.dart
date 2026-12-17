import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reproductor/core.dart';
import 'package:reproductor/models/track.dart';
import 'package:reproductor/services/settings.dart';
import 'package:reproductor/services/year_summary.dart';
import 'package:reproductor/ui/accent.dart';
import 'package:reproductor/ui/theme.dart';
import 'package:reproductor/ui/year_summary_view.dart';

// El Resumen del año se recorre página por página en un celular chico, uno
// normal y en PC, con nombres larguísimos: si algo se desborda o tira error,
// la prueba falla (y no se publica la versión).
Track _t(String title, String artist, String album, {String? genre}) => Track(
      path: '/m/$artist/$title.mp3',
      title: title,
      artist: artist,
      album: album,
      albumArtist: artist,
      genre: genre,
      durationMs: 200000,
      size: 1,
      modified: 0,
    );

YearSummary _fake({bool longNames = false}) {
  final x = longNames ? ' con un nombre larguísimo que no entra en ningún lado y sigue y sigue' : '';
  final songs = [
    for (var i = 0; i < 5; i++) _t('Canción $i$x', 'Artista $i$x', 'Disco $i$x', genre: 'Rock$x'),
  ];
  return YearSummary(
    year: 2026,
    totalMs: 123 * 3600000,
    plays: 4321,
    songs: 812,
    artistsCount: 97,
    activeDays: 211,
    topSongs: [for (var i = 0; i < 5; i++) RankItem(songs[i], 100 - i * 10, 3600000)],
    topArtists: [for (var i = 0; i < 5; i++) RankItem(songs[i].artist, 300 - i * 20, 7200000)],
    topAlbums: [RankItem(Album(songs[0].album, songs[0].artist, [songs[0]]), 80, 3600000)],
    topGenres: [RankItem('Rock$x', 50, 1), RankItem('Pop', 30, 1), RankItem('Jazz', 20, 1)],
    hours: [for (var i = 0; i < 24; i++) (i * 37) % 11 * 1000],
    months: [for (var i = 0; i < 12; i++) i * 1000],
    newInLibrary: 640,
    hasRealTime: true,
    artistTrack: {for (final s in songs) s.artist: s},
    librarySongs: 3752,
    libraryArtists: 382,
  );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final s = await Settings.load();
    themeCtl = ThemeController(s);
    accentCtl = AccentController(s);
  });

  const sizes = {'celular chico': Size(320, 640), 'celular': Size(400, 860), 'PC': Size(1400, 860)};
  for (final e in sizes.entries) {
    for (final long in [false, true]) {
      testWidgets('resumen del año: ${e.key}${long ? ", nombres larguísimos" : ""}, todas las páginas', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = e.value;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: YearSummaryView(summary: _fake(longNames: long)))));
        // (Cualquier desborde o error hace fallar la prueba con el detalle.)
        // Recorre las 8 páginas con la flecha del teclado (como en la PC).
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 2000));
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pump(const Duration(milliseconds: 500));
        }
      });
    }
  }

  test('época del aviso: diciembre y hasta el 15 de enero', () {
    expect(summaryYearFor(DateTime(2026, 12, 2)), 2026);
    expect(summaryYearFor(DateTime(2027, 1, 10)), 2026);
    expect(summaryYearFor(DateTime(2027, 1, 20)), isNull);
    expect(summaryYearFor(DateTime(2026, 7, 1)), isNull);
  });
}
