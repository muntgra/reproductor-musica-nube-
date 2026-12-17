// ENLACE (URL) GUARDADO EN LAS ETIQUETAS DE UNA CANCIÓN
//
// Programas como Tag Scanner o Mp3tag tienen un campo "URL" (por ejemplo el
// link de YouTube del tema). Cada formato lo guarda distinto, y el lector de
// etiquetas general no lo expone, así que acá se lee a mano:
//  · MP3 (ID3v2): marco WXXX ("URL definida por el usuario"); si no hay, los
//    marcos de enlace estándar (WOAS, WOAF, WOAR, WCOM, WPUB…) o un TXXX
//    llamado URL/WWW.
//  · FLAC, OGG y Opus (comentarios Vorbis): URL, WWW, WEBSITE o PURL.
//  · M4A/MP4: ítems "----" (com.apple.iTunes) llamados URL/WWW, o "purl".
//  · WMA y APE: se leen en scanner.dart (_extraTags) y llegan por [fallback].
// Se usa sólo lo que empieza con http:// o https://.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

String? findTagUrl(String path) {
  final ext = path.substring(path.lastIndexOf('.') + 1).toLowerCase();
  RandomAccessFile? raf;
  try {
    raf = File(path).openSync();
    final len = raf.lengthSync();
    if (len < 16) return null;
    final head = raf.readSync(4);
    final magic = String.fromCharCodes(head);
    if (magic.startsWith('ID3')) return _ok(_id3(raf, len));
    if (magic == 'fLaC') return _ok(_flac(raf, len));
    if (magic == 'OggS') return _ok(_ogg(raf, len));
    if (const {'m4a', 'mp4', 'm4b', 'aac', 'alac', 'mov'}.contains(ext)) return _ok(_mp4(raf, len));
    return null;
  } catch (_) {
    return null;
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

String? _ok(String? u) {
  if (u == null) return null;
  final v = u.replaceAll('\u0000', '').trim();
  return RegExp(r'^https?://', caseSensitive: false).hasMatch(v) ? v : null;
}

/// Primer enlace http(s) que aparezca en un texto (p. ej. al principio de la letra).
String? firstUrlIn(String? text) {
  if (text == null) return null;
  return RegExp(r'https?://[^\s<>"]+', caseSensitive: false).firstMatch(text)?.group(0);
}

// ── ID3v2 ────────────────────────────────────────────────────────────────────

int _syncsafe(List<int> b, int o) => (b[o] << 21) | (b[o + 1] << 14) | (b[o + 2] << 7) | b[o + 3];
int _be32(List<int> b, int o) => (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

List<int> _deunsync(List<int> d) {
  final out = <int>[];
  for (var i = 0; i < d.length; i++) {
    out.add(d[i]);
    if (d[i] == 0xFF && i + 1 < d.length && d[i + 1] == 0) i++;
  }
  return out;
}

String _latin1(List<int> b) => latin1.decode(b.where((c) => c != 0).toList(), allowInvalid: true);

/// Texto de un marco ID3 con TODOS sus valores: en ID3v2.4 un campo puede
/// tener varios separados por un carácter nulo ("Artista A\0Artista B");
/// se devuelven unidos con "; ".
String _textAll(int enc, List<int> b) {
  final parts = <String>[];
  if (enc == 1 || enc == 2) {
    var start = 0;
    for (var i = 0; i + 1 < b.length; i += 2) {
      if (b[i] == 0 && b[i + 1] == 0) {
        parts.add(_text(enc, b.sublist(start, i)));
        start = i + 2;
      }
    }
    if (start < b.length) parts.add(_text(enc, b.sublist(start)));
  } else {
    var start = 0;
    for (var i = 0; i <= b.length; i++) {
      if (i == b.length || b[i] == 0) {
        if (i > start) parts.add(_text(enc, b.sublist(start, i)));
        start = i + 1;
      }
    }
  }
  return parts.map((e) => e.trim()).where((e) => e.isNotEmpty).join('; ');
}

String _text(int enc, List<int> b) {
  // Muchos programas guardan texto UTF-8 (japonés, árabe, emojis…) marcándolo
  // como "Latin-1". Si los bytes son UTF-8 válido, se leen como UTF-8: así no
  // aparecen símbolos raros en lugar de las letras.
  if (enc == 0 && b.any((c) => c >= 0x80)) {
    try {
      return utf8.decode(b.takeWhile((c) => c != 0).toList());
    } catch (_) {}
  }
  try {
    switch (enc) {
      case 1:
      case 2:
        final be = enc == 2 || (b.length >= 2 && b[0] == 0xFE && b[1] == 0xFF);
        var o = (b.length >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) ? 2 : 0;
        final u = <int>[];
        for (; o + 1 < b.length; o += 2) {
          final c = be ? (b[o] << 8) | b[o + 1] : b[o] | (b[o + 1] << 8);
          if (c == 0) break;
          u.add(c);
        }
        return String.fromCharCodes(u);
      case 3:
        return utf8.decode(b.takeWhile((c) => c != 0).toList(), allowMalformed: true);
      default:
        return _latin1(b.takeWhile((c) => c != 0).toList());
    }
  } catch (_) {
    return '';
  }
}

/// Divide "descripción\0valor" según la codificación del marco.
(String, List<int>) _split(int enc, List<int> b) {
  if (enc == 1 || enc == 2) {
    for (var i = 0; i + 1 < b.length; i += 2) {
      if (b[i] == 0 && b[i + 1] == 0) return (_text(enc, b.sublist(0, i)), b.sublist(i + 2));
    }
    return (_text(enc, b), const []);
  }
  final z = b.indexOf(0);
  return z < 0 ? (_text(enc, b), const <int>[]) : (_text(enc, b.sublist(0, z)), b.sublist(z + 1));
}

String? _id3(RandomAccessFile raf, int len) => _id3Scan(raf, len).url;

/// Lee las etiquetas ID3v2 de un MP3 (v2.2, v2.3 y v2.4) y devuelve los
/// campos de texto principales y el enlace. Se usa para el ARTISTA, el
/// ARTISTA DEL ÁLBUM, el título, el álbum y el género porque el lector general
/// mezcla "artista" con "artista del álbum" (TPE2): una canción de Miranda
/// dentro de un compilado aparecía con el nombre del compilado como artista.
({Map<String, String> text, String? url}) _id3Scan(RandomAccessFile raf, int len) {
  const empty = (text: <String, String>{}, url: null);
  raf.setPositionSync(0);
  final h = raf.readSync(10);
  if (h.length < 10) return empty;
  final ver = h[3], flags = h[5];
  final size = _syncsafe(h, 6);
  if (size <= 0 || size > 64 << 20 || size + 10 > len) return empty;
  final text = <String, String>{};
  // Nombres de 3 letras de ID3v2.2 → los de 4 letras.
  const v22 = {'TT2': 'TIT2', 'TP1': 'TPE1', 'TP2': 'TPE2', 'TAL': 'TALB', 'TCO': 'TCON', 'TRK': 'TRCK', 'TYE': 'TYER', 'TPA': 'TPOS'};
  List<int> d = raf.readSync(size);
  if (ver <= 3 && flags & 0x80 != 0) d = _deunsync(d);
  var p = 0;
  if (flags & 0x40 != 0 && d.length >= 4) p = ver == 4 ? _syncsafe(d, 0) : _be32(d, 0) + 4;
  final found = <String, String>{};
  while (p + (ver == 2 ? 6 : 10) <= d.length) {
    final String id;
    final int fs;
    var fflags = 0;
    if (ver == 2) {
      id = String.fromCharCodes(d.sublist(p, p + 3));
      fs = (d[p + 3] << 16) | (d[p + 4] << 8) | d[p + 5];
      p += 6;
    } else {
      id = String.fromCharCodes(d.sublist(p, p + 4));
      fs = ver == 4 ? _syncsafe(d, p + 4) : _be32(d, p + 4);
      fflags = (d[p + 8] << 8) | d[p + 9];
      p += 10;
    }
    if (id.codeUnitAt(0) == 0 || fs <= 0 || p + fs > d.length) break;
    var f = d.sublist(p, p + fs);
    p += fs;
    if (ver == 4) {
      if (fflags & 0x0002 != 0) f = _deunsync(f);
      if (fflags & 0x0001 != 0 && f.length > 4) f = f.sublist(4);
    }
    if (f.isEmpty) continue;
    final tid = v22[id] ?? id;
    // Número de pista, de disco y año también: si el lector general no
    // entiende el archivo (MP3 dañado o con etiqueta rara) igual se ordenan.
    if (const {'TIT2', 'TPE1', 'TPE2', 'TALB', 'TCON', 'TRCK', 'TPOS', 'TYER', 'TDRC'}.contains(tid)) {
      text.putIfAbsent(tid, () => _textAll(f[0], f.sublist(1)));
      continue;
    }
    if (id == 'WXXX' || id == 'WXX') {
      final (_, v) = _split(f[0], f.sublist(1));
      found.putIfAbsent('WXXX', () => _latin1(v));
    } else if (id == 'TXXX' || id == 'TXX') {
      final (desc, v) = _split(f[0], f.sublist(1));
      final dsc = desc.toLowerCase();
      if (dsc == 'url' || dsc == 'www' || dsc.contains('website') || dsc.contains('youtube')) {
        found.putIfAbsent('TXXX', () => _text(f[0], v));
      }
    } else if (id.startsWith('W')) {
      found.putIfAbsent(id, () => _latin1(f));
    }
  }
  String? url;
  for (final k in const ['WXXX', 'TXXX', 'WOAS', 'WOAF', 'WOAR', 'WCOM', 'WPUB', 'WORS', 'WPAY', 'WAS', 'WAF', 'WAR']) {
    url ??= _ok(found[k]);
  }
  for (final v in found.values) {
    url ??= _ok(v);
  }
  return (text: text, url: url);
}

/// Campos de texto ID3v2 de un archivo (vacío si no tiene ID3v2 al principio).
/// Etiquetas ID3 (texto) Y enlace en UNA sola lectura del archivo: el
/// escaneo usa esto en vez de [readId3Text] + [findTagUrl] (antes cada MP3 se
/// abría y se recorría dos veces).
({Map<String, String> text, String? url}) readTagsAndUrl(String path) {
  final ext = path.substring(path.lastIndexOf('.') + 1).toLowerCase();
  RandomAccessFile? raf;
  try {
    raf = File(path).openSync();
    final len = raf.lengthSync();
    if (len < 16) return (text: const <String, String>{}, url: null);
    final magic = String.fromCharCodes(raf.readSync(4));
    if (magic.startsWith('ID3')) {
      final r = _id3Scan(raf, len);
      return (text: r.text, url: _ok(r.url));
    }
    String? url;
    if (magic == 'fLaC') {
      url = _ok(_flac(raf, len));
    } else if (magic == 'OggS') {
      url = _ok(_ogg(raf, len));
    } else if (const {'m4a', 'mp4', 'm4b', 'aac', 'alac', 'mov'}.contains(ext)) {
      url = _ok(_mp4(raf, len));
    }
    return (text: const <String, String>{}, url: url);
  } catch (_) {
    return (text: const <String, String>{}, url: null);
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

Map<String, String> readId3Text(String path) {
  RandomAccessFile? raf;
  try {
    raf = File(path).openSync();
    final len = raf.lengthSync();
    if (len < 16) return const {};
    final head = raf.readSync(3);
    if (String.fromCharCodes(head) != 'ID3') return const {};
    return _id3Scan(raf, len).text;
  } catch (_) {
    return const {};
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

// ── Comentarios Vorbis (FLAC / OGG / Opus) ──────────────────────────────────

String? _vorbis(List<int> b, int o) {
  final bd = ByteData.sublistView(Uint8List.fromList(b));
  if (o + 8 > b.length) return null;
  final vendor = bd.getUint32(o, Endian.little);
  o += 4 + vendor;
  if (o + 4 > b.length) return null;
  final count = bd.getUint32(o, Endian.little);
  o += 4;
  final found = <String, String>{};
  for (var i = 0; i < count && o + 4 <= b.length; i++) {
    final l = bd.getUint32(o, Endian.little);
    o += 4;
    if (o + l > b.length) break;
    // Se saltean sin decodificar los comentarios enormes (carátulas en base64).
    if (l < 4096) {
      final s = utf8.decode(b.sublist(o, o + l), allowMalformed: true);
      final eq = s.indexOf('=');
      if (eq > 0) {
        final k = s.substring(0, eq).toUpperCase();
        if (const {'URL', 'WWW', 'WEBSITE', 'WEB', 'PURL', 'WXXX', 'LINK'}.contains(k)) {
          found.putIfAbsent(k, () => s.substring(eq + 1));
        }
      }
    }
    o += l;
  }
  for (final k in const ['URL', 'WWW', 'WEBSITE', 'WXXX', 'WEB', 'LINK', 'PURL']) {
    final v = _ok(found[k]);
    if (v != null) return v;
  }
  return null;
}

String? _flac(RandomAccessFile raf, int len) {
  var pos = 4;
  for (var n = 0; n < 128 && pos + 4 <= len; n++) {
    raf.setPositionSync(pos);
    final h = raf.readSync(4);
    final last = h[0] & 0x80 != 0, type = h[0] & 0x7F;
    final size = (h[1] << 16) | (h[2] << 8) | h[3];
    if (type == 4 && size < 16 << 20) return _vorbis(raf.readSync(size), 0);
    pos += 4 + size;
    if (last) break;
  }
  return null;
}

/// OGG: arma el segundo paquete (el de comentarios) juntando las páginas.
String? _ogg(RandomAccessFile raf, int len) {
  raf.setPositionSync(0);
  final max = len < (8 << 20) ? len : (8 << 20);
  final d = raf.readSync(max);
  var p = 0, packet = 0;
  final cur = <int>[];
  while (p + 27 <= d.length && d[p] == 0x4F && d[p + 1] == 0x67 && d[p + 2] == 0x67 && d[p + 3] == 0x53) {
    final segs = d[p + 26];
    if (p + 27 + segs > d.length) break;
    final table = d.sublist(p + 27, p + 27 + segs);
    var o = p + 27 + segs;
    for (final s in table) {
      if (o + s > d.length) return null;
      cur.addAll(d.sublist(o, o + s));
      o += s;
      if (s < 255) {
        if (packet == 1) {
          if (cur.length > 8 && String.fromCharCodes(cur.sublist(0, 8)) == 'OpusTags') return _vorbis(cur, 8);
          if (cur.length > 7 && cur[0] == 3 && String.fromCharCodes(cur.sublist(1, 7)) == 'vorbis') return _vorbis(cur, 7);
          return null;
        }
        packet++;
        cur.clear();
      }
    }
    p = o;
  }
  return null;
}

// ── MP4 / M4A ────────────────────────────────────────────────────────────────

String? _mp4(RandomAccessFile raf, int len) {
  String? result;
  void walk(int start, int end, int depth) {
    var pos = start;
    while (pos + 8 <= end && result == null && depth < 8) {
      raf.setPositionSync(pos);
      final h = raf.readSync(8);
      var size = _be32(h, 0);
      final type = String.fromCharCodes(h.sublist(4, 8));
      var hdr = 8;
      if (size == 1) {
        final ext = raf.readSync(8);
        size = ByteData.sublistView(Uint8List.fromList(ext)).getUint64(0);
        hdr = 16;
      } else if (size == 0) {
        size = end - pos;
      }
      if (size < hdr || pos + size > end) return;
      if (const {'moov', 'udta', 'ilst'}.contains(type)) {
        walk(pos + hdr, pos + size, depth + 1);
      } else if (type == 'meta') {
        walk(pos + hdr + 4, pos + size, depth + 1); // "meta" lleva 4 bytes de versión/flags
      } else if ((type == '----' || type == 'purl') && size < (1 << 20)) {
        raf.setPositionSync(pos + hdr);
        final b = raf.readSync(size - hdr);
        String? name;
        String? value;
        var o = 0;
        while (o + 8 <= b.length) {
          final s = _be32(b, o);
          final t = String.fromCharCodes(b.sublist(o + 4, o + 8));
          if (s < 8 || o + s > b.length) break;
          if (t == 'name' && s > 12) name = utf8.decode(b.sublist(o + 12, o + s), allowMalformed: true);
          if (t == 'data' && s > 16) value = utf8.decode(b.sublist(o + 16, o + s), allowMalformed: true);
          o += s;
        }
        final n = (name ?? (type == 'purl' ? 'URL' : '')).toUpperCase();
        if (const {'URL', 'WWW', 'WEBSITE', 'WEB', 'LINK', 'PURL'}.contains(n)) result = _ok(value);
      }
      pos += size;
    }
  }

  walk(0, len, 0);
  return result;
}

// ═════════════════════════════════════════════════════════════════════════════
// LECTOR COMPLETO DE ETIQUETAS (todos los campos, todos los formatos)
// ═════════════════════════════════════════════════════════════════════════════
//
// La app lee las etiquetas ELLA MISMA, en vez de confiar en el lector general
// (audio_metadata_reader), porque ese lector tiene errores que afectan justo a
// lo que se edita con Tag Scanner / Mp3tag:
//  · MP3: si el archivo trae "año original" (TORY) lo usa como AÑO, tapando el
//    año que uno escribió (p. ej. un tema de Queen remasterizado: el año
//    puesto a mano es 2000, pero aparecía 1975). Tampoco lee el año de las
//    etiquetas ID3v2.2 y usa el "artista del álbum" como artista.
//  · M4A: no lee el "artista del álbum" (aART), el compositor ni los géneros
//    numéricos.
//  · FLAC/OGG: un número de pista raro ("A1", "3/") hace fallar TODO el
//    archivo; no reconoce YEAR ni UNSYNCEDLYRICS.
// El lector general queda sólo para la duración, la carátula y como respaldo
// si este lector no encuentra un dato.
//
// Todos los formatos se traducen a los MISMOS nombres internos (ver [Tag]):
//   ID3v2 (2.2, 2.3, 2.4) e ID3v1 · Vorbis (FLAC, OGG, Opus) · MP4/M4A
//   y, desde scanner.dart, APEv2 (APE, WavPack, Musepack…), WMA e INFO de WAV.
//
// AÑO: es SIEMPRE el campo "Año" que uno escribe (TYER/TDRC, DATE/YEAR, ©day,
// WM/Year, Year). El "año original" (TORY/TDOR, ORIGINALDATE…) se guarda
// aparte y sólo se usa si el archivo no trae ningún otro año.

/// Nombres internos de los campos.
abstract final class Tag {
  static const title = 'title';
  static const artist = 'artist';
  static const album = 'album';
  static const albumArtist = 'albumArtist';
  static const track = 'track';
  static const trackTotal = 'trackTotal';
  static const disc = 'disc';
  static const discTotal = 'discTotal';
  static const year = 'year';
  static const originalYear = 'originalYear';
  static const genre = 'genre';
  static const composer = 'composer';
  static const comment = 'comment';
  static const lyrics = 'lyrics';
  static const bpm = 'bpm';
  static const publisher = 'publisher';
  static const copyright = 'copyright';
  static const originalArtist = 'originalArtist';
  static const conductor = 'conductor';
  static const lyricist = 'lyricist';
  static const grouping = 'grouping';
  static const subtitle = 'subtitle';
  static const remixer = 'remixer';
  static const compilation = 'compilation';
  static const rating = 'rating'; // 1 a 5 estrellas
  static const encodedBy = 'encodedBy';
  static const key = 'key';
  static const url = 'url';
}

/// Campos "de más" que se guardan con cada canción y se muestran en
/// Información (los principales van en sus propios campos de Track).
const kExtraTagKeys = [
  Tag.trackTotal, Tag.discTotal, Tag.originalYear, Tag.composer, Tag.lyricist, Tag.conductor, Tag.remixer,
  Tag.originalArtist, Tag.publisher, Tag.copyright, Tag.grouping, Tag.subtitle, Tag.compilation, Tag.bpm,
  Tag.key, Tag.rating, Tag.comment, Tag.encodedBy,
];

/// Etiquetas leídas de un archivo, con los nombres de [Tag].
class TagSet {
  final Map<String, String> values = {};

  String? operator [](String k) => values[k];
  bool get isEmpty => values.isEmpty;

  /// Guarda [v] si el campo todavía está vacío (el primero que aparece gana).
  void fill(String k, String? v) {
    final s = cleanTag(v);
    if (s != null) values.putIfAbsent(k, () => s);
  }

  /// Guarda [v] reemplazando lo que hubiera.
  void put(String k, String? v) {
    final s = cleanTag(v);
    if (s != null) values[k] = s;
  }

  /// Completa sólo los campos que faltan con los de [o].
  void fillFrom(TagSet o) => o.values.forEach(fill);

  int? number(String k) => leadNumber(values[k]);
}

String? cleanTag(String? s) {
  if (s == null) return null;
  final v = s.replaceAll('\u0000', '').trim();
  return v.isEmpty ? null : v;
}

/// Primer número de un texto: "3/12" → 3, "2019-05-01" → 2019, "A1" → 1.
int? leadNumber(String? v) => int.tryParse(RegExp(r'\d+').firstMatch(v ?? '')?.group(0) ?? '');

/// Año de 4 cifras dentro de un texto ("2000", "2000-05-01", "05/2000").
String? yearOf(String? v) {
  final m = RegExp(r'(1[0-9]{3}|2[0-9]{3})').firstMatch(v ?? '');
  return m?.group(0);
}

/// "3/12" → número 3 en [n] y total 12 en [total].
void _numberAndTotal(TagSet t, String n, String total, String? v) {
  if (v == null) return;
  final parts = v.split('/');
  final a = leadNumber(parts.first);
  if (a != null && a > 0) t.fill(n, '$a');
  if (parts.length > 1) {
    final b = leadNumber(parts[1]);
    if (b != null && b > 0) t.fill(total, '$b');
  }
}

/// Valoración a estrellas (1–5) desde las distintas escalas que usan los
/// programas: 0–5, 0–10, 0–100 (Vorbis/MP4) o 0–255 (POPM de ID3).
String? _stars(int? r, {int scale = 0}) {
  if (r == null || r <= 0) return null;
  final s = switch (scale) {
    255 => r < 32 ? 1 : r < 96 ? 2 : r < 160 ? 3 : r < 224 ? 4 : 5,
    _ => r <= 5
        ? r
        : r <= 10
            ? (r / 2).ceil()
            : r <= 100
                ? ((r + 19) ~/ 20).clamp(1, 5)
                : r < 32 ? 1 : r < 96 ? 2 : r < 160 ? 3 : r < 224 ? 4 : 5,
  };
  return '$s';
}

/// Traduce un campo "con nombre" (Vorbis, APEv2, MP4 libre, WMA sin "WM/",
/// TXXX de ID3) a los nombres internos. Devuelve false si no lo conoce.
bool applyNamedTag(TagSet t, String rawKey, String? value) {
  final k = rawKey.toUpperCase().replaceAll(RegExp(r'^WM/'), '').replaceAll(RegExp(r'[ _\-]'), '');
  final v = cleanTag(value);
  if (v == null) return false;
  switch (k) {
    case 'TITLE':
      t.fill(Tag.title, v);
    case 'ARTIST' || 'AUTHOR':
      t.fill(Tag.artist, v);
    case 'ALBUM' || 'ALBUMTITLE':
      t.fill(Tag.album, v);
    case 'ALBUMARTIST':
      t.fill(Tag.albumArtist, v);
    case 'TRACKNUMBER' || 'TRACK':
      _numberAndTotal(t, Tag.track, Tag.trackTotal, v);
    case 'TRACKTOTAL' || 'TOTALTRACKS':
      t.fill(Tag.trackTotal, leadNumber(v)?.toString());
    case 'DISCNUMBER' || 'DISC' || 'PARTOFSET':
      _numberAndTotal(t, Tag.disc, Tag.discTotal, v);
    case 'DISCTOTAL' || 'TOTALDISCS':
      t.fill(Tag.discTotal, leadNumber(v)?.toString());
    case 'DATE' || 'YEAR':
      t.fill(Tag.year, yearOf(v));
    case 'ORIGINALDATE' || 'ORIGINALYEAR' || 'ORIGINALRELEASEYEAR' || 'ORIGYEAR':
      t.fill(Tag.originalYear, yearOf(v));
    case 'GENRE':
      t.fill(Tag.genre, v);
    case 'COMPOSER':
      t.fill(Tag.composer, v);
    case 'COMMENT' || 'DESCRIPTION':
      t.fill(Tag.comment, v);
    case 'LYRICS' || 'UNSYNCEDLYRICS':
      t.fill(Tag.lyrics, v);
    case 'BPM' || 'TEMPO' || 'BEATSPERMINUTE':
      final n = leadNumber(v);
      if (n != null && n > 0) t.fill(Tag.bpm, '$n');
    case 'ORGANIZATION' || 'PUBLISHER' || 'LABEL':
      t.fill(Tag.publisher, v);
    case 'COPYRIGHT':
      t.fill(Tag.copyright, v);
    case 'ORIGINALARTIST':
      t.fill(Tag.originalArtist, v);
    case 'CONDUCTOR':
      t.fill(Tag.conductor, v);
    case 'LYRICIST' || 'WRITER' || 'TEXTWRITER':
      t.fill(Tag.lyricist, v);
    case 'GROUPING' || 'CONTENTGROUP' || 'CONTENTGROUPDESCRIPTION':
      t.fill(Tag.grouping, v);
    case 'SUBTITLE':
      t.fill(Tag.subtitle, v);
    case 'REMIXER' || 'MIXARTIST' || 'MODIFIEDBY':
      t.fill(Tag.remixer, v);
    case 'COMPILATION' || 'ISCOMPILATION':
      if (v == '1' || v.toLowerCase() == 'true') t.fill(Tag.compilation, '1');
    case 'RATING':
      t.fill(Tag.rating, _stars(leadNumber(v)));
    case 'SHAREDUSERRATING':
      // WMA: 1, 25, 50, 75, 99.
      final n = leadNumber(v);
      if (n != null && n > 0) t.fill(Tag.rating, '${n < 13 ? 1 : n < 38 ? 2 : n < 63 ? 3 : n < 87 ? 4 : 5}');
    case 'ENCODEDBY' || 'ENCODER':
      t.fill(Tag.encodedBy, v);
    case 'INITIALKEY' || 'KEY':
      t.fill(Tag.key, v);
    case 'URL' || 'WWW' || 'WEBSITE' || 'WEB' || 'LINK' || 'PURL' || 'USERWEBURL' || 'AUTHORURL' || 'AUDIOFILEURL' ||
          'AUDIOSOURCEURL':
      final u = _ok(v);
      if (u != null) t.fill(Tag.url, u);
    default:
      return false;
  }
  return true;
}

/// Lee TODAS las etiquetas de un archivo (ID3v2 + ID3v1, Vorbis o MP4) en una
/// sola apertura. APEv2, WMA e INFO de WAV se suman en scanner.dart.
TagSet readAllTags(String path) {
  final t = TagSet();
  final ext = path.substring(path.lastIndexOf('.') + 1).toLowerCase();
  RandomAccessFile? raf;
  try {
    raf = File(path).openSync();
    final len = raf.lengthSync();
    if (len < 16) return t;
    final magic = String.fromCharCodes(raf.readSync(4));
    if (magic.startsWith('ID3')) {
      _id3All(raf, len, t);
      // Algunos programas le ponen una etiqueta ID3 ADELANTE a un FLAC: lo que
      // falte se completa con los comentarios propios del FLAC.
      raf.setPositionSync(0);
      final h = raf.readSync(10);
      final end = 10 + _syncsafe(h, 6) + ((h[5] & 0x10) != 0 ? 10 : 0);
      if (end + 4 < len) {
        raf.setPositionSync(end);
        if (String.fromCharCodes(raf.readSync(4)) == 'fLaC') {
          final b = _flacComments(raf, len, base: end);
          if (b != null) _vorbisAll(b, 0, t);
        }
      }
    } else if (magic == 'fLaC') {
      final b = _flacComments(raf, len);
      if (b != null) _vorbisAll(b, 0, t);
    } else if (magic == 'OggS') {
      // Las etiquetas están al principio: primero se mira 1 MB y sólo si no
      // alcanzó (carátula enorme incrustada) se lee más.
      final p = _oggCommentPacket(raf, len, 1 << 20) ?? (len > (1 << 20) ? _oggCommentPacket(raf, len, 16 << 20) : null);
      if (p != null) _vorbisAll(p.$1, p.$2, t);
    } else if (const {'m4a', 'mp4', 'm4b', 'aac', 'alac', 'mov', 'm4p'}.contains(ext)) {
      _mp4All(raf, len, t);
    }
    // ID3v1 (últimos 128 bytes): sólo completa lo que falte. La traen MP3
    // viejos y algunos programas la agregan además de la ID3v2.
    if (magic.startsWith('ID3') || const {'mp3', 'mp2', 'aac', 'ape', 'mpc', 'wv', 'tta', 'ofr'}.contains(ext)) {
      _id3v1(raf, len, t);
    }
  } catch (_) {
    // Archivo dañado o ilegible: queda lo que se haya podido leer.
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
  return t;
}

/// Letra incrustada (USLT, LYRICS/UNSYNCEDLYRICS, ©lyr, WM/Lyrics, APE Lyrics).
String? readEmbeddedLyricsTag(String path) => readAllTags(path)[Tag.lyrics];

// ── ID3v2 completo ───────────────────────────────────────────────────────────

void _id3All(RandomAccessFile raf, int len, TagSet t) {
  raf.setPositionSync(0);
  final h = raf.readSync(10);
  if (h.length < 10) return;
  final ver = h[3], flags = h[5];
  final size = _syncsafe(h, 6);
  if (size <= 0 || size > 64 << 20 || size + 10 > len) return;
  List<int> d = raf.readSync(size);
  if (ver <= 3 && flags & 0x80 != 0) d = _deunsync(d);
  // ID3v2.2 → nombres de 4 letras.
  const v22 = {
    'TT2': 'TIT2', 'TP1': 'TPE1', 'TP2': 'TPE2', 'TAL': 'TALB', 'TCO': 'TCON', 'TRK': 'TRCK', 'TYE': 'TYER',
    'TPA': 'TPOS', 'TCM': 'TCOM', 'TBP': 'TBPM', 'TPB': 'TPUB', 'TCR': 'TCOP', 'TOA': 'TOPE', 'TP3': 'TPE3',
    'TXT': 'TEXT', 'TT1': 'TIT1', 'TT3': 'TIT3', 'TP4': 'TPE4', 'TCP': 'TCMP', 'TEN': 'TENC', 'TKE': 'TKEY',
    'TOR': 'TORY', 'COM': 'COMM', 'ULT': 'USLT', 'POP': 'POPM', 'TXX': 'TXXX', 'WXX': 'WXXX',
    'WAR': 'WOAR', 'WAF': 'WOAF', 'WAS': 'WOAS', 'WCM': 'WCOM', 'WPB': 'WPUB',
  };
  const simple = {
    'TIT2': Tag.title, 'TPE1': Tag.artist, 'TPE2': Tag.albumArtist, 'TALB': Tag.album, 'TCON': Tag.genre,
    'TCOM': Tag.composer, 'TPUB': Tag.publisher, 'TCOP': Tag.copyright, 'TOPE': Tag.originalArtist,
    'TPE3': Tag.conductor, 'TEXT': Tag.lyricist, 'TIT1': Tag.grouping, 'GRP1': Tag.grouping, 'TIT3': Tag.subtitle,
    'TPE4': Tag.remixer, 'TENC': Tag.encodedBy, 'TKEY': Tag.key,
  };
  var p = 0;
  if (flags & 0x40 != 0 && d.length >= 4) p = ver == 4 ? _syncsafe(d, 0) : _be32(d, 0) + 4;
  String? tyer, tdrc, tory, comm, commAny;
  final urls = <String, String>{};
  while (p + (ver == 2 ? 6 : 10) <= d.length) {
    final String id;
    final int fs;
    var fflags = 0;
    if (ver == 2) {
      id = String.fromCharCodes(d.sublist(p, p + 3));
      fs = (d[p + 3] << 16) | (d[p + 4] << 8) | d[p + 5];
      p += 6;
    } else {
      id = String.fromCharCodes(d.sublist(p, p + 4));
      fs = ver == 4 ? _syncsafe(d, p + 4) : _be32(d, p + 4);
      fflags = (d[p + 8] << 8) | d[p + 9];
      p += 10;
    }
    if (id.codeUnitAt(0) == 0 || fs <= 0 || p + fs > d.length) break;
    var f = d.sublist(p, p + fs);
    p += fs;
    if (ver == 4) {
      if (fflags & 0x0002 != 0) f = _deunsync(f);
      if (fflags & 0x0001 != 0 && f.length > 4) f = f.sublist(4);
    }
    // Marcos comprimidos o cifrados: no se pueden leer, se saltean.
    if (ver == 3 && fflags & 0x00C0 != 0) continue;
    if (ver == 4 && fflags & 0x000C != 0) continue;
    if (f.isEmpty) continue;
    final tid = v22[id] ?? id;
    final key = simple[tid];
    if (key != null) {
      t.fill(key, _textAll(f[0], f.sublist(1)));
      continue;
    }
    switch (tid) {
      case 'TRCK':
        _numberAndTotal(t, Tag.track, Tag.trackTotal, _textAll(f[0], f.sublist(1)));
      case 'TPOS':
        _numberAndTotal(t, Tag.disc, Tag.discTotal, _textAll(f[0], f.sublist(1)));
      case 'TYER':
        tyer ??= yearOf(_textAll(f[0], f.sublist(1)));
      case 'TDRC':
        tdrc ??= yearOf(_textAll(f[0], f.sublist(1)));
      case 'TORY' || 'TDOR':
        tory ??= yearOf(_textAll(f[0], f.sublist(1)));
      case 'TBPM':
        final n = leadNumber(_textAll(f[0], f.sublist(1)));
        if (n != null && n > 0) t.fill(Tag.bpm, '$n');
      case 'TCMP':
        if (_textAll(f[0], f.sublist(1)).trim() == '1') t.fill(Tag.compilation, '1');
      case 'COMM':
        // idioma (3) + descripción + texto. Se prefiere el comentario SIN
        // descripción (el que se escribe a mano); los de iTunes (iTunNORM…)
        // son datos técnicos y se ignoran.
        if (f.length > 4) {
          final (desc, v) = _split(f[0], f.sublist(4));
          final text = _text(f[0], v);
          if (!desc.startsWith('iTun') && cleanTag(text) != null) {
            if (desc.isEmpty) {
              comm ??= text;
            } else {
              commAny ??= text;
            }
          }
        }
      case 'USLT':
        if (f.length > 4) {
          final (_, v) = _split(f[0], f.sublist(4));
          t.fill(Tag.lyrics, _text(f[0], v));
        }
      case 'POPM':
        // correo\0 + valoración (0–255) + contador.
        final z = f.indexOf(0);
        if (z >= 0 && z + 1 < f.length) t.fill(Tag.rating, _stars(f[z + 1], scale: 255));
      case 'TXXX':
        final (desc, v) = _split(f[0], f.sublist(1));
        final value = _text(f[0], v);
        final dsc = desc.toLowerCase();
        if (dsc == 'url' || dsc == 'www' || dsc.contains('website') || dsc.contains('youtube')) {
          final u = _ok(value);
          if (u != null) urls.putIfAbsent('TXXX', () => u);
        } else {
          applyNamedTag(t, desc, value);
        }
      case 'WXXX':
        final (_, v) = _split(f[0], f.sublist(1));
        urls.putIfAbsent('WXXX', () => _latin1(v));
      default:
        if (tid.startsWith('W')) urls.putIfAbsent(tid, () => _latin1(f));
    }
  }
  // AÑO: el que uno escribe. En ID3v2.4 manda TDRC; en 2.3, TYER (Tag
  // Scanner escribe TYER, y lee TDRC si no hay). El "año original" va aparte.
  final y = ver >= 4 ? (tdrc ?? tyer) : (tyer ?? tdrc);
  t.fill(Tag.year, y);
  t.fill(Tag.originalYear, tory);
  t.fill(Tag.comment, comm ?? commAny);
  for (final k in const ['WXXX', 'TXXX', 'WOAS', 'WOAF', 'WOAR', 'WCOM', 'WPUB', 'WORS', 'WPAY']) {
    final u = _ok(urls[k]);
    if (u != null) {
      t.fill(Tag.url, u);
      break;
    }
  }
  for (final v in urls.values) {
    t.fill(Tag.url, _ok(v));
  }
}

// ── ID3v1 ────────────────────────────────────────────────────────────────────

void _id3v1(RandomAccessFile raf, int len, TagSet t) {
  if (len < 128) return;
  raf.setPositionSync(len - 128);
  final b = raf.readSync(128);
  if (b.length < 128 || b[0] != 0x54 || b[1] != 0x41 || b[2] != 0x47) return; // "TAG"
  String s(int from, int n) {
    final raw = b.sublist(from, from + n).takeWhile((c) => c != 0).toList();
    return _text(0, raw).trim();
  }

  final title = s(3, 30), artist = s(33, 30);
  t.fill(Tag.title, title);
  t.fill(Tag.artist, artist);
  t.fill(Tag.album, s(63, 30));
  t.fill(Tag.year, yearOf(s(93, 4)));
  // ID3v1.1: byte 125 = 0 y byte 126 = número de pista.
  if (b[125] == 0 && b[126] != 0) {
    t.fill(Tag.comment, s(97, 28));
    t.fill(Tag.track, '${b[126]}');
  } else {
    t.fill(Tag.comment, s(97, 30));
  }
  // El género de ID3v1 es un número; muchos programas dejan 0 ("Blues") en
  // etiquetas vacías, así que sólo se usa si la etiqueta tiene algo escrito.
  if (b[127] < 192 && (title.isNotEmpty || artist.isNotEmpty)) t.fill(Tag.genre, '(${b[127]})');
}

// ── Vorbis (FLAC / OGG / Opus) ───────────────────────────────────────────────

List<int>? _flacComments(RandomAccessFile raf, int len, {int base = 0}) {
  var pos = base + 4;
  for (var n = 0; n < 128 && pos + 4 <= len; n++) {
    raf.setPositionSync(pos);
    final h = raf.readSync(4);
    if (h.length < 4) return null;
    final last = h[0] & 0x80 != 0, type = h[0] & 0x7F;
    final size = (h[1] << 16) | (h[2] << 8) | h[3];
    if (type == 4 && size < 16 << 20) return raf.readSync(size);
    pos += 4 + size;
    if (last) break;
  }
  return null;
}

(List<int>, int)? _oggCommentPacket(RandomAccessFile raf, int len, int limit) {
  raf.setPositionSync(0);
  final max = len < limit ? len : limit;
  final d = raf.readSync(max);
  var p = 0, packet = 0;
  final cur = <int>[];
  while (p + 27 <= d.length && d[p] == 0x4F && d[p + 1] == 0x67 && d[p + 2] == 0x67 && d[p + 3] == 0x53) {
    final segs = d[p + 26];
    if (p + 27 + segs > d.length) break;
    final table = d.sublist(p + 27, p + 27 + segs);
    var o = p + 27 + segs;
    for (final s in table) {
      if (o + s > d.length) return null;
      cur.addAll(d.sublist(o, o + s));
      o += s;
      if (s < 255) {
        if (packet == 1) {
          if (cur.length > 8 && String.fromCharCodes(cur.sublist(0, 8)) == 'OpusTags') return (List.of(cur), 8);
          if (cur.length > 7 && cur[0] == 3 && String.fromCharCodes(cur.sublist(1, 7)) == 'vorbis') return (List.of(cur), 7);
          return null;
        }
        packet++;
        cur.clear();
      }
    }
    p = o;
  }
  return null;
}

void _vorbisAll(List<int> b, int o, TagSet t) {
  final bd = ByteData.sublistView(Uint8List.fromList(b));
  if (o + 8 > b.length) return;
  final vendor = bd.getUint32(o, Endian.little);
  o += 4 + vendor;
  if (o + 4 > b.length) return;
  final count = bd.getUint32(o, Endian.little);
  o += 4;
  final multi = <String, List<String>>{};
  for (var i = 0; i < count && o + 4 <= b.length; i++) {
    final l = bd.getUint32(o, Endian.little);
    o += 4;
    if (o + l > b.length) break;
    // Se busca el "=" en los primeros bytes para no decodificar carátulas
    // enormes en base64 (METADATA_BLOCK_PICTURE / COVERART).
    final head = b.sublist(o, o + (l < 64 ? l : 64));
    final eq = head.indexOf(0x3D);
    if (eq > 0) {
      final k = String.fromCharCodes(head.sublist(0, eq)).toUpperCase();
      if (!k.contains('PICTURE') && !k.startsWith('COVERART') && l < (1 << 20)) {
        final v = utf8.decode(b.sublist(o + eq + 1, o + l), allowMalformed: true);
        multi.putIfAbsent(k, () => []).add(v);
      }
    }
    o += l;
  }
  // Campos repetidos (dos ARTIST, dos GENRE…) se unen con "; ".
  // DATE manda sobre YEAR (es el campo estándar).
  final keys = multi.keys.toList()..sort((a, b) => a == 'DATE' ? -1 : (b == 'DATE' ? 1 : 0));
  for (final k in keys) {
    final vals = multi[k]!.map(cleanTag).whereType<String>().toList();
    if (vals.isEmpty) continue;
    final joined = const {'ARTIST', 'GENRE', 'COMPOSER', 'ALBUMARTIST', 'ALBUM ARTIST', 'LYRICIST', 'PERFORMER'}.contains(k)
        ? vals.join('; ')
        : vals.first;
    applyNamedTag(t, k, joined);
  }
}

// ── MP4 / M4A completo ───────────────────────────────────────────────────────

void _mp4All(RandomAccessFile raf, int len, TagSet t) {
  void item(String type, List<int> b) {
    // Contenido: átomos "data" (y en los libres "----", también mean/name).
    String? name;
    final values = <(int, List<int>)>[];
    var o = 0;
    while (o + 8 <= b.length) {
      final s = _be32(b, o);
      if (s < 8 || o + s > b.length) break;
      final at = String.fromCharCodes(b.sublist(o + 4, o + 8));
      if (at == 'name' && s > 12) name = utf8.decode(b.sublist(o + 12, o + s), allowMalformed: true);
      if (at == 'data' && s >= 16) values.add((_be32(b, o + 8) & 0xFFFFFF, b.sublist(o + 16, o + s)));
      o += s;
    }
    if (values.isEmpty) return;
    final (kind, v) = values.first;
    String str() => utf8.decode(v, allowMalformed: true);
    int? u16(int at) => v.length >= at + 2 ? (v[at] << 8) | v[at + 1] : null;
    int? intVal() {
      if (kind == 1) return leadNumber(str());
      if (v.isEmpty) return null;
      var n = 0;
      for (final c in v.take(4)) {
        n = (n << 8) | c;
      }
      return n;
    }

    switch (type) {
      case '©nam':
        t.fill(Tag.title, str());
      case '©ART':
        t.fill(Tag.artist, str());
      case 'aART':
        t.fill(Tag.albumArtist, str());
      case '©alb':
        t.fill(Tag.album, str());
      case '©gen':
        t.fill(Tag.genre, str());
      case 'gnre':
        final g = u16(0);
        if (g != null && g > 0) t.fill(Tag.genre, '(${g - 1})');
      case 'trkn':
        final n = u16(2), tot = u16(4);
        if (n != null && n > 0) t.fill(Tag.track, '$n');
        if (tot != null && tot > 0) t.fill(Tag.trackTotal, '$tot');
      case 'disk':
        final n = u16(2), tot = u16(4);
        if (n != null && n > 0) t.fill(Tag.disc, '$n');
        if (tot != null && tot > 0) t.fill(Tag.discTotal, '$tot');
      case '©day':
        t.fill(Tag.year, yearOf(str()));
      case '©wrt':
        t.fill(Tag.composer, str());
      case '©cmt':
        t.fill(Tag.comment, str());
      case '©lyr':
        t.fill(Tag.lyrics, str());
      case 'tmpo':
        final n = intVal();
        if (n != null && n > 0) t.fill(Tag.bpm, '$n');
      case 'cpil':
        if ((intVal() ?? 0) > 0) t.fill(Tag.compilation, '1');
      case '©grp':
        t.fill(Tag.grouping, str());
      case 'cprt':
        t.fill(Tag.copyright, str());
      case '©enc':
        t.fill(Tag.encodedBy, str());
      case '©con':
        t.fill(Tag.conductor, str());
      case 'purl':
        t.fill(Tag.url, _ok(str()));
      case '----':
        if (name != null) applyNamedTag(t, name, str());
    }
  }

  void walk(int start, int end, int depth, bool inIlst) {
    var pos = start;
    while (pos + 8 <= end && depth < 10) {
      raf.setPositionSync(pos);
      final h = raf.readSync(8);
      if (h.length < 8) return;
      var size = _be32(h, 0);
      final type = latin1.decode(h.sublist(4, 8));
      var hdr = 8;
      if (size == 1) {
        final ext = raf.readSync(8);
        size = ByteData.sublistView(Uint8List.fromList(ext)).getUint64(0);
        hdr = 16;
      } else if (size == 0) {
        size = end - pos;
      }
      if (size < hdr || pos + size > end) return;
      if (inIlst) {
        // Se saltea la carátula (covr): puede pesar megas y no hace falta acá.
        if (type != 'covr' && size < (4 << 20)) {
          raf.setPositionSync(pos + hdr);
          item(type, raf.readSync(size - hdr));
        }
      } else if (const {'moov', 'udta', 'trak', 'mdia', 'minf'}.contains(type)) {
        walk(pos + hdr, pos + size, depth + 1, false);
      } else if (type == 'meta') {
        walk(pos + hdr + 4, pos + size, depth + 1, false); // "meta" lleva 4 bytes de versión/flags
      } else if (type == 'ilst') {
        walk(pos + hdr, pos + size, depth + 1, true);
      }
      pos += size;
    }
  }

  walk(0, len, 0, false);
}
