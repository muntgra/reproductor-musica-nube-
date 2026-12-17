// PRUEBAS DE PUNTA A PUNTA: ETIQUETAS → BIBLIOTECA
//
// Arma una colección de canciones de mentira (MP3 con ID3 v2.2, v2.3 y v2.4,
// en Latin-1, UTF-16 y UTF-8, y FLAC con comentarios Vorbis) repartidas en
// carpetas como las de un celular real, las pasa por el MISMO escáner que usa
// la app y comprueba, campo por campo, que cada canción quedó con su título,
// artista, artista del álbum, álbum, número de pista, disco, año y género, y
// que después los álbumes y artistas se agrupan como corresponde:
//  · un compilado de varios artistas es UN álbum;
//  · un álbum doble repartido en CD1/CD2 es UN álbum;
//  · dos discos distintos que se llaman igual ("Greatest Hits") son DOS;
//  · una colaboración aparece en la página de cada artista.
// También verifica que la lectura "en una sola pasada" (readTagsAndUrl) da
// exactamente lo mismo que las dos lecturas separadas de antes.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/models/track.dart';
import 'package:reproductor/services/scanner.dart';
import 'package:reproductor/services/tag_url.dart';

late Directory tmp;
late Directory covers;

List<int> _u32(int v) => [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255];
List<int> _le32(int v) => [v & 255, (v >> 8) & 255, (v >> 16) & 255, (v >> 24) & 255];
List<int> _ss(int n) => [(n >> 21) & 127, (n >> 14) & 127, (n >> 7) & 127, n & 127];

/// Relleno sin bytes 0xFF (no forma firmas de audio falsas).
Uint8List _filler(int n, int seed) => Uint8List.fromList(List.generate(n, (i) => (i * 7 + seed) % 200));

enum Enc { latin1, utf16, utf8 }

/// Marco de texto ID3 (v2.3 o v2.4 según [v4]).
List<int> _frame(String id, String text, {Enc enc = Enc.utf16, bool v4 = false}) {
  final List<int> body;
  switch (enc) {
    case Enc.latin1:
      body = [0, ...latin1.encode(text)];
    case Enc.utf16:
      body = [1, 0xFF, 0xFE, for (final c in text.codeUnits) ...[c & 255, c >> 8]];
    case Enc.utf8:
      body = [3, ...utf8.encode(text)];
  }
  return [...id.codeUnits, ...(v4 ? _ss(body.length) : _u32(body.length)), 0, 0, ...body];
}

/// Marco ID3v2.2 (nombres de 3 letras, tamaño de 3 bytes, Latin-1).
List<int> _frame22(String id, String text) {
  final body = [0, ...latin1.encode(text)];
  final n = body.length;
  return [...id.codeUnits, (n >> 16) & 255, (n >> 8) & 255, n & 255, ...body];
}

List<int> _id3(int ver, List<List<int>> frames) {
  final body = [for (final f in frames) ...f];
  return [...'ID3'.codeUnits, ver, 0, 0, ..._ss(body.length), ...body];
}

/// MP3 con etiquetas ID3v2.3/2.4 a partir de un mapa de campos.
List<int> _mp3(Map<String, String> tags, {int ver = 3, Enc enc = Enc.utf16, int seed = 1}) => [
      ..._id3(ver, [for (final e in tags.entries) _frame(e.key, e.value, enc: enc, v4: ver == 4)]),
      ..._filler(120000, seed),
    ];

/// FLAC mínimo válido: STREAMINFO + VORBIS_COMMENT.
List<int> _flac(Map<String, String> tags, {int seed = 1}) {
  final vendor = utf8.encode('prueba');
  final comments = [for (final e in tags.entries) utf8.encode('${e.key}=${e.value}')];
  final vc = [
    ..._le32(vendor.length),
    ...vendor,
    ..._le32(comments.length),
    for (final c in comments) ...[..._le32(c.length), ...c],
  ];
  // STREAMINFO: 44100 Hz, 2 canales, 16 bits, 441000 muestras (10 s).
  final si = <int>[
    0x10, 0x00, 0x10, 0x00, // bloque mín/máx
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, // frame mín/máx
    // 20 bits sample rate (44100 = 0xAC44), 3 bits canales-1 (1), 5 bits bps-1 (15), 36 bits muestras
    0x0A, 0xC4, 0x42, 0xF0, 0x00, 0x06, 0xBA, 0xA8,
    ...List.filled(16, 0), // MD5
  ];
  return [
    ...'fLaC'.codeUnits,
    0x00, (si.length >> 16) & 255, (si.length >> 8) & 255, si.length & 255, ...si,
    0x84, (vc.length >> 16) & 255, (vc.length >> 8) & 255, vc.length & 255, ...vc,
    ..._filler(60000, seed),
  ];
}


// ── Más formatos para la auditoría completa ─────────────────────────────────

/// COMM / USLT: codificación + idioma + descripción vacía + texto (UTF-16).
List<int> _langFrame(String id, String text, {String desc = ''}) {
  List<int> w(String s) => [0xFF, 0xFE, for (final c in s.codeUnits) ...[c & 255, c >> 8]];
  final body = [1, ...'spa'.codeUnits, ...w(desc), 0, 0, ...w(text)];
  return [...id.codeUnits, ..._u32(body.length), 0, 0, ...body];
}

List<int> _popm(int rating) {
  final body = [...'Windows Media Player 9 Series'.codeUnits, 0, rating];
  return [...'POPM'.codeUnits, ..._u32(body.length), 0, 0, ...body];
}

List<int> _id3v1({String title = '', String artist = '', String album = '', String year = '', int track = 0, int genre = 255}) {
  List<int> f(String s, int n) => [...latin1.encode(s).take(n), ...List.filled(n - (s.length < n ? s.length : n), 0)];
  return [...'TAG'.codeUnits, ...f(title, 30), ...f(artist, 30), ...f(album, 30), ...f(year, 4), ...f('', 28), 0, track, genre];
}

List<int> _atom(String type, List<int> body) => [..._u32(8 + body.length), ...latin1.encode(type), ...body];
List<int> _dataAtom(int kind, List<int> v) => _atom('data', [0, 0, 0, kind, 0, 0, 0, 0, ...v]);
List<int> _m4aText(String type, String v) => _atom(type, _dataAtom(1, utf8.encode(v)));

List<int> _m4a(List<List<int>> items) => [
      ..._atom('ftyp', [...'M4A '.codeUnits, 0, 0, 0, 0, ...'M4A '.codeUnits, ...'isom'.codeUnits]),
      ..._atom('moov', [
        ..._atom('udta', [
          ..._atom('meta', [
            0, 0, 0, 0,
            ..._atom('hdlr', [0, 0, 0, 0, 0, 0, 0, 0, ...'mdir'.codeUnits, ...'appl'.codeUnits, ...List.filled(9, 0)]),
            ..._atom('ilst', [for (final i in items) ...i]),
          ]),
        ]),
      ]),
      ..._atom('mdat', _filler(20000, 3)),
    ];

/// APEv2 con pie (al final del archivo).
List<int> _apeTag(Map<String, String> items) {
  final body = <int>[];
  for (final e in items.entries) {
    final v = utf8.encode(e.value);
    body.addAll([..._le32(v.length), 0, 0, 0, 0, ...latin1.encode(e.key), 0, ...v]);
  }
  final size = body.length + 32;
  return [...body, ...'APETAGEX'.codeUnits, ..._le32(2000), ..._le32(size), ..._le32(items.length), ..._le32(0), ...List.filled(8, 0)];
}

/// WAV con bloque LIST/INFO.
List<int> _wav(Map<String, String> info) {
  final fmt = [1, 0, 2, 0, ..._le32(44100), ..._le32(176400), 4, 0, 16, 0];
  final data = _filler(40000, 7);
  final infoBody = <int>[...'INFO'.codeUnits];
  for (final e in info.entries) {
    final v = [...latin1.encode(e.value), 0];
    infoBody.addAll([...e.key.codeUnits, ..._le32(v.length), ...v, if (v.length.isOdd) 0]);
  }
  final chunks = [
    ...'fmt '.codeUnits, ..._le32(fmt.length), ...fmt,
    ...'data'.codeUnits, ..._le32(data.length), ...data,
    ...'LIST'.codeUnits, ..._le32(infoBody.length), ...infoBody,
  ];
  return [...'RIFF'.codeUnits, ..._le32(chunks.length + 4), ...'WAVE'.codeUnits, ...chunks];
}

String _write(String rel, List<int> bytes) {
  final f = File('${tmp.path}/$rel')..createSync(recursive: true);
  f.writeAsBytesSync(bytes);
  return f.path;
}

Track _scan(String path) {
  final st = File(path).statSync();
  final j = parseBatch([
    [path, st.size, st.modified.millisecondsSinceEpoch]
  ], covers.path)
      .single;
  return Track.fromJson(j);
}

void main() {
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('musica_tags_');
    covers = Directory('${tmp.path}/covers')..createSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('Cada campo se lee exacto, en todas las versiones de ID3 y en FLAC', () {
    final a = _scan(_write('Music/Soda Stereo/Canción Animal/01.mp3', _mp3({
      'TIT2': 'Canción Animal',
      'TPE1': 'Soda Stereo',
      'TPE2': 'Soda Stereo',
      'TALB': 'Canción Animal',
      'TRCK': '3/10',
      'TPOS': '1/1',
      'TYER': '1990',
      'TCON': 'Rock',
    })));
    expect([a.title, a.artist, a.albumArtist, a.album, a.trackNo, a.discNo, a.year, a.genre],
        ['Canción Animal', 'Soda Stereo', 'Soda Stereo', 'Canción Animal', 3, 1, 1990, 'Rock']);
    expect(a.albumFromFolder, isFalse);

    // ID3v2.4 en UTF-8 con fecha completa (TDRC).
    final b = _scan(_write('Music/YOASOBI/THE BOOK/02.mp3', _mp3({
      'TIT2': '夜に駆ける',
      'TPE1': 'YOASOBI',
      'TALB': 'THE BOOK',
      'TRCK': '2',
      'TDRC': '2021-01-06',
      'TCON': 'J-Pop',
    }, ver: 4, enc: Enc.utf8)));
    expect([b.title, b.artist, b.albumArtist, b.album, b.trackNo, b.year, b.genre],
        ['夜に駆ける', 'YOASOBI', 'YOASOBI', 'THE BOOK', 2, 2021, 'J-Pop']);

    // ID3v2.2 (etiquetas viejas, nombres de 3 letras).
    final c = _scan(_write('Music/Viejo/track.mp3', [
      ..._id3(2, [
        _frame22('TT2', 'De Música Ligera'),
        _frame22('TP1', 'Soda Stereo'),
        _frame22('TAL', 'Canción Animal'),
        _frame22('TRK', '9'),
        _frame22('TYE', '1990'),
        _frame22('TCO', '(17)'),
      ]),
      ..._filler(120000, 5),
    ]));
    expect([c.title, c.artist, c.album, c.trackNo, c.year], ['De Música Ligera', 'Soda Stereo', 'Canción Animal', 9, 1990]);
    expect(genresOf(c.genre), ['Rock']);

    // FLAC con comentarios Vorbis.
    final d = _scan(_write('Music/Cerati/Bocanada/05.flac', _flac({
      'TITLE': 'Puente',
      'ARTIST': 'Gustavo Cerati',
      'ALBUMARTIST': 'Gustavo Cerati',
      'ALBUM': 'Bocanada',
      'TRACKNUMBER': '5',
      'DATE': '1999',
      'GENRE': 'Rock',
    })));
    expect([d.title, d.artist, d.albumArtist, d.album, d.trackNo, d.year, d.genre],
        ['Puente', 'Gustavo Cerati', 'Gustavo Cerati', 'Bocanada', 5, 1999, 'Rock']);
  });

  test('Sin etiquetas: título del archivo y álbum de la carpeta (marcado como tal)', () {
    final t = _scan(_write('Music/Demos Sueltos/mi tema.mp3', _filler(120000, 9)));
    expect(t.title, 'mi tema');
    expect(t.artist, 'Artista desconocido');
    expect(t.album, 'Demos Sueltos');
    expect(t.albumFromFolder, isTrue);
  });

  test('Una sola lectura (readTagsAndUrl) == las dos lecturas de antes', () {
    final paths = [
      _write('x/a.mp3', [
        ..._id3(3, [
          _frame('TIT2', 'Uno'),
          _frame('TPE1', 'Artista'),
          [...'WXXX'.codeUnits, ..._u32(1 + 1 + 'https://youtu.be/abc'.length), 0, 0, 0, 0, ...'https://youtu.be/abc'.codeUnits],
        ]),
        ..._filler(5000, 1),
      ]),
      _write('x/b.mp3', _mp3({'TIT2': 'Dos', 'TPE1': 'Otro', 'TRCK': '4'}, ver: 4, enc: Enc.utf8)),
      _write('x/c.flac', _flac({'TITLE': 'Tres', 'URL': 'https://example.com/tres'})),
      _write('x/d.mp3', _filler(5000, 2)),
    ];
    for (final p in paths) {
      final one = readTagsAndUrl(p);
      expect(one.text, readId3Text(p), reason: p);
      expect(one.url, findTagUrl(p), reason: p);
    }
    expect(readTagsAndUrl(paths[0]).url, 'https://youtu.be/abc');
    expect(readTagsAndUrl(paths[2]).url, 'https://example.com/tres');
  });

  test('Agrupación: compilados, álbumes dobles, nombres repetidos y colaboraciones', () {
    final all = <Track>[
      // Compilado CON "artista del álbum": varios artistas, un disco.
      for (final (i, ar) in ['Skrillex', 'Excision', 'Subtronics'].indexed)
        _scan(_write('Music/Dubstep Hits/$i.mp3',
            _mp3({'TIT2': 'Tema $i', 'TPE1': ar, 'TPE2': 'Varios artistas', 'TALB': 'Dubstep Hits 2024', 'TRCK': '${i + 1}'}, seed: i))),
      // Compilado SIN "artista del álbum", todo en una carpeta.
      for (final (i, ar) in ['Miranda!', 'Babasónicos', 'Los Pericos'].indexed)
        _scan(_write('Music/Rock Nacional/$i.mp3', _mp3({'TIT2': 'Canción $i', 'TPE1': ar, 'TALB': 'Rock Nacional Vol 1'}, seed: 10 + i))),
      // Álbum doble en CD1/CD2 con "(Disc N)" en el nombre.
      _scan(_write('Music/Pink Floyd/The Wall/CD1/01.mp3',
          _mp3({'TIT2': 'In the Flesh?', 'TPE1': 'Pink Floyd', 'TALB': 'The Wall (Disc 1)', 'TRCK': '1', 'TPOS': '1'}, seed: 20))),
      _scan(_write('Music/Pink Floyd/The Wall/CD2/01.mp3',
          _mp3({'TIT2': 'Hey You', 'TPE1': 'Pink Floyd', 'TALB': 'The Wall (Disc 2)', 'TRCK': '1', 'TPOS': '2'}, seed: 21))),
      // Dos discos DISTINTOS que se llaman igual.
      _scan(_write('Music/Queen/Greatest Hits/01.mp3', _mp3({'TIT2': 'Bohemian Rhapsody', 'TPE1': 'Queen', 'TALB': 'Greatest Hits'}, seed: 30))),
      _scan(_write('Music/Queen/Greatest Hits/02.mp3', _mp3({'TIT2': 'Somebody to Love', 'TPE1': 'Queen', 'TALB': 'Greatest Hits'}, seed: 31))),
      _scan(_write('Music/ABBA/Greatest Hits/01.mp3', _mp3({'TIT2': 'Dancing Queen', 'TPE1': 'ABBA', 'TALB': 'Greatest Hits'}, seed: 32))),
      // Colaboración dentro del disco de un artista (con artista del álbum).
      _scan(_write('Music/Queen/Hot Space/01.mp3',
          _mp3({'TIT2': 'Under Pressure', 'TPE1': 'Queen & David Bowie', 'TPE2': 'Queen', 'TALB': 'Hot Space'}, seed: 33))),
      _scan(_write('Music/Queen/Hot Space/02.mp3', _mp3({'TIT2': 'Staying Power', 'TPE1': 'Queen', 'TALB': 'Hot Space'}, seed: 34))),
      // Mismo artista escrito distinto.
      _scan(_write('Music/Bowie/01.mp3', _mp3({'TIT2': 'Heroes', 'TPE1': 'david bowie', 'TALB': '"Heroes"'}, seed: 35))),
    ];

    assignAlbumGroups(all);
    final albums = <String, List<Track>>{};
    for (final t in all) {
      albums.putIfAbsent(t.albumKey, () => []).add(t);
    }
    List<List<Track>> groupsNamed(String album) => [for (final g in albums.values) if (g.first.album.startsWith(album)) g];
    Set<String> titlesOf(String album) => {for (final g in groupsNamed(album)) for (final t in g) t.title};

    expect(groupsNamed('Dubstep Hits').length, 1);
    expect(titlesOf('Dubstep Hits').length, 3);
    expect(groupsNamed('Rock Nacional').length, 1, reason: 'compilado sin artista del álbum en una carpeta');
    expect(groupsNamed('Rock Nacional').single.length, 3);
    expect(groupsNamed('The Wall').length, 1, reason: 'álbum doble en CD1/CD2');
    expect(groupsNamed('The Wall').single.length, 2);
    expect(groupsNamed('Greatest Hits').length, 2, reason: 'Queen y ABBA no se mezclan');
    final gh = groupsNamed('Greatest Hits').map((g) => {for (final t in g) t.artist}).toSet();
    expect(gh, {
      {'Queen'},
      {'ABBA'}
    });
    expect(groupsNamed('Hot Space').length, 1, reason: 'la colaboración sigue en su disco');
    expect(albums.length, 7);

    // Artistas: la colaboración cuenta para los dos; "david bowie" = "David Bowie".
    final known = {for (final t in all) looseKey(t.artist)};
    final artists = <String, Set<String>>{};
    for (final t in all) {
      for (final n in splitArtists(t.artist, known: known)) {
        artists.putIfAbsent(looseKey(n), () => {}).add(t.title);
      }
    }
    expect(artists[looseKey('David Bowie')], {'Under Pressure', 'Heroes'});
    expect(artists[looseKey('Queen')], containsAll(['Bohemian Rhapsody', 'Under Pressure', 'Staying Power']));
    expect(artists[looseKey('Skrillex')], {'Tema 0'});
  });

  test('Compilado suelto en Descargas sin "artista del álbum": sigue siendo UN álbum', () {
    final all = [
      _scan(_write('Download/a.mp3', _mp3({'TIT2': 'A', 'TPE1': 'Miranda!', 'TALB': 'Rock Songs'}, seed: 40))),
      _scan(_write('Download/b.mp3', _mp3({'TIT2': 'B', 'TPE1': 'Babasónicos', 'TALB': 'Rock Songs'}, seed: 41))),
    ];
    assignAlbumGroups(all);
    expect(all[0].albumKey, all[1].albumKey);
  });

  test('AÑO: manda el que uno escribe, no el "año original" (remaster de Queen)', () {
    // ID3v2.3: Tag Scanner escribe TYER. El archivo trae además TORY = 1975.
    final a = _scan(_write('Music/Queen/Remaster/01.mp3', _mp3({
      'TIT2': 'Bohemian Rhapsody (Remastered 2011)',
      'TPE1': 'Queen',
      'TALB': 'A Night at the Opera',
      'TYER': '2000',
      'TORY': '1975',
    })));
    expect(a.year, 2000);
    expect(a.extra[Tag.originalYear], '1975');
    // ID3v2.4: TDRC (fecha completa) y TDOR.
    final b = _scan(_write('Music/Queen/Remaster/02.mp3', _mp3({
      'TIT2': 'Love of My Life',
      'TPE1': 'Queen',
      'TDRC': '2000-06-01',
      'TDOR': '1975-11-21',
    }, ver: 4, enc: Enc.utf8)));
    expect(b.year, 2000);
    expect(b.extra[Tag.originalYear], '1975');
    // FLAC: DATE y ORIGINALDATE.
    final c = _scan(_write('Music/Queen/Remaster/03.flac', _flac({'TITLE': 'You\'re My Best Friend', 'DATE': '2000', 'ORIGINALDATE': '1975'})));
    expect(c.year, 2000);
    expect(c.extra[Tag.originalYear], '1975');
    // Si SOLO hay año original, se usa ese.
    final d = _scan(_write('Music/Queen/Remaster/04.mp3', _mp3({'TIT2': 'Solo original', 'TORY': '1975'})));
    expect(d.year, 1975);
  });

  test('MP3: todos los campos que edita Tag Scanner', () {
    final t = _scan(_write('Music/Completo/01.mp3', [
      ..._id3(3, [
        _frame('TIT2', 'Tema'),
        _frame('TPE1', 'Artista'),
        _frame('TPE2', 'Artista del Álbum'),
        _frame('TALB', 'Disco'),
        _frame('TRCK', '3/12'),
        _frame('TPOS', '1/2'),
        _frame('TYER', '2000'),
        _frame('TCON', 'Rock'),
        _frame('TCOM', 'Compositora'),
        _frame('TEXT', 'Letrista'),
        _frame('TPE3', 'Director'),
        _frame('TPE4', 'Remixador'),
        _frame('TOPE', 'Artista Original'),
        _frame('TPUB', 'Sello'),
        _frame('TCOP', '© 2000 Sello'),
        _frame('TIT1', 'Grupo'),
        _frame('TIT3', 'Versión en vivo'),
        _frame('TBPM', '128'),
        _frame('TKEY', 'Am'),
        _frame('TCMP', '1'),
        _frame('TENC', 'Tag Scanner'),
        _langFrame('COMM', 'Lo escuché en YouTube'),
        _langFrame('COMM', 'datos técnicos', desc: 'iTunNORM'),
        _langFrame('USLT', 'Primer renglón\nSegundo renglón'),
        _popm(196),
      ]),
      ..._filler(120000, 50),
    ]));
    expect([t.title, t.artist, t.albumArtist, t.album, t.trackNo, t.discNo, t.year, t.genre],
        ['Tema', 'Artista', 'Artista del Álbum', 'Disco', 3, 1, 2000, 'Rock']);
    expect(t.extra, {
      Tag.trackTotal: '12',
      Tag.discTotal: '2',
      Tag.composer: 'Compositora',
      Tag.lyricist: 'Letrista',
      Tag.conductor: 'Director',
      Tag.remixer: 'Remixador',
      Tag.originalArtist: 'Artista Original',
      Tag.publisher: 'Sello',
      Tag.copyright: '© 2000 Sello',
      Tag.grouping: 'Grupo',
      Tag.subtitle: 'Versión en vivo',
      Tag.bpm: '128',
      Tag.key: 'Am',
      Tag.compilation: '1',
      Tag.encodedBy: 'Tag Scanner',
      Tag.comment: 'Lo escuché en YouTube',
      Tag.rating: '4',
    });
    expect(readEmbeddedLyricsTag(t.path), 'Primer renglón\nSegundo renglón');
  });

  test('FLAC: campos extra, número de pista raro y letra UNSYNCEDLYRICS', () {
    final t = _scan(_write('Music/Flac/01.flac', _flac({
      'TITLE': 'Tema',
      'ARTIST': 'Artista',
      'ALBUM ARTIST': 'Varios',
      'ALBUM': 'Disco',
      'TRACKNUMBER': 'A1',
      'TOTALTRACKS': '10',
      'DISCNUMBER': '2/3',
      'YEAR': '2005',
      'GENRE': 'Jazz',
      'COMPOSER': 'Compositor',
      'COMMENT': 'Un comentario',
      'ORGANIZATION': 'Sello',
      'BPM': '90',
      'RATING': '80',
      'COMPILATION': '1',
      'UNSYNCEDLYRICS': 'La letra',
    })));
    expect([t.title, t.artist, t.albumArtist, t.album, t.trackNo, t.discNo, t.year, t.genre],
        ['Tema', 'Artista', 'Varios', 'Disco', 1, 2, 2005, 'Jazz']);
    expect(t.extra[Tag.trackTotal], '10');
    expect(t.extra[Tag.discTotal], '3');
    expect(t.extra[Tag.composer], 'Compositor');
    expect(t.extra[Tag.comment], 'Un comentario');
    expect(t.extra[Tag.publisher], 'Sello');
    expect(t.extra[Tag.bpm], '90');
    expect(t.extra[Tag.rating], '4');
    expect(t.extra[Tag.compilation], '1');
    expect(readEmbeddedLyricsTag(t.path), 'La letra');
  });

  test('M4A: artista del álbum, género numérico, compositor y campos libres', () {
    final t = _scan(_write('Music/M4A/01.m4a', _m4a([
      _m4aText('©nam', 'Tema M4A'),
      _m4aText('©ART', 'Artista'),
      _m4aText('aART', 'Artista del Álbum'),
      _m4aText('©alb', 'Disco M4A'),
      _m4aText('©day', '2000-01-01T08:00:00Z'),
      _atom('trkn', _dataAtom(0, [0, 0, 0, 4, 0, 9, 0, 0])),
      _atom('disk', _dataAtom(0, [0, 0, 0, 1, 0, 2])),
      _atom('gnre', _dataAtom(0, [0, 18])), // 18 - 1 = 17 = Rock
      _m4aText('©wrt', 'Compositor'),
      _m4aText('©cmt', 'Comentario'),
      _atom('cpil', _dataAtom(21, [1])),
      _atom('tmpo', _dataAtom(21, [0, 120])),
      _atom('----', [..._atom('mean', [0, 0, 0, 0, ...'com.apple.iTunes'.codeUnits]), ..._atom('name', [0, 0, 0, 0, ...'LABEL'.codeUnits]), ..._dataAtom(1, utf8.encode('Sello'))]),
    ])));
    expect([t.title, t.artist, t.albumArtist, t.album, t.trackNo, t.discNo, t.year],
        ['Tema M4A', 'Artista', 'Artista del Álbum', 'Disco M4A', 4, 1, 2000]);
    expect(genresOf(t.genre), ['Rock']);
    expect(t.extra[Tag.trackTotal], '9');
    expect(t.extra[Tag.composer], 'Compositor');
    expect(t.extra[Tag.comment], 'Comentario');
    expect(t.extra[Tag.compilation], '1');
    expect(t.extra[Tag.bpm], '120');
    expect(t.extra[Tag.publisher], 'Sello');
  });

  test('MP3 viejo sólo con ID3v1', () {
    final t = _scan(_write('Music/Viejos/v1.mp3', [
      ..._filler(120000, 60),
      ..._id3v1(title: 'Titulo v1', artist: 'Artista v1', album: 'Album v1', year: '1998', track: 7, genre: 17),
    ]));
    expect([t.title, t.artist, t.album, t.year, t.trackNo], ['Titulo v1', 'Artista v1', 'Album v1', 1998, 7]);
    expect(genresOf(t.genre), ['Rock']);
  });

  test('WavPack con APEv2 y WAV con INFO', () {
    final wv = _scan(_write('Music/WV/01.wv', [
      ..._filler(60000, 70),
      ..._apeTag({'Title': 'Tema WV', 'Artist': 'Artista', 'Album': 'Disco', 'Year': '2000', 'Track': '2/8', 'Composer': 'Compositor', 'Comment': 'Hola'}),
    ]));
    expect([wv.title, wv.artist, wv.album, wv.year, wv.trackNo], ['Tema WV', 'Artista', 'Disco', 2000, 2]);
    expect(wv.extra[Tag.composer], 'Compositor');
    expect(wv.extra[Tag.comment], 'Hola');
    expect(wv.extra[Tag.trackTotal], '8');

    final wav = _scan(_write('Music/WAV/01.wav', _wav({'INAM': 'Tema WAV', 'IART': 'Artista', 'IPRD': 'Disco', 'ICRD': '2001-02-03', 'ICMT': 'Grabado en casa'})));
    expect([wav.title, wav.artist, wav.album, wav.year], ['Tema WAV', 'Artista', 'Disco', 2001]);
    expect(wav.extra[Tag.comment], 'Grabado en casa');
  });

  test('La información extra sobrevive a la caché (JSON ida y vuelta)', () {
    final t = _scan(_write('Music/Cache/01.mp3', _mp3({'TIT2': 'X', 'TCOM': 'Compositor', 'TYER': '2000', 'TORY': '1975'})));
    final back = Track.fromJson(jsonDecode(jsonEncode(t.toJson())) as Map<String, dynamic>);
    expect(back.extra, t.extra);
    expect(back.year, 2000);
  });

  test('FLAC con una etiqueta ID3 adelante: se leen las dos', () {
    final t = _scan(_write('Music/Flac/id3.flac', [
      ..._id3(3, [_frame('TIT2', 'Título ID3')]),
      ..._flac({'TITLE': 'Título FLAC', 'ARTIST': 'Artista FLAC', 'ALBUM': 'Disco FLAC', 'DATE': '2004'}),
    ]));
    expect(t.title, 'Título ID3'); // la ID3 manda
    expect([t.artist, t.album, t.year], ['Artista FLAC', 'Disco FLAC', 2004]); // el resto, del FLAC
  });
}
