// DATOS PROPIOS DEL USUARIO (no salen de los archivos de música)
//
//  - Favoritas (corazón).
//  - Listas propias: crear, renombrar, borrar, agregar, quitar y reordenar.
//  - Historial: cuántas veces se escuchó cada canción y cuándo fue la última.
//
// Se guarda en userdata.json, en la carpeta privada de la app, al lado de la
// biblioteca. Las canciones se identifican por su ruta: si un archivo se mueve
// o se borra, simplemente deja de aparecer en las listas (no se pierde nada más).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'files.dart';

import '../models/track.dart';
import 'library.dart';

class Playlist {
  Playlist({required this.id, required this.name, required this.paths, required this.created});
  final String id;
  String name;
  final List<String> paths;
  final int created;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'paths': paths, 'created': created};
  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        id: j['id'] as String,
        name: j['name'] as String,
        paths: (j['paths'] as List).cast<String>().toList(),
        created: (j['created'] as int?) ?? 0,
      );
}

/// Lo escuchado en UN año (para el "Resumen del año").
///  · plays: reproducciones por canción (las que cuentan como "escuchada").
///  · ms: tiempo realmente escuchado por canción, en milisegundos.
///  · hours / months: tiempo escuchado por hora del día (0–23) y por mes.
///  · days: días del año (1–366) en los que sonó algo.
///  · seeded: reproducciones de ANTES de que existiera este registro (el
///    contador de siempre); se suman al año en que se empezó a registrar, así
///    el primer resumen también incluye lo escuchado antes.
class YearStats {
  final Map<String, int> plays = {};
  final Map<String, int> ms = {};
  final List<int> hours = List.filled(24, 0);
  final List<int> months = List.filled(12, 0);
  final Set<int> days = {};
  final Map<String, int> seeded = {};

  Map<String, dynamic> toJson() =>
      {'plays': plays, 'ms': ms, 'hours': hours, 'months': months, 'days': days.toList(), 'seeded': seeded};

  static YearStats fromJson(Map<String, dynamic> j) {
    final y = YearStats();
    (j['plays'] as Map? ?? const {}).forEach((k, v) => y.plays[k as String] = (v as num).toInt());
    (j['ms'] as Map? ?? const {}).forEach((k, v) => y.ms[k as String] = (v as num).toInt());
    final h = (j['hours'] as List?)?.map((e) => (e as num).toInt()).toList();
    if (h != null && h.length == 24) y.hours.setAll(0, h);
    final m = (j['months'] as List?)?.map((e) => (e as num).toInt()).toList();
    if (m != null && m.length == 12) y.months.setAll(0, m);
    y.days.addAll((j['days'] as List? ?? const []).map((e) => (e as num).toInt()));
    (j['seeded'] as Map? ?? const {}).forEach((k, v) => y.seeded[k as String] = (v as num).toInt());
    return y;
  }
}

class UserData extends ChangeNotifier {
  final Set<String> favorites = {};
  final List<Playlist> playlists = [];
  final Map<String, int> playCount = {};
  final Map<String, int> lastPlayed = {};

  /// Registro por año (clave: el año). Ver [YearStats].
  final Map<int, YearStats> years = {};

  /// Último año cuyo resumen ya se mostró solo (aviso de diciembre).
  int summaryShown = 0;

  File? _file;
  Timer? _save;
  AppLifecycleListener? _life;

  Future<void> init() async {
    final dir = await getApplicationSupportDirectory();
    _file = File('${dir.path}${Platform.pathSeparator}userdata.json');
    // Cada parte se lee por separado: si una viniera dañada, las demás
    // (favoritas, listas…) se cargan igual. Y si el archivo entero no se
    // puede leer, se guarda una COPIA antes de seguir: si no, el próximo
    // guardado lo pisaría y se perderían las favoritas y las listas.
    Map<String, dynamic>? j;
    try {
      if (_file!.existsSync()) j = jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      try {
        await _file!.copy('${_file!.path}.dañado-${DateTime.now().millisecondsSinceEpoch}');
      } catch (_) {}
    }
    if (j != null) {
      final d = j;
      void part(void Function() f) {
        try {
          f();
        } catch (_) {}
      }

      part(() => favorites.addAll((d['fav'] as List? ?? const []).whereType<String>()));
      part(() => playlists.addAll((d['lists'] as List? ?? const []).whereType<Map>().map((m) => Playlist.fromJson(m.cast<String, dynamic>()))));
      part(() => (d['count'] as Map? ?? const {}).forEach((k, v) {
            if (v is num) playCount['$k'] = v.toInt();
          }));
      part(() => (d['last'] as Map? ?? const {}).forEach((k, v) {
            if (v is num) lastPlayed['$k'] = v.toInt();
          }));
      part(() => (d['years'] as Map? ?? const {}).forEach((k, v) {
            final y = int.tryParse('$k');
            if (y != null && v is Map) {
              try {
                years[y] = YearStats.fromJson(v.cast<String, dynamic>());
              } catch (_) {}
            }
          }));
      part(() => summaryShown = (d['summaryShown'] as num?)?.toInt() ?? 0);
    }
    // Primera vez con el registro por año: lo escuchado hasta hoy (que no
    // tiene fecha) se suma al año actual, para que el resumen lo incluya.
    if (years.isEmpty && playCount.isNotEmpty) {
      years[DateTime.now().year] = YearStats()..seeded.addAll(playCount);
      _changed();
    }
    // Si la app pasa a segundo plano (y Android la puede cerrar), lo que
    // estaba esperando para guardarse se guarda ya.
    _life ??= AppLifecycleListener(onHide: () {
      if (_save?.isActive ?? false) {
        _save!.cancel();
        saveNow();
      }
    });
  }

  void _changed() {
    notifyListeners();
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 800), saveNow);
  }

  Future<void> saveNow() async {
    final f = _file;
    if (f == null) return;
    try {
      await writeAtomic(f, jsonEncode({
        'fav': favorites.toList(),
        'lists': [for (final p in playlists) p.toJson()],
        'count': playCount,
        'last': lastPlayed,
        'years': {for (final e in years.entries) '${e.key}': e.value.toJson()},
        'summaryShown': summaryShown,
      }));
    } catch (_) {}
  }

  // ── FAVORITAS ─────────────────────────────────────────────────────────────

  bool isFav(String path) => favorites.contains(path);

  void toggleFav(String path) {
    if (!favorites.remove(path)) favorites.add(path);
    _changed();
  }

  // ── LISTAS ────────────────────────────────────────────────────────────────

  Playlist? playlist(String id) => playlists.where((p) => p.id == id).firstOrNull;

  Playlist createPlaylist(String name, [List<String> paths = const []]) {
    final p = Playlist(
      id: DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      name: name.trim().isEmpty ? 'Nueva lista' : name.trim(),
      paths: List.of(paths),
      created: DateTime.now().millisecondsSinceEpoch,
    );
    playlists.add(p);
    _changed();
    return p;
  }

  void renamePlaylist(String id, String name) {
    final p = playlist(id);
    if (p == null || name.trim().isEmpty) return;
    p.name = name.trim();
    _changed();
  }

  void deletePlaylist(String id) {
    playlists.removeWhere((p) => p.id == id);
    _changed();
  }

  /// Agrega canciones al final. Devuelve cuántas se agregaron (las que ya
  /// estaban en la lista no se repiten).
  int addToPlaylist(String id, List<String> paths) {
    final p = playlist(id);
    if (p == null) return 0;
    final have = p.paths.toSet();
    var n = 0;
    for (final x in paths) {
      if (have.add(x)) {
        p.paths.add(x);
        n++;
      }
    }
    _changed();
    return n;
  }

  void removeFromPlaylist(String id, String path) {
    playlist(id)?.paths.remove(path);
    _changed();
  }

  /// Reordenar con la convención de Flutter (newIndex "antes de" en la lista original).
  void movePlaylistItem(String id, int oldIndex, int newIndex) {
    final p = playlist(id);
    if (p == null) return;
    if (newIndex > oldIndex) newIndex--;
    final x = p.paths.removeAt(oldIndex);
    p.paths.insert(newIndex.clamp(0, p.paths.length), x);
    _changed();
  }

  // ── HISTORIAL ─────────────────────────────────────────────────────────────

  /// Se llama cuando una canción se escuchó de verdad (ver AppAudio).
  void recordPlay(String path) {
    final now = DateTime.now();
    playCount[path] = (playCount[path] ?? 0) + 1;
    lastPlayed[path] = now.millisecondsSinceEpoch;
    final y = years.putIfAbsent(now.year, YearStats.new);
    y.plays[path] = (y.plays[path] ?? 0) + 1;
    _changed();
  }

  /// Tiempo realmente escuchado (lo manda el reproductor cada tanto, en
  /// tandas). Va al año, a la hora y al mes en que sonó.
  void recordListen(String path, int ms, DateTime at) {
    if (ms <= 0) return;
    final y = years.putIfAbsent(at.year, YearStats.new);
    y.ms[path] = (y.ms[path] ?? 0) + ms;
    y.hours[at.hour] += ms;
    y.months[at.month - 1] += ms;
    y.days.add(at.difference(DateTime(at.year)).inDays + 1);
    // Sin avisar a la interfaz (nadie muestra esto en vivo): sólo se guarda.
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 800), saveNow);
  }

  void markSummaryShown(int year) {
    summaryShown = year;
    _changed();
  }

  // ── LISTAS AUTOMÁTICAS (se arman al momento con la biblioteca actual) ─────

  List<Track> _resolve(Library lib, Iterable<String> paths) =>
      [for (final p in paths) lib.byPath[p]].whereType<Track>().toList();

  List<Track> favTracks(Library lib) {
    final l = _resolve(lib, favorites);
    l.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return l;
  }

  List<Track> playlistTracks(Library lib, String id) => _resolve(lib, playlist(id)?.paths ?? const []);

  // (Primero se descartan las canciones que ya no existen y DESPUÉS se toman
  // las primeras: antes las borradas ocupaban lugares y la lista salía corta.)
  List<Track> recent(Library lib, {int limit = 200}) {
    final e = lastPlayed.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return _resolve(lib, e.map((x) => x.key)).take(limit).toList();
  }

  List<Track> mostPlayed(Library lib, {int limit = 200}) {
    final e = playCount.entries.where((x) => x.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    return _resolve(lib, e.map((x) => x.key)).take(limit).toList();
  }

  /// "Agregadas recientemente": por fecha del archivo (cuándo se descargó/copió).
  List<Track> recentlyAdded(Library lib, {int limit = 300}) {
    // Ordenar miles de canciones en cada redibujo era trabajo tirado: se
    // recuerda el resultado mientras la biblioteca sea la misma lista.
    if (identical(_addedSrc, lib.tracks) && _addedLen == lib.tracks.length && _addedLimit == limit) {
      return _added;
    }
    final l = List.of(lib.tracks)..sort((a, b) => b.modified.compareTo(a.modified));
    _addedSrc = lib.tracks;
    _addedLen = lib.tracks.length;
    _addedLimit = limit;
    return _added = l.take(limit).toList();
  }

  Object? _addedSrc;
  int _addedLen = -1;
  int _addedLimit = -1;
  List<Track> _added = const [];
}
