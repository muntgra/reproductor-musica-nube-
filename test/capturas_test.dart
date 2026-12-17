// CAPTURAS DE PANTALLA DE LAS FUNCIONES NUEVAS (para revisarlas a ojo)
//
// Dibuja, con la tipografía y los íconos reales, en tamaño celular y PC:
// el panel del temporizador (apagado y andando), los botones del temporizador,
// el panel de canciones repetidas, el panel de Ajustes completo y todas las
// páginas del Resumen del año (más su aviso). Si algo se desborda, la prueba
// falla. Las imágenes se guardan sólo si se corre con --update-goldens (lo
// hace la revisión automática y las sube para mirarlas); en una corrida normal
// esta prueba se saltea.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reproductor/core.dart';
import 'package:reproductor/models/track.dart';
import 'package:reproductor/services/audio_fx.dart';
import 'package:reproductor/services/library.dart';
import 'package:reproductor/services/player.dart' show SleepState;
import 'package:reproductor/services/settings.dart';
import 'package:reproductor/services/userdata.dart';
import 'package:reproductor/services/year_summary.dart';
import 'package:reproductor/ui/accent.dart';
import 'package:reproductor/ui/add_music.dart';
import 'package:reproductor/ui/actions.dart' show showEqualizer, confirm, askName;
import 'package:reproductor/ui/duplicates_view.dart';
import 'package:reproductor/ui/settings_sheet.dart';
import 'package:reproductor/ui/sleep_timer.dart';
import 'package:reproductor/ui/theme.dart';
import 'package:reproductor/ui/widgets.dart' show showTrackInfo;
import 'package:reproductor/ui/year_summary_view.dart';
import 'package:reproductor/services/tag_url.dart' show Tag;

Future<void> _loadFonts() async {
  final inter = FontLoader('Inter');
  for (final w in [400, 500, 600, 700, 800]) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
  }
  await inter.load();
  // Íconos de Material, del propio Flutter instalado.
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final f = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (f.existsSync()) {
    final icons = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    await icons.load();
  }
}

Track _t(String path, String title, String artist, String album, {int ms = 200000, String? genre}) => Track(
      path: path,
      title: title,
      artist: artist,
      album: album,
      albumArtist: artist,
      genre: genre,
      durationMs: ms,
      size: 7340032,
      modified: 0,
    );

YearSummary _summary() {
  final s = [
    _t('/m/1.flac', 'Tablero Principal', 'Los Eléctricos', 'Noches de Ciudad', genre: 'Rock'),
    _t('/m/2.mp3', 'Amanecer en el Puerto', 'Marea Alta', 'Horizonte', genre: 'Pop'),
    _t('/m/3.m4a', 'La Plaza', 'Trío Central', 'Sesiones en Vivo', genre: 'Jazz'),
    _t('/m/4.mp3', '00 Titulo extremadamente largo para probar que nada se rompa en ninguna pantalla', 'Skrillex', 'Colaboraciones'),
    _t('/m/5.mp3', 'Faro', 'Marea Alta', 'Horizonte', genre: 'Pop'),
  ];
  return YearSummary(
    year: 2026,
    totalMs: 187 * 3600000 + 25 * 60000,
    plays: 2984,
    songs: 641,
    artistsCount: 88,
    activeDays: 233,
    topSongs: [for (var i = 0; i < 5; i++) RankItem(s[i], 96 - i * 13, 4 * 3600000)],
    topArtists: [for (var i = 0; i < 5; i++) RankItem(s[i].artist, 310 - i * 41, 12 * 3600000)],
    topAlbums: [RankItem(Album('Noches de Ciudad', 'Los Eléctricos', [s[0]]), 140, 9 * 3600000)],
    topGenres: [RankItem('Rock', 500, 1), RankItem('Pop', 310, 1), RankItem('Jazz', 120, 1)],
    hours: [for (var i = 0; i < 24; i++) (i >= 20 ? 9 : (i >= 14 ? 5 : (i >= 8 ? 3 : 1))) * 1000 + i * 37],
    months: [for (var i = 0; i < 12; i++) (i == 9 ? 30 : 10 + i) * 1000],
    newInLibrary: 412,
    hasRealTime: true,
    artistTrack: {for (final t in s) t.artist: t},
    librarySongs: 3752,
    libraryArtists: 382,
  );
}

const _phone = Size(400, 860);
const _pc = Size(1400, 860);

Future<void> _size(WidgetTester tester, Size s) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = s;
  addTearDown(tester.view.reset);
}

/// App mínima con un botón que abre [open] (paneles: hoja abajo en el
/// celular, ventana en el medio en PC).
Widget _host(void Function(BuildContext) open) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: themeCtl.material,
      home: Builder(
        builder: (ctx) => Scaffold(
          backgroundColor: themeCtl.palette.bg,
          body: Center(child: TextButton(key: const Key('abrir'), onPressed: () => open(ctx), child: const Text('abrir'))),
        ),
      ),
    );

Future<void> _shot(WidgetTester tester, String name) async {
  await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('capturas/$name.png'));
}

void main() {
  final update = autoUpdateGoldenFiles;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'theme': 'dark'});
    settings = await Settings.load();
    themeCtl = ThemeController(settings);
    accentCtl = AccentController(settings);
    library = Library(settings);
    userData = UserData();
    audioFx = AudioFx(await SharedPreferences.getInstance());
    await _loadFonts();
  });

  for (final e in {'cel': _phone, 'pc': _pc}.entries) {
    testWidgets('temporizador ${e.key}', (tester) async {
      if (!update) return;
      await _size(tester, e.value);
      debugSleepState = ValueNotifier(null);
      await tester.pumpWidget(_host(showSleepTimer));
      await tester.tap(find.byKey(const Key('abrir')));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 500));
      await _shot(tester, 'temporizador-${e.key}-apagado');
      debugSleepState!.value = SleepState(at: DateTime.now().add(const Duration(minutes: 23, seconds: 41)));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 500));
      await _shot(tester, 'temporizador-${e.key}-andando');
    });

    testWidgets('botones del temporizador ${e.key}', (tester) async {
      if (!update) return;
      await _size(tester, const Size(420, 200));
      final st = ValueNotifier<SleepState?>(SleepState(at: DateTime.now().add(const Duration(minutes: 9, seconds: 5))));
      debugSleepState = st;
      final p = themeCtl.palette;
      await tester.pumpWidget(MaterialApp(
        theme: themeCtl.material,
        home: Scaffold(
          backgroundColor: p.bg,
          body: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            // La fila de abajo del reproductor del celular, como está en la app.
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              IconButton(onPressed: () {}, icon: Icon(Icons.equalizer_rounded, color: p.muted)),
              IconButton(onPressed: () {}, icon: Icon(Icons.playlist_add_rounded, color: p.muted)),
              const SleepIconButton(),
              TextButton(onPressed: () {}, child: Text('1×', style: TextStyle(fontWeight: FontWeight.w800, color: p.muted))),
            ]),
            const SizedBox(height: 20),
            const Row(mainAxisAlignment: MainAxisAlignment.end, children: [SleepIndicator(), SizedBox(width: 20)]),
          ]),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 500));
      await _shot(tester, 'temporizador-botones-andando');
      st.value = null;
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 500));
      await _shot(tester, 'temporizador-botones-apagado');
    });

    testWidgets('repetidas ${e.key}', (tester) async {
      if (!update) return;
      await _size(tester, e.value);
      library.tracks = [
        _t('C:\\Users\\Usuario\\Music\\Queen\\Bohemian Rhapsody.mp3', 'Bohemian Rhapsody', 'Queen', 'A Night at the Opera', ms: 354000),
        _t('C:\\Users\\Usuario\\Downloads\\Bohemian Rhapsody (Remastered 2011).flac', 'Bohemian Rhapsody (Remastered 2011)', 'Queen', 'A Night at the Opera', ms: 355000),
        _t('C:\\Users\\Usuario\\Music\\Skrillex\\Bangarang.mp3', 'Bangarang', 'Skrillex', 'Bangarang EP', ms: 215000),
        _t('C:\\Users\\Usuario\\Downloads\\Bangarang.mp3', 'Bangarang', 'Skrillex', 'Bangarang EP', ms: 215000),
        _t('C:\\Users\\Usuario\\Desktop\\copia\\Bangarang.m4a', 'Bangarang', 'Skrillex feat. Sirah', 'Bangarang EP', ms: 216000),
      ];
      await tester.pumpWidget(_host(showDuplicates));
      await tester.tap(find.byKey(const Key('abrir')));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 500));
      await _shot(tester, 'repetidas-${e.key}');
      library.tracks = const [];
    });

    testWidgets('aviso del resumen ${e.key}', (tester) async {
      if (!update) return;
      await _size(tester, e.value);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: themeCtl.material,
        home: Scaffold(backgroundColor: themeCtl.palette.bg, body: debugYearSummaryTeaser(_summary())),
      ));
      for (var f = 0; f < 30; f++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      await _shot(tester, 'resumen-${e.key}-0-aviso');
    });

    testWidgets('resumen ${e.key}', (tester) async {
      if (!update) return;
      await _size(tester, e.value);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: themeCtl.material,
        home: Scaffold(backgroundColor: Colors.black, body: YearSummaryView(summary: _summary())),
      ));
      for (var i = 0; i < 8; i++) {
        // Varios cuadros seguidos (como en la app real) hasta que terminan las
        // animaciones de entrada.
        for (var f = 0; f < 40; f++) {
          await tester.pump(const Duration(milliseconds: 80));
        }
        await _shot(tester, 'resumen-${e.key}-${i + 1}');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump(const Duration(milliseconds: 600));
      }
    });
  }

  // Información de una canción con TODAS las etiquetas (celular).
  testWidgets('información completa (celular)', (tester) async {
    if (!update) return;
    await _size(tester, _phone);
    final t = Track(
      path: '/storage/emulated/0/Music/Queen/A Night at the Opera/01 Bohemian Rhapsody (Remastered 2011).mp3',
      title: 'Bohemian Rhapsody (Remastered 2011)',
      artist: 'Queen',
      album: 'A Night at the Opera',
      albumArtist: 'Queen',
      trackNo: 11,
      discNo: 1,
      year: 2000,
      genre: 'Rock; Opera Rock',
      durationMs: 355000,
      size: 8912345,
      modified: 0,
      url: 'https://www.youtube.com/watch?v=fJ9rUzIMcZQ',
      extra: const {
        Tag.trackTotal: '12', Tag.discTotal: '1', Tag.originalYear: '1975', Tag.composer: 'Freddie Mercury',
        Tag.publisher: 'EMI', Tag.copyright: '© 2011 Queen Productions Ltd', Tag.bpm: '72', Tag.key: 'Bb',
        Tag.rating: '5', Tag.comment: 'La escuché en el video remasterizado de YouTube', Tag.encodedBy: 'Tag Scanner',
      },
    );
    await tester.pumpWidget(_host((ctx) => showTrackInfo(ctx, t)));
    await tester.tap(find.byKey(const Key('abrir')));
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 500));
    await _shot(tester, 'informacion-cel');
  });

  // Tarjeta del resumen en Inicio: bloqueada con progreso (3 de 10) y lista.
  for (final e in {'cel': _phone, 'pc': _pc}.entries) {
    testWidgets('tarjeta del resumen ${e.key}', (tester) async {
      if (!update) return;
      final year = summaryYearFor(DateTime.now()) ?? DateTime.now().year;
      if (summaryYearFor(DateTime.now()) == null) return; // sólo en diciembre/enero
      await _size(tester, e.value);
      for (final n in [3, 12]) {
        userData.years[year] = YearStats()..plays['/m/x.mp3'] = n;
        await tester.pumpWidget(MaterialApp(
          key: ValueKey(n),
          debugShowCheckedModeBanner: false,
          theme: themeCtl.material,
          home: Scaffold(
            backgroundColor: themeCtl.palette.bg,
            body: const Padding(padding: EdgeInsets.only(top: 60), child: Column(children: [YearSummaryBanner(pad: 16)])),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 300));
        await _shot(tester, 'resumen-tarjeta-${e.key}-$n');
      }
      userData.years.remove(year);
    });
  }

  for (final e in {'cel': _phone, 'pc': _pc}.entries) {
    testWidgets('agregar música ${e.key}', (tester) async {
      if (!update) return;
      await _size(tester, e.value);
      MusicBrowser.listHere = true;
      final dir = Directory.systemTemp.createTempSync('musica');
      for (final d in ['Rock nacional', 'Bandas sonoras', 'Sueltos']) {
        Directory('${dir.path}/$d').createSync();
      }
      for (final f in ['01 - Tablero Principal.flac', '02 - Amanecer en el Puerto.mp3', '03 - La Plaza.m4a', 'notas.txt']) {
        File('${dir.path}/$f').writeAsBytesSync(List.filled(5000, 0));
      }
      final p = themeCtl.palette;
      final pc = e.key == 'pc';
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: themeCtl.material,
        home: Scaffold(
          backgroundColor: p.bg,
          body: pc
              ? Center(
                  child: Container(
                    width: 720,
                    height: 640,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.lineStrong)),
                    child: MusicBrowser(dialog: true, startDir: dir.path),
                  ),
                )
              : MusicBrowser(startDir: dir.path),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      await _shot(tester, 'agregar-musica-${e.key}');
      // marcar una canción y una carpeta: aparece la barra de abajo
      await tester.tap(find.text('02 - Amanecer en el Puerto.mp3'));
      await tester.tap(find.byTooltip('Agregar esta carpeta entera').first);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Agregar'), findsOneWidget); // la barra de abajo
      await _shot(tester, 'agregar-musica-${e.key}-marcado');
      dir.deleteSync(recursive: true);
    });
  }

  testWidgets('ajustes (panel completo, celular)', (tester) async {
    if (!update) return;
    await _size(tester, const Size(400, 2600));
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: themeCtl.material,
      home: Scaffold(backgroundColor: themeCtl.palette.bg, body: const SafeArea(child: SettingsBody(inDrawer: true))),
    ));
    await tester.pump(const Duration(seconds: 4));
    await _shot(tester, 'ajustes-completo');
  });

  // Ecualizador (celular y PC): todo el texto tiene que verse entero.
  for (final e in {'cel': _phone, 'pc': _pc}.entries) {
    testWidgets('ecualizador ${e.key}', (tester) async {
      if (!update) return;
      await _size(tester, e.value);
      await tester.pumpWidget(_host(showEqualizer));
      await tester.tap(find.byKey(const Key('abrir')));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 500));
      await _shot(tester, 'ecualizador-${e.key}');
    });
  }

  // Panel lateral de Ajustes en un celular con barra de estado (hora arriba):
  // el panel tiene que empezar DEBAJO de la hora.
  testWidgets('panel de ajustes con barra de estado (celular)', (tester) async {
    if (!update) return;
    await _size(tester, _phone);
    tester.view.padding = const FakeViewPadding(top: 36, bottom: 24);
    final key = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: themeCtl.material,
      home: Scaffold(key: key, backgroundColor: themeCtl.palette.bg, endDrawer: const SettingsDrawer(), body: const SizedBox()),
    ));
    key.currentState!.openEndDrawer();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await _shot(tester, 'panel-ajustes-cel');
  });

  // Ventanas de confirmación y de nombre, con textos MUY largos.
  for (final e in {'cel': _phone, 'pc': _pc}.entries) {
    testWidgets('confirmar y nombre ${e.key}', (tester) async {
      if (!update) return;
      await _size(tester, e.value);
      await tester.pumpWidget(_host((ctx) => confirm(ctx,
          title: '¿Borrar “00 Titulo extremadamente largo para probar que nada se rompa en ninguna pantalla (remix)”?',
          message: 'Se borra el archivo del teléfono. No se puede deshacer.\n\n/storage/emulated/0/Music/Una carpeta con nombre larguísimo/Otra subcarpeta más/00 Titulo extremadamente largo para probar.mp3')));
      await tester.tap(find.byKey(const Key('abrir')));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 500));
      await _shot(tester, 'confirmar-${e.key}');
      await tester.pumpWidget(_host((ctx) => askName(ctx, title: 'Nueva lista con un nombre larguísimo para ver si entra en la ventana', initial: 'Mis favoritas de todos los tiempos para escuchar en el colectivo')));
      await tester.tap(find.byKey(const Key('abrir')));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 500));
      await _shot(tester, 'nombre-${e.key}');
    });
  }
}
