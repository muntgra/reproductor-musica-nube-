// PRUEBAS DEL COLOR SEGÚN LA CARÁTULA

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/ui/accent.dart';

List<int> _solid(int r, int g, int b, {int n = 400}) => [for (var i = 0; i < n; i++) ...[r, g, b, 255]];

void main() {
  test('Carátula roja → acento rojo', () {
    final c = dominantVivid(_solid(200, 30, 30));
    expect(HSVColor.fromColor(c).hue, anyOf(lessThan(15), greaterThan(345)));
  });

  test('Carátula en blanco y negro → gris (la app se pone monocromática)', () {
    final c = dominantVivid([..._solid(20, 20, 20), ..._solid(230, 230, 230)]);
    expect(HSLColor.fromColor(c).saturation, lessThan(0.12));
  });

  test('Rojos parecidos dan acentos distintos (bordó ≠ rojo vivo) y el marrón sigue marrón', () {
    final bordo = dominantVivid(_solid(110, 15, 35));
    final rojo = dominantVivid(_solid(235, 30, 30));
    expect(bordo, isNot(rojo));
    final marron = HSLColor.fromColor(dominantVivid(_solid(120, 75, 40)));
    expect(marron.hue, inInclusiveRange(15, 45));
    expect(marron.saturation, lessThan(0.7)); // no se "satura" a naranja chillón
  });

  test('Carátula oscura con color (azul noche) → azul, no el azul por defecto', () {
    final c = HSVColor.fromColor(dominantVivid(_solid(20, 30, 90)));
    expect(c.hue, inInclusiveRange(215, 250));
  });

  test('Carátula casi negra con un detalle rojo → rojo (no gris)', () {
    final c = HSVColor.fromColor(dominantVivid([..._solid(12, 12, 14, n: 900), ..._solid(220, 40, 40, n: 60)]));
    expect(c.hue, anyOf(lessThan(20), greaterThan(340)));
    expect(c.saturation, greaterThan(0.4));
  });

  test('Muchos colores distintos posibles', () {
    final seen = <int>{};
    for (var h = 0; h < 360; h += 12) {
      final src = HSVColor.fromAHSV(1, h.toDouble(), 0.8, 0.8).toColor();
      final c = dominantVivid(_solid((src.r * 255).round(), (src.g * 255).round(), (src.b * 255).round()));
      seen.add(c.toARGB32());
    }
    expect(seen.length, 30);
  });

  test('Domina el color con más presencia aunque haya otro', () {
    final c = dominantVivid([..._solid(30, 160, 60, n: 700), ..._solid(220, 40, 40, n: 100)]);
    final h = HSVColor.fromColor(c).hue;
    expect(h, inInclusiveRange(100, 160)); // verde
  });

  test('Texto con el acento siempre legible (contraste 4.5:1), incluso amarillo y gris', () {
    for (final col in const [Color(0xFFFFEB3B), Color(0xFF9E9E9E), Color(0xFF1E88E5), Color(0xFF00E676)]) {
      for (final dark in [false, true]) {
        final ink = inkFor(col, dark);
        final bg = Color.lerp(dark ? const Color(0xFF18181B) : Colors.white, col, 0.12)!;
        expect(contrast(ink, bg), greaterThanOrEqualTo(4.5), reason: '$col dark=$dark');
      }
    }
  });

  test('Ícono sobre botón de acento: negro si el acento es muy claro, blanco si es oscuro', () {
    expect(onAccentColor(const Color(0xFFFFEB3B)), const Color(0xFF09090B));
    expect(onAccentColor(const Color(0xFF1E40AF)), const Color(0xFFFFFFFF));
  });
}
