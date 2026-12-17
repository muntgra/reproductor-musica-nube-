// CANCIONES REPETIDAS
//
// Busca la misma canción guardada más de una vez (por ejemplo un MP3 y un
// FLAC del mismo tema, o una copia en Descargas). Se consideran "la misma"
// cuando coinciden:
//  · el título, sin importar mayúsculas, tildes, signos ni agregados como
//    "(Remastered 2011)", "[Live]", "- Radio Edit" o "feat. Alguien";
//  · el artista principal (el primero, comparado igual de flexible);
//  · y la duración, con hasta 3 segundos de diferencia (si se conocen las
//    dos). Así una versión en vivo o extendida, que dura distinto, NO cuenta
//    como repetida.
// Quedan afuera las canciones sin artista en las etiquetas.
// No borra nada sola: la pantalla (ui/duplicates_view.dart) muestra los
// grupos y el usuario decide qué archivo borrar.

import '../models/track.dart';

/// Título "limpio" para comparar.
String duplicateTitleKey(String title) {
  var t = title.toLowerCase();
  // Agregados entre paréntesis o corchetes: (Remastered), [Live], (feat. X)…
  t = t.replaceAll(RegExp(r'[\(\[][^\)\]]*[\)\]]'), ' ');
  // " - Remastered 2011", " - Radio Edit", " - Live"…
  t = t.replaceAll(RegExp(r'\s[-–]\s.*$'), ' ');
  // "feat. X" / "ft. X" al final sin paréntesis.
  t = t.replaceAll(RegExp(r'\s(feat\.?|ft\.?|featuring)\s.*$'), ' ');
  // Número de pista al principio del nombre ("03 Canción", "03. Canción").
  t = t.replaceAll(RegExp(r'^\s*\d{1,3}\s*[-.)]?\s+'), '');
  return looseKey(t);
}

String _artistKey(String artist) {
  final first = artist.split(RegExp(r'\s*(;|/|,|&| feat\.? | ft\.? | x )\s*', caseSensitive: false)).first;
  return looseKey(first);
}

/// Grupos de canciones repetidas (de 2 o más), ordenados por título.
List<List<Track>> findDuplicates(List<Track> tracks) {
  final byKey = <String, List<Track>>{};
  for (final t in tracks) {
    // Sin artista en las etiquetas (el nombre sale del archivo): no se puede
    // saber si dos "Pista 1" son la misma canción; se dejan afuera.
    if (t.artist.trim().isEmpty || t.artist == 'Artista desconocido') continue;
    final tk = duplicateTitleKey(t.title);
    if (tk.length < 2) continue;
    byKey.putIfAbsent('$tk\u0001${_artistKey(t.artist)}', () => []).add(t);
  }
  final out = <List<Track>>[];
  for (final g in byKey.values) {
    if (g.length < 2) continue;
    // Dentro del grupo, se separan las de duración muy distinta.
    g.sort((a, b) => (a.durationMs ?? 0).compareTo(b.durationMs ?? 0));
    var cur = <Track>[g.first];
    for (final t in g.skip(1)) {
      final a = cur.last.durationMs, b = t.durationMs;
      final close = a == null || b == null || a == 0 || b == 0 || (a - b).abs() <= 3000;
      if (close) {
        cur.add(t);
      } else {
        if (cur.length > 1) out.add(cur);
        cur = [t];
      }
    }
    if (cur.length > 1) out.add(cur);
  }
  out.sort((a, b) => a.first.title.toLowerCase().compareTo(b.first.title.toLowerCase()));
  return out;
}
