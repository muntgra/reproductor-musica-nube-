// LETRAS
//
// Dónde se buscan, en orden:
//  1. Un archivo .lrc con el mismo nombre que la canción, en la misma carpeta
//     (lo más común en música descargada; trae los tiempos de cada línea).
//  2. La letra guardada dentro del archivo (etiqueta de letras de MP3, FLAC,
//     M4A, OGG...). Si trae tiempos estilo LRC, también se sincroniza.
// Con tiempos → la línea actual se resalta y la vista la sigue sola.
// Sin tiempos → se muestra el texto completo para leer.
//
// TRES FORMAS DE LETRA
//  · LRC (cada renglón con su tiempo, "[01:02.52] texto"): se resalta el
//    renglón que suena.
//  · POR PARTES (marcas propias, como las escribe Javier en Tag Scanner): un
//    tiempo entre paréntesis donde empieza una parte de la letra, solo en su
//    renglón o al principio/final de un renglón: "(1.2.52)", "(1:02)",
//    "(1:02.52)", "[1.2.52]". 1.2.52 = minuto 1, segundo 2, centésimas 52.
//    Cada parte va desde su marca hasta la siguiente: se resalta la parte
//    entera que suena, se muestra su tiempo (tocándolo se salta ahí) y una
//    barrita de avance. Lo que está antes de la primera marca es la parte del
//    principio (desde 0:00).
//  · TEXTO COMÚN: se lee entera.
//
// INSTRUMENTALES (canciones sin voces): para marcarlas, en el lugar de la
// letra (Tag Scanner o el .lrc) se escribe SOLO la palabra «Instrumental».
// Se reconoce escrita de muchas formas: "Instrumental", "[Instrumental]",
// "(instrumental)", "#instrumental", "INSTRUMENTAL.", "Sin letra", "Sin voz",
// "Sin voces", "No tiene letra", "Inst.", "♪" o "♪ Instrumental ♪", y también
// con el link de YouTube arriba o con una marca de tiempo ("[00:00] Instrumental",
// "(0.0.0) Instrumental"). Ahí la app muestra «Instrumental» (con un ícono de
// ondas) en vez del aviso «Sin letra todavía». Sin letra, looksInstrumental()
// mira el título, el álbum y el género (Instrumental, OST, Soundtrack, Karaoke,
// BGM…) y tampoco avisa.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'pc_link.dart';
import 'tag_url.dart';

class LyricLine {
  final Duration? time;
  final String text;

  /// Letra POR PARTES: primer renglón de una parte (ahí va su tiempo).
  final bool head;
  const LyricLine(this.time, this.text, {this.head = false});
}

class Lyrics {
  final List<LyricLine> lines;
  final bool synced;
  final String source; // 'lrc' | 'tag'

  /// Enlace que estaba escrito al principio de la letra (p. ej. el link de
  /// YouTube). Se saca del texto y se muestra como botón.
  final String? url;

  /// true = letra POR PARTES (marcas propias): cada renglón lleva el tiempo de
  /// su parte; se resalta la parte entera (ver arriba).
  final bool sections;

  /// true = la letra dice sólo "Instrumental": la canción no tiene voces.
  final bool instrumental;
  const Lyrics(this.lines, this.synced, this.source, {this.url, this.sections = false, this.instrumental = false});

  /// Letra por partes: tiempo donde empieza la parte que suena en [pos].
  Duration? sectionAt(Duration pos) {
    final i = indexAt(pos);
    return i < 0 ? null : lines[i].time;
  }

  /// Letra por partes: dónde empieza la parte siguiente a la que empieza en [t]
  /// (null si es la última).
  Duration? nextSection(Duration t) {
    for (final l in lines) {
      if (l.head && l.time! > t) return l.time;
    }
    return null;
  }

  /// Índice de la línea que corresponde a [pos] (-1 antes de la primera).
  int indexAt(Duration pos) {
    if (!synced) return -1;
    var lo = 0, hi = lines.length - 1, ans = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid].time! <= pos) {
        ans = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return ans;
  }
}

final _tag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');

/// Marca de una parte: "(1.2.52)", "(1:02)", "(1:02.52)", "[1.2.52]".
final _mark = RegExp(r'[(\[]\s*(\d{1,2})\s*[.:]\s*(\d{1,2})(?:\s*[.:,]\s*(\d{1,3}))?\s*[)\]]');

/// Lo que, escrito SOLO como letra, marca la canción como instrumental (ya
/// sin tildes, mayúsculas, espacios ni signos; ver INSTRUMENTALES arriba).
const _instrumentalWords = {
  'instrumental', 'instrumentales', 'instrumento', 'instrumentos', 'inst', 'instr',
  'sinletra', 'sinletras', 'sinvoz', 'sinvoces', 'notieneletra', 'notienevoces', 'notienevoz',
  'musicainstrumental', 'temainstrumental', 'cancioninstrumental', 'versioninstrumental',
  'instrumentalsinvoces', 'instrumentalsinletra', 'novocals', 'novocal', 'nolyrics',
};

/// ¿La letra dice sólo que la canción es instrumental?
bool isInstrumentalText(String text) {
  final notes = RegExp(r'[♪♫♬♩🎵🎶]').hasMatch(text);
  var t = text.replaceAll(_tag, ' ').replaceAll(_mark, ' ').replaceAll(_offset, ' ').toLowerCase();
  const from = 'áéíóúüñ', to = 'aeiouun';
  for (var i = 0; i < from.length; i++) {
    t = t.replaceAll(from[i], to[i]);
  }
  t = t.replaceAll(RegExp(r'[^a-z]'), '');
  if (t.isEmpty) return notes; // sólo notas musicales: "♪"
  return _instrumentalWords.contains(t);
}

/// ¿Parece una canción sin voces? (para no mostrar "no tiene letra").
bool looksInstrumental({String title = '', String album = '', String? genre}) {
  final words = RegExp(
      r'\binstrumental\b|\(inst\.?\)|\binst\.?\s*ver|\bkaraoke\b|\boff ?vocal\b|\bbgm\b|\bost\b|\bsoundtrack\b|\bbanda sonora\b|\boriginal score\b',
      caseSensitive: false);
  if (words.hasMatch(title) || words.hasMatch(album)) return true;
  final g = (genre ?? '').toLowerCase();
  return RegExp(r'instrumental|soundtrack|score|banda sonora|classical|cl[aá]sica|ambient|new age|lo-?fi|bgm').hasMatch(g);
}

Duration? _markTime(RegExpMatch m) {
  final min = int.parse(m.group(1)!), sec = int.parse(m.group(2)!);
  if (sec >= 60) return null;
  final fr = m.group(3);
  final ms = fr == null ? 0 : int.parse(fr.padRight(3, '0').substring(0, 3));
  return Duration(milliseconds: min * 60000 + sec * 1000 + ms);
}
final _offset = RegExp(r'\[offset:\s*([+-]?\d+)\s*\]', caseSensitive: false);

/// Interpreta texto LRC (o texto común). Público para las pruebas.
Lyrics? parseLyrics(String raw, String source) {
  var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  if (text.isEmpty) return null;
  // Renglones que son sólo un enlace (al principio de la letra): se sacan del
  // texto y se guardan aparte para mostrarlos como botón.
  String? url;
  final urlLine = RegExp(r'^\s*(https?://\S+)\s*$', caseSensitive: false);
  final kept = <String>[];
  var leading = true;
  for (final line in text.split('\n')) {
    final m = urlLine.firstMatch(line);
    if (m != null && (leading || url == null)) {
      url ??= m.group(1);
      continue;
    }
    if (line.trim().isNotEmpty) leading = false;
    kept.add(line);
  }
  text = kept.join('\n').trim();
  if (text.isEmpty) return null;
  if (isInstrumentalText(text)) return Lyrics(const [], false, source, url: url, instrumental: true);
  final off = int.tryParse(_offset.firstMatch(text)?.group(1) ?? '') ?? 0;
  final timed = <LyricLine>[];
  final plain = <LyricLine>[];
  for (final line in text.split('\n')) {
    final tags = _tag.allMatches(line).toList();
    if (tags.isEmpty) {
      // Encabezados LRC ([ar:], [ti:], [by:]...) no son letra.
      if (RegExp(r'^\[[a-zA-Z]+:.*\]$').hasMatch(line.trim())) continue;
      plain.add(LyricLine(null, line.trim()));
      continue;
    }
    final words = line.substring(tags.last.end).trim();
    for (final m in tags) {
      final min = int.parse(m.group(1)!);
      final sec = int.parse(m.group(2)!);
      final fr = m.group(3);
      final ms = fr == null ? 0 : int.parse(fr.padRight(3, '0').substring(0, 3));
      final t = Duration(milliseconds: min * 60000 + sec * 1000 + ms - off);
      timed.add(LyricLine(t.isNegative ? Duration.zero : t, words));
    }
  }
  if (timed.length >= 2) {
    timed.sort((a, b) => a.time!.compareTo(b.time!));
    return Lyrics(timed, true, source, url: url);
  }
  final parts = _sections(text);
  if (parts != null) return Lyrics(parts, true, source, url: url, sections: true);
  final lines = plain.isEmpty ? timed.map((l) => LyricLine(null, l.text)).toList() : plain;
  while (lines.isNotEmpty && lines.first.text.isEmpty) {
    lines.removeAt(0);
  }
  return lines.isEmpty ? null : Lyrics(lines, false, source, url: url);
}

final _cache = <String, Lyrics?>{};

/// Busca la letra de una canción (resultado guardado en memoria).
///
/// [stamp]: fecha de modificación del archivo; si cambió (p. ej. se editó la
/// letra con un programa de etiquetas), se vuelve a leer.
/// MÚSICA DE LA PC (pc_link.dart): la letra se le pide a la PC, que la lee de
/// su archivo igual que acá.
Future<Lyrics?> loadLyrics(String path, {int stamp = 0}) async {
  final key = '$path#$stamp';
  if (_cache.containsKey(key)) return _cache[key];
  Lyrics? res;
  try {
    final raw = conexionPc.usando ? await conexionPc.letra(path) : await rawLyrics(path);
    if (raw != null) res = parseLyrics(raw.$1, raw.$2);
  } catch (_) {}
  // (sin respuesta de la PC no se recuerda «sin letra»: se vuelve a pedir)
  if (res != null || !conexionPc.usando) _cache[key] = res;
  return res;
}

/// La letra SIN interpretar y de dónde salió ('lrc' = archivo al lado de la
/// canción; 'tag' = dentro de sus etiquetas). La usa [loadLyrics] y la PC para
/// mandársela al celular.
Future<(String, String)?> rawLyrics(String path) async {
  try {
    final dot = path.lastIndexOf('.');
    final base = dot > 0 ? path.substring(0, dot) : path;
    for (final ext in const ['.lrc', '.LRC', '.Lrc', '.txt']) {
      final f = File('$base$ext');
      // (Un .txt con el mismo nombre podría ser cualquier cosa: si pesa más
      // de 1 MB no es una letra y no se lee.)
      if (f.existsSync() && f.lengthSync() <= 1024 * 1024) {
        final bytes = await f.readAsBytes();
        String raw;
        try {
          raw = utf8.decode(bytes);
        } catch (_) {
          raw = latin1.decode(bytes);
        }
        if (parseLyrics(raw, 'lrc') != null) return (raw, 'lrc');
      }
    }
    final raw = await Isolate.run(() => _embedded(path));
    if (raw != null && parseLyrics(raw, 'tag') != null) return (raw, 'tag');
  } catch (_) {}
  return null;
}

String? _embedded(String path) {
  // Primero el lector propio (también entiende UNSYNCEDLYRICS de FLAC, la
  // letra de WMA y la de APEv2); después el general, de respaldo.
  final own = readEmbeddedLyricsTag(path);
  if (own != null && own.trim().isNotEmpty) return own;
  try {
    final dynamic m = readMetadata(File(path), getImage: false);
    final dynamic l = m.lyrics;
    if (l is String && l.trim().isNotEmpty) return l;
    if (l is List && l.isNotEmpty) return l.join('\n');
  } catch (_) {}
  return null;
}

/// Letra POR PARTES (ver arriba). null si no trae ninguna marca válida.
List<LyricLine>? _sections(String text) {
  final out = <LyricLine>[];
  var marks = 0;
  Duration current = Duration.zero;
  Duration? pending; // marca sola en su renglón: vale para el siguiente con texto
  var started = false;
  for (final raw in text.split('\n')) {
    final ms = _mark.allMatches(raw).toList();
    Duration? t;
    for (final m in ms) {
      t ??= _markTime(m);
    }
    final words = ms.isEmpty ? raw.trim() : raw.replaceAll(_mark, '').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    if (t != null) marks++;
    if (words.isEmpty) {
      if (t != null) {
        pending = t;
      } else if (started) {
        out.add(LyricLine(current, '')); // renglón vacío: separa estrofas
      }
      continue;
    }
    final start = t ?? pending;
    pending = null;
    if (start != null || !started) {
      // empieza una parte (la primera, aunque no tenga marca, desde 0:00)
      if (start != null) current = start;
      out.add(LyricLine(current, words, head: true));
    } else {
      out.add(LyricLine(current, words));
    }
    started = true;
  }
  if (marks == 0) return null;
  // Las partes deben ir en orden: si una marca quedó antes que la anterior
  // (error de tipeo), se ordena por tiempo conservando el orden de cada parte.
  var sorted = true;
  Duration? last;
  for (final l in out) {
    if (!l.head) continue;
    if (last != null && l.time! < last) sorted = false;
    last = l.time;
  }
  if (!sorted) {
    final blocks = <List<LyricLine>>[];
    for (final l in out) {
      if (l.head || blocks.isEmpty) blocks.add([]);
      blocks.last.add(l);
    }
    blocks.sort((a, b) => a.first.time!.compareTo(b.first.time!));
    return [for (final b in blocks) ...b];
  }
  return out;
}
