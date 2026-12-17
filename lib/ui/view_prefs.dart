// FILTRAR Y ORDENAR — lógica COMPARTIDA por la PC y el celular
//
// Cada vista (Álbumes, Artistas, Géneros, Carpetas, y cada lista de
// canciones) recuerda mientras la app está abierta:
//   · el texto de su buscador propio (filtra SOLO esa vista),
//   · por qué se ordena y si va de menor a mayor o al revés.
// La PC lo muestra en una barra arriba de cada sección (desktop.dart,
// _ViewToolbar) y el celular en un buscador + píldoras (home.dart,
// MobileViewTools). Las reglas de orden están acá una sola vez, así las dos
// interfaces ordenan exactamente igual.

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../i18n.dart';
import '../models/track.dart';
import '../services/cover_colors.dart';

class ViewPrefs extends ChangeNotifier {
  ViewPrefs() {
    // Ordenar por color: a medida que se calculan los colores de las
    // carátulas (en segundo plano), las listas se reacomodan.
    coverColors.addListener(notifyListeners);
  }

  final _filter = <String, String>{};
  final _sort = <String, String>{};
  final _desc = <String, bool>{};
  final _hue = <String, double>{};

  /// Color elegido para "Ordenar por color" (posición en la rueda de pintor,
  /// 0 = rojo). Cada vista recuerda el suyo.
  double hueOf(String v) => _hue[v] ?? 0;
  void setHue(String v, double ryb) {
    _hue[v] = ryb % 360;
    notifyListeners();
  }

  String filterOf(String v) => _filter[v] ?? '';
  /// Canciones de la Librería (celular "m:songs" y PC "songs"): de fábrica,
  /// las agregadas más recientemente primero. Las demás vistas usan [def].
  static const _newestFirst = {'m:songs', 'songs'};
  String sortOf(String v, String def) => _sort[v] ?? (_newestFirst.contains(v) ? 'added' : def);
  bool descOf(String v, {bool def = false}) => _desc[v] ?? def;

  void setFilter(String v, String q) {
    _filter[v] = q;
    notifyListeners();
  }

  /// Cambia el orden; [descending] fija la dirección (si no, la conserva).
  void setSort(String v, String s, {bool? descending}) {
    _sort[v] = s;
    if (descending != null) _desc[v] = descending;
    notifyListeners();
  }

  void flip(String v, {bool def = false}) {
    _desc[v] = !descOf(v, def: def);
    notifyListeners();
  }
}

final viewPrefs = ViewPrefs();

/// Texto en minúsculas y sin tildes, para comparar y ordenar.
String foldText(String s) {
  // RENDIMIENTO: recorre los códigos de letra sin crear una lista de
  // caracteres; si el texto no tiene tildes (lo más común) no copia nada.
  final low = s.toLowerCase();
  var plain = true;
  for (var i = 0; i < low.length; i++) {
    if (low.codeUnitAt(i) > 127) {
      plain = false;
      break;
    }
  }
  if (plain) return low;
  const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const to = 'aaaaaeeeeiiiiooooouuuunc';
  final b = StringBuffer();
  for (var i = 0; i < low.length; i++) {
    final c = low.codeUnitAt(i);
    if (c < 128) {
      b.writeCharCode(c);
      continue;
    }
    final k = from.indexOf(low[i]);
    if (k >= 0) {
      b.write(to[k]);
    } else {
      b.writeCharCode(c);
    }
  }
  return b.toString();
}

/// ¿[text] contiene TODAS las palabras de [q]? (sin importar mayúsculas ni tildes)
bool matchesQuery(String text, String q) {
  if (q.trim().isEmpty) return true; // sin filtro: no hay nada que comparar
  final words = foldText(q).split(' ').where((w) => w.isNotEmpty);
  final t = foldText(text);
  return words.every(t.contains);
}

/// Una forma de ordenar: nombre que se muestra y si por defecto va de mayor a menor.
class SortOption {
  /// Nombre en español (clave de traducción); [label] lo da en el idioma elegido.
  final String _label;
  final bool descByDefault;
  const SortOption(this._label, {this.descByDefault = false});
  String get label => tr(_label);
}

/// Ordena [l] por cercanía al color elegido en la vista (ver cover_colors.dart).
/// La clave se calcula una vez por elemento (no en cada comparación).
void sortByColor<T>(List<T> l, String view, Color? Function(T) colorOf) {
  final target = viewPrefs.hueOf(view);
  final key = {for (final x in l) x: colorSortKey(colorOf(x), target)};
  l.sort((a, b) => key[a]!.compareTo(key[b]!));
}

/// Opción "Color" (va en todas las vistas).
const colorSort = SortOption('Color');

int _newest(List<Track> l) => l.fold(0, (m, t) => t.modified > m ? t.modified : m);

List<T> _finish<T>(List<T> l, String view, Map<String, SortOption> opts, String sort) {
  final desc = viewPrefs.descOf(view, def: opts[sort]?.descByDefault ?? false);
  return desc ? l.reversed.toList() : l;
}

// RENDIMIENTO: cada vista recuerda su última lista ya filtrada y ordenada.
// Antes se volvía a filtrar y ordenar cada vez que la pestaña se armaba (al
// deslizar entre Canciones, Álbumes, Artistas…), aunque nada hubiera cambiado.
final _viewCache = <String, (String, Object)>{};

List<T> _memo<T>(String view, List<T> all, Map<String, SortOption> opts, String def, List<T> Function() compute) {
  final sort = viewPrefs.sortOf(view, def);
  final key = '${identityHashCode(all)}|${all.length}|$sort|${viewPrefs.descOf(view, def: opts[sort]?.descByDefault ?? false)}'
      '|${viewPrefs.filterOf(view)}|${sort == 'color' ? '${viewPrefs.hueOf(view)}|${coverColors.version}' : ''}';
  final hit = _viewCache[view];
  if (hit != null && hit.$1 == key) return hit.$2 as List<T>;
  final r = compute();
  _viewCache[view] = (key, r);
  return r;
}

// ── Canciones (celular; la tabla de la PC tiene sus columnas propias) ───────
const songSorts = {
  'title': SortOption('Título'),
  'artist': SortOption('Artista'),
  'album': SortOption('Álbum'),
  'added': SortOption('Agregadas recientemente', descByDefault: true),
  'duration': SortOption('Duración', descByDefault: true),
  'year': SortOption('Año', descByDefault: true),
  'color': colorSort,
};

// RENDIMIENTO: ordenar 4000 canciones en cada redibujo era caro; el resultado
// se guarda y se reutiliza mientras no cambien la biblioteca, el filtro, el
// orden ni (si se ordena por color) los colores calculados.
final _songsCache = <String, (String, List<Track>)>{};

List<Track> viewSongs(List<Track> all, String view) {
  final sortKey = viewPrefs.sortOf(view, 'title');
  final key = '${identityHashCode(all)}|${all.length}|$sortKey|${viewPrefs.descOf(view, def: songSorts[sortKey]?.descByDefault ?? false)}'
      '|${viewPrefs.filterOf(view)}|${sortKey == 'color' ? '${viewPrefs.hueOf(view)}|${coverColors.version}' : ''}';
  final hit = _songsCache[view];
  if (hit != null && hit.$1 == key) return hit.$2;
  final r = _viewSongs(all, view);
  _songsCache[view] = (key, r);
  return r;
}

List<Track> _viewSongs(List<Track> all, String view) {
  final q = viewPrefs.filterOf(view);
  final l = q.isEmpty ? [...all] : all.where((t) => matchesQuery(t.title, q)).toList();
  final sort = viewPrefs.sortOf(view, 'title');
  if (sort == 'color') {
    sortByColor<Track>(l, view, trackColor);
    return _finish(l, view, songSorts, sort);
  }
  // El texto sin tildes se calcula una vez por canción (no en cada comparación).
  final fold = <Track, String>{};
  String k(Track t, String Function(Track) f) => fold[t] ??= foldText(f(t));
  l.sort((a, b) => switch (sort) {
        'artist' => k(a, (t) => '${t.artist}\u0001${t.title}').compareTo(k(b, (t) => '${t.artist}\u0001${t.title}')),
        'album' => k(a, (t) => t.album) != k(b, (t) => t.album)
            ? k(a, (t) => t.album).compareTo(k(b, (t) => t.album))
            : (a.trackNo ?? 999).compareTo(b.trackNo ?? 999),
        'added' => a.modified.compareTo(b.modified),
        'duration' => (a.durationMs ?? 0).compareTo(b.durationMs ?? 0),
        'year' => (a.year ?? 0).compareTo(b.year ?? 0),
        _ => k(a, (t) => t.title).compareTo(k(b, (t) => t.title)),
      });
  return _finish(l, view, songSorts, sort);
}

// ── Álbumes ──────────────────────────────────────────────────────────────────
const albumSorts = {
  'name': SortOption('Nombre'),
  'artist': SortOption('Artista'),
  'added': SortOption('Agregados recientemente', descByDefault: true),
  'year': SortOption('Año', descByDefault: true),
  'count': SortOption('Cantidad de canciones', descByDefault: true),
  'color': colorSort,
};

List<Album> viewAlbums(List<Album> all, String view) =>
    _memo(view, all, albumSorts, 'name', () => _viewAlbums(all, view));

List<Album> _viewAlbums(List<Album> all, String view) {
  final q = viewPrefs.filterOf(view);
  final l = all.where((a) => matchesQuery(a.name, q)).toList();
  final sort = viewPrefs.sortOf(view, 'name');
  if (sort == 'color') {
    sortByColor<Album>(l, view, (a) => groupColor(a.tracks, a.tracks.isEmpty ? a.name : a.tracks.first.coverSeed));
    return _finish(l, view, albumSorts, sort);
  }
  l.sort((a, b) => switch (sort) {
        'artist' => foldText(a.artist).compareTo(foldText(b.artist)),
        'added' => _newest(a.tracks).compareTo(_newest(b.tracks)),
        'year' => (a.year ?? 0).compareTo(b.year ?? 0),
        'count' => a.tracks.length.compareTo(b.tracks.length),
        _ => foldText(a.name).compareTo(foldText(b.name)),
      });
  return _finish(l, view, albumSorts, sort);
}

// ── Artistas ─────────────────────────────────────────────────────────────────
const artistSorts = {
  'name': SortOption('Nombre'),
  'count': SortOption('Cantidad de canciones', descByDefault: true),
  'albums': SortOption('Cantidad de álbumes', descByDefault: true),
  'added': SortOption('Agregados recientemente', descByDefault: true),
  'color': colorSort,
};

List<Artist> viewArtists(List<Artist> all, String view) =>
    _memo(view, all, artistSorts, 'name', () => _viewArtists(all, view));

List<Artist> _viewArtists(List<Artist> all, String view) {
  final q = viewPrefs.filterOf(view);
  final l = all.where((a) => matchesQuery(a.name, q)).toList();
  final sort = viewPrefs.sortOf(view, 'name');
  if (sort == 'color') {
    sortByColor<Artist>(l, view, (a) => groupColor(a.tracks, a.name));
    return _finish(l, view, artistSorts, sort);
  }
  l.sort((a, b) => switch (sort) {
        'count' => a.tracks.length.compareTo(b.tracks.length),
        'albums' => a.albumCount.compareTo(b.albumCount),
        'added' => _newest(a.tracks).compareTo(_newest(b.tracks)),
        _ => foldText(a.name).compareTo(foldText(b.name)),
      });
  return _finish(l, view, artistSorts, sort);
}

// ── Géneros ──────────────────────────────────────────────────────────────────
const genreSorts = {
  'name': SortOption('Nombre'),
  'count': SortOption('Cantidad de canciones', descByDefault: true),
  'added': SortOption('Agregados recientemente', descByDefault: true),
  'color': colorSort,
};

List<Genre> viewGenres(List<Genre> all, String view) =>
    _memo(view, all, genreSorts, 'name', () => _viewGenres(all, view));

List<Genre> _viewGenres(List<Genre> all, String view) {
  final q = viewPrefs.filterOf(view);
  final l = all.where((g) => matchesQuery(g.name, q)).toList();
  final sort = viewPrefs.sortOf(view, 'name');
  if (sort == 'color') {
    sortByColor<Genre>(l, view, (g) => groupColor(g.tracks, g.name));
    return _finish(l, view, genreSorts, sort);
  }
  l.sort((a, b) => switch (sort) {
        'count' => a.tracks.length.compareTo(b.tracks.length),
        'added' => _newest(a.tracks).compareTo(_newest(b.tracks)),
        _ => foldText(a.name).compareTo(foldText(b.name)),
      });
  return _finish(l, view, genreSorts, sort);
}

// ── Carpetas ─────────────────────────────────────────────────────────────────
const folderSorts = {
  'name': SortOption('Nombre'),
  'count': SortOption('Cantidad de canciones', descByDefault: true),
  'added': SortOption('Agregadas recientemente', descByDefault: true),
  'color': colorSort,
};

List<Folder> viewFolders(List<Folder> all, String view) =>
    _memo(view, all, folderSorts, 'name', () => _viewFolders(all, view));

List<Folder> _viewFolders(List<Folder> all, String view) {
  final q = viewPrefs.filterOf(view);
  final l = all.where((f) => matchesQuery('${f.name} ${f.path}', q)).toList();
  final sort = viewPrefs.sortOf(view, 'name');
  if (sort == 'color') {
    sortByColor<Folder>(l, view, (f) => groupColor(f.tracks, f.name));
    return _finish(l, view, folderSorts, sort);
  }
  l.sort((a, b) => switch (sort) {
        'count' => a.tracks.length.compareTo(b.tracks.length),
        'added' => _newest(a.tracks).compareTo(_newest(b.tracks)),
        _ => foldText(a.name).compareTo(foldText(b.name)),
      });
  return _finish(l, view, folderSorts, sort);
}
