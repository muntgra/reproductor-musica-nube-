// Botón «ir al final / al principio» (scroll_extras.dart) cuando VARIAS listas
// comparten el mismo controlador de desplazamiento, como pasaba en el celular
// (las páginas vecinas del deslizamiento vivas a la vez): antes el botón no
// hacía nada porque el controlador no sabía a qué lista mover.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reproductor/core.dart';
import 'package:reproductor/services/settings.dart';
import 'package:reproductor/ui/accent.dart';
import 'package:reproductor/ui/scroll_extras.dart';
import 'package:reproductor/ui/theme.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final s = await Settings.load();
    themeCtl = ThemeController(s);
    accentCtl = AccentController(s);
  });

  testWidgets('«Ir al final» mueve la lista que se movió aunque el controlador sea compartido', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    final shared = ScrollController();
    Widget list(String k) => ListView.builder(
          key: Key(k),
          controller: shared,
          itemCount: 400,
          itemBuilder: (_, i) => SizedBox(height: 60, child: Text('$k $i')),
        );
    await tester.pumpWidget(MaterialApp(
      // (sin la barra de la PC: con dos listas en un controlador se queja en las pruebas)
      scrollBehavior: const AppScrollBehavior().copyWith(scrollbars: false),
      home: Scaffold(
        body: Row(children: [
          Expanded(child: list('a')),
          Expanded(child: list('b')),
        ]),
      ),
    ));
    expect(shared.positions.length, 2);
    // se mueve la lista «b» hacia abajo: aparece el botón «ir al final»
    await tester.drag(find.byKey(const Key('b')), const Offset(0, -500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.descendant(of: find.byKey(const Key('b')), matching: find.byIcon(Icons.vertical_align_bottom_rounded)));
    await tester.pump(const Duration(milliseconds: 300));
    final pb = shared.positions.last;
    final pa = shared.positions.first;
    expect(pb.pixels, pb.maxScrollExtent, reason: 'la lista «b» llegó al final');
    expect(pa.pixels, 0, reason: 'la otra no se tocó');
    await tester.pump(const Duration(seconds: 3));
  });
}
