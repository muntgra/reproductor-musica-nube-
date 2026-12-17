// Orden por color (rueda de pintor): rojo primero, verde (su opuesto) al final.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/services/cover_colors.dart';

const rojo = Color(0xFFE53935), naranja = Color(0xFFFB8C00), amarillo = Color(0xFFFDD835);
const verde = Color(0xFF43A047), azul = Color(0xFF1E88E5), violeta = Color(0xFF8E24AA);
const gris = Color(0xFF8A8A8A), negro = Color(0xFF111111);

List<Color> ordenar(List<Color> l, double ryb) =>
    [...l]..sort((a, b) => colorSortKey(a, ryb).compareTo(colorSortKey(b, ryb)));

void main() {
  test('opuestos de pintor: rojo↔verde, amarillo↔violeta, azul↔naranja', () {
    expect(rybFromHue(HSVColor.fromColor(rojo).hue), closeTo(0, 25));
    expect((rybFromHue(HSVColor.fromColor(verde).hue) - 180).abs(), lessThan(25));
    final am = rybFromHue(HSVColor.fromColor(amarillo).hue), vi = rybFromHue(HSVColor.fromColor(violeta).hue);
    expect(((am - vi).abs() - 180).abs(), lessThan(35));
  });

  test('eligiendo rojo: rojo, naranja, amarillo… y el verde al final (grises después)', () {
    final r = ordenar([verde, gris, amarillo, azul, rojo, negro, naranja, violeta], 0);
    expect(r.first, rojo);
    expect(r.indexOf(naranja), lessThan(r.indexOf(amarillo)));
    expect(r.indexOf(verde), 5); // el último de los que tienen color
    expect(r.sublist(6), [gris, negro]); // sin color: al final, de claro a oscuro
  });

  test('eligiendo verde: el rojo queda al final', () {
    final r = ordenar([rojo, verde, amarillo, azul], 180);
    expect(r.first, verde);
    expect(r.last, rojo);
  });

  test('la rueda va y vuelve sin saltos', () {
    for (var h = 0.0; h < 360; h += 7) {
      expect(rybFromHue(hueFromRyb(h)), closeTo(h, 0.01));
    }
  });
}
