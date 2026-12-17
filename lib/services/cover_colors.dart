// COLORES DE LAS CARÁTULAS — para "Ordenar por color"
//
// Cada carátula tiene un color dominante (el mismo detector que usa el color
// de acento de la app: accent.dart → dominantVivid). Calcularlo cuesta (hay
// que abrir la imagen), así que:
//  - se calcula UNA vez por carátula, en segundo plano y de a una, sólo cuando
//    alguien ordena por color;
//  - se guarda en "colores.json" (carpeta de datos de la app) y la próxima vez
//    ya está;
//  - mientras se calcula, la lista se va reacomodando sola (avisa cada medio
//    segundo, no por cada imagen).
// Las canciones SIN carátula usan el color de su carátula generada, que es
// instantáneo (GeneratedCover.accentFor).
//
// ORDEN POR COLOR (rueda de color "de pintor", RYB)
// En la rueda de las pantallas (RGB) el opuesto del rojo es el celeste; en la
// rueda de los pintores, la que se aprende en el colegio, el opuesto del rojo
// es el VERDE, del amarillo el violeta y del azul el naranja. Se usa esa:
//   rojo → naranja → amarillo → verde → azul → violeta → (vuelve al rojo)
// Al elegir un color, primero salen los de ese color, después los vecinos
// (de los dos lados de la rueda) y al final el opuesto. Las carátulas casi
// sin color (blanco, gris, negro) van al final de todo, de claras a oscuras.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../models/track.dart';
import '../ui/accent.dart';
import '../ui/widgets.dart';
import 'files.dart';

class CoverColors extends ChangeNotifier {
  CoverColors._();
  static final instance = CoverColors._();

  final Map<String, int> _cache = {}; // carátula → color (ARGB)
  final List<String> _queue = [];
  final Set<String> _queued = {};
  bool _loaded = false, _working = false;
  Timer? _notify, _save;
  File? _file;

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final dir = await getApplicationSupportDirectory();
      _file = File('${dir.path}${Platform.pathSeparator}colores.json');
      if (_file!.existsSync()) {
        final m = jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
        m.forEach((k, v) => _cache[k] = v as int);
      }
    } catch (_) {}
  }

  /// Color de una carátula; si todavía no se calculó, lo pide y devuelve null.
  Color? colorOfCover(String path) {
    final c = _cache[path];
    if (c != null) return Color(c);
    if (_queued.add(path)) {
      _queue.add(path);
      _run();
    }
    return null;
  }

  /// Color de lo que se ve: la carátula real o, si no hay, la generada.
  Color? colorFor(String? coverPath, String seed) =>
      coverPath != null ? colorOfCover(coverPath) : GeneratedCover.accentFor(seed);

  Future<void> _run() async {
    if (_working) return;
    _working = true;
    await _load();
    while (_queue.isNotEmpty) {
      final path = _queue.removeAt(0);
      if (_cache.containsKey(path)) continue;
      _cache[path] = (await _extract(path) ?? const Color(0xFF808080)).toARGB32();
      _notify ??= Timer(const Duration(milliseconds: 500), () {
        _notify = null;
        version++;
        notifyListeners();
      });
      // Deja respirar a la interfaz entre imagen e imagen.
      await Future<void>.delayed(const Duration(milliseconds: 4));
    }
    _working = false;
    _save?.cancel();
    _save = Timer(const Duration(seconds: 2), () async {
      final f = _file;
      if (f != null) await writeAtomic(f, jsonEncode(_cache));
    });
  }

  static Future<Color?> _extract(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 48);
      final frame = await codec.getNextFrame();
      final w = frame.image.width;
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      frame.image.dispose();
      codec.dispose();
      if (data == null) return null;
      return dominantVivid(data.buffer.asUint8List(), width: w);
    } catch (_) {
      return null;
    }
  }

  /// Sube cada vez que se calculan colores nuevos (para saber si un orden
  /// por color guardado sigue valiendo).
  int version = 0;

  /// Cuántas carátulas faltan calcular (para mostrar "Analizando colores…").
  int get pending => _queue.length;
}

final coverColors = CoverColors.instance;

// ── RUEDA DE PINTOR ──────────────────────────────────────────────────────────

// Puntos de paso entre el tono de pantalla (HSV) y el tono de pintor (RYB).
const _rgbAnchors = [0.0, 35.0, 60.0, 120.0, 180.0, 240.0, 300.0, 360.0];
const _rybAnchors = [0.0, 60.0, 120.0, 180.0, 210.0, 240.0, 300.0, 360.0];

double _map(double h, List<double> from, List<double> to) {
  h = h % 360;
  for (var i = 0; i < from.length - 1; i++) {
    if (h <= from[i + 1]) {
      final k = (h - from[i]) / (from[i + 1] - from[i]);
      return to[i] + k * (to[i + 1] - to[i]);
    }
  }
  return h;
}

/// Tono de pantalla (0–360) → posición en la rueda de pintor (0–360).
double rybFromHue(double hue) => _map(hue, _rgbAnchors, _rybAnchors);

/// Posición en la rueda de pintor → tono de pantalla (para dibujar la rueda).
double hueFromRyb(double ryb) => _map(ryb, _rybAnchors, _rgbAnchors);

/// Color "de muestra" de un punto de la rueda de pintor.
Color colorAtRyb(double ryb, {double s = 0.82, double v = 0.95}) =>
    HSVColor.fromAHSV(1, hueFromRyb(ryb), s, v).toColor();

/// Clave para ordenar por cercanía a [targetRyb]: menor = más parecido.
/// Sin color (gris/blanco/negro) → al final, de claros a oscuros.
/// Sin calcular todavía → después de todo.
double colorSortKey(Color? c, double targetRyb) {
  if (c == null) return 2000;
  final hsv = HSVColor.fromColor(c);
  final chroma = hsv.saturation * hsv.value;
  if (chroma < 0.12) return 1000 + (1 - hsv.value) * 100;
  var d = (rybFromHue(hsv.hue) - targetRyb).abs() % 360;
  if (d > 180) d = 360 - d;
  // Dentro de un mismo tono, primero los más vivos.
  return d + (1 - chroma) * 0.9;
}

// ── QUÉ COLOR TIENE CADA COSA (lo mismo que se ve en su carátula) ────────────

Color? trackColor(Track t) => coverColors.colorFor(t.coverPath, t.coverSeed);

String? _firstCover(List<Track> l) {
  for (final t in l) {
    if (t.coverPath != null) return t.coverPath;
  }
  return null;
}

Color? groupColor(List<Track> tracks, String seed) => coverColors.colorFor(_firstCover(tracks), seed);
