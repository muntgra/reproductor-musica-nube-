import 'package:shared_preferences/shared_preferences.dart';

/// Ajustes persistentes (se guardan solos en el dispositivo).
///
/// Claves:
///  - theme:     'auto' | 'light' | 'dark'  (auto = claro 07:00–18:59, como los dashboards)
///  - folders:   carpetas a escanear (vacío = carpetas por defecto del sistema)
///  - files:     canciones sueltas elegidas una por una («Abrir archivos…»):
///               se suman a la biblioteca sin tener que agregar su carpeta entera
///  - q.paths / q.index / q.pos: última cola, canción y posición, para retomar
///  - shuffle / repeat: modos de reproducción
class Settings {
  Settings._(this._p);
  final SharedPreferences _p;
  SharedPreferences get prefs => _p;

  static Future<Settings> load() async => Settings._(await SharedPreferences.getInstance());

  String get theme => _p.getString('theme') ?? 'auto';
  set theme(String v) => _p.setString('theme', v);

  List<String> get folders => _p.getStringList('folders') ?? const [];
  set folders(List<String> v) => _p.setStringList('folders', v);

  /// true = el usuario ya armó su propia lista de carpetas (aunque la haya
  /// dejado vacía). false = todavía se usan las de fábrica.
  bool get foldersSet => _p.containsKey('folders');
  void resetFolders() => _p.remove('folders');

  /// Canciones SUELTAS (rutas completas) elegidas con «Abrir archivos…». Son
  /// independientes de las carpetas: para escuchar un par de temas de una
  /// carpeta enorme (p. ej. 100.000 archivos) no hace falta escanearla entera.
  List<String> get files => _p.getStringList('files') ?? const [];
  set files(List<String> v) => _p.setStringList('files', v);

  List<String> get queuePaths => _p.getStringList('q.paths') ?? const [];
  int get queueIndex => _p.getInt('q.index') ?? 0;
  int get queuePositionMs => _p.getInt('q.pos') ?? 0;
  void saveQueue(List<String> paths, int index) {
    _p.setStringList('q.paths', paths);
    _p.setInt('q.index', index);
  }

  /// Solo la posición en la cola (barato): se usa en cada cambio de canción.
  void saveQueueIndex(int index) => _p.setInt('q.index', index);

  void savePosition(int ms) => _p.setInt('q.pos', ms);

  bool get shuffle => _p.getBool('shuffle') ?? false;
  set shuffle(bool v) => _p.setBool('shuffle', v);

  /// 0 = sin repetir, 1 = repetir todo, 2 = repetir una
  int get repeat => _p.getInt('repeat') ?? 0;
  set repeat(int v) => _p.setInt('repeat', v);

  /// Volumen 0–100 (la app recuerda el último).
  double get volume => _p.getDouble('volume') ?? 100;
  set volume(double v) => _p.setDouble('volume', v);

  /// Celular: sub-pestaña de "Librería" en la que se quedó (Canciones,
  /// Carpetas, Álbumes…). Se recuerda entre aperturas de la app.
  int get libraryTab => _p.getInt('ui.libraryTab') ?? 0;
  set libraryTab(int v) => _p.setInt('ui.libraryTab', v);

  /// Inicio: secciones ocultas por el usuario ("Personalizar inicio").
  List<String> get homeHidden => _p.getStringList('home.hidden') ?? const [];
  set homeHidden(List<String> v) => _p.setStringList('home.hidden', v);

  /// Inicio: cuántas canciones trae la "Mezcla del día".
  int get mixSize => _p.getInt('home.mixSize') ?? 30;
  set mixSize(int v) => _p.setInt('home.mixSize', v);

  /// Silenciado con el botón del parlante (el nivel de [volume] se conserva).
  bool get muted => _p.getBool('volume.muted') ?? false;
  set muted(bool v) => _p.setBool('volume.muted', v);

  /// Último volumen con sonido: a donde vuelve el botón del parlante si el
  /// volumen se había bajado a 0 arrastrando la barra.
  double get lastAudibleVolume => _p.getDouble('volume.audible') ?? 100;
  set lastAudibleVolume(double v) => _p.setDouble('volume.audible', v);

  /// Color de la app según la carátula de lo que suena.
  /// Color de la app según la carátula. En Música JB Nube viene APAGADO: la app
  /// usa su rojo fijo (estética tipo Apple Music); se puede prender en Ajustes.
  // (Nube, rediseño «Metro»: el color sigue a la carátula DE FÁBRICA; llave
  // nueva para que se encienda también a quien ya tenía la app instalada)
  bool get dynamicAccent => _p.getBool('accent.dynamic.nube2') ?? true;
  set dynamicAccent(bool v) => _p.setBool('accent.dynamic.nube2', v);

  /// PC: al cerrar la ventana, la música sigue en la bandeja del sistema.
  /// La X de la ventana deja la app en la bandeja (sigue sonando y, en Música JB
  /// Nube, sigue compartiendo la música con el celular). Clave nueva en dic 2026:
  /// en la PC de Javier había quedado apagado (la X cerraba todo) y él lo quiere
  /// siempre así; para salir del todo: clic derecho en el ícono → Salir.
  bool get closeToTray => _p.getBool('tray.close.nube') ?? true;
  set closeToTray(bool v) => _p.setBool('tray.close.nube', v);
  bool get trayExplained => _p.getBool('tray.explained') ?? false;
  set trayExplained(bool v) => _p.setBool('tray.explained', v);

  bool get permissionExplained => _p.getBool('perm.ok') ?? false;
  set permissionExplained(bool v) => _p.setBool('perm.ok', v);

  // ── REPRODUCCIÓN ──────────────────────────────────────────────────────────

  /// Al abrir la app, sigue sonando la última cola donde quedó.
  bool get autoPlayOnStart => _p.getBool('play.autostart') ?? false;
  set autoPlayOnStart(bool v) => _p.setBool('play.autostart', v);

  /// Sin silencios entre canciones (discos en vivo, mezclas continuas).
  bool get gapless => _p.getBool('play.gapless') ?? true;
  set gapless(bool v) => _p.setBool('play.gapless', v);

  /// Fundido entre canciones, en segundos (0 = apagado).
  int get fadeSeconds => _p.getInt('play.fade') ?? 0;
  set fadeSeconds(int v) => _p.setInt('play.fade', v);

  /// ¿Buscar también audios de WhatsApp/Telegram, notas de voz y grabaciones?
  /// Apagado de fábrica: en un celular con años de WhatsApp son MILES de
  /// archivos (la biblioteca pasaba de ~4.000 canciones a ~11.000 archivos).
  /// Si se activa, aparecen aparte en la lista "Audios", nunca entre la música.
  bool get includePersonalAudios => _p.getBool('lib.audios') ?? false;
  set includePersonalAudios(bool v) => _p.setBool('lib.audios', v);

  /// Android: no pausar ni pausar a otras apps de audio (suenan a la vez).
  bool get mixWithOthers => _p.getBool('play.mix') ?? false;
  set mixWithOthers(bool v) => _p.setBool('play.mix', v);

  /// Android: después de una llamada u otra interrupción, sigue sonando.
  bool get resumeAfterInterruption => _p.getBool('play.resumeAfterCall') ?? true;
  set resumeAfterInterruption(bool v) => _p.setBool('play.resumeAfterCall', v);

  // ── AURICULARES Y BLUETOOTH (Android) ─────────────────────────────────────

  bool get pauseOnUnplug => _p.getBool('hp.pauseOnUnplug') ?? true;
  set pauseOnUnplug(bool v) => _p.setBool('hp.pauseOnUnplug', v);

  bool get resumeOnWired => _p.getBool('hp.resumeWired') ?? false;
  set resumeOnWired(bool v) => _p.setBool('hp.resumeWired', v);

  bool get resumeOnBluetooth => _p.getBool('hp.resumeBt') ?? false;
  set resumeOnBluetooth(bool v) => _p.setBool('hp.resumeBt', v);

  // ── NOTIFICACIÓN ──────────────────────────────────────────────────────────

  /// Botones de favorita y aleatorio en el panel de música del sistema.
  bool get notifExtraButtons => _p.getBool('notif.extra') ?? true;
  set notifExtraButtons(bool v) => _p.setBool('notif.extra', v);

  // ── IDIOMA ────────────────────────────────────────────────────────────────

  /// 'auto' (el del sistema) | 'es' | 'en'.
  String get language => _p.getString('ui.lang') ?? 'auto';
  set language(String v) => _p.setString('ui.lang', v);
}
