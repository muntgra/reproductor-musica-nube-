import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reproductor/core.dart';
import 'package:reproductor/services/settings.dart';
import 'package:reproductor/ui/accent.dart';
import 'package:reproductor/ui/intro.dart';
import 'package:reproductor/ui/theme.dart';
import 'package:reproductor/ui/widgets.dart';

// La intro se recorre entera en sus dos versiones (celular y PC) para
// asegurar que ningún cuadro tira error y que al terminar avisa. También se
// prueban los íconos animados de las secciones.
void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final s = await Settings.load();
    themeCtl = ThemeController(s);
    accentCtl = AccentController(s);
  });

  for (final mobile in [true, false]) {
    testWidgets('intro ${mobile ? "celular" : "PC"} completa sin errores', (tester) async {
      await tester.binding.setSurfaceSize(mobile ? const Size(400, 860) : const Size(1400, 860));
      var done = false;
      await tester.pumpWidget(MaterialApp(
        home: IntroView(mobile: mobile, onDone: () => done = true),
      ));
      for (var i = 0; i < 140; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(done, isTrue);
    });
  }

  testWidgets('intro celular: pantalla angosta con la letra del sistema enorme no desborda', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    var done = false;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(2.0)),
        child: IntroView(mobile: true, onDone: () => done = true),
      ),
    ));
    for (var i = 0; i < 140; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(done, isTrue); // cualquier desborde habría hecho fallar la prueba
  });

  testWidgets('intro: si la app todavía carga, espera completa y después se cierra sola', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 860));
    var done = false, revealed = false;
    appReady.value = false;
    await tester.pumpWidget(MaterialApp(
      home: IntroView(mobile: true, onReveal: () => revealed = true, onDone: () => done = true),
    ));
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(done, isFalse);
    expect(revealed, isFalse);
    appReady.value = true;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(revealed, isTrue);
    expect(done, isTrue);
  });

  testWidgets('íconos de sección animan al activarse', (tester) async {
    for (final icon in [
      Icons.music_note_rounded, Icons.album_rounded, Icons.favorite_rounded, Icons.mic_external_on_rounded,
      Icons.folder_rounded, Icons.history_rounded, Icons.trending_up_rounded, Icons.style_rounded,
    ]) {
      Widget w(bool a) => MaterialApp(home: Center(child: NavIcon(icon: icon, active: a, color: Colors.white)));
      await tester.pumpWidget(w(false));
      await tester.pumpWidget(w(true));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
    }
  });
}
