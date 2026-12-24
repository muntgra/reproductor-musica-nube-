// EXTRAS DE ANDROID: widget de la pantalla de inicio y carátulas para el
// panel de controles del sistema.
//
// 1) WIDGET "Música" (pantalla de inicio): lo dibuja Android, no Flutter
//    (archivo MusicWidget.kt + layout widget_player.xml). Acá sólo se le pasan
//    los datos por el canal "musica/widget": canción, artista, carátula,
//    si está sonando y los colores de la app (tema claro/oscuro + acento).
//    Sus botones mandan las mismas teclas multimedia que unos auriculares
//    Bluetooth, así controlan la música aunque la app esté cerrada.
//
// 2) CARÁTULA GENERADA EN ARCHIVO: el panel de música del sistema (al bajar la
//    cortina de notificaciones y en la pantalla bloqueada) y el widget
//    necesitan una IMAGEN. Para las canciones sin carátula se guarda en un
//    archivo la misma carátula generada que dibuja la app (GeneratedCover), así
//    el panel no queda gris y Android toma de ella los colores del recuadro.

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../i18n.dart';
import '../core.dart';
import '../models/track.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

final _genCache = <String, String>{};

/// Archivo PNG (512 px) con la carátula generada de [seed]; se crea una vez.
Future<String?> generatedCoverFile(String seed) async {
  final hit = _genCache[seed];
  if (hit != null && File(hit).existsSync()) return hit;
  try {
    final dir = Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}generadas');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}${GeneratedCover.hashOf(seed).toRadixString(16)}.png');
    if (!file.existsSync()) {
      const size = 512.0;
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      GeneratedCover.paintTo(canvas, seed, const Size(size, size), dark: true);
      final img = await rec.endRecording().toImage(size.toInt(), size.toInt());
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      if (png == null) return null;
      await file.writeAsBytes(png.buffer.asUint8List(), flush: true);
    }
    return _genCache[seed] = file.path;
  } catch (_) {
    return null;
  }
}

/// Carátula para mostrar FUERA de la app (sistema / widget): la real o la generada.
Future<String?> artFileFor(Track t) async => t.coverPath ?? await generatedCoverFile(t.coverSeed);

class HomeWidgetBridge {
  HomeWidgetBridge._();
  static final instance = HomeWidgetBridge._();
  static const _ch = MethodChannel('musica/widget');

  Timer? _debounce;
  String? _lastSent;

  void start() {
    if (!Platform.isAndroid) return;
    final l = Listenable.merge([audio.changes, themeCtl, accentCtl]);
    l.addListener(_schedule);
    audio.player.stream.playing.listen((_) => _schedule());
    _schedule();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), _push);
  }

  Future<void> _push() async {
    final t = audio.current;
    final p = themeCtl.palette;
    final accent = Palette.accent;
    final art = t == null ? null : await artFileFor(t);
    final data = <String, Object>{
        'title': t?.title ?? kAppName,
        'artist': t == null ? tr('Tocá para elegir música') : t.artist,
        'art': art ?? '',
        'playing': audio.player.state.playing,
        // Para «Ahora suena» de Launcher JB (AvisoLauncher.kt): álbum, posición y duración.
        'hay': t != null,
        'album': t?.album ?? '',
        'pos': audio.player.state.position.inMilliseconds,
        'dur': audio.player.state.duration.inMilliseconds,
        'bg': p.card.toARGB32(),
        'text': p.strong.toARGB32(),
        'muted': p.muted.toARGB32(),
        'icon': p.text.toARGB32(),
        'accent': accent.toARGB32(),
        'onAccent': p.onAccent.toARGB32(),
    };
    // RENDIMIENTO: si no cambió nada desde el último envío, no se molesta al
    // widget (cada envío lo hace redibujar en el sistema).
    final key = data.toString();
    if (key == _lastSent) return;
    try {
      await _ch.invokeMethod('update', data);
      _lastSent = key;
    } catch (_) {
      // Sin widget en la pantalla de inicio (o versión vieja): no pasa nada.
    }
  }
}
