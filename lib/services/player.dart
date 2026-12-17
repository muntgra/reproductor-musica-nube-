// MOTOR DE REPRODUCCIÓN
//
// Une tres piezas:
//  - media_kit (libmpv/FFmpeg): decodifica y reproduce cualquier formato, con
//    transición sin cortes entre canciones de una misma cola (gapless).
//  - audio_service (solo Android): publica la canción en la notificación, la
//    pantalla de bloqueo y los botones de auriculares/Bluetooth, y mantiene el
//    proceso vivo con la pantalla apagada.
//  - audio_session: pausa si entra una llamada o se desconectan los auriculares.
//
// La COLA es propia (lista de Track). Con aleatorio activado se reordena la
// cola dejando la canción actual primera; al desactivarlo se vuelve al orden
// original sin cortar la canción que suena.
//
// La interfaz escucha:
//   - `changes` (ValueNotifier) para canción actual / cola / modos;
//   - `player.stream.position|duration|playing` para la barra de progreso.

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
// media_kit también define una clase "Track" (pistas de audio internas); se oculta
// para no confundirla con nuestra canción (models/track.dart).
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:path_provider/path_provider.dart';

import '../i18n.dart';
import '../models/track.dart';
import 'android_extras.dart';
import 'library.dart';
import 'settings.dart';
import '../core.dart' show kAppName;
import 'userdata.dart' show UserData;
import 'pc_link.dart';

class AppAudio extends BaseAudioHandler with QueueHandler, SeekHandler {
  AppAudio(this.library, this.settings, this.userData) {
    _shuffle = settings.shuffle;
    _repeat = settings.repeat;
    _volume = settings.volume;
    _muted = settings.muted;
    _lastAudible = settings.lastAudibleVolume;
    player.setVolume(_effectiveVolume);
    _configureEngine();
    _wire();
    // El corazón del panel de música del sistema se actualiza al marcar o
    // desmarcar favoritas desde la app.
    userData.addListener(_broadcast);
  }

  /// Si no hay salida de audio (auriculares Bluetooth que se desconectan, PC
  /// sin parlantes), el motor seguía "fallando" canción tras canción y recorría
  /// toda la cola a máxima velocidad, trabando la app. Con esta opción sigue
  /// la reproducción en silencio y no salta canciones.
  Future<void> _configureEngine() async {
    try {
      final dynamic native = player.platform;
      await native.setProperty('audio-fallback-to-null', 'yes');
    } catch (_) {}
    applyGapless();
  }

  /// Ajuste "Sin pausas entre canciones": el motor prepara la siguiente
  /// mientras suena la actual y las une sin silencio en el medio.
  Future<void> applyGapless() async {
    try {
      final dynamic native = player.platform;
      // 'weak' (y no 'yes'): sin silencio entre canciones del mismo formato,
      // sin forzar a todas al formato de la primera (con 'yes' un FLAC de
      // alta resolución después de un MP3 se convertía y perdía calidad).
      await native.setProperty('gapless-audio', settings.gapless ? 'weak' : 'no');
    } catch (_) {}
  }

  final Library library;
  final Settings settings;
  final UserData userData;
  final Player player = Player(configuration: const PlayerConfiguration(title: kAppName, bufferSize: 64 * 1024 * 1024));

  /// Avisa a la interfaz de cambios de canción, cola o modos.
  final changes = ValueNotifier<int>(0);

  /// Hacia dónde fue el último cambio de canción, para la animación de la
  /// carátula y el título: 1 = siguiente, -1 = anterior, 0 = lista nueva
  /// (sin dirección: aparece con un fundido).
  int lastDir = 0;
  int? _pendingDir;

  /// Posición para la INTERFAZ (barras de progreso, letra): como mucho 10 veces
  /// por segundo. El motor avisa la posición decenas de veces por segundo, y
  /// redibujar con cada aviso gastaba procesador y batería sin verse mejor.
  Stream<Duration> get uiPosition => _uiPos.stream;
  final _uiPos = StreamController<Duration>.broadcast();
  int _lastUiMs = 0;

  List<Track> _original = [];
  List<Track> _order = [];
  int _index = -1;
  bool _shuffle = false;
  int _repeat = 0;
  double _volume = 100;
  bool _muted = false;
  double _lastAudible = 100;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);
  AudioSession? _session;
  bool _counted = false;

  List<Track> get queueTracks => _order;
  int get index => _index;
  Track? get current => (_index >= 0 && _index < _order.length) ? _order[_index] : null;
  bool get shuffleOn => _shuffle;
  int get repeatMode => _repeat;
  bool get isPlaying => player.state.playing;
  // ── VOLUMEN ─────────────────────────────────────────────────────────────
  // Silenciar NO toca el nivel: el botón del parlante sólo prende/apaga
  // [_muted] y, al volver, suena exactamente al nivel que tenía (antes se
  // guardaba 0 como volumen y al reactivarlo se ponía un 70 % fijo).
  //  - [volume]  lo que muestra la barra: 0 si está silenciado, si no el nivel.
  //  - [level]   el nivel real elegido, aunque esté silenciado.
  //  - Mover la barra o Ctrl+↑/↓ quita el silencio.
  //  - Si el nivel se bajó a 0 arrastrando la barra, el parlante vuelve al
  //    último nivel con sonido ([_lastAudible]).
  // Nivel, silencio y último nivel con sonido se guardan para la próxima vez.

  double get volume => _muted ? 0 : _volume;
  double get level => _volume;
  bool get muted => _muted || _volume == 0;
  double get _effectiveVolume => (_muted ? 0 : _volume) * _fadeK * _duckK * _sleepK;

  // ── TEMPORIZADOR PARA DORMIR ─────────────────────────────────────────────
  // Dos modos: a una hora fija ("en 30 minutos") o "al terminar esta
  // canción". En el modo por tiempo, los últimos 30 segundos el volumen baja
  // de a poco (nada de cortes de golpe); al llegar a cero se pausa y el
  // volumen vuelve a su nivel para la próxima vez. La interfaz escucha
  // [sleep] para mostrar el tiempo que falta. Ver ui/sleep_timer.dart.
  final sleep = ValueNotifier<SleepState?>(null);
  Timer? _sleepTick;
  double _sleepK = 1;
  int _sleepSec = -1;
  Duration _sleepPos = Duration.zero;
  // "Al terminar esta canción" + el usuario cambia de canción a mano (o salta
  // con la barra): el temporizador pasa a la canción nueva / sigue, en vez de
  // pausar en ese momento como si hubiera terminado.
  DateTime _sleepMoveAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool get _sleepUserMove => DateTime.now().difference(_sleepMoveAt) < const Duration(seconds: 2);
  static const _sleepFade = Duration(seconds: 30);

  /// Para dentro de [d] (con la bajada de volumen al final).
  void sleepIn(Duration d) {
    _sleepSet(SleepState(at: DateTime.now().add(d), total: d));
  }

  /// Para cuando termine la canción que suena.
  void sleepAfterTrack() {
    _sleepSet(SleepState(endOfTrack: true, trackPath: current?.path));
  }

  void cancelSleep() {
    _sleepTick?.cancel();
    _sleepTick = null;
    sleep.value = null;
    if (_sleepK != 1) {
      _sleepK = 1;
      player.setVolume(_effectiveVolume);
    }
  }

  void _sleepSet(SleepState st) {
    _sleepTick?.cancel();
    _sleepMoveAt = DateTime.fromMillisecondsSinceEpoch(0);
    _sleepK = 1;
    _sleepSec = -1;
    _sleepPos = player.state.position;
    player.setVolume(_effectiveVolume);
    sleep.value = st;
    _sleepTick = Timer.periodic(const Duration(milliseconds: 250), (_) => _sleepStep());
  }

  void _sleepStep() {
    final st = sleep.value;
    if (st == null) return;
    if (st.endOfTrack) {
      // Al terminar la canción: con fundido corto en sus últimos 8 s.
      final dur = player.state.duration;
      final pos = player.state.position;
      // Cambió de canción, o volvió a empezar sola ("repetir una").
      final changed = current?.path != st.trackPath || pos < _sleepPos - const Duration(seconds: 2);
      _sleepPos = pos;
      if (changed && _sleepUserMove) {
        _sleepMoveAt = DateTime.fromMillisecondsSinceEpoch(0);
        _sleepK = 1;
        player.setVolume(_effectiveVolume);
        sleep.value = SleepState(endOfTrack: true, trackPath: current?.path);
        return;
      }
      final left = dur - pos;
      if (changed || (dur > Duration.zero && left <= const Duration(milliseconds: 400))) {
        _sleepFinish(rewindToStart: changed);
        return;
      }
      if (dur > Duration.zero && left < const Duration(seconds: 8)) {
        _sleepK = (left.inMilliseconds / 8000).clamp(0.0, 1.0);
        player.setVolume(_effectiveVolume);
      }
      return;
    }
    final left = st.at!.difference(DateTime.now());
    // Avisa a la interfaz una vez por segundo (la cuenta regresiva).
    if (left.inSeconds != _sleepSec) {
      _sleepSec = left.inSeconds;
      sleep.value = st.copy();
    }
    if (left <= Duration.zero) {
      _sleepFinish();
      return;
    }
    if (left < _sleepFade && isPlaying) {
      _sleepK = (left.inMilliseconds / _sleepFade.inMilliseconds).clamp(0.0, 1.0);
      player.setVolume(_effectiveVolume);
    }
  }

  Future<void> _sleepFinish({bool rewindToStart = false}) async {
    _sleepTick?.cancel();
    _sleepTick = null;
    sleep.value = null;
    await pause();
    // Si ya había arrancado la siguiente, queda lista desde el principio.
    if (rewindToStart) await player.seek(Duration.zero);
    _sleepK = 1;
    player.setVolume(_effectiveVolume);
  }

  /// Baja momentánea del volumen mientras otra app avisa algo (notificación,
  /// GPS): factor aparte para que el fundido no la pise ni al revés.
  double _duckK = 1;

  // ── FUNDIDO ENTRE CANCIONES ──────────────────────────────────────────────
  // Con "Fundido" en N segundos: los últimos N segundos de cada canción
  // bajan de a poco y la siguiente entra subiendo (en la mitad de ese
  // tiempo). Sólo cambia el volumen que se le manda al motor: la barra de
  // volumen no se mueve. Apagado (0) no hace nada.
  double _fadeK = 1;
  String? _fadeInFor; // canción que todavía está "entrando"

  void _fadeTick(Duration pos) {
    final n = settings.fadeSeconds;
    var k = 1.0;
    if (n > 0 && current != null) {
      final ms = pos.inMilliseconds;
      final dur = player.state.duration.inMilliseconds;
      final fadeMs = n * 1000;
      // Entrada: sólo si la canción empezó desde el principio.
      // (También si la anterior terminó bajando: así no hay un "golpe" de
      // volumen en el instante del cambio, antes de que llegue el aviso.)
      if (_fadeInFor == current!.path || (_fadeK < 0.5 && ms < fadeMs ~/ 2)) {
        final inMs = fadeMs ~/ 2;
        if (ms < inMs) {
          k = ms / inMs;
        } else {
          _fadeInFor = null;
        }
      }
      // Salida: si hay una siguiente (no en "repetir una").
      final hasNext = _repeat != 2 && (_index < _order.length - 1 || _repeat == 1);
      if (hasNext && dur > fadeMs * 2) {
        final left = dur - ms;
        if (left < fadeMs) k = k < left / fadeMs ? k : left / fadeMs;
      }
    }
    k = k.clamp(0.0, 1.0);
    if ((k - _fadeK).abs() > 0.01 || (k == 1 && _fadeK != 1) || (k == 0 && _fadeK != 0)) {
      _fadeK = k;
      player.setVolume(_effectiveVolume);
    }
  }

  /// Volumen 0–100 (barra, teclado). Se guarda para la próxima vez.
  void setVolume(double v) {
    _volume = v.clamp(0, 100).toDouble();
    if (_volume > 0) {
      _muted = false;
      _lastAudible = _volume;
    }
    _applyVolume();
  }

  /// Botón del parlante: silencia o vuelve al nivel de antes.
  void toggleMute() {
    if (muted) {
      _muted = false;
      if (_volume == 0) _volume = _lastAudible > 0 ? _lastAudible : 100;
    } else {
      _muted = true;
    }
    _applyVolume();
  }

  void _applyVolume() {
    settings.volume = _volume;
    settings.muted = _muted;
    settings.lastAudibleVolume = _lastAudible;
    player.setVolume(_effectiveVolume);
    _notify();
  }

  void _notify() => changes.value++;

  // ── CONEXIÓN DE EVENTOS ───────────────────────────────────────────────────

  void _wire() {
    player.setPlaylistMode(_modeFor(_repeat));
    // MÚSICA DE LA PC: si la PC se suspende, se apaga o se va del Wi-Fi, la
    // canción que no se pudo abrir NO hace saltar a la siguiente (y a la
    // siguiente…): la música se pausa ahí, la app avisa «La PC no responde» y,
    // cuando la PC vuelve, la canción queda lista en el mismo punto.
    player.stream.error.listen((_) => _errorDeLaPc());
    conexionPc.alVolver = _volvioLaPc;

    player.stream.playlist.listen((pl) {
      // Avisos intermedios mientras se reordena por el aleatorio: no valen.
      if (_reordering) return;
      // Se ignoran avisos atrasados de una cola anterior (otra cantidad de
      // canciones o un archivo distinto en esa posición): evitaba que, al
      // cambiar de cola rápido, se marcara como "sonando" la canción equivocada.
      if (pl.medias.length != _order.length) return;
      if (pl.index < 0 || pl.index >= _order.length) return;
      if (!_samePath(pl.medias[pl.index].uri, _order[pl.index].path)) {
        // Misma cantidad pero otra canción en esa posición: se ubica por archivo.
        _syncIndexFromEngine();
        return;
      }
      if (pl.index != _index) {
        // Si nadie pidió una dirección (la canción terminó sola), es "siguiente".
        lastDir = _pendingDir ?? (pl.index > _index ? 1 : -1);
        _pendingDir = null;
        _index = pl.index;
        if (_want == _index) _want = null;
        _counted = false;
        _fadeInFor = current?.path;
        // Solo el número de canción: guardar la cola entera (miles de rutas)
        // en cada cambio era lento.
        settings.saveQueueIndex(_index);
        _ensureQueueWindow();
        _publishItem();
        _broadcast(); // la notificación arranca la barra de progreso desde 0
        _notify();
      }
    });
    player.stream.duration.listen((d) {
      // La duración se asigna a la canción que el motor tiene cargada, no a la
      // que la interfaz cree actual (pueden diferir durante un cambio de tema).
      final t = _loadedTrack();
      if (t != null && d > Duration.zero) {
        library.updateDuration(t.path, d.inMilliseconds);
        if (identical(t, current)) _publishItem(duration: d);
      }
    });
    player.stream.playing.listen((_) {
      _broadcast();
      _notify();
      // Al pausar, la barra queda en el punto exacto (no en el último aviso).
      _uiPos.add(player.state.position);
    });
    player.stream.buffering.listen((_) => _broadcast());
    player.stream.rate.listen((_) => _broadcast());
    player.stream.completed.listen((done) {
      if (done) _broadcast();
    });
    player.stream.position.listen((p) {
      // Cuenta como "escuchada" a los 30 s (o a la mitad, si es más corta).
      if (!_counted && current != null) {
        final dur = player.state.duration.inMilliseconds;
        final need = dur > 0 && dur < 60000 ? dur ~/ 2 : 30000;
        if (p.inMilliseconds >= need && need > 0) {
          _counted = true;
          userData.recordPlay(current!.path);
        }
      }
      _fadeTick(p);
      _listenTick(p);
      final now = DateTime.now();
      final ms = now.millisecondsSinceEpoch;
      if (ms - _lastUiMs >= 100) {
        _lastUiMs = ms;
        _uiPos.add(p);
      }
      if (now.difference(_lastSave).inSeconds >= 5) {
        _lastSave = now;
        settings.savePosition(p.inMilliseconds);
      }
    });
    _initSession();
  }

  // ── TIEMPO ESCUCHADO (para el Resumen del año) ─────────────────────────
  // Se suma lo que avanza la canción mientras suena (dividido por la
  // velocidad: a 1,5× un minuto de canción son 40 s de tu tiempo). Saltos
  // grandes (adelantar con la barra) no cuentan. Se manda en tandas de ~20 s
  // y al cambiar de canción o pausar.
  String? _lsPath;
  Duration _lsLast = Duration.zero;
  int _lsAcc = 0;

  void _listenTick(Duration p) {
    final path = current?.path;
    if (path != _lsPath) {
      _listenFlush();
      _lsPath = path;
      _lsLast = p;
      return;
    }
    final d = p - _lsLast;
    _lsLast = p;
    if (!isPlaying || d <= Duration.zero || d > const Duration(seconds: 2)) return;
    final rate = player.state.rate <= 0 ? 1.0 : player.state.rate;
    _lsAcc += (d.inMilliseconds / rate).round();
    if (_lsAcc >= 20000) _listenFlush();
  }

  void _listenFlush() {
    final path = _lsPath;
    if (path != null && _lsAcc > 0) userData.recordListen(path, _lsAcc, DateTime.now());
    _lsAcc = 0;
  }

  /// Compara la ruta que informa el motor (a veces como file:///...) con la nuestra.
  /// Lo que se le da al motor para una canción: el archivo, o —con la MÚSICA
  /// DE LA PC (pc_link.dart)— su dirección en la PC, con la clave del celular.
  static Media _medio(String path) =>
      conexionPc.usando ? Media(conexionPc.urlAudio(path), httpHeaders: conexionPc.cabeceras) : Media(path);

  static bool _samePath(String uri, String path) {
    if (uri == path) return true;
    var u = uri;
    // (canción de la PC: la ruta va en la dirección, «…/audio?p=RUTA»)
    if (u.startsWith('http://') || u.startsWith('https://')) {
      final p = Uri.tryParse(u)?.queryParameters['p'];
      return p != null && p == path;
    }
    if (u.startsWith('file://')) {
      try {
        u = Uri.parse(u).toFilePath();
      } catch (_) {}
    }
    return u.replaceAll('\\', '/').toLowerCase() == path.replaceAll('\\', '/').toLowerCase();
  }

  /// Canción que el motor tiene cargada en este momento.
  Track? _loadedTrack() {
    final pl = player.state.playlist;
    if (pl.index < 0 || pl.index >= pl.medias.length || pl.medias.length != _order.length) return current;
    final t = _order[pl.index];
    return _samePath(pl.medias[pl.index].uri, t.path) ? t : current;
  }

  Future<void> _initSession() async {
    // Android e iPhone: foco de audio, llamadas, auriculares. (En el iPhone,
    // además, la categoría "música" es la que deja seguir sonando con la
    // pantalla bloqueada y con el interruptor de silencio puesto.)
    if (!(Platform.isAndroid || Platform.isIOS)) return;
    try {
      final s = await AudioSession.instance;
      await s.configure(const AudioSessionConfiguration.music());
      _session = s;
      // Llamada entrante / otra app que toma el audio: pausa; al terminar,
      // sigue (si el ajuste lo permite). Con "Sonar junto a otras apps" no se
      // pide el audio para la app sola, así que no hay interrupciones.
      bool resumeAfter = false;
      s.interruptionEventStream.listen((e) {
        if (settings.mixWithOthers) return;
        if (e.begin) {
          if (e.type == AudioInterruptionType.duck) {
            _duckK = 0.35;
            player.setVolume(_effectiveVolume);
          } else if (isPlaying) {
            resumeAfter = e.type == AudioInterruptionType.pause && settings.resumeAfterInterruption;
            pause();
          }
        } else {
          _duckK = 1;
          player.setVolume(_effectiveVolume);
          if (resumeAfter) play();
          resumeAfter = false;
        }
      });
      // Se desconectan los auriculares (cable o Bluetooth): pausa, para que
      // el audio no salga de golpe por el parlante. Se puede apagar.
      s.becomingNoisyEventStream.listen((_) {
        if (settings.pauseOnUnplug) pause();
      });
      // Se conectan auriculares: si el ajuste está prendido y hay algo en la
      // cola, sigue sonando. (Funciona mientras la app esté abierta o en
      // segundo plano; si Android la cerró del todo, no se entera.)
      // Android avisa, apenas se empieza a escuchar, los dispositivos que YA
      // estaban conectados: esos primeros segundos no cuentan (si no, la app
      // arrancaba a sonar sola al abrirla con el Bluetooth puesto).
      final since = DateTime.now();
      s.devicesChangedEventStream.listen((e) {
        if (DateTime.now().difference(since).inSeconds < 4) return;
        var wired = false, bt = false;
        for (final d in e.devicesAdded) {
          if (!d.isOutput) continue;
          final n = d.type.name.toLowerCase();
          if (n.contains('bluetooth') || n.startsWith('ble')) {
            bt = true;
          } else if (n.contains('wired') || n.contains('usbheadset')) {
            wired = true;
          }
        }
        if (!((wired && settings.resumeOnWired) || (bt && settings.resumeOnBluetooth))) return;
        if (_order.isEmpty || isPlaying) return;
        // El Bluetooth tarda un instante en tomar el audio: se espera un poco
        // para que el principio no salga por el parlante.
        Future<void>.delayed(Duration(milliseconds: bt ? 1500 : 400), () {
          if (!isPlaying && _order.isNotEmpty) play();
        });
      });
    } catch (_) {}
  }

  /// Ajuste "Sonar junto a otras apps": se suelta (o se vuelve a tomar) el
  /// audio del teléfono en el momento, sin esperar a la próxima canción.
  void applyMixWithOthers() {
    if (isPlaying) _session?.setActive(!settings.mixWithOthers);
  }

  PlaylistMode _modeFor(int r) =>
      r == 2 ? PlaylistMode.single : (r == 1 ? PlaylistMode.loop : PlaylistMode.none);

  // ── PUBLICACIÓN PARA NOTIFICACIÓN / PANTALLA DE BLOQUEO ───────────────────

  void _publishItem({Duration? duration}) {
    final t = current;
    if (t == null) return;
    mediaItem.add(MediaItem(
      id: t.path,
      title: t.title,
      artist: t.artist,
      album: t.album,
      // Algunos paneles (Samsung, Android Auto, auto) muestran esta línea extra.
      displayDescription: t.album.isEmpty ? null : t.album,
      duration: duration ?? (t.durationMs != null ? Duration(milliseconds: t.durationMs!) : null),
      artUri: t.coverPath != null ? Uri.file(t.coverPath!) : null,
    ));
    // Sin carátula: se manda la carátula generada (la misma que se ve en la
    // app) para que el panel del sistema no quede gris; Android toma de esa
    // imagen los colores del recuadro de música.
    if (t.coverPath == null && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
      generatedCoverFile(t.coverSeed).then((f) {
        if (f == null || current?.path != t.path) return;
        mediaItem.add(mediaItem.value?.copyWith(artUri: Uri.file(f)));
      });
    }
  }

  // Botones extra del panel de música del sistema (cortina de notificaciones y
  // pantalla bloqueada): favorita y aleatorio, con su estado actual.
  static MediaControl get _favOn => MediaControl.custom(androidIcon: 'drawable/ic_fav_on', label: tr('Quitar de favoritas'), name: 'fav');
  static MediaControl get _favOff => MediaControl.custom(androidIcon: 'drawable/ic_fav_off', label: tr('Agregar a favoritas'), name: 'fav');
  static MediaControl get _shufOn => MediaControl.custom(androidIcon: 'drawable/ic_shuffle_on', label: tr('Aleatorio: sí'), name: 'shuffle');
  static MediaControl get _shufOff => MediaControl.custom(androidIcon: 'drawable/ic_shuffle_off', label: tr('Aleatorio: no'), name: 'shuffle');

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) async {
    switch (name) {
      case 'fav':
        final t = current;
        if (t != null) userData.toggleFav(t.path);
      case 'shuffle':
        await toggleShuffle();
    }
    _broadcast();
  }

  // RENDIMIENTO: al sistema (notificación, Android Auto, relojes) se le pasa
  // sólo una VENTANA de la cola alrededor de la canción actual. Mandarle las
  // miles de canciones de la biblioteca en cada cambio era lento y, en
  // Android, puede pasarse del tamaño máximo que acepta el sistema.
  static const _qBefore = 20, _qAfter = 80;
  int _qOffset = 0;
  int _qEnd = 0;

  void _publishQueue() {
    _qOffset = (_index - _qBefore).clamp(0, _order.length);
    _qEnd = (_index + _qAfter).clamp(0, _order.length);
    queue.add([
      for (var i = _qOffset; i < _qEnd; i++)
        MediaItem(id: _order[i].path, title: _order[i].title, artist: _order[i].artist, album: _order[i].album)
    ]);
  }

  /// Si la canción actual se acerca al borde de la ventana publicada, se corre.
  void _ensureQueueWindow() {
    if (_index < _qOffset + 5 && _qOffset > 0 || _index > _qEnd - 10 && _qEnd < _order.length) _publishQueue();
  }

  void _broadcast() {
    final playing = player.state.playing;
    final AudioProcessingState ps;
    if (_order.isEmpty) {
      ps = AudioProcessingState.idle;
    } else if (player.state.buffering) {
      ps = AudioProcessingState.buffering;
    } else if (player.state.completed && !playing) {
      ps = AudioProcessingState.completed;
    } else {
      ps = AudioProcessingState.ready;
    }
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        if (settings.notifExtraButtons) ...[
          if (current != null) userData.isFav(current!.path) ? _favOn : _favOff,
          _shuffle ? _shufOn : _shufOff,
        ],
      ],
      systemActions: const {MediaAction.seek, MediaAction.seekForward, MediaAction.seekBackward},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: ps,
      playing: playing,
      updatePosition: player.state.position,
      bufferedPosition: player.state.position,
      // Velocidad real (si no, con 1,25× la barra de la notificación se atrasaba).
      speed: player.state.rate,
      queueIndex: _index < 0 ? null : (_index - _qOffset).clamp(0, 1 << 30),
      shuffleMode: _shuffle ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
      repeatMode: _repeat == 2
          ? AudioServiceRepeatMode.one
          : (_repeat == 1 ? AudioServiceRepeatMode.all : AudioServiceRepeatMode.none),
    ));
  }

  // ── COLA ──────────────────────────────────────────────────────────────────

  /// Reproduce [list] empezando por [start]. Si [shuffle] viene indicado,
  /// cambia el modo aleatorio (botón "Aleatorio" de álbumes y listas).
  Future<void> playTracks(List<Track> list, int start, {bool? shuffle}) async {
    if (list.isEmpty) return;
    // Si el aleatorio está reacomodando la cola del motor, primero termina.
    await _shuffleJob;
    if (shuffle != null) {
      _shuffle = shuffle;
      settings.shuffle = shuffle;
    }
    _original = List.of(list);
    lastDir = 0;
    _pendingDir = 0;
    final first = list[start.clamp(0, list.length - 1)];
    if (_shuffle) {
      // La elegida suena primero y el resto en orden aleatorio.
      final rest = list.where((t) => !identical(t, first)).toList()..shuffle(Random());
      await _open([first, ...rest], 0, play: true);
    } else {
      await _open(_original, list.indexOf(first), play: true);
    }
  }

  Future<void> _open(List<Track> order, int index, {required bool play, Duration? seekTo}) async {
    if (sleep.value?.endOfTrack ?? false) _sleepMoveAt = DateTime.now();
    _order = order;
    _index = index;
    _want = null;
    // Fundido: la canción que arranca desde el principio entra subiendo.
    _fadeInFor = (seekTo == null || seekTo == Duration.zero) ? current?.path : null;
    _publishQueue();
    _publishItem();
    _notify();
    settings.saveQueue([for (final t in _order) t.path], _index);
    final seeking = seekTo != null && seekTo > Duration.zero;
    // Con un punto de partida, se abre en pausa, se salta y recién ahí suena
    // (si no, se escuchaba un instante el principio de la canción).
    await player.open(Playlist([for (final t in order) _medio(t.path)], index: index), play: play && !seeking);
    if (seeking) {
      // Hay que esperar a que el archivo esté cargado para poder saltar.
      try {
        await player.stream.duration
            .firstWhere((d) => d > Duration.zero)
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
      await player.seek(seekTo);
      if (play) await player.play();
    }
    if (play && !settings.mixWithOthers) _session?.setActive(true);
    _broadcast();
  }

  // ── MÚSICA DE LA PC: cuando la PC deja de responder ──────────────────────
  bool _pcCaida = false;
  int _caidaEn = 0;
  Duration _caidaPos = Duration.zero;

  void _errorDeLaPc() {
    if (!conexionPc.usando || _order.isEmpty) return;
    if (_pcCaida) {
      player.pause();
      return;
    }
    _pcCaida = true;
    _caidaEn = _index.clamp(0, _order.length - 1);
    _caidaPos = player.state.position;
    player.pause();
    conexionPc.avisarCaida();
    // (el motor pasa solo a la siguiente: se lo vuelve a la que se cortó)
    Future<void>.delayed(const Duration(milliseconds: 250), () async {
      if (!_pcCaida || _caidaEn >= _order.length) return;
      await _open(_order, _caidaEn, play: false, seekTo: _caidaPos);
    });
  }

  /// La PC volvió: la canción que se cortó queda lista (en pausa) en el mismo punto.
  Future<void> _volvioLaPc() async {
    if (!_pcCaida) return;
    _pcCaida = false;
    if (_order.isEmpty || _caidaEn >= _order.length) return;
    await _open(_order, _caidaEn, play: false, seekTo: _caidaPos);
  }

  /// Vuelve a armar los botones del panel de música del sistema (p. ej. al
  /// prender o apagar "Botones de favorita y aleatorio" en Ajustes).
  void refreshControls() => _broadcast();

  /// Al abrir la app: recupera la última cola y posición (en pausa, salvo
  /// que esté prendido "Reproducir al abrir la app").
  Future<void> restore() async {
    final paths = settings.queuePaths;
    if (paths.isEmpty) return;
    final list = [for (final p in paths) library.byPath[p]].whereType<Track>().toList();
    if (list.isEmpty) return;
    final idx = settings.queueIndex.clamp(0, list.length - 1);
    _original = List.of(list);
    // "Reproducir al abrir la app": sigue donde quedó, sin tocar nada.
    await _open(list, idx, play: settings.autoPlayOnStart, seekTo: Duration(milliseconds: settings.queuePositionMs));
  }

  /// Agrega una canción para que suene después de la actual.
  void playNext(Track t) {
    if (_deferWhileShuffling(() => playNext(t))) return;
    if (_order.isEmpty) {
      playTracks([t], 0);
      return;
    }
    final at = _index + 1;
    _order.insert(at, t);
    _original.add(t);
    player.add(_medio(t.path)).then((_) => player.move(player.state.playlist.medias.length - 1, at));
    _publishQueue();
    _saveQueueSoon();
    _notify();
  }

  Timer? _queueSave;

  /// Guarda la cola completa un momento después del último cambio.
  void _saveQueueSoon() {
    _queueSave?.cancel();
    _queueSave = Timer(const Duration(seconds: 2), () {
      settings.saveQueue([for (final t in _order) t.path], _index < 0 ? 0 : _index);
    });
  }

  /// Agrega una canción al final de la cola.
  void enqueue(Track t) {
    if (_deferWhileShuffling(() => enqueue(t))) return;
    if (_order.isEmpty) {
      playTracks([t], 0);
      return;
    }
    _order.add(t);
    _original.add(t);
    player.add(_medio(t.path));
    _publishQueue();
    _saveQueueSoon();
    _notify();
  }

  /// Saca de la cola TODAS las apariciones de una canción (se borró del
  /// dispositivo). Si es la que suena, primero pasa a la siguiente.
  Future<void> dropTrack(String path) async {
    if (current?.path == path) {
      if (_order.length == 1) {
        await player.stop();
        _order = [];
        _original = [];
        _index = -1;
        _publishQueue();
        mediaItem.add(null);
        settings.saveQueue(const [], 0);
        _broadcast();
        _notify();
        return;
      }
      await jumpTo(_index < _order.length - 1 ? _index + 1 : _index - 1);
      // Se espera a que el motor confirme el cambio antes de sacarla.
      for (var n = 0; n < 40 && current?.path == path; n++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    for (var i = _order.length - 1; i >= 0; i--) {
      if (_order[i].path == path && i != _index) removeFromQueue(i);
    }
    _original.removeWhere((t) => t.path == path);
  }

  void removeFromQueue(int i) {
    // (Se busca por la canción, no por el número: el reacomodo los cambia.)
    if (_shuffleJobs > 0 && i >= 0 && i < _order.length) {
      final t = _order[i];
      _deferWhileShuffling(() {
        final j = _order.indexWhere((x) => identical(x, t));
        if (j >= 0) removeFromQueue(j);
      });
      return;
    }
    if (i == _index || i < 0 || i >= _order.length) return;
    final t = _order.removeAt(i);
    _original.remove(t);
    if (i < _index) _index--;
    player.remove(i);
    _publishQueue();
    _saveQueueSoon();
    _notify();
  }

  /// Reordena la cola (convención de Flutter: [newIndex] cuenta "antes de" en
  /// la lista original). La canción que suena sigue sonando sin cortes.
  void moveInQueue(int oldIndex, int newIndex) {
    // Mientras el aleatorio reacomoda, los números de la cola cambian: un
    // arrastre en ese instante se ignora (la lista se vuelve a dibujar sola).
    if (_shuffleJobs > 0) return;
    if (oldIndex < 0 || oldIndex >= _order.length) return;
    newIndex = newIndex.clamp(0, _order.length);
    if (newIndex == oldIndex || newIndex == oldIndex + 1) return;
    final pos = List<int>.generate(_order.length, (i) => i);
    final to = newIndex > oldIndex ? newIndex - 1 : newIndex;
    final t = _order.removeAt(oldIndex);
    _order.insert(to, t);
    final pi = pos.removeAt(oldIndex);
    pos.insert(to, pi);
    _index = pos.indexOf(_index);
    player.move(oldIndex, newIndex);
    _publishQueue();
    _saveQueueSoon();
    _notify();
  }

  /// Deja en la cola solo la canción que suena.
  Future<void> clearQueue() async {
    await _shuffleJob;
    final t = current;
    if (t == null) return;
    final pos = player.state.position;
    final wasPlaying = isPlaying;
    _original = [t];
    await _open([t], 0, play: wasPlaying, seekTo: pos);
  }

  // ── MODOS ─────────────────────────────────────────────────────────────────

  /// Activa/desactiva el aleatorio SIN volver a cargar la canción que suena.
  /// Antes se rearmaba toda la cola desde cero (player.open) y el audio se
  /// cortaba un instante. Ahora la cola se reordena "en vivo", moviendo las
  /// canciones dentro del reproductor, y la actual sigue sonando sin pausa.
  // ── ALEATORIO ─────────────────────────────────────────────────────────────
  //
  // ANTES: se reordenaba la cola del motor moviendo canción por canción y
  // esperando cada movimiento (con 4000 canciones, 4000 órdenes; cada una
  // hacía recalcular la lista entera). Tardaba varios segundos, trababa la
  // app y, si en el medio terminaba una canción o se volvía a tocar el botón,
  // la cola del motor y la de la app quedaban distintas: saltaban canciones.
  //
  // AHORA: (1) la canción que suena NO se toca (sigue sonando sin cortes);
  // (2) se borra del motor todo lo demás con una sola orden y (3) se vuelve a
  // cargar en el orden nuevo de una tirada (sin esperar orden por orden), así
  // el motor avisa una o dos veces en vez de miles. Mientras tanto se ignoran
  // sus avisos intermedios ([_reordering]) y, al terminar, se verifica que
  // ambas colas coincidan. Tocar el botón varias veces seguidas no mezcla
  // nada: cada cambio espera a que termine el anterior ([_shuffleJob]).
  bool _reordering = false;
  Future<void> _shuffleJob = Future.value();
  int _shuffleJobs = 0; // reacomodos pendientes (encolados o en curso)

  /// Cambios de la cola (agregar, quitar, mover) mientras el aleatorio
  /// reacomoda el motor: se hacen apenas termina, no en el medio (si no, la
  /// cola del motor quedaba con una canción de más o de menos).
  bool _deferWhileShuffling(void Function() f) {
    if (_shuffleJobs == 0) return false;
    _shuffleJob.then((_) => f());
    return true;
  }

  Future<void> toggleShuffle() {
    _shuffle = !_shuffle;
    settings.shuffle = _shuffle;
    _broadcast();
    _notify();
    final want = _shuffle;
    _shuffleJobs++;
    return _shuffleJob = _shuffleJob
        .then((_) => _applyShuffle(want))
        .catchError((_) {})
        .whenComplete(() => _shuffleJobs--);
  }

  Future<void> _applyShuffle(bool on) async {
    final t = current;
    if (t == null || _order.isEmpty || on != _shuffle) return;
    final List<Track> target;
    if (on) {
      final rest = [for (final x in _original) if (!identical(x, t)) x]..shuffle(Random());
      target = [t, ...rest];
    } else {
      target = List.of(_original);
    }
    // Cola actual con canciones que no están en la original (p. ej. "reproducir
    // a continuación"): se respeta lo que hay ahora. (Con conjuntos: antes era
    // una comparación de todas contra todas, lentísima con miles.)
    final live = Set<Track>.identity()..addAll(_order);
    final inTarget = Set<Track>.identity()..addAll(target);
    target.removeWhere((x) => !live.contains(x));
    target.addAll(_order.where((x) => !inTarget.contains(x)));
    final at = target.indexWhere((x) => identical(x, t));
    if (at < 0) return;

    _order = target;
    _index = at;
    _want = null;
    _publishQueue();
    settings.saveQueue([for (final x in _order) x.path], _index);
    _broadcast();
    _notify();

    _reordering = true;
    final dynamic native = player.platform;
    // media_kit guarda SU PROPIA copia de la lista ("current") y con ella
    // arma player.state.playlist: las órdenes directas al motor no la tocan.
    // Antes quedaba con el orden viejo (alfabético) y la app, al preguntar
    // "¿qué suena?", leía la canción equivocada: mostraba un tema, sonaba
    // otro y el "siguiente" parecía no estar mezclado. Mientras se reordena
    // se le pide que no informe posiciones (serían de la lista a medio armar).
    try {
      native.isPlaylistStateChangeAllowed = false;
    } catch (_) {}
    try {
      // Las canciones se le pasan al motor en una LISTA (archivo .m3u) en vez
      // de una orden por canción: 2 a 4 órdenes en total, sin importar si son
      // 10 o 10.000 canciones (antes eran miles y trababan la app).
      final before = target.sublist(0, at);
      final after = target.sublist(at + 1);
      // El motor lee cada lista EN SEGUNDO PLANO: antes de cada paso se espera
      // a que confirme que ya la cargó (si no, con varios toques seguidos una
      // carga vieja podía mezclarse con la nueva y el orden quedaba mal).
      Future<void> waitCount(int n) async {
        for (var i = 0; i < 300; i++) {
          final c = int.tryParse('${await native.getProperty('playlist-count')}') ?? -1;
          if (c == n) return;
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        throw StateError('el motor no cargó la lista');
      }

      // 1) Deja sólo la canción que suena (queda primera, sin cortarse).
      await native.command(['playlist-clear']);
      await waitCount(1);
      if (before.isNotEmpty) {
        // 2) Lo que va antes, detrás de la actual…
        await native.command(['loadlist', await _m3u(before), 'append']);
        await waitCount(1 + before.length);
        // 3) …y la actual se corre a su lugar (después de esas). Moverla no
        //    la interrumpe: sólo cambia su posición en la lista.
        await native.command(['playlist-move', '0', '${before.length + 1}']);
      }
      // 4) Lo que va después, al final.
      if (after.isNotEmpty) {
        await native.command(['loadlist', await _m3u(after), 'append']);
        await waitCount(target.length);
      }
      // Control: la que suena tiene que haber quedado en su lugar.
      final pos = int.tryParse('${await native.getProperty('playlist-playing-pos')}') ?? -1;
      if (pos != at) throw StateError('la canción actual quedó en otro lugar');
      // 5) media_kit se entera del orden nuevo (su lista y su estado).
      final medias = [for (final x in target) _medio(x.path)];
      native.current = medias;
      final pl = Playlist(medias, index: at);
      native.state = player.state.copyWith(playlist: pl);
      native.isPlaylistStateChangeAllowed = true;
      native.playlistController.add(pl);
    } catch (_) {
      try {
        native.isPlaylistStateChangeAllowed = true;
      } catch (_) {}
      // Motor sin esas órdenes (no debería pasar): se reabre la cola en el
      // mismo punto de la canción (un corte mínimo, pero queda todo bien).
      final pos = player.state.position;
      final playing = player.state.playing;
      _reordering = false;
      await _open(_order, _index, play: playing, seekTo: pos);
      return;
    } finally {
      _reordering = false;
    }
    _verifySync();
  }

  /// Comprueba que el motor y la app tengan la misma cola y la misma canción
  /// actual; si no (algo raro pasó en el medio), lo corrige.
  Future<void> _verifySync() async {
    // Espera (hasta ~2 s) a que el motor informe la cola completa.
    for (var n = 0; n < 20; n++) {
      if (player.state.playlist.medias.length == _order.length) break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    _syncIndexFromEngine();
  }

  /// La canción que REALMENTE suena (según el motor) manda: si la app quedó
  /// mostrando otra, se busca por su archivo y se corrige.
  void _syncIndexFromEngine() {
    final pl = player.state.playlist;
    if (pl.index < 0 || pl.index >= pl.medias.length) return;
    final uri = pl.medias[pl.index].uri;
    if (_index >= 0 && _index < _order.length && _samePath(uri, _order[_index].path)) return;
    var found = -1;
    if (pl.index < _order.length && _samePath(uri, _order[pl.index].path)) {
      found = pl.index;
    } else {
      found = _order.indexWhere((t) => _samePath(uri, t.path));
    }
    if (found < 0 || found == _index) return;
    _index = found;
    _counted = false;
    settings.saveQueueIndex(_index);
    _ensureQueueWindow();
    _publishItem();
    _broadcast();
    _notify();
  }

  /// Escribe una lista .m3u temporal con estas canciones (para el motor).
  /// Cada una con nombre propio: una lista vieja nunca pisa a la nueva.
  int _m3uSeq = 0;
  Future<String> _m3u(List<Track> l) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}${Platform.pathSeparator}colas');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    // Limpieza: se dejan sólo las últimas.
    for (final old in dir.listSync().whereType<File>()) {
      if (DateTime.now().difference(old.statSync().modified).inMinutes > 2) {
        try {
          old.deleteSync();
        } catch (_) {}
      }
    }
    final f = File('${dir.path}${Platform.pathSeparator}cola-${DateTime.now().microsecondsSinceEpoch}-${_m3uSeq++}.m3u');
    await f.writeAsString('#EXTM3U\n${l.map((t) => t.path).join('\n')}\n', flush: true);
    return f.path;
  }


  void cycleRepeat() {
    _repeat = (_repeat + 1) % 3;
    settings.repeat = _repeat;
    player.setPlaylistMode(_modeFor(_repeat));
    _broadcast();
    _notify();
  }

  // ── CONTROLES (los usa la interfaz y también la notificación) ─────────────

  @override
  Future<void> play() async {
    if (_order.isEmpty) return;
    if (!settings.mixWithOthers) _session?.setActive(true);
    // Si la cola ya había terminado, "Reproducir" vuelve a empezar la canción
    // actual (antes el botón no hacía nada).
    if (player.state.completed) {
      await player.jump(_index < 0 ? 0 : _index);
    }
    await player.play();
  }

  @override
  Future<void> pause() async {
    _listenFlush();
    await player.pause();
    settings.savePosition(player.state.position.inMilliseconds);
  }

  Future<void> playPause() => isPlaying ? pause() : play();

  @override
  Future<void> seek(Duration position) async {
    if (sleep.value?.endOfTrack ?? false) _sleepMoveAt = DateTime.now();
    await player.seek(position);
    _broadcast();
  }

  /// Siguiente. En la última canción: con "repetir todo" vuelve a la primera;
  /// si no, no hace nada (igual que los reproductores comunes).
  // Saltos seguidos rápidos ("siguiente, siguiente, siguiente"): cada uno
  // parte del ÚLTIMO pedido, no de la canción que el motor todavía no
  // confirmó; antes tres toques avanzaban una sola canción.
  int? _want;
  DateTime _wantAt = DateTime.fromMillisecondsSinceEpoch(0);
  int get _base =>
      (_want != null && DateTime.now().difference(_wantAt).inMilliseconds < 1500 && _want! < _order.length)
          ? _want!
          : _index;
  Future<void> _jump(int i) {
    if (sleep.value?.endOfTrack ?? false) _sleepMoveAt = DateTime.now();
    _want = i;
    _wantAt = DateTime.now();
    return player.jump(i);
  }

  @override
  Future<void> skipToNext() async {
    // Si se está reordenando por el aleatorio, primero termina eso (es
    // instantáneo); si no, el salto podía caer en la cola a medio armar.
    await _shuffleJob;
    if (_order.isEmpty) return;
    _pendingDir = 1;
    final b = _base;
    if (b < _order.length - 1) {
      await _jump(b + 1);
    } else if (_repeat == 1) {
      await _jump(0);
    } else {
      return;
    }
    if (!isPlaying) await player.play();
  }

  /// Más de 3 segundos dentro de la canción: vuelve al principio de la misma.
  /// En la primera canción con "repetir todo": va a la última.
  @override
  Future<void> skipToPrevious() async {
    // Si se está reordenando por el aleatorio, primero termina eso (es
    // instantáneo); si no, el salto podía caer en la cola a medio armar.
    await _shuffleJob;
    if (_order.isEmpty) return;
    if (player.state.position.inSeconds > 3 || (_index == 0 && _repeat != 1)) {
      await seek(Duration.zero);
      return;
    }
    _pendingDir = -1;
    final b = _base;
    await _jump(b > 0 ? b - 1 : _order.length - 1);
    if (!isPlaying) await player.play();
  }

  @override
  Future<void> skipToQueueItem(int index) => jumpTo(index + _qOffset);

  /// Salta a la canción [index] de la cola completa (la usa la interfaz).
  /// (skipToQueueItem es la del sistema, que cuenta desde la ventana publicada.)
  Future<void> jumpTo(int index) async {
    await _shuffleJob;
    if (index < 0 || index >= _order.length) return;
    _pendingDir = index > _index ? 1 : -1;
    await _jump(index);
    if (!isPlaying) await player.play();
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final want = shuffleMode != AudioServiceShuffleMode.none;
    if (want != _shuffle) await toggleShuffle();
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    _repeat = switch (repeatMode) {
      AudioServiceRepeatMode.one => 2,
      AudioServiceRepeatMode.all || AudioServiceRepeatMode.group => 1,
      _ => 0,
    };
    settings.repeat = _repeat;
    player.setPlaylistMode(_modeFor(_repeat));
    _broadcast();
    _notify();
  }

  @override
  Future<void> stop() async {
    await player.pause();
    settings.savePosition(player.state.position.inMilliseconds);
    await super.stop();
  }
}

/// Estado del temporizador para dormir (lo muestra la interfaz).
class SleepState {
  SleepState({this.at, this.total, this.endOfTrack = false, this.trackPath});

  /// Hora a la que para (modo por tiempo).
  final DateTime? at;
  final Duration? total;

  /// true = para al terminar [trackPath].
  final bool endOfTrack;
  final String? trackPath;

  Duration get left {
    final a = at;
    if (a == null) return Duration.zero;
    final d = a.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  /// Copia (para que el aviso a la interfaz cuente como cambio).
  SleepState copy() => SleepState(at: at, total: total, endOfTrack: endOfTrack, trackPath: trackPath);
}
