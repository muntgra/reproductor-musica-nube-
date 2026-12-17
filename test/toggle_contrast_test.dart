// BOTONES PRENDIDOS: SIEMPRE SE TIENEN QUE DISTINGUIR
//
// Prendido = círculo relleno con inkFor(acento) y el ícono con
// onAccentColor(relleno) (ver ToggleIconButton en ui/widgets.dart). Se prueba
// con colores de carátula difíciles (blanco, amarillo, negro, grises,
// pasteles) en tema claro y oscuro: el relleno tiene que contrastar con el
// fondo y el ícono con el relleno.

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/ui/accent.dart';

void main() {
  const accents = [
    Color(0xFFFFFFFF), Color(0xFFF5F5F5), Color(0xFFFDE047), Color(0xFFFFF7CC), Color(0xFF000000),
    Color(0xFF18181B), Color(0xFF808080), Color(0xFFBDBDBD), Color(0xFF3B82F6), Color(0xFFEF4444),
    Color(0xFF22C55E), Color(0xFFF9A8D4), Color(0xFFA5F3FC), Color(0xFF7C3AED), Color(0xFFFB923C),
  ];
  for (final dark in [false, true]) {
    final bg = dark ? const Color(0xFF09090B) : const Color(0xFFF5F5F7);
    test('tema ${dark ? 'oscuro' : 'claro'}: relleno visible e ícono legible', () {
      for (final a in accents) {
        final fill = inkFor(a, dark);
        final ink = onAccentColor(fill);
        expect(contrast(fill, bg), greaterThanOrEqualTo(3.0), reason: 'relleno de ${a.toARGB32().toRadixString(16)}');
        expect(contrast(ink, fill), greaterThanOrEqualTo(3.0), reason: 'ícono sobre ${fill.toARGB32().toRadixString(16)}');
      }
    });
  }
}
