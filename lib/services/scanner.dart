// ESCÁNER DE LA BIBLIOTECA
//
// Todo lo de este archivo corre en hilos aparte (Isolate.run) para que la
// interfaz no se trabe aunque haya miles de canciones. Por eso son funciones
// sueltas que reciben y devuelven datos simples (String, int, Map, List).
//
// Flujo (lo orquesta services/library.dart):
//   1. listAudioFiles(): recorre las carpetas elegidas y junta los archivos de
//      audio con su tamaño y fecha de modificación.
//   2. La biblioteca compara contra la caché: lo que no cambió se reutiliza.
//   3. parseBatch(): lee etiquetas y carátula SOLO de lo nuevo o modificado, en
//      tandas, para poder mostrar el progreso.
//
// CARÁTULAS ("banner" del álbum) — se prueban en este orden hasta encontrar una:
//   a) la imagen incrustada que informa el lector de etiquetas (ID3 APIC en MP3,
//      bloque PICTURE en FLAC, "covr" en M4A, etc.);
//   b) OGG/Opus: el campo METADATA_BLOCK_PICTURE (imagen en base64);
//   c) búsqueda directa de una imagen JPEG o PNG dentro del archivo (principio y
//      final). Cubre formatos que el lector no entiende: WMA, APE, WavPack, WAV
//      con ID3, MPC... y archivos con etiquetas dañadas;
//   d) una imagen suelta en la carpeta del álbum: cover / folder / front /
//      AlbumArt... (.jpg, .jpeg, .png, .webp, .bmp) o, si hay una sola imagen, esa.
// Cada imagen distinta se guarda UNA vez en la caché (nombre = huella del
// contenido): canciones con la misma carátula la comparten y canciones de un
// mismo álbum con carátulas distintas conservan cada una la suya.
// Además, Library completa con la carátula del álbum las canciones que no traen.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import 'audio_kind.dart';
import 'tag_url.dart';

/// Formatos que se buscan. El motor (libmpv/FFmpeg) puede reproducirlos todos.
const audioExtensions = <String>{
  'mp3', 'mp2', 'flac', 'alac', 'm4a', 'm4b', 'aac', 'ogg', 'oga', 'opus',
  'wav', 'wave', 'wma', 'ape', 'aiff', 'aif', 'aifc', 'wv', 'mka', 'dsf',
  'dff', 'mpc', 'tta', 'caf', 'ac3', 'dts', 'amr', 'spx', 'webm', 'weba',
};

/// Archivos más chicos que esto se ignoran: son tonos de notificación,
/// sonidos de sistema o notas de voz, no canciones.
const _minBytes = 100 * 1024;

/// Recorre [roots] y devuelve `[ruta, tamaño, fechaModificaciónMs]` por archivo.
/// Ignora carpetas ocultas y la carpeta de sistema "Android" en la raíz del
/// almacenamiento. Las carpetas sin permiso se saltean sin cortar el escaneo.
///
/// Con [personal] en false (lo de fábrica) se busca SÓLO MÚSICA: no se entra
/// a "Android/media" (WhatsApp, Telegram…) y se saltean las notas de voz,
/// audios de WhatsApp y grabaciones que estén en cualquier otra carpeta.
///
/// [files]: canciones sueltas elegidas una por una. Entran SIEMPRE (sin el
/// filtro de tamaño ni el de audios personales: el usuario las eligió a
/// propósito); las que ya no existen se saltean.
List<List<Object>> listAudioFiles(List<String> roots, {bool personal = false, List<String> files = const []}) {
  final out = <List<Object>>[];
  final seen = <String>{};

  void walk(Directory dir, int depth) {
    List<FileSystemEntity> items;
    try {
      items = dir.listSync(followLinks: false);
    } catch (_) {
      return;
    }
    for (final e in items) {
      final name = e.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '';
      if (name.startsWith('.')) continue;
      if (e is Directory) {
        // Carpeta de sistema "Android": sólo se entra a "Android/media", donde
        // WhatsApp y Telegram guardan los audios (desde Android 11). Lo demás
        // (data, obb) son archivos internos de otras apps.
        if (depth == 0 && name == 'Android') {
          final media = Directory('${e.path}${Platform.pathSeparator}media');
          if (personal && media.existsSync()) walk(media, 2);
          continue;
        }
        if (name == r'$RECYCLE.BIN' || name == 'System Volume Information') continue;
        walk(e, depth + 1);
      } else if (e is File) {
        final dot = name.lastIndexOf('.');
        if (dot < 0) continue;
        if (!audioExtensions.contains(name.substring(dot + 1).toLowerCase())) continue;
        try {
          final st = e.statSync();
          // Archivos chicos: tonos y sonidos del sistema, salvo que sean
          // notas de voz / audios de WhatsApp (que suelen pesar pocos KB).
          if (!personal) {
            if (st.size < _minBytes || isPersonalAudio(e.path)) continue;
          } else if (st.size < _minBytes && (st.size < 2048 || !isPersonalAudio(e.path))) {
            continue;
          }
          if (!seen.add(e.path)) continue;
          out.add([e.path, st.size, st.modified.millisecondsSinceEpoch]);
        } catch (_) {}
      }
    }
  }

  for (final r in roots) {
    final d = Directory(r);
    if (d.existsSync()) walk(d, 0);
  }
  for (final path in files) {
    final dot = path.lastIndexOf('.');
    if (dot < 0 || !audioExtensions.contains(path.substring(dot + 1).toLowerCase())) continue;
    try {
      final f = File(path);
      if (!f.existsSync() || !seen.add(f.path)) continue;
      final st = f.statSync();
      out.add([f.path, st.size, st.modified.millisecondsSinceEpoch]);
    } catch (_) {}
  }
  return out;
}

/// Datos provisorios de un archivo (sin abrirlo): título = nombre del archivo,
/// álbum = carpeta. Sirven para mostrar TODAS las canciones al instante mientras
/// se leen las etiquetas, y como respaldo si un archivo no se puede leer.
Map<String, dynamic> basicTrackJson(List<Object> f) {
  final path = f[0] as String;
  final sep = path.lastIndexOf(RegExp(r'[/\\]'));
  final fileName = path.substring(sep + 1);
  final dot = fileName.lastIndexOf('.');
  final folderPath = sep > 0 ? path.substring(0, sep) : '';
  final folderName = folderPath.substring(folderPath.lastIndexOf(RegExp(r'[/\\]')) + 1);
  return {
    'p': path,
    't': dot > 0 ? fileName.substring(0, dot) : fileName,
    'a': 'Artista desconocido',
    'al': folderName.isEmpty ? 'Álbum desconocido' : folderName,
    'aa': 'Artista desconocido',
    's': f[1],
    'm': f[2],
    'x': 1,
    'af': 1,
  };
}

/// Formatos que pueden traer etiquetas ASF, INFO o APEv2 (las que lee
/// [_extraTags]). APEv2 también aparece en algunos MP3.
const _extraTagFormats = <String>{
  'wma', 'asf', 'wmv', 'wav', 'wave', 'ape', 'wv', 'mpc', 'tta', 'mp3', 'ofr', 'aac',
};

/// Formatos que el lector de etiquetas general no entiende (o entiende a
/// medias): para estos sí se busca la imagen "a mano" dentro del archivo.
const _rawFormats = <String>{
  'wma', 'asf', 'ape', 'wv', 'mpc', 'tta', 'dsf', 'dff', 'wav', 'wave', 'aif',
  'aiff', 'aifc', 'mka', 'webm', 'weba', 'caf', 'ac3', 'dts', 'amr', 'spx', 'alac',
};

/// Lee etiquetas de una tanda de archivos. Cada entrada de [batch] es
/// `[ruta, tamaño, fecha]`. Devuelve los mapas JSON de Track (ver Track.toJson).
/// Las carátulas se guardan una vez por álbum en [coversDir].
List<Map<String, dynamic>> parseBatch(List<List<Object>> batch, String coversDir) {
  return [for (final f in batch) _parseOne(f[0] as String, f[1] as int, f[2] as int, coversDir)];
}

Map<String, dynamic> _parseOne(String path, int size, int modified, String coversDir) {
  final sep = path.lastIndexOf(RegExp(r'[/\\]'));
  final fileName = path.substring(sep + 1);
  final dot = fileName.lastIndexOf('.');
  final folderPath = sep > 0 ? path.substring(0, sep) : '';
  final folderName = folderPath.substring(folderPath.lastIndexOf(RegExp(r'[/\\]')) + 1);

  // Valores por defecto si el archivo no tiene etiquetas (o no se pueden leer):
  // el título sale del nombre del archivo y el álbum de la carpeta.
  String title = dot > 0 ? fileName.substring(0, dot) : fileName;
  String artist = '';
  String album = '';
  String albumArtist = '';
  int? trackNo, discNo, year, durationMs;
  String? genre, coverPath;
  List<int>? cover;

  final ext = dot > 0 ? fileName.substring(dot + 1).toLowerCase() : '';

  // 1) LECTOR GENERAL: se usa para la DURACIÓN y la CARÁTULA, y sus etiquetas
  //    sólo como RESPALDO (tiene errores: ver el comienzo de la sección
  //    "Lector completo de etiquetas" en tag_url.dart).
  var readerOk = false;
  String? rTitle, rArtist, rAlbum, rAlbumArtist, rGenre;
  int? rTrack, rDisc, rYear;
  try {
    // Acceso dinámico a propósito: tolera diferencias entre versiones del lector
    // (si un campo no existe, simplemente queda vacío).
    final dynamic m = readMetadata(File(path), getImage: true);
    readerOk = m != null;
    rTitle = _str(() => m.title);
    rArtist = _str(() => m.artist);
    rAlbum = _str(() => m.album);
    rAlbumArtist = _str(() => m.albumArtist);
    rTrack = _int(() => m.trackNumber);
    rDisc = _int(() => m.discNumber);
    final y = _get(() => m.year);
    if (y is DateTime) rYear = y.year;
    if (y is int) rYear = y;
    final d = _get(() => m.duration);
    if (d is Duration && d.inMilliseconds > 0) durationMs = d.inMilliseconds;
    final g = _get(() => m.genres);
    // TODOS los géneros (antes sólo el primero: "Dubstep; Drum & Bass" quedaba en Dubstep).
    if (g is List && g.isNotEmpty) rGenre = g.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).join('; ');
    if (g is String && g.trim().isNotEmpty) rGenre = g.trim();
    final pics = _get(() => m.pictures);
    if (pics is List && pics.isNotEmpty) {
      // Si hay varias, se prefiere la portada frontal.
      Object? chosen;
      for (final pic in pics) {
        final type = _get(() => pic.pictureType)?.toString().toLowerCase() ?? '';
        if (type.contains('front') || type.contains('cover')) {
          chosen = pic;
          break;
        }
      }
      final dynamic src = chosen ?? pics.first;
      final b = _get(() => src.bytes);
      if (b is List<int> && _isImage(b)) cover = b;
    }
  } catch (_) {}

  // 2) LECTOR PROPIO (manda): ID3v2/ID3v1, Vorbis y MP4 en tag_url.dart; y
  //    acá abajo WMA (ASF), APEv2 (.ape, .wv, .mpc… y algunos MP3) e INFO de
  //    los WAV, sólo en los formatos que pueden traerlas.
  final tags = readAllTags(path);
  final extra = _extraTagFormats.contains(ext) ? _extraTags(path) : null;
  if (extra != null) {
    tags.fillFrom(extra.tags);
    if (cover == null && extra.cover != null && _isImage(extra.cover!)) cover = extra.cover;
  }
  int? pos(int? n) => n != null && n > 0 ? n : null;
  title = tags[Tag.title] ?? rTitle ?? title;
  artist = tags[Tag.artist] ?? rArtist ?? '';
  album = tags[Tag.album] ?? rAlbum ?? '';
  albumArtist = tags[Tag.albumArtist] ?? rAlbumArtist ?? '';
  trackNo = pos(tags.number(Tag.track)) ?? pos(rTrack);
  discNo = pos(tags.number(Tag.disc)) ?? pos(rDisc);
  // AÑO = el que uno escribe en el campo "Año". El "año original" sólo si no
  // hay otro (el lector general pone el original por encima: por eso va último).
  year = pos(tags.number(Tag.year)) ?? pos(tags.number(Tag.originalYear)) ?? pos(rYear);
  genre = tags[Tag.genre] ?? rGenre;
  final url = tags[Tag.url];
  // Resto de los campos (compositor, comentario, BPM, valoración…): se
  // guardan con la canción y se ven en "Información".
  final more = <String, String>{};
  for (final k in kExtraTagKeys) {
    final v = tags[k];
    if (v == null) continue;
    more[k] = v.length > 1000 ? '${v.substring(0, 1000)}…' : v;
  }

  // b) + c) Respaldo: buscar la imagen dentro del propio archivo. Es la parte
  // lenta (lee hasta 16 MB), así que solo se hace cuando tiene sentido: si el
  // lector general entendió el archivo y no trae imagen, es que no la tiene.
  if (cover == null) {
    if (!readerOk || _rawFormats.contains(ext)) {
      cover = _embeddedImageFallback(path);
    } else if (ext == 'ogg' || ext == 'oga' || ext == 'opus') {
      cover = _embeddedImageFallback(path, headOnly: 2 << 20);
    }
  }
  // d) Respaldo: imagen suelta en la carpeta del álbum.
  final folderImage = cover == null ? _folderImage(folderPath) : null;

  if (artist.isEmpty) artist = 'Artista desconocido';
  final albumFromFolder = album.isEmpty;
  if (album.isEmpty) album = folderName.isEmpty ? 'Álbum desconocido' : folderName;
  if (albumArtist.isEmpty) albumArtist = artist;

  if (cover != null) {
    final f = File('$coversDir${Platform.pathSeparator}${_imageKeyMemo(cover)}.img');
    try {
      if (!f.existsSync()) f.writeAsBytesSync(cover, flush: false);
      coverPath = f.path;
    } catch (_) {}
  } else if (folderImage != null) {
    coverPath = folderImage;
  }

  return {
    'p': path,
    't': title,
    'a': artist,
    'al': album,
    'aa': albumArtist,
    if (trackNo != null && trackNo > 0) 'n': trackNo,
    if (discNo != null && discNo > 0) 'd': discNo,
    if (year != null && year > 0) 'y': year,
    if (genre != null && genre.isNotEmpty) 'g': genre,
    if (durationMs != null) 'ms': durationMs,
    if (coverPath != null) 'c': coverPath,
    if (url != null) 'u': url,
    if (more.isNotEmpty) 'e': more,
    's': size,
    'm': modified,
    if (albumFromFolder) 'af': 1,
  };
}

// ── ETIQUETAS EXTRA: WMA (ASF), APEv2, WAV INFO ────────────────────────────

class _Tags {
  final TagSet tags = TagSet();
  List<int>? cover;
  bool get isEmpty => tags.isEmpty && cover == null;
}

_Tags? _extraTags(String path) {
  final ext = path.substring(path.lastIndexOf('.') + 1).toLowerCase();
  RandomAccessFile? raf;
  try {
    raf = File(path).openSync();
    final len = raf.lengthSync();
    _Tags? t;
    if (ext == 'wma' || ext == 'asf' || ext == 'wmv') {
      t = _asfTags(raf, len);
    } else if (ext == 'wav' || ext == 'wave') {
      t = _riffInfo(raf, len);
    }
    // APEv2 puede estar en .ape, .wv, .mpc, .tta y hasta en MP3: se prueba siempre.
    final ape = _apeTags(raf, len);
    if (t == null || t.isEmpty) return ape;
    if (ape != null) {
      t.tags.fillFrom(ape.tags);
      t.cover ??= ape.cover;
    }
    return t;
  } catch (_) {
    return null;
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

String? _clean(String? s) {
  if (s == null) return null;
  final v = s.replaceAll('\u0000', '').trim();
  return v.isEmpty ? null : v;
}

int? _num(String? s) => s == null ? null : int.tryParse(s.split('/').first.trim());

String _utf16le(List<int> b) {
  final units = <int>[];
  for (var i = 0; i + 1 < b.length; i += 2) {
    final u = b[i] | (b[i + 1] << 8);
    if (u == 0) break;
    units.add(u);
  }
  return String.fromCharCodes(units);
}

bool _guid(Uint8List d, int at, List<int> g) {
  if (at + 16 > d.length) return false;
  for (var i = 0; i < 16; i++) {
    if (d[at + i] != g[i]) return false;
  }
  return true;
}

const _asfHeader = [0x30, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11, 0xA6, 0xD9, 0x00, 0xAA, 0x00, 0x62, 0xCE, 0x6C];
const _asfContent = [0x33, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11, 0xA6, 0xD9, 0x00, 0xAA, 0x00, 0x62, 0xCE, 0x6C];
const _asfExtContent = [0x40, 0xA4, 0xD0, 0xD2, 0x07, 0xE3, 0xD2, 0x11, 0x97, 0xF0, 0x00, 0xA0, 0xC9, 0x5E, 0xA8, 0x50];

/// WMA: objetos "Content Description" (título, autor) y "Extended Content
/// Description" (WM/AlbumTitle, WM/AlbumArtist, WM/TrackNumber, WM/Year,
/// WM/Genre y WM/Picture con la carátula).
_Tags? _asfTags(RandomAccessFile raf, int len) {
  final head = raf.readSync(len < 30 ? len : 30);
  if (!_guid(head, 0, _asfHeader)) return null;
  final hd = ByteData.sublistView(head);
  final headerSize = hd.getUint64(16, Endian.little);
  if (headerSize > 64 << 20 || headerSize > len) return null;
  raf.setPositionSync(0);
  final d = raf.readSync(headerSize);
  final bd = ByteData.sublistView(d);
  final t = _Tags();
  int? trackFromZero;
  var o = 30;
  while (o + 24 <= d.length) {
    final size = bd.getUint64(o + 16, Endian.little);
    if (size < 24 || o + size > d.length) break;
    final data = o + 24;
    if (_guid(d, o, _asfContent)) {
      // Título, autor, copyright, descripción (y valoración, que no se usa).
      final l = [for (var i = 0; i < 5; i++) bd.getUint16(data + i * 2, Endian.little)];
      var p = data + 10;
      final fields = [Tag.title, Tag.artist, Tag.copyright, Tag.comment];
      for (var i = 0; i < 4; i++) {
        if (p + l[i] > d.length) break;
        t.tags.fill(fields[i], _utf16le(d.sublist(p, p + l[i])));
        p += l[i];
      }
    } else if (_guid(d, o, _asfExtContent)) {
      final count = bd.getUint16(data, Endian.little);
      var p = data + 2;
      for (var i = 0; i < count && p + 6 <= d.length; i++) {
        final nameLen = bd.getUint16(p, Endian.little);
        final name = _utf16le(d.sublist(p + 2, p + 2 + nameLen));
        p += 2 + nameLen;
        final type = bd.getUint16(p, Endian.little);
        final vLen = bd.getUint16(p + 2, Endian.little);
        if (p + 4 + vLen > d.length) break;
        final v = d.sublist(p + 4, p + 4 + vLen);
        p += 4 + vLen;
        String? str() => switch (type) {
              0 => _utf16le(v),
              2 || 3 => v.length >= 4 ? '${ByteData.sublistView(v).getUint32(0, Endian.little)}' : null,
              4 => v.length >= 8 ? '${ByteData.sublistView(v).getUint64(0, Endian.little)}' : null,
              5 => v.length >= 2 ? '${ByteData.sublistView(v).getUint16(0, Endian.little)}' : null,
              _ => null,
            };
        switch (name.toLowerCase()) {
          case 'wm/track':
            // WM/Track cuenta desde 0; WM/TrackNumber (desde 1) tiene prioridad.
            trackFromZero ??= _num(str());
          case 'wm/picture':
            if (type == 1 && v.length > 8 && t.cover == null) {
              // tipo(1) + largo(4) + mime UTF-16 terminado en 0 + descripción UTF-16 + datos
              final pl = ByteData.sublistView(v).getUint32(1, Endian.little);
              var q = 5;
              for (var z = 0; z < 2; z++) {
                while (q + 1 < v.length && (v[q] != 0 || v[q + 1] != 0)) {
                  q += 2;
                }
                q += 2;
              }
              if (q + pl <= v.length) t.cover = v.sublist(q, q + pl);
            }
          default:
            // WM/AlbumTitle, WM/AlbumArtist, WM/TrackNumber, WM/Year,
            // WM/Genre, WM/Composer, WM/Publisher, WM/Lyrics, WM/BeatsPerMinute…
            applyNamedTag(t.tags, name, str());
        }
      }
    }
    o += size;
  }
  if (trackFromZero != null) t.tags.fill(Tag.track, '${trackFromZero + 1}');
  return t;
}

/// APEv2 (al final del archivo, a veces seguida de una etiqueta ID3v1 de 128 bytes).
_Tags? _apeTags(RandomAccessFile raf, int len) {
  if (len < 64) return null;
  for (final tail in const [32, 160]) {
    if (len < tail) continue;
    raf.setPositionSync(len - tail);
    final f = raf.readSync(32);
    if (String.fromCharCodes(f.sublist(0, 8)) != 'APETAGEX') continue;
    final fd = ByteData.sublistView(f);
    final size = fd.getUint32(12, Endian.little); // ítems + pie
    final count = fd.getUint32(16, Endian.little);
    if (size < 32 || size > 64 << 20 || size > len) return null;
    final start = len - tail + 32 - size;
    raf.setPositionSync(start);
    final d = raf.readSync(size - 32);
    final bd = ByteData.sublistView(d);
    final t = _Tags();
    var p = 0;
    for (var i = 0; i < count && p + 8 < d.length; i++) {
      final vLen = bd.getUint32(p, Endian.little);
      final flags = bd.getUint32(p + 4, Endian.little);
      var k = p + 8;
      while (k < d.length && d[k] != 0) {
        k++;
      }
      final key = String.fromCharCodes(d.sublist(p + 8, k)).toLowerCase();
      final vs = k + 1;
      if (vs + vLen > d.length) break;
      final v = d.sublist(vs, vs + vLen);
      p = vs + vLen;
      final isBinary = (flags >> 1) & 3 == 1;
      // Un campo APEv2 puede tener varios valores separados por un nulo.
      String text() => utf8.decode(v, allowMalformed: true).split('\u0000').map((e) => e.trim()).where((e) => e.isNotEmpty).join('; ');
      if (isBinary) {
        if (key.startsWith('cover art') && t.cover == null) {
          final z = v.indexOf(0); // "nombre.jpg\0" + imagen
          final img = v.sublist(z < 0 ? 0 : z + 1);
          if (key.contains('front') || t.cover == null) t.cover = img;
        }
        continue;
      }
      // Title, Artist, Album, Album Artist, Track, Disc, Year, Genre,
      // Comment, Composer, Lyrics, BPM, Publisher, Copyright, URL…
      applyNamedTag(t.tags, key, text());
    }
    return t;
  }
  return null;
}

/// WAV: bloque LIST/INFO (INAM título, IART artista, IPRD álbum, ICRD año,
/// IGNR género, ITRK/IPRT pista).
_Tags? _riffInfo(RandomAccessFile raf, int len) {
  final h = raf.readSync(12);
  if (h.length < 12 || String.fromCharCodes(h.sublist(0, 4)) != 'RIFF') return null;
  final t = _Tags();
  var pos = 12;
  while (pos + 8 <= len) {
    raf.setPositionSync(pos);
    final ch = raf.readSync(8);
    if (ch.length < 8) break;
    final id = String.fromCharCodes(ch.sublist(0, 4));
    final size = ByteData.sublistView(ch).getUint32(4, Endian.little);
    if (id == 'LIST' && size >= 4 && size < 4 << 20) {
      final body = raf.readSync(size);
      if (String.fromCharCodes(body.sublist(0, 4)) == 'INFO') {
        var q = 4;
        while (q + 8 <= body.length) {
          final sid = String.fromCharCodes(body.sublist(q, q + 4));
          final sl = ByteData.sublistView(body).getUint32(q + 4, Endian.little);
          if (q + 8 + sl > body.length) break;
          final v = _clean(latin1.decode(body.sublist(q + 8, q + 8 + sl), allowInvalid: true));
          const info = {
            'INAM': Tag.title, 'IART': Tag.artist, 'IPRD': Tag.album, 'IGNR': Tag.genre, 'ICMT': Tag.comment,
            'ICOP': Tag.copyright, 'IMUS': Tag.composer, 'IWRI': Tag.lyricist, 'IENC': Tag.encodedBy,
          };
          if (info[sid] != null) {
            t.tags.fill(info[sid]!, v);
          } else if (sid == 'ICRD') {
            t.tags.fill(Tag.year, yearOf(v));
          } else if (sid == 'ITRK' || sid == 'IPRT') {
            t.tags.fill(Tag.track, _num(v)?.toString());
          }
          q += 8 + sl + (sl & 1);
        }
      }
    }
    pos += 8 + size + (size & 1);
    if (id == 'data') {
      // El bloque de audio suele ser el último: no hace falta seguir más allá
      // salvo que haya algo después (algunos programas ponen INFO al final).
      if (pos >= len) break;
    }
  }
  return t;
}

// ── CARÁTULAS: RESPALDOS ───────────────────────────────────────────────────

/// ¿Los bytes empiezan como una imagen que Flutter sabe mostrar?
bool _isImage(List<int> b) {
  if (b.length < 1024) return false;
  if (b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return true; // JPEG
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return true; // PNG
  if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return true; // GIF
  if (b[0] == 0x42 && b[1] == 0x4D) return true; // BMP
  if (b.length > 12 && b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) return true; // WEBP
  return false;
}

/// Huella del contenido de la imagen (rápida: muestrea los bytes).
/// Las canciones de un mismo disco traen la MISMA carátula: en vez de
/// recorrer la imagen entera (cientos de KB) en cada canción, se recuerda la
/// clave por una "firma" (tamaño + primeros y últimos 256 bytes). Dos imágenes
/// distintas con el mismo tamaño exacto y los mismos 512 bytes de las puntas
/// no se dan en la práctica (el final de un JPEG depende de toda la imagen).
final _keyBySig = <String, String>{};

String _imageKeyMemo(List<int> b) {
  final n = b.length;
  final head = b.sublist(0, n < 256 ? n : 256);
  final tail = b.sublist(n < 256 ? 0 : n - 256);
  final sig = '$n:${Object.hashAll(head)}:${Object.hashAll(tail)}';
  if (_keyBySig.length > 2000) _keyBySig.clear();
  return _keyBySig[sig] ??= _imageKey(b);
}

String _imageKey(List<int> b) {
  // Se recorren TODOS los bytes (antes se salteaban en imágenes grandes y
  // dos carátulas distintas del mismo tamaño podían terminar en el mismo
  // archivo, o sea, canciones sin relación mostrando la misma imagen).
  var h = 0x811c9dc5 ^ b.length;
  var h2 = 0x01000193;
  for (var i = 0; i < b.length; i++) {
    h ^= b[i];
    h = (h * 0x01000193) & 0xffffffff;
    h2 = (h2 * 31 + b[i]) & 0xffffffff;
  }
  h = h ^ (h2 << 1);
  return '${h.toRadixString(16).padLeft(8, '0')}${b.length.toRadixString(16)}';
}

/// Lee el principio (12 MB) y el final (4 MB) del archivo y busca una imagen.
List<int>? _embeddedImageFallback(String path, {int? headOnly}) {
  RandomAccessFile? raf;
  try {
    raf = File(path).openSync();
    final len = raf.lengthSync();
    final maxHead = headOnly ?? 12 << 20;
    final headLen = len < maxHead ? len : maxHead;
    final head = raf.readSync(headLen);
    final fromOgg = _oggPicture(head);
    if (fromOgg != null) return fromOgg;
    final img = _findImage(head);
    if (img != null) return img;
    if (headOnly == null && len > headLen) {
      final tailLen = (len - headLen) < 4 << 20 ? len - headLen : 4 << 20;
      raf.setPositionSync(len - tailLen);
      return _findImage(raf.readSync(tailLen));
    }
  } catch (_) {
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
  return null;
}

/// Busca la imagen JPEG o PNG más grande dentro de [d] recorriendo su
/// estructura real (segmentos JPEG / bloques PNG), no solo la firma, para
/// cortar exactamente donde termina. Se ignoran miniaturas de menos de 4 KB.
List<int>? _findImage(Uint8List d) {
  Uint8List? best;
  var i = 0;
  final n = d.length;
  while (i < n - 8) {
    if (d[i] == 0xFF && d[i + 1] == 0xD8 && d[i + 2] == 0xFF) {
      final end = _jpegEnd(d, i);
      if (end > 0) {
        if (end - i > 4096 && (best == null || end - i > best.length)) best = Uint8List.sublistView(d, i, end);
        i = end;
        continue;
      }
    } else if (d[i] == 0x89 && d[i + 1] == 0x50 && d[i + 2] == 0x4E && d[i + 3] == 0x47 &&
        d[i + 4] == 0x0D && d[i + 5] == 0x0A) {
      final end = _pngEnd(d, i);
      if (end > 0) {
        if (end - i > 4096 && (best == null || end - i > best.length)) best = Uint8List.sublistView(d, i, end);
        i = end;
        continue;
      }
    }
    i++;
  }
  return best == null ? null : Uint8List.fromList(best);
}

int _jpegEnd(Uint8List d, int start) {
  var i = start + 2;
  final n = d.length;
  while (i + 4 < n) {
    if (d[i] != 0xFF) return -1;
    final marker = d[i + 1];
    if (marker == 0xD9) return i + 2;
    if (marker == 0xFF) {
      i++;
      continue;
    }
    if (marker >= 0xD0 && marker <= 0xD7) {
      i += 2;
      continue;
    }
    final segLen = (d[i + 2] << 8) | d[i + 3];
    if (segLen < 2) return -1;
    if (marker == 0xDA) {
      // Datos de imagen: termina en el primer FF D9 (los FF de datos van seguidos de 00).
      var j = i + 2 + segLen;
      while (j + 1 < n) {
        if (d[j] == 0xFF) {
          final m = d[j + 1];
          if (m == 0xD9) return j + 2;
          if (m != 0x00 && !(m >= 0xD0 && m <= 0xD7) && m != 0xFF) {
            i = j; // otro segmento (JPEG progresivo)
            break;
          }
        }
        j++;
      }
      if (j + 1 >= n) return -1;
      continue;
    }
    i += 2 + segLen;
  }
  return -1;
}

int _pngEnd(Uint8List d, int start) {
  var i = start + 8;
  final n = d.length;
  while (i + 12 <= n) {
    final len = (d[i] << 24) | (d[i + 1] << 16) | (d[i + 2] << 8) | d[i + 3];
    if (len < 0 || i + 12 + len > n) return -1;
    final isEnd = d[i + 4] == 0x49 && d[i + 5] == 0x45 && d[i + 6] == 0x4E && d[i + 7] == 0x44;
    i += 12 + len;
    if (isEnd) return i;
  }
  return -1;
}

/// OGG / Opus guardan la carátula como texto base64 (METADATA_BLOCK_PICTURE).
List<int>? _oggPicture(Uint8List head) {
  if (head.length < 4 || head[0] != 0x4F || head[1] != 0x67 || head[2] != 0x67 || head[3] != 0x53) return null;
  const key = 'METADATA_BLOCK_PICTURE=';
  final text = latin1.decode(head, allowInvalid: true);
  final at = text.toUpperCase().indexOf(key);
  if (at < 0) return null;
  var e = at + key.length;
  final sb = StringBuffer();
  // El base64 puede venir partido entre páginas OGG: se juntan solo caracteres válidos.
  while (e < text.length) {
    final c = text.codeUnitAt(e);
    final ok = (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57) || c == 43 || c == 47 || c == 61;
    if (ok) {
      sb.writeCharCode(c);
    } else if (text.startsWith('OggS', e)) {
      e += 27 + (e + 26 < text.length ? text.codeUnitAt(e + 26) : 0);
      continue;
    } else {
      break;
    }
    e++;
  }
  try {
    var b64 = sb.toString();
    b64 = b64.substring(0, b64.length - b64.length % 4);
    final block = base64.decode(b64);
    // Estructura del bloque PICTURE de FLAC: tipo, mime, descripción, medidas, datos.
    final bd = ByteData.sublistView(block);
    var o = 4;
    final mimeLen = bd.getUint32(o);
    o += 4 + mimeLen;
    final descLen = bd.getUint32(o);
    o += 4 + descLen + 16;
    final dataLen = bd.getUint32(o);
    o += 4;
    final img = block.sublist(o, (o + dataLen).clamp(o, block.length));
    return _isImage(img) ? img : _findImage(block);
  } catch (_) {
    return null;
  }
}

final _folderCache = <String, String?>{};

/// Imagen suelta en la carpeta del álbum (lo típico de un álbum descargado).
const _genericFolders = [
  'download', 'descarga', 'music', 'música', 'musica', 'whatsapp', 'telegram', 'audio', 'document',
  'desktop', 'escritorio', 'bluetooth', 'record', 'grabacion', 'grabación', 'dcim', 'picture', 'imagen',
  'snaptube', 'videoder', 'ringtone', 'notification', 'alarm', 'podcast', 'storage', 'emulated', 'sdcard',
];

/// ¿Es una carpeta "de todo" (Descargas, Música, WhatsApp…) y no la de un disco?
bool isGenericFolder(String folder) {
  final name = folder.substring(folder.lastIndexOf(RegExp(r'[/\\]')) + 1).toLowerCase();
  return _genericFolders.any(name.contains);
}

String? _folderImage(String folder) {
  if (folder.isEmpty) return null;
  return _folderCache.putIfAbsent(folder, () {
    try {
      final imgs = Directory(folder)
          .listSync(followLinks: false)
          .whereType<File>()
          .where((f) => RegExp(r'\.(jpe?g|png|webp|bmp)$', caseSensitive: false).hasMatch(f.path))
          .toList();
      if (imgs.isEmpty) return null;
      String base(File f) => f.uri.pathSegments.last.toLowerCase();
      const preferred = ['cover', 'folder', 'front', 'albumart', 'album', 'portada', 'tapa', 'art', 'scan'];
      for (final pref in preferred) {
        for (final f in imgs) {
          if (base(f).startsWith(pref)) return f.path;
        }
      }
      // Una sola imagen sin nombre claro: sirve sólo si la carpeta parece de un
      // álbum. En carpetas "de todo" (Descargas, WhatsApp, Música…) una foto
      // suelta no tiene nada que ver con las canciones.
      if (imgs.length == 1 && !isGenericFolder(folder)) return imgs.first.path;
      return null;
    } catch (_) {
      return null;
    }
  });
}

Object? _get(Object? Function() f) {
  try {
    return f();
  } catch (_) {
    return null;
  }
}

String? _str(Object? Function() f) {
  final v = _get(f);
  if (v == null) return null;
  final s = (v is List ? v.join(', ') : v.toString()).replaceAll('\u0000', '').trim();
  return s.isEmpty ? null : s;
}

int? _int(Object? Function() f) {
  final v = _get(f);
  if (v is int) return v;
  if (v is String) return int.tryParse(v.split('/').first.trim());
  return null;
}
