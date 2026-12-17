// BOTONES MULTIMEDIA: auriculares Bluetooth, teclado y sistema (PC).
//
// Cómo llegan los botones según el equipo:
//  - Android: los botones de auriculares (cable o Bluetooth) los recibe el
//    sistema y los entrega a la sesión multimedia de audio_service
//    (MediaButtonReceiver en el AndroidManifest). AppAudio (player.dart)
//    implementa play / pause / skipToNext / skipToPrevious, y audio_service ya
//    traduce: 1 toque = play/pausa, 2 toques = siguiente, 3 = anterior.
//    Este archivo NO interviene en Android.
//  - Windows: el runner nativo (windows/runner/media_controls.cpp) registra la
//    app en los "Controles de transporte multimedia" de Windows (SMTC). Así
//    los auriculares Bluetooth y las teclas multimedia funcionan aunque la
//    ventana esté minimizada o en la bandeja, y Windows muestra título,
//    artista y carátula en su cartelito de volumen. Los botones llegan por el
//    canal "musica/media" como `button` y los botones laterales del mouse
//    (cuando Windows los manda como comandos) como `nav`.
//
// Una misma pulsación puede llegar por 2 o 3 caminos a la vez (por ejemplo,
// una tecla de play del teclado llega como tecla, como comando de ventana y
// por SMTC). [mediaButton] descarta repeticiones del mismo grupo en menos de
// 350 ms, para que nunca se pause y se reanude en el mismo toque.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core.dart';
import 'android_extras.dart';

const _channel = MethodChannel('musica/media');

final _last = <String, DateTime>{};

bool _repeated(String group, {int ms = 350}) {
  final now = DateTime.now();
  final prev = _last[group];
  _last[group] = now;
  return prev != null && now.difference(prev).inMilliseconds < ms;
}

/// Ejecuta un botón multimedia ('play', 'pause', 'toggle', 'next', 'previous', 'stop').
void mediaButton(String b) {
  final group = switch (b) {
    'play' || 'pause' || 'toggle' => 'pp',
    _ => b,
  };
  if (_repeated(group)) return;
  switch (b) {
    case 'play':
      if (audio.current == null) {
        _startSomething();
      } else {
        audio.play();
      }
    case 'pause':
      audio.pause();
    case 'toggle':
      if (audio.current == null) {
        _startSomething();
      } else {
        audio.playPause();
      }
    case 'next':
      audio.skipToNext();
    case 'previous':
      audio.skipToPrevious();
    case 'stop':
      audio.pause();
  }
}

void _startSomething() {
  if (library.tracks.isNotEmpty) audio.playTracks(library.tracks, 0);
}

/// Quién atiende los botones Atrás/Adelante (lo registra la interfaz).
void Function(bool forward)? onNavButton;

/// Atrás / Adelante del mouse, venga por donde venga (puntero o comando de Windows).
void navButton(bool forward) {
  if (_repeated(forward ? 'navF' : 'navB', ms: 300)) return;
  onNavButton?.call(forward);
}

/// Conecta la app con los controles multimedia de Windows. Sólo en Windows.
void startWindowsMedia() {
  if (!Platform.isWindows) return;
  _channel.setMethodCallHandler((call) async {
    final v = call.arguments is String ? call.arguments as String : '';
    if (call.method == 'button') mediaButton(v);
    if (call.method == 'nav') navButton(v == 'forward');
    return null;
  });
  audio.changes.addListener(_push);
  audio.player.stream.playing.listen((_) => _push());
  _push();
}

String? _sentKey;

void _push() {
  final t = audio.current;
  final playing = audio.isPlaying;
  final key = '${t?.path}|$playing';
  if (key == _sentKey) return;
  _sentKey = key;
  Future<String?> art = Future.value(null);
  if (t != null) art = artFileFor(t);
  art.then((a) {
    if (audio.current?.path != t?.path) return; // ya cambió de canción
    _channel.invokeMethod('update', {
      'title': t?.title ?? '',
      'artist': t?.artist ?? '',
      'album': t?.album ?? '',
      'playing': playing,
      'art': a ?? '',
    }).catchError((_) => null);
  });
}
