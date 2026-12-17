// RESUMEN DEL AÑO — cálculo (sin interfaz; la pantalla está en
// ui/year_summary_view.dart).
//
// De dónde salen los datos (userdata.dart → YearStats):
//  · reproducciones de cada canción en el año (cuentan a los 30 s, o a la
//    mitad si es más corta) y tiempo realmente escuchado, por hora y por mes;
//  · lo escuchado ANTES de que existiera este registro ("seeded"), que se
//    suma al año en que se empezó a registrar. Como de eso no se sabe cuánto
//    duró cada escucha, se estima con la duración de la canción.
// Las canciones que ya no están en la biblioteca se saltean (no se puede
// mostrar su carátula ni su nombre).
//
// Artistas: cada artista de una colaboración suma por separado (igual que en
// la sección Artistas). Géneros: cada género de la etiqueta suma por separado.

import '../models/track.dart';
import 'library.dart';
import 'userdata.dart';

class RankItem<T> {
  RankItem(this.item, this.plays, this.ms);
  final T item;
  final int plays;
  final int ms;
}

class YearSummary {
  YearSummary({
    required this.year,
    required this.totalMs,
    required this.plays,
    required this.songs,
    required this.artistsCount,
    required this.activeDays,
    required this.topSongs,
    required this.topArtists,
    required this.topAlbums,
    required this.topGenres,
    required this.hours,
    required this.months,
    required this.newInLibrary,
    required this.hasRealTime,
    this.artistTrack = const {},
    this.librarySongs = 0,
    this.libraryArtists = 0,
  });

  /// Tamaño actual de la biblioteca (página "Tu biblioteca").
  final int librarySongs;
  final int libraryArtists;

  /// Para la imagen de cada artista: su canción más escuchada del año.
  final Map<String, Track> artistTrack;

  final int year;

  /// Tiempo total escuchado (real + estimado de lo de antes del registro).
  final int totalMs;
  final int plays;
  final int songs; // canciones distintas
  final int artistsCount; // artistas distintos
  final int activeDays; // días con música (0 si sólo hay datos de antes)
  final List<RankItem<Track>> topSongs;
  final List<RankItem<String>> topArtists; // nombre del artista
  final List<RankItem<Album>> topAlbums;
  final List<RankItem<String>> topGenres;
  final List<int> hours; // ms por hora del día
  final List<int> months; // ms por mes
  final int newInLibrary; // canciones que entraron a la biblioteca este año

  /// Hay datos de hora/mes (si no, esas pantallas se saltean).
  final bool hasRealTime;

  /// ¿Alcanza para un resumen? (no se muestra uno "vacío").
  bool get enough => plays >= 10 || totalMs >= 30 * 60000;

  int? get peakHour {
    if (!hasRealTime) return null;
    var best = 0;
    for (var i = 1; i < 24; i++) {
      if (hours[i] > hours[best]) best = i;
    }
    return hours[best] > 0 ? best : null;
  }

  int? get peakMonth {
    if (!hasRealTime) return null;
    var best = 0;
    for (var i = 1; i < 12; i++) {
      if (months[i] > months[best]) best = i;
    }
    return months[best] > 0 ? best : null;
  }
}

YearSummary computeYearSummary(int year, Library lib, UserData u) {
  final y = u.years[year] ?? YearStats();
  final plays = <String, int>{};
  final ms = <String, int>{};
  void addPlays(String p, int n) => plays[p] = (plays[p] ?? 0) + n;
  y.plays.forEach(addPlays);
  y.seeded.forEach(addPlays);
  y.ms.forEach((p, v) => ms[p] = (ms[p] ?? 0) + v);
  // Lo de antes del registro: tiempo estimado con la duración de la canción.
  y.seeded.forEach((p, n) {
    final d = lib.byPath[p]?.durationMs ?? 0;
    if (d > 0) ms[p] = (ms[p] ?? 0) + d * n;
  });

  final songsRank = <RankItem<Track>>[];
  final artistPlays = <String, int>{}, artistMs = <String, int>{};
  final genrePlays = <String, int>{}, genreMs = <String, int>{};
  final albumPlays = <String, int>{}, albumMs = <String, int>{};
  var totalPlays = 0, totalMs = 0;
  for (final e in {...plays.keys, ...ms.keys}) {
    final t = lib.byPath[e];
    if (t == null) continue;
    final n = plays[e] ?? 0, m = ms[e] ?? 0;
    if (n == 0 && m == 0) continue;
    totalPlays += n;
    totalMs += m;
    songsRank.add(RankItem(t, n, m));
    for (final a in lib.artistsOf(t)) {
      if (a.trim().isEmpty) continue;
      artistPlays[a] = (artistPlays[a] ?? 0) + n;
      artistMs[a] = (artistMs[a] ?? 0) + m;
    }
    for (final g in genresOf(t.genre)) {
      genrePlays[g] = (genrePlays[g] ?? 0) + n;
      genreMs[g] = (genreMs[g] ?? 0) + m;
    }
    albumPlays[t.albumKey] = (albumPlays[t.albumKey] ?? 0) + n;
    albumMs[t.albumKey] = (albumMs[t.albumKey] ?? 0) + m;
  }
  int byPlaysThenMs<T>(RankItem<T> a, RankItem<T> b) {
    final c = b.plays.compareTo(a.plays);
    return c != 0 ? c : b.ms.compareTo(a.ms);
  }

  songsRank.sort(byPlaysThenMs);
  final artistTrack = <String, Track>{};
  for (final r in songsRank) {
    for (final a in lib.artistsOf(r.item)) {
      artistTrack.putIfAbsent(a, () => r.item);
    }
  }
  final artists = [for (final k in artistPlays.keys) RankItem(k, artistPlays[k]!, artistMs[k] ?? 0)]..sort(byPlaysThenMs);
  // (Géneros sin ninguna reproducción completa no se muestran: salían "0 %".)
  final genres = [
    for (final k in genrePlays.keys)
      if (genrePlays[k]! > 0) RankItem(k, genrePlays[k]!, genreMs[k] ?? 0),
  ]..sort(byPlaysThenMs);
  // Álbumes: sólo los "de verdad" (con nombre en las etiquetas).
  final albumsByKey = {for (final a in lib.albums) a.tracks.first.albumKey: a};
  final albums = <RankItem<Album>>[
    for (final k in albumPlays.keys)
      if (albumsByKey[k] != null && !albumsByKey[k]!.tracks.first.albumFromFolder)
        RankItem(albumsByKey[k]!, albumPlays[k]!, albumMs[k] ?? 0),
  ]..sort(byPlaysThenMs);

  final from = DateTime(year).millisecondsSinceEpoch, to = DateTime(year + 1).millisecondsSinceEpoch;
  final added = lib.tracks.where((t) => t.modified >= from && t.modified < to).length;
  final real = y.hours.any((h) => h > 0);

  return YearSummary(
    year: year,
    totalMs: totalMs,
    plays: totalPlays,
    songs: songsRank.length,
    artistsCount: artists.length,
    activeDays: y.days.length,
    topSongs: songsRank.take(5).toList(),
    topArtists: artists.take(5).toList(),
    topAlbums: albums.take(3).toList(),
    topGenres: genres.take(3).toList(),
    hours: List.of(y.hours),
    months: List.of(y.months),
    newInLibrary: added,
    hasRealTime: real,
    artistTrack: artistTrack,
    librarySongs: lib.tracks.length,
    libraryArtists: lib.artists.length,
  );
}

/// Chequeo rápido (sin armar el resumen): ¿hay música suficiente en [year]?
/// Reproducciones contadas en [year] (incluye las heredadas del conteo
/// histórico). Una canción cuenta como escuchada a los 30 s, o a la mitad si
/// dura menos de un minuto.
int yearPlayCount(UserData u, int year) {
  final y = u.years[year];
  if (y == null) return 0;
  var n = 0;
  for (final v in y.plays.values) {
    n += v;
  }
  for (final v in y.seeded.values) {
    n += v;
  }
  return n;
}

/// Mínimo de reproducciones para desbloquear el resumen.
const kSummaryMinPlays = 10;

bool yearHasData(UserData u, int year) => yearPlayCount(u, year) >= kSummaryMinPlays;

/// Año del resumen que corresponde mostrar SOLO hoy (o null):
///  · del 1 de diciembre al 31: el año que termina;
///  · del 1 al 15 de enero: el año que acaba de terminar (si no se vio).
int? summaryYearFor(DateTime now) {
  if (now.month == 12) return now.year;
  if (now.month == 1 && now.day <= 15) return now.year - 1;
  return null;
}
