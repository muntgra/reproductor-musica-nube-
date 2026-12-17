// PRUEBAS DEL ESCÁNER (biblioteca y carátulas)
// Se ejecutan solas en cada compilación (GitHub Actions → "flutter test").
// Arman archivos de mentira en una carpeta temporal y comprueban que la app
// encuentra la carátula por cada uno de sus caminos de respaldo.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:reproductor/services/scanner.dart';

late Directory tmp;
late Directory covers;

/// Imagen con "ruido" de colores: no se comprime a casi nada (pesa > 4 KB).
img.Image _picture(int seed) {
  final im = img.Image(width: 160, height: 160);
  var x = seed;
  for (final p in im) {
    x = (x * 1103515245 + 12345) & 0x7fffffff;
    p.setRgb(x & 0xff, (x >> 8) & 0xff, (x >> 16) & 0xff);
  }
  return im;
}

/// Relleno que imita audio sin contener nunca el byte 0xFF (no forma firmas falsas).
Uint8List _filler(int n, int seed) => Uint8List.fromList(List.generate(n, (i) => (i * 7 + seed) % 200));

String _write(String rel, List<int> bytes) {
  final f = File('${tmp.path}/$rel')..createSync(recursive: true);
  f.writeAsBytesSync(bytes);
  return f.path;
}

Map<String, dynamic> _parse(String path) {
  final st = File(path).statSync();
  return parseBatch([
    [path, st.size, st.modified.millisecondsSinceEpoch]
  ], covers.path)
      .single;
}

void main() {
  test('Canciones sueltas: entran aunque su carpeta no esté en la biblioteca (y las que no existen se saltean)', () {
    final dir = Directory.systemTemp.createTempSync('sueltas');
    try {
      final enorme = Directory('${dir.path}/enorme')..createSync();
      final elegida = File('${enorme.path}/elegida.mp3')..writeAsBytesSync(List.filled(3000, 0)); // chica: igual entra
      File('${enorme.path}/otra.mp3').writeAsBytesSync(List.filled(200 * 1024, 0));
      File('${enorme.path}/notas.txt').writeAsStringSync('x');
      final r = listAudioFiles(const [], files: [elegida.path, '${enorme.path}/notas.txt', '${enorme.path}/no-existe.mp3', elegida.path]);
      expect(r.map((f) => f[0]), [elegida.path]); // ni la otra de la carpeta, ni repetida
      // junto con una carpeta que ya la incluye, no se duplica
      final todo = listAudioFiles([enorme.path], files: [elegida.path]);
      expect(todo.where((f) => f[0] == elegida.path).length, 1);
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test('MP3 de un compilado: el artista es la banda, no el "artista del álbum"', () {
    final r = _parse(_write('Compilado/hola.mp3', [
      ..._id3([
        _txt('TIT2', 'Hola'),
        _txt('TPE1', 'Miranda!'),
        _txt('TPE2', 'Rock Songs'),
        _txt('TALB', 'Rock Songs'),
      ]),
      ..._filler(200000, 3),
    ]));
    expect(r['t'], 'Hola');
    expect(r['a'], 'Miranda!');
    expect(r['al'], 'Rock Songs');
  });

  test('Etiquetas en otros idiomas: japonés en UTF-8 aunque diga Latin-1, y emojis', () {
    final r = _parse(_write('Japones/yoru.mp3', [
      ..._id3([
        [...'TIT2'.codeUnits, ..._u32(1 + utf8.encode('夜に駆ける').length), 0, 0, 0, ...utf8.encode('夜に駆ける')],
        _txt('TPE1', 'YOASOBI 🔥'),
      ]),
      ..._filler(200000, 4),
    ]));
    expect(r['t'], '夜に駆ける');
    expect(r['a'], 'YOASOBI 🔥');
  });

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('musica_test_');
    covers = Directory('${tmp.path}/covers')..createSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('WMA/APE sin etiquetas legibles: encuentra el JPEG incrustado y lo extrae entero', () {
    final jpg = img.encodeJpg(_picture(1), quality: 90);
    final path = _write('Album/01 tema.wma', [..._filler(60000, 1), ...jpg, ..._filler(300000, 2)]);
    final r = _parse(path);
    expect(r['c'], isNotNull, reason: 'debería haber carátula');
    expect(File(r['c'] as String).readAsBytesSync(), equals(jpg));
  });

  test('Imagen al FINAL de un archivo grande (etiqueta APE): la encuentra en la cola', () {
    final png = img.encodePng(_picture(2));
    final path = _write('Album/02 largo.ape', [..._filler(13 << 20, 3), ...png, ..._filler(200, 4)]);
    final r = _parse(path);
    expect(r['c'], isNotNull);
    expect(File(r['c'] as String).readAsBytesSync(), equals(png));
  });

  test('OGG/Opus con METADATA_BLOCK_PICTURE (base64)', () {
    final jpg = img.encodeJpg(_picture(3), quality: 85);
    final mime = ascii.encode('image/jpeg');
    final b = BytesBuilder()
      ..add(_u32(3)) // portada frontal
      ..add(_u32(mime.length))
      ..add(mime)
      ..add(_u32(0)) // sin descripción
      ..add(_u32(160))
      ..add(_u32(160))
      ..add(_u32(24))
      ..add(_u32(0))
      ..add(_u32(jpg.length))
      ..add(jpg);
    final comment = ascii.encode('METADATA_BLOCK_PICTURE=${base64.encode(b.toBytes())}');
    final path = _write('Album/03 tema.opus', [
      ...ascii.encode('OggS'),
      ...List.filled(40, 0),
      ...comment,
      0x01,
      ..._filler(120000, 5),
    ]);
    final r = _parse(path);
    expect(r['c'], isNotNull);
    expect(File(r['c'] as String).readAsBytesSync(), equals(jpg));
  });

  test('Sin imagen en el archivo: usa la imagen de la carpeta (Folder.jpg antes que otras)', () {
    _write('Disco/otra.png', img.encodePng(_picture(4)));
    final cover = _write('Disco/Folder.JPG', img.encodeJpg(_picture(5)));
    final path = _write('Disco/01 tema.mp3', _filler(200000, 6));
    final r = _parse(path);
    expect(r['c'], cover);
  });

  test('Sin imagen en ningún lado: no inventa carátula; título y álbum salen del archivo y la carpeta', () {
    final path = _write('Mi Disco/05 - Canción.flac', _filler(200000, 7));
    final r = _parse(path);
    expect(r['c'], isNull);
    expect(r['t'], '05 - Canción');
    expect(r['al'], 'Mi Disco');
    expect(r['a'], 'Artista desconocido');
  });

  test('Descargas con una foto cualquiera: NO la usa como carátula', () {
    _write('Download/foto vacaciones.jpg', img.encodeJpg(_picture(8)));
    final r = _parse(_write('Download/tema suelto.mp3', _filler(200000, 12)));
    expect(r['c'], isNull);
    expect(r['af'], 1); // álbum tomado de la carpeta: no comparte carátula
  });

  test('Carátulas distintas del mismo tamaño no se confunden', () {
    final a = List<int>.generate(300000, (i) => (i * 7) & 255);
    final b = List<int>.of(a)..[150001] ^= 0x55;
    final ra = _parse(_write('Y/a.wma', [..._filler(50000, 13), 0xFF, 0xD8, 0xFF, 0xE0, ...a, 0xFF, 0xD9, ..._filler(1000, 1)]));
    final rb = _parse(_write('Y/b.wma', [..._filler(50000, 13), 0xFF, 0xD8, 0xFF, 0xE0, ...b, 0xFF, 0xD9, ..._filler(1000, 1)]));
    if (ra['c'] != null && rb['c'] != null) expect(ra['c'], isNot(rb['c']));
  });

  test('La misma imagen en varias canciones se guarda una sola vez', () {
    final jpg = img.encodeJpg(_picture(6));
    final a = _parse(_write('X/a.wma', [..._filler(50000, 8), ...jpg, ..._filler(150000, 9)]));
    final b = _parse(_write('X/b.wma', [..._filler(70000, 10), ...jpg, ..._filler(150000, 11)]));
    expect(a['c'], b['c']);
    expect(covers.listSync().length, 1);
  });

  test('WMA: lee título, artista, álbum, pista, año y la carátula WM/Picture', () {
    final jpg = img.encodeJpg(_picture(7));
    final title = _w('Nothing Else Matters'), author = _w('Metallica');
    final content = [..._le16(title.length), ..._le16(author.length), ..._le16(0), ..._le16(0), ..._le16(0), ...title, ...author];
    List<int> entry(String name, int type, List<int> v) => [..._le16(_w(name).length), ..._w(name), ..._le16(type), ..._le16(v.length), ...v];
    final pic = [3, ..._le32(jpg.length), ..._w('image/jpeg'), ..._w(''), ...jpg];
    final entries = [
      ...entry('WM/AlbumTitle', 0, _w('Metallica (Black Album)')),
      ...entry('WM/AlbumArtist', 0, _w('Metallica')),
      ...entry('WM/TrackNumber', 3, _le32(8)),
      ...entry('WM/Year', 0, _w('1991')),
      ...entry('WM/Picture', 1, pic),
    ];
    const hdr = [0x30, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11, 0xA6, 0xD9, 0x00, 0xAA, 0x00, 0x62, 0xCE, 0x6C];
    const cd = [0x33, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11, 0xA6, 0xD9, 0x00, 0xAA, 0x00, 0x62, 0xCE, 0x6C];
    const ecd = [0x40, 0xA4, 0xD0, 0xD2, 0x07, 0xE3, 0xD2, 0x11, 0x97, 0xF0, 0x00, 0xA0, 0xC9, 0x5E, 0xA8, 0x50];
    final o1 = [...cd, ..._le64(24 + content.length), ...content];
    final ecdData = [..._le16(5), ...entries];
    final o2 = [...ecd, ..._le64(24 + ecdData.length), ...ecdData];
    final header = [...hdr, ..._le64(30 + o1.length + o2.length), ..._le32(2), 1, 2, ...o1, ...o2];
    final r = _parse(_write('Metallica/08 - Nothing Else Matters.wma', [...header, ..._filler(300000, 12)]));
    expect(r['t'], 'Nothing Else Matters');
    expect(r['a'], 'Metallica');
    expect(r['al'], 'Metallica (Black Album)');
    expect(r['n'], 8);
    expect(r['y'], 1991);
    expect(File(r['c'] as String).readAsBytesSync(), equals(jpg));
  });

  test('APEv2 (.ape / .wv / .mpc): etiquetas y "Cover Art (Front)"', () {
    final png = img.encodePng(_picture(8));
    List<int> item(String key, List<int> v, {bool binary = false}) =>
        [..._le32(v.length), ..._le32(binary ? 2 : 0), ...ascii.encode(key), 0, ...v];
    final items = [
      ...item('Title', utf8.encode('Fade to Black')),
      ...item('Artist', utf8.encode('Metallica')),
      ...item('Album', utf8.encode('Ride the Lightning')),
      ...item('Track', utf8.encode('4/8')),
      ...item('Cover Art (Front)', [...ascii.encode('cover.png'), 0, ...png], binary: true),
    ];
    final footer = [...ascii.encode('APETAGEX'), ..._le32(2000), ..._le32(items.length + 32), ..._le32(5), ..._le32(0), ...List.filled(8, 0)];
    final r = _parse(_write('Ride/04.ape', [..._filler(250000, 13), ...items, ...footer]));
    expect(r['t'], 'Fade to Black');
    expect(r['a'], 'Metallica');
    expect(r['al'], 'Ride the Lightning');
    expect(r['n'], 4);
    expect(File(r['c'] as String).readAsBytesSync(), equals(png));
  });

  test('WAV con bloque INFO: título, artista y álbum', () {
    List<int> sub(String id, String v) {
      final b = [...latin1.encode(v), 0];
      if (b.length.isOdd) b.add(0);
      return [...ascii.encode(id), ..._le32(b.length), ...b];
    }

    final info = [...ascii.encode('INFO'), ...sub('INAM', 'One'), ...sub('IART', 'Metallica'), ...sub('IPRD', 'And Justice for All')];
    final fmt = [...ascii.encode('fmt '), ..._le32(16), ..._le16(1), ..._le16(2), ..._le32(44100), ..._le32(176400), ..._le16(4), ..._le16(16)];
    final data = _filler(200000, 14);
    final body = [...ascii.encode('WAVE'), ...fmt, ...ascii.encode('LIST'), ..._le32(info.length), ...info, ...ascii.encode('data'), ..._le32(data.length), ...data];
    final r = _parse(_write('Justice/one.wav', [...ascii.encode('RIFF'), ..._le32(body.length), ...body]));
    expect(r['t'], 'One');
    expect(r['a'], 'Metallica');
    expect(r['al'], 'And Justice for All');
  });

  test('Búsqueda de archivos: formatos en mayúsculas, ignora ocultos, Android/data y archivos chicos; '
      'sí encuentra las notas de voz de WhatsApp (en Android/media, aunque sean chicas)', () {
    _write('Musica/A.MP3', _filler(150000, 1));
    _write('Musica/b.flac', _filler(150000, 2));
    _write('Musica/tono.ogg', _filler(20000, 3)); // tono de notificación: se ignora
    _write('Musica/.oculta/c.mp3', _filler(150000, 4));
    _write('Android/data/com.algo/d.mp3', _filler(150000, 5)); // datos internos de otra app: se ignora
    _write('Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Voice Notes/202649/PTT-20261203-WA0001.opus',
        _filler(9000, 7)); // nota de voz chiquita: SÍ
    _write('Android/media/com.algo/Notifications/ding.ogg', _filler(9000, 8)); // sonido chico: no
    _write('Musica/foto.jpg', _filler(150000, 6));
    _write('Recordings/Grabación 001.m4a', _filler(150000, 9)); // grabación: sólo con "audios" activado
    Set<String> names(bool personal) => listAudioFiles([tmp.path], personal: personal)
        .map((f) => (f[0] as String).replaceAll('\\', '/').split('/').last)
        .toSet();
    // De fábrica: SÓLO MÚSICA (ni WhatsApp ni grabaciones).
    expect(names(false), {'A.MP3', 'b.flac'});
    // Con "Incluir audios de WhatsApp y grabaciones" activado.
    expect(names(true), {'A.MP3', 'b.flac', 'PTT-20261203-WA0001.opus', 'Grabación 001.m4a'});
  });
}

List<int> _u32(int v) => [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255];
List<int> _le16(int v) => [v & 255, (v >> 8) & 255];
List<int> _le32(int v) => [v & 255, (v >> 8) & 255, (v >> 16) & 255, (v >> 24) & 255];
List<int> _le64(int v) => [..._le32(v), 0, 0, 0, 0];
List<int> _w(String s) => [for (final c in s.codeUnits) ..._le16(c), 0, 0]; // UTF-16LE terminado en 0

/// Marco de texto ID3v2.3 en UTF-16 con BOM (como lo guarda Tag Scanner).
List<int> _txt(String id, String text) {
  final body = [1, 0xFF, 0xFE, for (final c in text.codeUnits) ..._le16(c)];
  return [...id.codeUnits, ..._u32(body.length), 0, 0, ...body];
}

/// Etiqueta ID3v2.3 completa con los marcos dados.
List<int> _id3(List<List<int>> frames) {
  final body = [for (final f in frames) ...f];
  final n = body.length;
  return [...'ID3'.codeUnits, 3, 0, 0, (n >> 21) & 127, (n >> 14) & 127, (n >> 7) & 127, n & 127, ...body];
}
