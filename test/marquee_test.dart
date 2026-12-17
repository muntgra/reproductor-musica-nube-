// Texto deslizante: un título largo no se corta ni ocupa 2 renglones, se mueve.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/ui/widgets.dart';

Widget _app(Widget child, {double width = 200}) => MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(width: width, child: child))),
    );

void main() {
  const largo = 'Un título de canción exageradamente largo que no entra 日本語 🎵';

  testWidgets('si entra, es un texto quieto', (t) async {
    await t.pumpWidget(_app(const MarqueeText('Corto'), width: 400));
    await t.pump(const Duration(seconds: 3));
    expect(find.text('Corto'), findsOneWidget);
  });

  testWidgets('si no entra, se desliza en un solo renglón', (t) async {
    await t.pumpWidget(_app(const MarqueeText(largo)));
    await t.pump(); // arranca después del primer cuadro
    // Se dibuja dos veces (la vuelta continua) en una sola línea.
    expect(find.text(largo), findsNWidgets(2));
    final h = t.getSize(find.byType(MarqueeText)).height;
    expect(h, lessThan(30));
    final before = t.getTopLeft(find.text(largo).first).dx;
    await t.pump(const Duration(milliseconds: 1600)); // pausa inicial
    await t.pump(const Duration(seconds: 2));
    expect(t.getTopLeft(find.text(largo).first).dx, lessThan(before));
    await t.pumpWidget(const SizedBox()); // se desmonta sin errores
  });

  testWidgets('inactivo: quieto con puntos suspensivos', (t) async {
    await t.pumpWidget(_app(const MarqueeText(largo, active: false)));
    await t.pump(const Duration(seconds: 3));
    expect(find.text(largo), findsOneWidget);
  });
}
