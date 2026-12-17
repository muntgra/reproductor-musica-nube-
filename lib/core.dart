// Servicios únicos de la app, accesibles desde cualquier pantalla.
// Se crean una sola vez en main.dart antes de dibujar la interfaz.
//
//   settings → ajustes guardados (tema, carpetas, última cola)
//   library  → canciones, álbumes, artistas, carpetas (ChangeNotifier)
//   audio    → reproductor + cola + notificación (AppAudio)
//   themeCtl → claro / oscuro / automático (ChangeNotifier)
//   accentCtl→ color de acento según la carátula (ChangeNotifier)

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'services/audio_fx.dart';
import 'services/library.dart';
import 'services/player.dart';
import 'services/settings.dart';
import 'services/userdata.dart';
import 'ui/accent.dart';
import 'ui/theme.dart';

/// Nombre de la app (marca: no se traduce). Es lo que se ve en el ícono, la
/// intro, la ventana, la bandeja y el widget. Los identificadores internos
/// (app.musica.reproductor, carpeta de instalación, nombres de los archivos
/// de descarga) NO cambian con el nombre: si cambiaran, el teléfono o la PC
/// lo tomarían como otra app y se perderían favoritas, listas y ajustes.
/// OJO en Windows: CompanyName/ProductName de windows/runner/Runner.rc
/// ("musica"/"Musica") definen la carpeta de datos %APPDATA%\musica\Musica:
/// NO cambiarlos (la prueba de PC lo detectó: la app arrancaba vacía).
const kAppName = 'Música JB Nube';
const kAppShort = 'Música'; // la parte "Música" del nombre (para la firma en dos colores)
const kAppMark = 'JB'; // las iniciales (van en el color de la carátula)
const kAuthor = 'Javier Boccanera';

late final Settings settings;
late final Library library;
late final AppAudio audio;
late final ThemeController themeCtl;
late final AccentController accentCtl;
late final UserData userData;
late final AudioFx audioFx;

/// false mientras arrancan los servicios pesados (audio, biblioteca, listas):
/// la intro se ve DESDE EL PRIMER INSTANTE y la pantalla principal recién se
/// arma cuando esto pasa a true (ver main.dart e intro.dart). En las pruebas
/// queda en true (no hay arranque).
final appReady = ValueNotifier<bool>(true);

/// true cuando la intro de la app terminó (o no hubo intro). Lo pone
/// IntroGate (ui/intro.dart). En las pruebas queda en true.
final introDone = ValueNotifier<bool>(true);

/// Espera a que termine la intro (como mucho [max]) para lo que puede esperar
/// un momento y es pesado, como revisar la carpeta de música buscando
/// canciones nuevas: hecho DURANTE la intro, la trababa (sobre todo en la PC).
Future<void> afterIntro({Duration max = const Duration(seconds: 6)}) {
  if (introDone.value) return Future.value();
  final c = Completer<void>();
  late final Timer timer;
  void listo() {
    if (!introDone.value || c.isCompleted) return;
    introDone.removeListener(listo);
    timer.cancel();
    c.complete();
  }

  timer = Timer(max, () {
    introDone.removeListener(listo);
    if (!c.isCompleted) c.complete();
  });
  introDone.addListener(listo);
  return c.future;
}
