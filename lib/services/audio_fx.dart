// SONIDO: ECUALIZADOR, NORMALIZACIÓN Y VELOCIDAD
//
// Todo se aplica en el motor (libmpv/FFmpeg), así funciona igual en el
// celular y en la PC y con cualquier formato:
//  - Ecualizador de 10 bandas (31 Hz – 16 kHz, ±12 dB) + preamplificador,
//    con presets. Se arma como una cadena de filtros "equalizer" de FFmpeg.
//    OJO (por qué antes "no hacía nada"): la versión liviana del motor que
//    usa la app trae SÓLO el filtro "equalizer" de FFmpeg; la cadena vieja
//    también usaba "volume" y "alimiter", que no existen ahí, y mpv
//    rechazaba la cadena ENTERA. Ahora la cadena tiene sólo ecualizadores, y
//    el preamplificador y el margen contra la saturación se hacen con la
//    ganancia propia de mpv ("volume-gain"), que siempre está.
//  - Normalización de volumen (ReplayGain): iguala el volumen entre canciones
//    y discos usando las etiquetas ReplayGain de los archivos.
//  - Velocidad de reproducción (0,5× – 2×) sin cambiar el tono de la voz.
// Los ajustes se guardan y se vuelven a aplicar al abrir la app.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const eqBands = <int>[31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];

String eqBandLabel(int hz) => hz >= 1000 ? '${hz ~/ 1000}k' : '$hz';

/// Presets (dB por banda). Pensados para escuchar con auriculares o parlantes comunes.
const eqPresets = <String, List<double>>{
  'Plano': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  'Más graves': [6, 5, 4, 2, 0, 0, 0, 0, 0, 0],
  'Más agudos': [0, 0, 0, 0, 0, 1, 2, 4, 5, 6],
  'Rock': [5, 4, 2, -1, -2, -1, 2, 3, 4, 4],
  'Pop': [-1, 1, 3, 4, 3, 0, -1, -1, 1, 2],
  'Electrónica': [6, 5, 1, 0, -2, 1, 0, 1, 4, 5],
  'Hip-hop': [6, 5, 2, 3, -1, -1, 1, 0, 2, 3],
  'Jazz': [3, 2, 1, 2, -1, -1, 0, 1, 2, 3],
  'Clásica': [4, 3, 2, 1, -1, -1, 0, 2, 3, 4],
  'Voces': [-2, -2, -1, 1, 4, 4, 3, 1, 0, -1],
  'Acústica': [4, 3, 2, 1, 2, 2, 3, 3, 3, 2],
  'Parlante del celular': [-4, -2, 0, 2, 3, 3, 2, 2, 1, 0],
};

class AudioFx extends ChangeNotifier {
  AudioFx(this._prefs) {
    try {
      final raw = _prefs.getString('fx');
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        eqOn = j['on'] as bool? ?? false;
        final g = (j['gains'] as List?)?.map((e) => (e as num).toDouble()).toList();
        if (g != null && g.length == eqBands.length) gains = g;
        preamp = (j['pre'] as num?)?.toDouble() ?? 0;
        preset = j['preset'] as String? ?? 'Plano';
        replayGain = j['rg'] as String? ?? 'no';
        speed = (j['speed'] as num?)?.toDouble() ?? 1.0;
      }
    } catch (_) {}
  }

  final SharedPreferences _prefs;
  Player? _player;

  bool eqOn = false;
  List<double> gains = List.filled(eqBands.length, 0);
  double preamp = 0;
  String preset = 'Plano';

  /// 'no' | 'track' (por canción) | 'album' (respeta las diferencias dentro del disco)
  String replayGain = 'no';
  double speed = 1.0;

  void attach(Player p) {
    _player = p;
    _probe().then((_) => _apply());
  }

  /// Al arrancar se prueba una vez si el motor acepta el ecualizador (con
  /// una banda casi nula, inaudible) y se deja anotado en diagnostico.txt,
  /// en la carpeta de datos de la app (lo lee la prueba automática).
  Future<void> _probe() async {
    final p = _player;
    if (p == null) return;
    try {
      final dynamic native = p.platform;
      await native.setProperty('af', 'lavfi=[equalizer=f=1000:t=o:w=1:g=0.1]');
      final back = (await native.getProperty('af')).toString();
      engineOk = back.contains('equalizer');
      await native.setProperty('af', '');
      final dir = await getApplicationSupportDirectory();
      await File('${dir.path}${Platform.pathSeparator}diagnostico.txt')
          .writeAsString('ecualizador=${engineOk == true ? 'ok' : 'no'}\naf=$back\n');
    } catch (_) {}
  }

  void _persist() {
    _prefs.setString(
        'fx',
        jsonEncode({
          'on': eqOn,
          'gains': gains,
          'pre': preamp,
          'preset': preset,
          'rg': replayGain,
          'speed': speed,
        }));
  }

  void _changed() {
    _persist();
    _apply();
    notifyListeners();
  }

  void setEq(bool on) {
    eqOn = on;
    _changed();
  }

  void setBand(int i, double db) {
    gains[i] = db.clamp(-12, 12).toDouble();
    preset = 'Personalizado';
    eqOn = true;
    _changed();
  }

  void setPreamp(double db) {
    preamp = db.clamp(-12, 6).toDouble();
    _changed();
  }

  void applyPreset(String name) {
    final g = eqPresets[name];
    if (g == null) return;
    gains = List.of(g);
    preset = name;
    eqOn = true;
    _changed();
  }

  void setReplayGain(String mode) {
    replayGain = mode;
    _changed();
  }

  void setSpeed(double s) {
    speed = ((s * 20).round() / 20).clamp(0.5, 2.0).toDouble();
    _changed();
  }

  /// Cadena de filtros para mpv (propiedad "af"). Vacía = sin procesamiento.
  /// Sólo filtros "equalizer" (los únicos que trae el motor).
  @visibleForTesting
  String filterChain() {
    if (!eqOn) return '';
    final parts = <String>[];
    for (var i = 0; i < eqBands.length; i++) {
      final g = gains[i];
      if (g.abs() < 0.1) continue;
      parts.add('equalizer=f=${eqBands[i]}:t=o:w=1:g=${g.toStringAsFixed(1)}');
    }
    return parts.isEmpty ? '' : 'lavfi=[${parts.join(',')}]';
  }

  /// Ganancia general en dB: el preamplificador, menos el refuerzo más alto
  /// de las bandas (así subir graves no "satura" el sonido).
  @visibleForTesting
  double gainDb() {
    if (!eqOn) return 0;
    final maxBoost = gains.fold<double>(0, (m, g) => g > m ? g : m);
    return (preamp - maxBoost).clamp(-24.0, 12.0);
  }

  /// null = todavía no se sabe; false = el motor rechazó el ecualizador.
  bool? engineOk;

  Future<void> _apply() async {
    final p = _player;
    if (p == null) return;
    try {
      final dynamic native = p.platform;
      final chain = filterChain();
      await native.setProperty('af', chain);
      // Comprobación: si el motor no aceptó la cadena, "af" queda vacío.
      if (chain.isNotEmpty) {
        final back = (await native.getProperty('af')).toString();
        final ok = back.contains('equalizer');
        if (ok != engineOk) {
          engineOk = ok;
          notifyListeners();
        }
      }
      await native.setProperty('volume-gain', gainDb().toStringAsFixed(1));
      await native.setProperty('replaygain', replayGain);
      await native.setProperty('replaygain-clip', 'no');
    } catch (_) {}
    try {
      await p.setRate(speed); // mpv corrige el tono solo (audio-pitch-correction)
    } catch (_) {}
  }
}
