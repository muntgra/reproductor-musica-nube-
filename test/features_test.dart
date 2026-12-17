// PRUEBAS DE LAS FUNCIONES NUEVAS: letras, listas propias y ecualizador.

import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/services/audio_fx.dart';
import 'package:reproductor/services/lyrics.dart';
import 'package:reproductor/services/userdata.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Letras', () {
    test('LRC sincronizado: tiempos, encabezados, varias marcas en una línea y offset', () {
      const lrc = '''[ar:Metallica]
[ti:One]
[offset:+500]
[00:10.00]Primera línea
[00:15.50][01:02.25]Estribillo
[00:20.300]Tercera
''';
      final l = parseLyrics(lrc, 'lrc')!;
      expect(l.synced, isTrue);
      expect(l.lines.map((e) => e.text).toList(), ['Primera línea', 'Estribillo', 'Tercera', 'Estribillo']);
      expect(l.lines.first.time, const Duration(milliseconds: 9500)); // offset +500 adelanta
      expect(l.indexAt(const Duration(seconds: 5)), -1);
      expect(l.indexAt(const Duration(seconds: 16)), 1);
      expect(l.indexAt(const Duration(seconds: 70)), 3);
    });

    test('Letra sin tiempos: texto común', () {
      final l = parseLyrics('Hola\nmundo\n', 'tag')!;
      expect(l.synced, isFalse);
      expect(l.lines.length, 2);
    });

    test('Vacío → sin letra', () => expect(parseLyrics('  \n ', 'tag'), isNull));

    test('Letra POR PARTES con las marcas de Tag Scanner: (1.2.52), (1:30), marca sola o al principio', () {
      const raw = '''https://youtu.be/abc
Intro sin marca
primera estrofa

(1.2.52)
Estribillo uno
estribillo dos

(1:30) Puente
y sigue (2x)
[2.05] Final
''';
      final l = parseLyrics(raw, 'tag')!;
      expect(l.url, 'https://youtu.be/abc');
      expect(l.sections, isTrue);
      final heads = l.lines.where((x) => x.head).map((x) => (x.time, x.text)).toList();
      expect(heads, [
        (Duration.zero, 'Intro sin marca'),
        (const Duration(milliseconds: 62520), 'Estribillo uno'),
        (const Duration(seconds: 90), 'Puente'),
        (const Duration(seconds: 125), 'Final'),
      ]);
      // "(2x)" no es una marca: queda en el texto
      expect(l.lines.any((x) => x.text == 'y sigue (2x)'), isTrue);
      expect(l.sectionAt(const Duration(seconds: 30)), Duration.zero);
      expect(l.sectionAt(const Duration(seconds: 70)), const Duration(milliseconds: 62520));
      expect(l.sectionAt(const Duration(seconds: 100)), const Duration(seconds: 90));
      expect(l.nextSection(const Duration(seconds: 90)), const Duration(seconds: 125));
      expect(l.nextSection(const Duration(seconds: 125)), isNull);
    });

    test('Sin marcas sigue siendo texto común; "(1)" o "(x2)" no son marcas', () {
      final l = parseLyrics('Verso (1)\notro (x2)\n', 'tag')!;
      expect(l.sections, isFalse);
      expect(l.synced, isFalse);
    });

    test('Instrumental: la letra lo dice, o el título / álbum / género', () {
      expect(parseLyrics('[Instrumental]', 'tag')!.instrumental, isTrue);
      expect(parseLyrics('instrumental', 'tag')!.instrumental, isTrue);
      // escrita de muchas formas (lo que se pega en Tag Scanner)
      for (final x in ['INSTRUMENTAL.', '(Instrumental)', '#instrumental', 'Sin letra', 'Sin voces', 'No tiene letra', 'Inst.', '♪', '♪ Instrumental ♪',
        'https://youtu.be/abc\nInstrumental', '[00:00.00] Instrumental', '(0.0.0) Instrumental', 'Instrumental (sin voces)', 'Música instrumental']) {
        expect(parseLyrics(x, 'tag')?.instrumental, isTrue, reason: x);
      }
      // una letra de verdad que menciona la palabra NO es instrumental
      expect(parseLyrics('Instrumental\nY después canta esto', 'tag')!.instrumental, isFalse);
      expect(parseLyrics('El instrumental de mi vida', 'tag')!.instrumental, isFalse);
      expect(looksInstrumental(title: 'Tema (Instrumental)'), isTrue);
      expect(looksInstrumental(title: 'Main Theme', album: 'Dark Souls OST'), isTrue);
      expect(looksInstrumental(title: 'X', genre: 'Soundtrack'), isTrue);
      expect(looksInstrumental(title: 'Bohemian Rhapsody', album: 'A Night at the Opera', genre: 'Rock'), isFalse);
    });
  });

  group('Listas propias', () {
    test('Crear, agregar sin repetir, reordenar, quitar, renombrar y borrar', () {
      final u = UserData();
      final p = u.createPlaylist('Para el auto', ['a', 'b']);
      expect(u.addToPlaylist(p.id, ['b', 'c', 'd']), 2);
      expect(p.paths, ['a', 'b', 'c', 'd']);
      u.movePlaylistItem(p.id, 0, 3); // "a" antes de "d"
      expect(p.paths, ['b', 'c', 'a', 'd']);
      u.movePlaylistItem(p.id, 3, 0);
      expect(p.paths, ['d', 'b', 'c', 'a']);
      u.removeFromPlaylist(p.id, 'c');
      expect(p.paths, ['d', 'b', 'a']);
      u.renamePlaylist(p.id, 'Ruta');
      expect(u.playlist(p.id)!.name, 'Ruta');
      u.deletePlaylist(p.id);
      expect(u.playlists, isEmpty);
    });

    test('Favoritas y contador de escuchas', () {
      final u = UserData();
      u.toggleFav('x');
      expect(u.isFav('x'), isTrue);
      u.toggleFav('x');
      expect(u.isFav('x'), isFalse);
      u.recordPlay('y');
      u.recordPlay('y');
      expect(u.playCount['y'], 2);
      expect(u.lastPlayed['y'], isNotNull);
    });
  });

  group('Ecualizador', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('Apagado o plano → sin filtros; preset → cadena de filtros válida', () async {
      final fx = AudioFx(await SharedPreferences.getInstance());
      expect(fx.filterChain(), '');
      fx.applyPreset('Plano');
      expect(fx.filterChain(), '');
      fx.applyPreset('Más graves');
      final f = fx.filterChain();
      expect(f, startsWith('lavfi=['));
      expect(f, contains('equalizer=f=31:t=o:w=1:g=6.0'));
      // Sólo filtros "equalizer": el motor no trae "volume" ni "alimiter".
      expect(f.contains('volume') || f.contains('alimiter'), isFalse);
      // Margen contra la saturación: la ganancia general baja lo que sube la banda más alta.
      expect(fx.gainDb(), -6.0);
      fx.setEq(false);
      expect(fx.filterChain(), '');
    });

    test('Los ajustes se guardan y se recuperan', () async {
      final prefs = await SharedPreferences.getInstance();
      final a = AudioFx(prefs)
        ..applyPreset('Rock')
        ..setSpeed(1.25)
        ..setReplayGain('album');
      final b = AudioFx(prefs);
      expect(b.preset, 'Rock');
      expect(b.gains, a.gains);
      expect(b.speed, 1.25);
      expect(b.replayGain, 'album');
    });
  });
}
