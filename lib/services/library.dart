// BIBLIOTECA MUSICAL
//
// Fuente única de verdad de "qué canciones hay". La interfaz escucha a este
// ChangeNotifier y se redibuja cuando termina un escaneo.
//
// - Caché: library.json en la carpeta privada de la app. Al abrir la app se
//   carga al instante y después se re-escanea en segundo plano (incremental).
// - Permisos: en Android 11+ se pide "Acceso a todos los archivos" para poder
//   leer cualquier formato en cualquier carpeta; en Android ≤10, almacenamiento.
// - Agrupaciones (álbumes, artistas, carpetas) se recalculan tras cada escaneo.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core.dart' show afterIntro;
import 'pc_link.dart';
import '../i18n.dart';
import '../models/track.dart';
import 'audio_kind.dart';
import 'files.dart';
import 'scanner.dart';
import 'settings.dart';

enum LibraryState { needsPermission, loading, ready }

// Funciones sueltas a propósito: el trabajo que se manda a otro hilo solo debe
// llevar los datos que necesita (una lista de rutas), nunca el objeto Library
// entero, que no se puede copiar entre hilos.
Future<List<List<Object>>> _listInIsolate(List<String> roots, bool personal, List<String> files) =>
    Isolate.run(() => listAudioFiles(roots, personal: personal, files: files));
Future<List<Map<String, dynamic>>> _parseInIsolate(List<List<Object>> batch, String coversDir) =>
    Isolate.run(() => parseBatch(batch, coversDir));

class Library extends ChangeNotifier {
  Library(this.settings);
  final Settings settings;

  LibraryState state = LibraryState.loading;
  bool scanning = false;
  bool _busy = false; // hay una revisión en marcha (visible o de fondo)
  int scanDone = 0;
  int scanTotal = 0;

  /// La MÚSICA (lo que se ve en Canciones, Álbumes, Artistas, mezclas…).
  List<Track> tracks = const [];

  /// Notas de voz, audios de WhatsApp y grabaciones (ver audio_kind.dart):
  /// sólo en la lista automática "Audios", de la más nueva a la más vieja.
  List<Track> audios = const [];

  /// Todo junto (música + audios): lo que se guarda y se vuelve a revisar.
  List<Track> allTracks = const [];
  List<Album> albums = const [];
  List<Artist> artists = const [];
  List<Folder> folders = const [];
  List<Genre> genres = const [];
  final Map<String, Track> byPath = {};

  AppLifecycleListener? _lifecycle;
  bool _rescanAgain = false;
  bool _rescanAgainFull = false;
  Timer? _saveTimer;

  late Directory _dataDir;
  late Directory _coversDir;
  /// La caché de la biblioteca. MÚSICA DE LA PC (pc_link.dart): con «Escuchar
  /// la música de la PC» encendido la biblioteca es la de la PC y se guarda
  /// APARTE (library_pc.json): la del celular queda intacta en library.json y
  /// vuelve tal cual al apagarlo.
  File get _cacheFile => File('${_dataDir.path}${Platform.pathSeparator}${conexionPc.usando ? 'library_pc.json' : 'library.json'}');

  /// La biblioteca es la de la PC (no se escanea nada en este aparato).
  bool get dePc => conexionPc.usando;

  Future<void> init() async {
    _dataDir = await getApplicationSupportDirectory();
    _coversDir = Directory('${_dataDir.path}${Platform.pathSeparator}covers');
    if (!_coversDir.existsSync()) _coversDir.createSync(recursive: true);
    await _loadCache();
    // Android: si el permiso se da desde los Ajustes del sistema y se vuelve a
    // la app, se detecta al volver (antes había que cerrar y abrir la app).
    _lifecycle = AppLifecycleListener(
      onHide: () => _foreground = false,
      onResume: () async {
        _foreground = true;
        if (dePc) {
          if (DateTime.now().millisecondsSinceEpoch - conexionPc.ultimaSincro > 60000) conexionPc.sincronizar();
          return;
        }
        if (state == LibraryState.needsPermission && await hasPermission()) {
          state = LibraryState.ready;
          notifyListeners();
          rescan();
        } else if (state == LibraryState.ready &&
            DateTime.now().difference(_lastScan) > const Duration(seconds: 20)) {
          // Volviste a la app: se revisa si hay música nueva o cambiada.
          rescan(quiet: true);
        }
      },
    );
    // Cambio de idioma: los nombres armados por la app ("Varios artistas")
    // se rehacen en el idioma nuevo.
    appLang.addListener(() {
      _apply(List.of(allTracks));
      notifyListeners();
    });
    if (dePc) {
      // Música de la PC: no hace falta permiso de archivos ni escanear nada;
      // la lista guardada se ve al instante y se actualiza desde la PC.
      state = LibraryState.ready;
      notifyListeners();
      afterIntro().then((_) => conexionPc.sincronizar());
      conexionPc.revisarCadaTanto();
      return;
    }
    _startWatching();
    if (await hasPermission()) {
      state = LibraryState.ready;
      notifyListeners();
      // La revisión de la carpeta (canciones nuevas o cambiadas) espera a que
      // termine la intro: hecha durante, la trababa. La caché ya se ve al instante.
      // (Sin canciones guardadas —primera vez— arranca ya: no hay nada que mostrar.)
      if (allTracks.isEmpty) {
        rescan();
      } else {
        afterIntro().then((_) => rescan());
      }
    } else {
      state = LibraryState.needsPermission;
      notifyListeners();
    }
  }

  // ── PERMISOS ──────────────────────────────────────────────────────────────

  Future<bool> hasPermission() async {
    if (!Platform.isAndroid) return true;
    if (await Permission.manageExternalStorage.isGranted) return true;
    // Android ≤10 no tiene "todos los archivos": alcanza con almacenamiento.
    if (await Permission.storage.isGranted) return true;
    // Android 13+: con "Música y audio" alcanza para lo común; ya no se insiste
    // con la pantalla de permisos (en Ajustes queda la opción de dar acceso total).
    return await Permission.audio.isGranted;
  }

  /// ¿Puede leer cualquier archivo y carpeta? (para formatos poco comunes).
  Future<bool> hasFullAccess() async {
    if (!Platform.isAndroid) return true;
    return await Permission.manageExternalStorage.isGranted || await Permission.storage.isGranted;
  }

  /// Pide el permiso. En Android 11+ abre la pantalla del sistema "Acceso a
  /// todos los archivos" donde hay que activar el interruptor de la app.
  Future<void> requestPermission() async {
    if (Platform.isAndroid) {
      var ok = (await Permission.manageExternalStorage.request()).isGranted;
      if (!ok) ok = (await Permission.storage.request()).isGranted;
      if (!ok) ok = (await Permission.audio.request()).isGranted;
      // Notificaciones (Android 13+): para los controles en la barra.
      await Permission.notification.request();
      if (!ok) return;
    }
    state = LibraryState.ready;
    notifyListeners();
    await rescan();
  }

  // ── CARPETAS ──────────────────────────────────────────────────────────────

  /// Carpetas a escanear. De fábrica: en Android todo el almacenamiento
  /// interno; en Windows "Música" y "Descargas" del usuario. Pero son sólo el
  /// punto de partida: el usuario puede quitar CUALQUIERA (también éstas) y
  /// agregar las que quiera. Si las quita todas, no se escanea nada.
  List<String> get scanRoots => settings.foldersSet ? settings.folders : defaultRoots;

  /// Vuelve a las carpetas de fábrica.
  void resetFolders() {
    settings.resetFolders();
    _startWatching();
    rescan();
  }

  /// iPhone: carpeta "Documentos" de la app. Con UIFileSharingEnabled (ver
  /// ios/Runner/Info.plist) aparece en la app Archivos como
  /// "En mi iPhone → Música JB", y desde la compu en el Finder / iTunes. Es la
  /// ÚNICA carpeta que una app puede leer libremente en el iPhone.
  static String? appleMusicDir;

  static Future<void> prepareAppleFolder() async {
    if (!Platform.isIOS) return;
    try {
      final d = await getApplicationDocumentsDirectory();
      appleMusicDir = d.path;
    } catch (_) {}
  }

  /// iPhone: copia a la carpeta de la app las canciones elegidas con el
  /// selector del sistema (Archivos, iCloud Drive, Descargas…). Si ya hay un
  /// archivo con ese nombre se agrega " (2)", " (3)"… Devuelve cuántas copió.
  Future<int> importFiles(List<String> paths) async {
    final dir = appleMusicDir;
    if (dir == null) return 0;
    var n = 0;
    for (final src in paths) {
      try {
        final name = src.split('/').last;
        final dot = name.lastIndexOf('.');
        final base = dot > 0 ? name.substring(0, dot) : name;
        final ext = dot > 0 ? name.substring(dot) : '';
        var dest = '$dir/$name';
        for (var i = 2; File(dest).existsSync(); i++) {
          dest = '$dir/$base ($i)$ext';
        }
        await File(src).copy(dest);
        n++;
      } catch (_) {}
    }
    if (n > 0) await rescan(quiet: true);
    return n;
  }

  static List<String> get defaultRoots {
    if (Platform.isAndroid) return ['/storage/emulated/0'];
    if (Platform.isIOS) return [if (appleMusicDir != null) appleMusicDir!];
    final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '';
    final s = Platform.pathSeparator;
    return ['$home${s}Music', '$home${s}Downloads'];
  }

  /// Accesos rápidos para agregar carpetas sin usar el selector del sistema
  /// (en Android, el selector NO deja elegir "Descargas" ni la raíz del teléfono:
  /// "No se puede usar esta carpeta"). Solo se listan las que existen.
  static List<(String, String)> quickFolders({bool withDrives = false}) {
    final out = <(String, String)>[];
    void add(String label, String path) {
      try {
        if (Directory(path).existsSync()) out.add((label, path));
      } catch (_) {}
    }

    if (Platform.isAndroid) {
      const root = '/storage/emulated/0';
      add(tr('Todo el teléfono'), root);
      add(tr('Descargas'), '$root/Download');
      add(tr('Música'), '$root/Music');
      try {
        for (final d in Directory('/storage').listSync(followLinks: false)) {
          final name = d.path.split('/').last;
          if (d is Directory && name != 'emulated' && name != 'self') add(trf('Tarjeta SD ({0})', [name]), d.path);
        }
      } catch (_) {}
    } else if (Platform.isMacOS) {
      final home = Platform.environment['HOME'] ?? '';
      add(tr('Música'), '$home/Music');
      add(tr('Descargas'), '$home/Downloads');
      add(tr('Escritorio'), '$home/Desktop');
      add(tr('Documentos'), '$home/Documents');
      if (withDrives) {
        // Discos externos y pendrives.
        try {
          for (final d in Directory('/Volumes').listSync(followLinks: false)) {
            final name = d.path.split('/').last;
            if (d is Directory && name != 'Macintosh HD') add(trf('Disco {0}', [name]), d.path);
          }
        } catch (_) {}
      }
    } else if (Platform.isWindows) {
      final home = Platform.environment['USERPROFILE'] ?? '';
      add(tr('Música'), '$home\\Music');
      add(tr('Descargas'), '$home\\Downloads');
      add(tr('Escritorio'), '$home\\Desktop');
      add(tr('Documentos'), '$home\\Documents');
      if (withDrives) {
        for (var c = 'D'.codeUnitAt(0); c <= 'Z'.codeUnitAt(0); c++) {
          add(trf('Disco {0}:', [String.fromCharCode(c)]), '${String.fromCharCode(c)}:\\');
        }
      }
    }
    return out;
  }

  static List<(String, String)> _quickWithDrives() => quickFolders(withDrives: true);

  static Future<List<(String, String)>>? _quick;
  static DateTime _quickAt = DateTime(2000);

  /// Versión SIN TRABAR la pantalla. Revisar si existen los discos D: a Z:
  /// puede tardar muchísimo en una PC con una unidad de red desconectada, un
  /// lector de tarjetas vacío o un disco dormido: antes se hacía en cada
  /// redibujo del panel de ajustes y la app quedaba congelada. Ahora se hace
  /// en segundo plano, una vez por minuto, y si los discos no contestan en 3 s
  /// se muestran sólo las carpetas personales.
  static Future<List<(String, String)>> quickFoldersAsync() {
    if (_quick != null && DateTime.now().difference(_quickAt) < const Duration(minutes: 1)) return _quick!;
    _quickAt = DateTime.now();
    return _quick = Isolate.run(_quickWithDrives)
        .timeout(const Duration(seconds: 3), onTimeout: () => quickFolders(withDrives: false))
        .catchError((_) => quickFolders(withDrives: false));
  }

  /// Agrega una carpeta a la búsqueda SIN quitar las que ya se usaban (antes,
  /// elegir una carpeta reemplazaba "todo el teléfono" por solo esa carpeta).
  void addFolder(String path) {
    final current = List.of(scanRoots);
    final norm = path.replaceAll('\\', '/').toLowerCase();
    final covered = current.any((c) {
      final cn = c.replaceAll('\\', '/').toLowerCase();
      return norm == cn || norm.startsWith(cn.endsWith('/') ? cn : '$cn/');
    });
    if (covered) return; // ya está incluida (p. ej. Descargas dentro de "todo el teléfono")
    current.add(path);
    setFolders(current);
  }

  void setFolders(List<String> f) {
    settings.folders = f;
    _startWatching();
    rescan();
  }

  // ── ARCHIVOS SUELTOS («Abrir archivos…») ──────────────────────────────────

  /// Suma canciones elegidas una por una y las devuelve listas para sonar (en
  /// el orden en que se eligieron). Sólo se leen ESOS archivos (en otro hilo),
  /// sin esperar a ningún escaneo: suenan enseguida aunque haya una carpeta
  /// enorme leyéndose por detrás. Quedan guardadas (Ajustes → Archivos
  /// sueltos) y aparecen en la biblioteca como cualquier otra canción.
  Future<List<Track>> addFiles(List<String> paths) async {
    final wanted = <String>[];
    for (final path in paths) {
      final dot = path.lastIndexOf('.');
      if (dot < 0 || !audioExtensions.contains(path.substring(dot + 1).toLowerCase())) continue;
      if (!wanted.contains(path)) wanted.add(path);
    }
    if (wanted.isEmpty) return const [];
    // Se guardan (sin repetir) aunque ya estén dentro de una carpeta: si
    // después se quita esa carpeta, la canción elegida sigue estando.
    final saved = List.of(settings.files);
    for (final w in wanted) {
      if (!saved.contains(w)) saved.add(w);
    }
    settings.files = saved;
    _gone.removeAll(wanted); // (si se había borrado desde la app y volvió a aparecer)

    final listed = await _listInIsolate(const [], true, wanted);
    // Lo que ya estaba leído y no cambió no se vuelve a leer.
    final toParse = listed.where((f) {
      final old = byPath[f[0] as String];
      return old == null || old.partial || old.size != f[1] || old.modified != f[2];
    }).toList();
    if (toParse.isNotEmpty) {
      List<Map<String, dynamic>> res;
      try {
        res = await _parseInIsolate(toParse, _coversDir.path);
      } catch (_) {
        res = [for (final f in toParse) basicTrackJson(f)];
      }
      final merged = {for (final t in allTracks) t.path: t};
      for (final r in res) {
        final t = Track.fromJson(r);
        merged[t.path] = t;
      }
      _apply(merged.values.toList());
      notifyListeners();
      unawaited(_saveCache());
    }
    return [
      for (final f in listed)
        if (byPath[f[0] as String] != null) byPath[f[0] as String]!,
    ];
  }

  /// Quita una canción suelta de la lista (no borra el archivo). Si no está
  /// dentro de ninguna carpeta de la biblioteca, deja de verse.
  void removeFile(String path) {
    settings.files = List.of(settings.files)..remove(path);
    rescan(quiet: true);
  }

  // ── «AGREGAR MÚSICA» (carpetas y canciones juntas) ────────────────────────

  static String _norm(String p) {
    var n = p.replaceAll('\\', '/').toLowerCase();
    while (n.length > 1 && n.endsWith('/') && !n.endsWith(':/')) {
      n = n.substring(0, n.length - 1);
    }
    return n;
  }

  /// ¿[a] es [b] o está adentro de [b]?
  static bool _inside(String a, String b) {
    final na = _norm(a), nb = _norm(b);
    return na == nb || na.startsWith(nb.endsWith('/') ? nb : '$nb/');
  }

  /// ¿Ya está en la biblioteca? (una carpeta de la lista o algo adentro de
  /// una, o una canción suelta elegida antes).
  bool isIncluded(String path) =>
      scanRoots.any((r) => _inside(path, r)) || settings.files.any((f) => _norm(f) == _norm(path));

  /// Suma de una sola vez lo elegido en «Agregar música»: carpetas enteras y
  /// canciones sueltas. Las carpetas que ya están (o que quedan adentro de
  /// otra de la lista) no se repiten, y si se agrega una carpeta que CONTIENE
  /// a otras de la lista, ésas se reemplazan por la nueva. Devuelve las
  /// canciones sueltas listas para sonar (en el orden elegido).
  Future<List<Track>> addSources({List<String> folders = const [], List<String> files = const []}) async {
    // Primero las canciones: quedan guardadas antes del escaneo de las
    // carpetas nuevas, que así ya las incluye.
    final loose = files.isEmpty ? const <Track>[] : await addFiles(files);
    if (folders.isNotEmpty) {
      var current = List.of(scanRoots);
      for (final f in folders) {
        if (current.any((r) => _inside(f, r))) continue;
        current = [...current.where((r) => !_inside(r, f)), f];
      }
      setFolders(current);
    }
    return loose;
  }

  /// Quita una carpeta o una canción suelta de la lista (no borra nada del disco).
  void removeSource(String path) {
    if (settings.files.contains(path)) {
      removeFile(path);
    } else {
      setFolders(List.of(scanRoots)..remove(path));
    }
  }

  /// Cuántas canciones de la biblioteca hay dentro de [root] (para la lista
  /// de Ajustes). Se recuerda hasta que cambia la biblioteca.
  int countUnder(String root) {
    if (!identical(_countFor, allTracks)) {
      _countFor = allTracks;
      _counts.clear();
    }
    return _counts.putIfAbsent(root, () {
      final n = _norm(root);
      final pre = n.endsWith('/') ? n : '$n/';
      var c = 0;
      for (final t in allTracks) {
        final tp = _norm(t.path);
        if (tp == n || tp.startsWith(pre)) c++;
      }
      return c;
    });
  }

  List<Track>? _countFor;
  final _counts = <String, int>{};

  // ── CACHÉ Y ESCANEO ───────────────────────────────────────────────────────

  /// Versión del formato de la caché. Al subirla, el próximo escaneo vuelve a
  /// leer todas las etiquetas (p. ej. cuando mejora la búsqueda de carátulas).
  static const _cacheVersion = 6; // 6: lector de etiquetas propio (año correcto, compositor, comentario…)
  bool _cacheOutdated = false;

  Future<void> _loadCache() async {
    try {
      if (!_cacheFile.existsSync()) return;
      // Leer y convertir la caché (miles de canciones) en OTRO hilo: hecho en
      // el de la interfaz trababa la intro al abrir la app en el celular.
      final path = _cacheFile.path;
      final (tracks, outdated) = await Isolate.run(() => _readCache(path, _cacheVersion));
      if (outdated) _cacheOutdated = true;
      _apply(tracks);
    } catch (_) {}
  }

  /// (En otro hilo) Canciones de la caché y si es de una versión anterior: un
  /// formato viejo (lista sola) o de otra versión se usa para mostrar algo al
  /// instante, pero se relee todo en segundo plano.
  static (List<Track>, bool) _readCache(String path, int version) {
    final raw = jsonDecode(File(path).readAsStringSync());
    final List list;
    var outdated = false;
    if (raw is Map && raw['v'] == version) {
      list = raw['tracks'] as List;
    } else {
      list = raw is Map ? (raw['tracks'] as List? ?? const []) : raw as List;
      outdated = true;
    }
    return (list.cast<Map<String, dynamic>>().map(Track.fromJson).toList(), outdated);
  }

  Future<void> _saveCache() async {
    try {
      // (el texto se arma en OTRO hilo: con miles de canciones trababa la pantalla)
      final data = {
        'v': _cacheVersion,
        'tracks': [for (final t in allTracks) t.toJson()],
      };
      await writeAtomic(_cacheFile, await Isolate.run(() => jsonEncode(data)));
    } catch (_) {}
  }

  /// Escaneo incremental: solo se leen etiquetas de archivos nuevos o
  /// modificados; los borrados desaparecen de la biblioteca.
  /// [quiet]: revisión automática de fondo. No muestra la barra de "Leyendo…"
  /// ni redibuja nada si no hubo cambios; si encontró canciones nuevas,
  /// modificadas (p. ej. editadas con un programa de etiquetas) o borradas,
  /// las actualiza solo a ellas.
  Future<void> rescan({bool full = false, bool quiet = false}) async {
    _lastScan = DateTime.now();
    // (música de la PC: «revisar» es pedirle la lista a la PC)
    if (dePc) return conexionPc.sincronizar(forzar: full);
    if (_busy) {
      // Ya hay un escaneo en marcha (p. ej. se agregó una carpeta mientras
      // tanto): se repite al terminar, en vez de ignorar el pedido.
      _rescanAgain = true;
      _rescanAgainFull |= full;
      return;
    }
    if (_cacheOutdated) {
      full = true;
      _cacheOutdated = false;
    }
    _busy = true;
    if (!quiet) {
      scanning = true;
      scanDone = 0;
      scanTotal = 0;
      notifyListeners();
    }
    try {
      final roots = scanRoots;
      final files = await _listInIsolate(roots, settings.includePersonalAudios, settings.files);
      // Lo borrado desde la app ya no está en disco: esta revisión no lo trae.
      if (_gone.isNotEmpty) {
        final listed = {for (final f in files) f[0] as String};
        _gone.removeWhere((p) => !listed.contains(p));
      }
      final keep = <Track>[];
      final toParse = <List<Object>>[];
      for (final f in files) {
        final old = full ? null : byPath[f[0] as String];
        if (old != null && !old.partial && old.size == f[1] && old.modified == f[2]) {
          keep.add(old);
        } else {
          toParse.add(f);
        }
      }
      // Revisión automática sin novedades: no se toca nada.
      final nothingNew = quiet && toParse.isEmpty && keep.length == allTracks.length;
      if (!nothingNew) {
      if (quiet) {
        scanning = true;
        scanDone = 0;
        scanTotal = 0;
        notifyListeners();
      }

      // 1) TODAS las canciones visibles al instante: las que faltan leer se
      //    muestran con datos provisorios (nombre de archivo y carpeta), o con
      //    los datos viejos si ya estaban, y se van completando solas.
      final pending = <String, Track>{
        for (final f in toParse) f[0] as String: byPath[f[0] as String] ?? Track.fromJson(basicTrackJson(f)),
      };
      final done = <String, Track>{};
      List<Track> current() => [...keep, for (final e in pending.entries) done[e.key] ?? e.value];
      _apply(current());
      scanTotal = toParse.length;
      notifyListeners();

      // 2) Lectura de etiquetas y carátulas EN PARALELO (varios núcleos), en
      //    tandas chicas. Si una tanda falla, se reintenta archivo por archivo, y
      //    un archivo ilegible queda igual en la biblioteca con sus datos básicos
      //    (antes un solo archivo problemático podía cortar todo el escaneo).
      final coversDir = _coversDir.path;
      const batchSize = 40;
      final batches = <List<List<Object>>>[
        for (var i = 0; i < toParse.length; i += batchSize)
          toParse.sublist(i, (i + batchSize).clamp(0, toParse.length)),
      ];
      final workers = (Platform.numberOfProcessors - 1).clamp(2, 8);
      var nextBatch = 0;
      var lastApply = DateTime.now();
      var lastNotify = DateTime.fromMillisecondsSinceEpoch(0);
      var lastSaveCount = 0;

      Future<void> worker() async {
        while (nextBatch < batches.length) {
          final batch = batches[nextBatch++];
          List<Map<String, dynamic>> res;
          try {
            res = await _parseInIsolate(batch, coversDir);
          } catch (_) {
            res = [];
            for (final f in batch) {
              try {
                res.addAll(await _parseInIsolate([f], coversDir));
              } catch (_) {
                res.add(basicTrackJson(f));
              }
            }
          }
          for (final r in res) {
            done[r['p'] as String] = Track.fromJson(r);
          }
          scanDone += batch.length;
          final now = DateTime.now();
          if (now.difference(lastApply).inMilliseconds > 2500) {
            lastApply = now;
            _apply(current());
          }
          // Guarda el avance de vez en cuando: si se cierra la app a mitad de
          // camino, lo ya leído no se vuelve a leer.
          if (scanDone - lastSaveCount >= 500) {
            lastSaveCount = scanDone;
            await _saveCache();
          }
          // Avisar el avance como mucho ~3 veces por segundo: cada aviso
          // redibuja las pantallas que muestran la biblioteca (antes era uno
          // por cada tanda de 25 canciones).
          final n = DateTime.now();
          if (n.difference(lastNotify).inMilliseconds > 300) {
            lastNotify = n;
            notifyListeners();
          }
        }
      }

      await Future.wait([for (var i = 0; i < workers; i++) worker()]);
      _apply(current());
      await _saveCache();
      }
    } catch (_) {
      // Error inesperado (p. ej. una carpeta que dejó de existir): se conserva
      // lo que haya y se sigue usando la app.
    } finally {
      _busy = false;
      if (scanning) {
        scanning = false;
        notifyListeners();
      }
    }
    if (_rescanAgain) {
      final f = _rescanAgainFull;
      _rescanAgain = false;
      _rescanAgainFull = false;
      await rescan(full: f);
    }
  }

  // ── DETECCIÓN AUTOMÁTICA DE CAMBIOS ──────────────────────────────────────
  //
  // No hace falta tocar "Buscar canciones nuevas": la biblioteca se mantiene al
  // día sola.
  //  · PC: Windows avisa al instante cuando se agrega, borra, renombra o
  //    modifica un archivo en las carpetas de música (también al editar
  //    etiquetas con Mp3tag, Tag Scanner, etc.). Dos segundos después del
  //    último aviso se revisa y se actualiza sólo lo que cambió.
  //  · Celular: Android no da ese aviso para carpetas enteras, así que se
  //    revisa al volver a la app y cada 10 minutos mientras está abierta.
  //    La revisión es liviana: sólo se leen los archivos nuevos o modificados.
  final List<StreamSubscription<FileSystemEvent>> _watchers = [];
  Timer? _watchDebounce;
  Timer? _poll;
  DateTime _lastScan = DateTime(2000);
  bool _foreground = true;

  static const _audioExt = {
    'mp3', 'flac', 'm4a', 'aac', 'ogg', 'oga', 'opus', 'wav', 'wave', 'wma', 'ape', 'wv', 'mpc', 'aif', 'aiff',
    'aifc', 'alac', 'mka', 'dsf', 'dff', 'tta', 'mp4', 'm4b', 'webm', 'weba', 'caf', 'ac3', 'dts', 'amr', 'spx',
  };

  void _autoRescan() {
    _watchDebounce?.cancel();
    _watchDebounce = Timer(const Duration(seconds: 2), () => rescan(quiet: true));
  }

  void _startWatching() {
    for (final w in _watchers) {
      w.cancel();
    }
    _watchers.clear();
    _poll?.cancel();
    if (Platform.isWindows || Platform.isMacOS) {
      for (final root in scanRoots) {
        try {
          final d = Directory(root);
          if (!d.existsSync()) continue;
          _watchers.add(d.watch(recursive: true).listen((e) {
            final p = e.path.toLowerCase();
            final dot = p.lastIndexOf('.');
            final ext = dot < 0 ? '' : p.substring(dot + 1);
            // Archivos de audio, imágenes de carátula y carpetas (una carpeta
            // copiada entera llega como un solo aviso).
            if (_audioExt.contains(ext) || ext == 'jpg' || ext == 'jpeg' || ext == 'png' || e.isDirectory || ext.isEmpty) {
              _autoRescan();
            }
          }, onError: (_) {}));
        } catch (_) {}
      }
      // Respaldo por si Windows pierde algún aviso (discos externos, red).
      _poll = Timer.periodic(const Duration(minutes: 10), (_) => rescan(quiet: true));
    } else {
      // Cada 10 minutos (además de al volver a la app): recorrer todo el
      // teléfono más seguido gastaba batería y podía trabar la interfaz.
      _poll = Timer.periodic(const Duration(minutes: 10), (_) {
        if (_foreground && state == LibraryState.ready) rescan(quiet: true);
      });
    }
  }

  /// Completa la duración cuando el reproductor la conoce y la etiqueta no la tenía.
  /// Para las pruebas: pone [list] como biblioteca (sin escanear ni guardar).
  @visibleForTesting
  void ponerParaPrueba(List<Track> list) {
    _apply(List.of(list));
    state = LibraryState.ready;
    notifyListeners();
  }

  /// MÚSICA DE LA PC: la lista que mandó la PC pasa a ser la biblioteca.
  void ponerDeLaPc(List<Track> list) {
    if (!dePc) return;
    _gone.clear();
    _apply(List.of(list));
    state = LibraryState.ready;
    _saveCache();
    notifyListeners();
  }

  /// Se encendió o apagó «Escuchar la música de la PC» (o se conectó / olvidó
  /// la PC): la biblioteca pasa a la otra fuente, cada una con su caché.
  Future<void> cambiarFuente() async {
    _gone.clear();
    _apply([]);
    await _loadCache();
    if (dePc) {
      for (final w in _watchers) {
        w.cancel();
      }
      _watchers.clear();
      _poll?.cancel();
      state = LibraryState.ready;
      conexionPc.revisarCadaTanto();
    } else {
      conexionPc.revisarCadaTanto();
      _startWatching();
      state = await hasPermission() ? LibraryState.ready : LibraryState.needsPermission;
      if (state == LibraryState.ready) rescan(quiet: allTracks.isNotEmpty);
    }
    notifyListeners();
  }

  void updateDuration(String path, int ms) {
    final t = byPath[path];
    if (t == null || t.durationMs == ms || ms <= 0) return;
    t.durationMs = ms;
    // Guardado diferido: no reescribir la caché entera en cada canción.
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 8), _saveCache);
  }

  /// Una canción borrada desde la app sale de la biblioteca al instante (sin
  /// esperar a la próxima revisión de carpetas).
  /// Varias de una vez (p. ej. "Borrar todos" en Audios): un solo reacomodo.
  void forgetMany(Set<String> paths) {
    if (paths.isEmpty) return;
    _gone.addAll(paths);
    _apply([for (final t in allTracks) if (!paths.contains(t.path)) t]);
    _saveCache();
    notifyListeners();
  }

  void forget(String path) {
    if (!byPath.containsKey(path)) return;
    // Si justo hay una revisión en marcha, su lista vieja todavía la tiene:
    // [_gone] evita que vuelva a aparecer hasta que termine.
    _gone.add(path);
    _apply([for (final t in allTracks) if (t.path != path) t]);
    _saveCache();
    notifyListeners();
  }

  static int _cmp(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

  /// Ordena por un texto sin distinguir mayúsculas, pasando a minúsculas cada
  /// texto UNA vez (con [_cmp] se hacía en cada comparación: con miles de
  /// canciones eran cientos de miles de textos nuevos en cada arranque).
  static void _sortBy<T>(List<T> list, String Function(T) key) {
    if (list.length < 2) return;
    final keyed = [for (final x in list) (key(x).toLowerCase(), x)];
    keyed.sort((a, b) => a.$1.compareTo(b.$1));
    for (var i = 0; i < keyed.length; i++) {
      list[i] = keyed[i].$2;
    }
  }

  final _gone = <String>{};

  void _apply(List<Track> list) {
    if (_gone.isNotEmpty) list.removeWhere((t) => _gone.contains(t.path));
    _sortBy<Track>(list, (t) => t.title);
    allTracks = list;
    byPath
      ..clear()
      ..addEntries(list.map((t) => MapEntry(t.path, t)));
    // Música por un lado, audios (notas de voz, WhatsApp…) por el otro.
    final music = <Track>[], voice = <Track>[];
    for (final t in list) {
      (isPersonalAudio(t.path) ? voice : music).add(t);
    }
    voice.sort((a, b) => b.modified.compareTo(a.modified));
    audios = voice;
    tracks = music;
    list = music;

    // ÁLBUMES, ARTISTAS Y GÉNEROS: cada uno se agrupa por lo suyo y nada más.
    //  · Álbum = nombre del álbum (sin importar el artista de cada tema).
    //  · Artista = cada artista de la canción por separado (las colaboraciones
    //    aparecen en la página de todos los que participan), sin importar
    //    mayúsculas ni tildes.
    //  · Género = cada género de la etiqueta, unificando escrituras distintas.
    final al = <String, List<Track>>{};
    final ar = <String, List<Track>>{};
    final arNames = <String, Map<String, int>>{}; // clave → escrituras y cuántas veces
    final fo = <String, List<Track>>{};
    // Artistas "sueltos" (sin colaboración): sirven para decidir si "A & B" son
    // dos artistas o el nombre de una sola banda.
    final known = {for (final t in list) looseKey(t.artist)};
    // Discos distintos con el mismo nombre ("Greatest Hits" de dos bandas)
    // se separan; los compilados y los álbumes dobles siguen juntos.
    assignAlbumGroups(list);
    _artistsOf.clear();
    for (final t in list) {
      al.putIfAbsent(t.albumKey, () => []).add(t);
      final names = splitArtists(t.artist, known: known);
      _artistsOf[t.path] = names;
      for (final name in names) {
        final k = looseKey(name).isEmpty ? name.toLowerCase() : looseKey(name);
        final l = ar.putIfAbsent(k, () => []);
        if (l.isEmpty || !identical(l.last, t)) l.add(t);
        final m = arNames.putIfAbsent(k, () => {});
        m[name] = (m[name] ?? 0) + 1;
      }
      fo.putIfAbsent(t.folder, () => []).add(t);
    }
    String mostUsed(Map<String, int> m) => (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    int byDiscTrack(Track a, Track b) {
      final d = (a.discNo ?? 1).compareTo(b.discNo ?? 1);
      if (d != 0) return d;
      final n = (a.trackNo ?? 9999).compareTo(b.trackNo ?? 9999);
      return n != 0 ? n : _cmp(a.title, b.title);
    }

    albums = [
      for (final e in al.values) Album(e.first.album, _albumArtist(e), e..sort(byDiscTrack))
    ];
    _sortBy<Album>(albums, (a) => a.name);
    // Canciones sin carátula propia: toman la de su álbum (la primera que haya),
    // pero SÓLO si el álbum es real (viene en las etiquetas). Las canciones sin
    // álbum se agrupan por el nombre de la carpeta, y en carpetas como
    // Descargas eso juntaba temas que no tienen nada que ver.
    for (final a in albums) {
      // Basta con que UNA canción del grupo tenga el álbum en sus etiquetas.
      final real = a.tracks.where((t) => !t.albumFromFolder);
      if (real.isEmpty) continue;
      final c = real.map((t) => t.coverPath).whereType<String>().firstOrNull;
      if (c == null) continue;
      for (final t in a.tracks) {
        t.coverPath ??= c;
      }
    }
    // Una canción SIN etiquetas (p. ej. un WAV) dentro de la carpeta de un
    // álbum toma su carátula, pero sólo si todas las canciones con etiquetas
    // de esa carpeta son de UN mismo álbum (la carpeta es ese disco).
    for (final e in fo.entries) {
      if (isGenericFolder(e.key)) continue;
      final group = e.value;
      final keys = {for (final t in group) if (!t.albumFromFolder) t.albumKey};
      if (keys.length != 1) continue;
      String? c;
      for (final t in group) {
        if (!t.albumFromFolder && t.coverPath != null) {
          c = t.coverPath;
          break;
        }
      }
      if (c == null) continue;
      for (final t in group) {
        if (t.albumFromFolder) t.coverPath ??= c;
      }
    }
    artists = [
      for (final e in ar.entries)
        Artist(mostUsed(arNames[e.key]!), e.value, e.value.map((t) => t.albumKey).toSet().length)
    ];
    _sortBy<Artist>(artists, (a) => a.name);
    folders = [
      for (final e in fo.entries) Folder(e.key, e.value..sort(byDiscTrack))
    ];
    _sortBy<Folder>(folders, (f) => f.name);
    // Géneros: salen de la etiqueta de género del propio archivo. Una canción
    // puede tener varios ("Rock; Pop"). Los números viejos de ID3 ("(17)" o
    // "17") se traducen a su nombre ("Rock"), y las escrituras distintas de un
    // mismo género se unifican ("Hip-Hop", "hip hop", "HipHop").
    final ge = <String, List<Track>>{};
    final geNames = <String, Map<String, int>>{};
    for (final t in list) {
      for (final name in genresOf(t.genre)) {
        final k = looseKey(name);
        if (k.isEmpty) continue;
        final l = ge.putIfAbsent(k, () => []);
        if (l.isEmpty || !identical(l.last, t)) l.add(t);
        final m = geNames.putIfAbsent(k, () => {});
        m[name] = (m[name] ?? 0) + 1;
      }
    }
    genres = [for (final e in ge.entries) Genre(mostUsed(geNames[e.key]!), e.value)];
    _sortBy<Genre>(genres, (g) => g.name);
    notifyListeners();
  }

  final Map<String, List<String>> _artistsOf = {};

  /// Artistas de una canción (separados si es una colaboración).
  List<String> artistsOf(Track t) => _artistsOf[t.path] ?? [t.artist];

  /// Página de artista del primer artista de la canción.
  Artist? artistOf(Track t) {
    final k = looseKey(artistsOf(t).first);
    return artists.where((a) => looseKey(a.name) == k).firstOrNull;
  }

  /// Artista que se muestra para un álbum: el "artista del álbum" si todas las
  /// canciones coinciden; si hay temas de varios artistas, "Varios artistas".
  static String _albumArtist(List<Track> e) {
    final aa = {for (final t in e) looseKey(t.albumArtist)};
    if (aa.length == 1) return e.first.albumArtist;
    final a = {for (final t in e) looseKey(t.artist)};
    return a.length == 1 ? e.first.artist : tr('Varios artistas');
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _saveTimer?.cancel();
    super.dispose();
  }

  /// BÚSQUEDA GENERAL: busca en título, artista, álbum, género y carpeta a la
  /// vez, sin importar mayúsculas ni tildes, y con varias palabras ("skrillex
  /// bangarang" encuentra el tema aunque una palabra esté en el artista y otra
  /// en el título). Primero aparecen las que coinciden en el título.
  // Índice de búsqueda: el texto sin tildes de cada canción se arma UNA vez
  // por biblioteca (antes se recalculaba todo en cada letra que se escribía).
  List<Track>? _idxSrc;
  List<(String, String)> _idx = const [];

  List<Track> search(String q) {
    final words = _fold(q).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    if (!identical(_idxSrc, tracks)) {
      _idxSrc = tracks;
      _idx = [
        for (final t in tracks)
          (_fold(t.title), '${_fold(t.title)} ${_fold(t.artist)} ${_fold(t.album)} ${_fold(t.genre ?? '')} ${_fold(t.folder)}'),
      ];
    }
    final byTitle = <Track>[], other = <Track>[];
    for (var i = 0; i < tracks.length; i++) {
      final t = tracks[i];
      final (title, all) = _idx[i];
      if (!words.every(all.contains)) continue;
      (words.every(title.contains) ? byTitle : other).add(t);
    }
    return [...byTitle, ...other];
  }

  /// Álbumes, artistas y géneros cuyo NOMBRE coincide con la búsqueda general.
  List<Album> searchAlbums(String q) => albums.where((a) => _hit(a.name, q)).toList();
  List<Artist> searchArtists(String q) => artists.where((a) => _hit(a.name, q)).toList();
  List<Genre> searchGenres(String q) => genres.where((g) => _hit(g.name, q)).toList();

  static bool _hit(String text, String q) {
    final words = _fold(q).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final t = _fold(text);
    return words.isNotEmpty && words.every(t.contains);
  }

  static String _fold(String s) {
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
}
