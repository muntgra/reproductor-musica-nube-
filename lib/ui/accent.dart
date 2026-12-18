// COLOR DE ACENTO SEGÚN LA CARÁTULA
//
// Igual que los entornos del Registro de Trabajo (variable --theme-color, que
// teñía el logo y los textos destacados), acá la parte azul de la app (logo,
// selección, barras de progreso, textos destacados, botones de ▶) toma el color
// predominante de la carátula de la canción que suena.
//
//  - El color se extrae reduciendo la imagen a 48 px y buscando el tono más
//    "vivo" (saturado y no oscuro) con más presencia. Carátulas en blanco y
//    negro → se vuelve al azul del logo.
//  - Se normaliza para que nunca quede ni chillón ni apagado, y para TEXTO se
//    usa una variante con contraste 4.5:1 sobre el fondo (misma regla que
//    inkColor() del Registro de Trabajo), así un amarillo o un gris siempre se lee.
//  - El cambio es una transición suave de ~0,5 s.
//  - Se puede desactivar en Ajustes ("Color según la carátula").

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/settings.dart';

/// Acento de Música JB Nube: el ROJO de Apple Music (la app ya no toma el color
/// de la carátula de fábrica; se puede prender en Ajustes). El LOGO sigue azul
/// (ver kAzulLogo en widgets.dart).
// (Nube: el azul del logo es el color principal; con cada canción el acento
// toma el color de su carátula —ver AccentController— y vuelve a este azul
// cuando no suena nada)
const defaultAccent = Color(0xFF2563EB);

class AccentController extends ChangeNotifier {
  AccentController(this._settings) : _enabled = _settings.dynamicAccent;

  final Settings _settings;
  bool _enabled;
  Color _color = defaultAccent;
  Color _target = defaultAccent;
  Timer? _anim;
  String? _lastCover;
  int _request = 0;
  final _cache = <String, Color>{};

  Color get color => _color;
  bool get enabled => _enabled;

  /// El color de la carátula que suena, SIEMPRE (aunque la app use su rojo fijo):
  /// lo usa el reproductor grande para su fondo, como Apple Music.
  final colorCaratula = ValueNotifier<Color>(const Color(0xFF3A3A3C));

  set enabled(bool v) {
    _enabled = v;
    _settings.dynamicAccent = v;
    final c = _lastCover;
    _lastCover = null;
    _update(c != null && c.startsWith('gen#') ? null : c, _lastFallback);
  }

  Color? _lastFallback;

  Timer? _debounce;

  /// Llamar cuando cambia la canción. [coverPath] puede ser null.
  /// Espera un instante: si se pasan varias canciones seguidas (siguiente,
  /// siguiente...), solo se calcula el color de la última.
  ///
  /// [fallback]: color a usar cuando la canción NO tiene carátula (el de su
  /// carátula generada). Antes, sin imagen, la app volvía siempre al azul y
  /// parecía que el color "no seguía" a la canción.
  void update(String? coverPath, {Color? fallback}) {
    final key = coverPath ?? 'gen#${fallback?.toARGB32()}';
    if (key == _lastCover) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => _update(coverPath, fallback));
  }

  Future<void> _update(String? coverPath, [Color? fallback]) async {
    final key = coverPath ?? 'gen#${fallback?.toARGB32()}';
    if (key == _lastCover) return;
    _lastCover = key;
    _lastFallback = fallback;
    final req = ++_request;
    Color next = defaultAccent;
    Color? deLaTapa;
    if (coverPath != null) {
      deLaTapa = _cache[coverPath] ?? await _extract(coverPath) ?? fallback;
      if (deLaTapa != null) _cache[coverPath] = deLaTapa;
    } else {
      deLaTapa = fallback;
    }
    if (_enabled && deLaTapa != null) next = deLaTapa;
    if (req != _request) return; // llegó otra canción mientras se calculaba
    if (deLaTapa != null) colorCaratula.value = deLaTapa;
    _animateTo(next);
  }

  void _animateTo(Color to) {
    if (to == _target) return;
    _target = to;
    _anim?.cancel();
    final from = _color;
    // 8 pasos: cada paso redibuja toda la app (cambia el tema), así que menos
    // pasos = menos trabajo, y a 45 ms sigue viéndose como una transición suave.
    // En el celular, 3 pasos más espaciados: cada paso rearma toda la pantalla
    // y en un teléfono eso se notaba como un tirón al cambiar de canción.
    final steps = Platform.isAndroid ? 3 : 8;
    var i = 0;
    _anim = Timer.periodic(Duration(milliseconds: Platform.isAndroid ? 90 : 45), (t) {
      i++;
      final k = Curves.easeOutCubic.transform(i / steps);
      _color = Color.lerp(from, to, k)!;
      notifyListeners();
      if (i >= steps) t.cancel();
    });
  }

  static Future<Color?> _extract(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 64);
      final frame = await codec.getNextFrame();
      final width = frame.image.width;
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      frame.image.dispose();
      codec.dispose();
      if (data == null) return null;
      return dominantVivid(data.buffer.asUint8List(), width: width);
    } catch (_) {
      return null;
    }
  }
}

// ── DETECCIÓN DEL COLOR DE LA CARÁTULA ──────────────────────────────────────
//
// Versión 2 (la anterior fallaba seguido): trabaja en OKLab, un espacio de
// color "como lo ve el ojo", donde dos rojos parecidos quedan cerca y un rojo
// y un naranja quedan lejos. Pasos:
//  1. Se achica la carátula a 64 px y cada píxel se pasa a OKLab.
//  2. Se reparten en cajitas (luz × verde-rojo × azul-amarillo): miles de
//     colores posibles, no 36 tonos como antes. Cada píxel suma por su ÁREA,
//     un poco más si está cerca del centro (el motivo principal suele estar
//     ahí) y un poco más si tiene color (para que un fondo gris enorme no le
//     gane a un sujeto rojo grande).
//  3. Gana la cajita (sumada con sus vecinas) con más peso entre las que
//     tienen color (alcanza con que el 2 % de la imagen tenga color); si es
//     prácticamente toda gris, gana un gris (la app se
//     pone monocromática en vez de quedarse siempre en azul).
//  4. El color final es el PROMEDIO real de los píxeles de esa zona: un bordó
//     queda bordó, un rojo vivo queda rojo vivo, un marrón queda marrón.
//  5. Sólo se corrige la LUZ lo mínimo para que se vea en la interfaz (no se
//     "empareja" la saturación como antes, que volvía todo parecido).

const _lBins = 8, _abBins = 18;
const _abMax = 0.32; // rango de a y b en OKLab que se reparte en cajitas

Color dominantVivid(List<int> rgba, {int width = 0}) {
  final n = rgba.length ~/ 4;
  if (n == 0) return defaultAccent;
  final w = width > 0 ? width : math.sqrt(n).round();
  final h = (n / w).ceil();
  final bins = _lBins * _abBins * _abBins;
  final wt = List<double>.filled(bins, 0);
  final sl = List<double>.filled(bins, 0), sa = List<double>.filled(bins, 0), sb = List<double>.filled(bins, 0);
  final chroma = List<double>.filled(bins, 0);
  var colorful = 0.0, total = 0.0;
  for (var i = 0; i < n; i++) {
    if (rgba[i * 4 + 3] < 128) continue;
    final lab = _toOklab(rgba[i * 4], rgba[i * 4 + 1], rgba[i * 4 + 2]);
    final c = math.sqrt(lab[1] * lab[1] + lab[2] * lab[2]);
    // Cercanía al centro: 1 en el centro, 0,6 en las esquinas.
    final x = (i % w) / (w - 1 == 0 ? 1 : w - 1) - 0.5, y = (i ~/ w) / (h - 1 == 0 ? 1 : h - 1) - 0.5;
    final center = 1 - 0.55 * math.sqrt(x * x + y * y);
    final vivid = c > 0.045;
    final pw = center * (vivid ? 1 + math.min(c, 0.25) * 3 : 1);
    total += center;
    if (vivid) colorful += center;
    final li = (lab[0] * _lBins).floor().clamp(0, _lBins - 1);
    final ai = (((lab[1] + _abMax) / (2 * _abMax)) * _abBins).floor().clamp(0, _abBins - 1);
    final bi = (((lab[2] + _abMax) / (2 * _abMax)) * _abBins).floor().clamp(0, _abBins - 1);
    final k = (li * _abBins + ai) * _abBins + bi;
    wt[k] += pw;
    sl[k] += lab[0] * pw;
    sa[k] += lab[1] * pw;
    sb[k] += lab[2] * pw;
    chroma[k] += c * pw;
  }
  if (total == 0) return defaultAccent;
  // Basta con un 2 % de la imagen con color: una carátula casi negra con un
  // detalle rojo es "roja" (el negro es el fondo; como acento no sirve).
  // Sólo si es prácticamente toda gris, el acento pasa a gris.
  final wantColor = colorful / total >= 0.02;

  // Mejor cajita (sumando vecinas en las 3 direcciones).
  var best = -1;
  var bestW = 0.0;
  for (var k = 0; k < bins; k++) {
    if (wt[k] == 0) continue;
    final isVivid = chroma[k] / wt[k] > 0.045;
    if (wantColor != isVivid) continue;
    final li = k ~/ (_abBins * _abBins), ai = (k ~/ _abBins) % _abBins, bi = k % _abBins;
    var sum = 0.0;
    for (var dl = -1; dl <= 1; dl++) {
      for (var da = -1; da <= 1; da++) {
        for (var db = -1; db <= 1; db++) {
          final l2 = li + dl, a2 = ai + da, b2 = bi + db;
          if (l2 < 0 || a2 < 0 || b2 < 0 || l2 >= _lBins || a2 >= _abBins || b2 >= _abBins) continue;
          sum += wt[(l2 * _abBins + a2) * _abBins + b2] * (dl == 0 && da == 0 && db == 0 ? 1 : 0.45);
        }
      }
    }
    if (sum > bestW) {
      bestW = sum;
      best = k;
    }
  }
  if (best < 0) return defaultAccent;

  // Promedio de la zona ganadora (la cajita y sus vecinas inmediatas).
  final li0 = best ~/ (_abBins * _abBins), ai0 = (best ~/ _abBins) % _abBins, bi0 = best % _abBins;
  var tw = 0.0, tl = 0.0, ta = 0.0, tb = 0.0;
  for (var dl = -1; dl <= 1; dl++) {
    for (var da = -1; da <= 1; da++) {
      for (var db = -1; db <= 1; db++) {
        final l2 = li0 + dl, a2 = ai0 + da, b2 = bi0 + db;
        if (l2 < 0 || a2 < 0 || b2 < 0 || l2 >= _lBins || a2 >= _abBins || b2 >= _abBins) continue;
        final k = (l2 * _abBins + a2) * _abBins + b2;
        final f = dl == 0 && da == 0 && db == 0 ? 1.0 : 0.45;
        tw += wt[k] * f;
        tl += sl[k] * f;
        ta += sa[k] * f;
        tb += sb[k] * f;
      }
    }
  }
  var l = tl / tw, a = ta / tw, b = tb / tw;
  // Sólo la luz se lleva a un rango visible en la interfaz (en tema claro y
  // oscuro). El tono y la intensidad del color quedan como en la carátula.
  l = l.clamp(0.50, 0.80);
  if (!wantColor) {
    // Carátula en blanco y negro: un gris neutro, apenas teñido.
    l = l.clamp(0.62, 0.74);
  }
  return _fromOklab(l, a, b);
}

double _lin(int v) {
  final c = v / 255;
  return c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

int _gam(double c) {
  final v = c <= 0.0031308 ? 12.92 * c : 1.055 * math.pow(c, 1 / 2.4) - 0.055;
  return (v * 255).round().clamp(0, 255);
}

List<double> _toOklab(int r8, int g8, int b8) {
  final r = _lin(r8), g = _lin(g8), b = _lin(b8);
  final l = math.pow(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b, 1 / 3).toDouble();
  final m = math.pow(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b, 1 / 3).toDouble();
  final s = math.pow(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b, 1 / 3).toDouble();
  return [
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  ];
}

/// OKLab → sRGB. Si el color cae fuera de lo que una pantalla muestra, se le
/// baja la intensidad de a poco (mismo tono y luz) hasta que entre.
Color _fromOklab(double L, double a, double b) {
  for (var k = 1.0; k >= 0; k -= 0.05) {
    final aa = a * k, bb = b * k;
    final l_ = math.pow(L + 0.3963377774 * aa + 0.2158037573 * bb, 3).toDouble();
    final m_ = math.pow(L - 0.1055613458 * aa - 0.0638541728 * bb, 3).toDouble();
    final s_ = math.pow(L - 0.0894841775 * aa - 1.2914855480 * bb, 3).toDouble();
    final r = 4.0767416621 * l_ - 3.3077115913 * m_ + 0.2309699292 * s_;
    final g = -1.2684380046 * l_ + 2.6097574011 * m_ - 0.3413193965 * s_;
    final bl = -0.0041960863 * l_ - 0.7034186147 * m_ + 1.7076147010 * s_;
    if (r >= -0.001 && r <= 1.001 && g >= -0.001 && g <= 1.001 && bl >= -0.001 && bl <= 1.001 || k <= 0.0001) {
      return Color.fromARGB(255, _gam(r.clamp(0, 1)), _gam(g.clamp(0, 1)), _gam(bl.clamp(0, 1)));
    }
  }
  return defaultAccent;
}

double _lum(Color c) => c.computeLuminance();

double contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Variante del color para usar como TEXTO: se aclara (oscuro) u oscurece
/// (claro) lo justo para tener contraste 4.5:1 con el fondo teñido.
Color inkFor(Color c, bool dark) {
  final base = dark ? const Color(0xFF111827) : const Color(0xFFFFFFFF);
  final bg = Color.lerp(base, c, 0.12)!;
  final to = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
  for (var t = 0.0; t <= 1.0001; t += 0.05) {
    final out = Color.lerp(c, to, t)!;
    if (contrast(out, bg) >= 4.5) return out;
  }
  return to;
}

/// Color del ícono/texto encima de un botón relleno con el acento.
Color onAccentColor(Color c) => contrast(c, const Color(0xFFFFFFFF)) >= 2.6 ? const Color(0xFFFFFFFF) : const Color(0xFF09090B);

String hex6(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
