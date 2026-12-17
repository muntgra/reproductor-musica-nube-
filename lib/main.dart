// ═══════════════════════════════════════════════════════════════════════════
//  MÚSICA JB — Reproductor de música personal de Javier Boccanera
// ═══════════════════════════════════════════════════════════════════════════
//
//  QUÉ ES
//  App de música 100 % local (sin anuncios, sin cuentas, sin Internet) para
//  escuchar canciones descargadas en cualquier formato. Prioridad: celular
//  Android. Del mismo código salen la versión de Windows (.exe), la de Mac
//  (.dmg) y la de iPhone (.ipa sin firmar: se instala con Sideloadly/AltStore).
//
//  DIFERENCIAS POR SISTEMA (todo lo demás es idéntico)
//   · Android: recorre todo el almacenamiento; notificación y widget propios.
//   · Windows: Música + Descargas; bandeja del sistema; Papelera de reciclaje.
//   · Mac: Música + Descargas (sin "sandbox", como Windows); la X deja la app
//     en el Dock; Papelera y "Mostrar en el Finder" (macos/Runner/
//     MainFlutterWindow.swift, canal "musica/media"); ⌘ además de Ctrl.
//   · iPhone: SÓLO la carpeta de la app (el iPhone no deja leer otras), que se
//     ve en Archivos → En mi iPhone → Música JB; botón "Importar canciones…";
//     sigue sonando bloqueado (UIBackgroundModes = audio, ios/Runner/Info.plist).
//
//  DOS INTERFACES, UNA SOLA APP
//   La interfaz depende del ANCHO de la ventana, no del aparato:
//    · ancho ≥ 860 px en PC → interfaz de escritorio (ui/desktop.dart):
//      barra lateral, tablas, barra de reproducción abajo.
//    · más angosto (celular, o la ventana de la PC achicada) → interfaz de
//      celular (ui/home.dart): pestañas deslizables y mini reproductor.
//   Toda función nueva tiene que existir en LAS DOS (el celular es la
//   prioridad; la PC se usa a diario).
//
//  MAPA DEL CÓDIGO
//   main.dart                  → arranque: motor de audio, servicio en segundo plano, tema, intro
//   core.dart                  → servicios únicos (settings, library, audio, themeCtl, accentCtl…)
//   models/track.dart          → Track (canción), Album / Artist / Genre / Folder y las reglas
//                                para agrupar (álbum por nombre, artistas de colaboraciones,
//                                géneros ID3) y la "semilla" de la carátula generada
//   services/scanner.dart      → búsqueda de archivos y lectura de etiquetas (en hilos aparte)
//   services/tag_url.dart      → lector propio de TODAS las etiquetas (ID3v1/v2, Vorbis, MP4,
//                                y con scanner.dart APEv2, WMA e INFO de WAV): año correcto,
//                                compositor, comentario, BPM, valoración, enlace…
//   services/library.dart      → biblioteca, caché, permisos, agrupaciones, búsqueda y
//                                detección automática de cambios en las carpetas
//   services/player.dart       → reproducción (media_kit), cola, aleatorio/repetir,
//                                notificación y pantalla de bloqueo (audio_service)
//   services/settings.dart     → ajustes guardados
//   services/userdata.dart     → favoritas, listas propias e historial de escucha
//   services/audio_fx.dart     → ecualizador, normalización (ReplayGain) y velocidad
//   services/lyrics.dart       → letras (.lrc y letras guardadas en el archivo)
//   services/android_extras.dart → widget de inicio y carátulas para el panel del sistema
//   services/desktop_tray.dart → PC: seguir sonando al cerrar la ventana (bandeja en
//                                Windows, Dock en Mac)
//   services/media_buttons.dart → botones de auriculares Bluetooth y teclas multimedia
//                                (Windows: SMTC del runner nativo; Android: audio_service)
//   ui/theme.dart              → paleta (claro/oscuro) y tipografía
//   ui/theme_fade.dart         → fundido de 1 s al cambiar entre claro y oscuro
//   ui/accent.dart             → color de acento tomado de la carátula (OKLab)
//   ui/intro.dart              → intro animada (una para PC y otra para celular)
//   ui/widgets.dart            → piezas reutilizables (logo, carátulas y carátula generada,
//                                filas de canción, íconos animados de sección)
//   ui/actions.dart            → acciones compartidas: listas, ecualizador, enlace, letras
//   ui/goto.dart               → ir al artista / álbum / género / carpeta de una canción
//   ui/home.dart               → interfaz de celular: buscador arriba, pestañas de abajo
//                                (Inicio · Librería · Playlists) y mini reproductor
//   ui/home_dashboard.dart     → pantalla de Inicio (celular y PC): mezcla del día, filas
//   ui/section_icons.dart      → íconos de secciones dibujados a mano y animados
//   ui/color_sort.dart         → rueda de color para "Ordenar por color"
//   services/cover_colors.dart → color de cada carátula (en segundo plano) y orden por color
//   ui/player_host.dart        → celular: reproductor que se arrastra con el dedo
//   ui/collection.dart         → celular: detalle de álbum / artista / carpeta / lista
//   ui/now_playing.dart        → reproductor a pantalla completa (las dos interfaces)
//   ui/queue_view.dart         → PC: cola de reproducción (panel lateral de la ventana y
//                                del reproductor grande)
//   ui/search.dart             → celular: búsqueda
//   ui/settings_sheet.dart     → panel lateral de ajustes (tema, carpetas, biblioteca)
//   ui/add_music.dart          → «Agregar música…»: explorador propio (PC y celular) donde se
//                                marcan carpetas enteras o canciones sueltas, juntas; la app
//                                ve sola qué es cada cosa (Library.addSources). Lo que forma la
//                                biblioteca se ve y se quita en Ajustes → Tu música
//   ui/desktop.dart            → interfaz de PC (barra lateral, tablas, filtros, orden e
//                                historial Atrás/Adelante)
//   ui/mouse_nav.dart          → PC: botones laterales del mouse (Atrás / Adelante)
//   windows/runner/media_controls.cpp → Windows: controles multimedia del sistema (SMTC)
//                                y comandos de mouse/teclado (WM_APPCOMMAND)
//   android/…/MusicWidget.kt   → widget de la pantalla de inicio (lo dibuja Android)
//
//  REGLAS QUE NO SE DEBEN ROMPER
//   - Nada de permisos de Internet, anuncios ni rastreo (los enlaces se abren
//     en el navegador del sistema, la app no se conecta a nada).
//   - El escaneo y la lectura de etiquetas NUNCA corren en el hilo de la interfaz.
//   - Ningún texto puede partirse letra por letra ni desbordar: todo título va
//     en UN renglón. Los títulos/nombres importantes que no entran usan
//     MarqueeText (widgets.dart): se deslizan despacio para leerse enteros.
//     En listas largas sólo se mueven la fila que suena y la que tiene el
//     mouse encima; el resto lleva "…".
//   - Cualquier cambio visual respeta la paleta de ui/theme.dart y funciona en
//     tema claro y oscuro.
//   - El nombre visible sale de kAppName / kAuthor (core.dart); los
//     identificadores internos (app.musica.reproductor, carpeta Musica,
//     archivos Musica-*.apk/.exe) NO se cambian: serían otra app.

import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'i18n.dart';
import 'core.dart';
import 'services/android_extras.dart';
import 'services/audio_fx.dart';
import 'services/desktop_tray.dart';
import 'services/library.dart';
import 'services/media_buttons.dart';
import 'services/player.dart';
import 'services/settings.dart';
import 'services/userdata.dart';
import 'ui/accent.dart';
import 'ui/desktop.dart';
import 'ui/home.dart';
import 'ui/intro.dart';
import 'ui/mouse_nav.dart';
import 'ui/scroll_extras.dart';
import 'ui/theme.dart';
import 'ui/theme_fade.dart';
import 'ui/widgets.dart';
import 'services/pc_link.dart';

// ARRANQUE EN DOS TIEMPOS (rendimiento de la intro, sobre todo en el celular)
//  1) Lo mínimo para dibujar la intro (ajustes, idioma, tema y color) y
//     runApp(): la intro aparece enseguida. Antes, TODO lo de abajo (audio,
//     listas, la biblioteca con miles de canciones) se cargaba ANTES de
//     dibujar nada, y mientras tanto Android mostraba el ícono de la app
//     quieto en el medio de la pantalla ("logo trabado").
//  2) _startServices(): lo pesado, con la intro ya corriendo encima. Al
//     terminar, appReady pasa a true: recién ahí se arma la pantalla principal
//     (debajo de la intro) y la intro puede cerrarse.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  settings = await Settings.load();
  applyLanguage(settings.language); // español / inglés (ver i18n.dart)
  library = Library(settings);
  themeCtl = ThemeController(settings);
  accentCtl = AccentController(settings);

  appReady.value = false;
  introDone.value = false; // (IntroGate lo pone en true al terminar la intro)
  runApp(const MusicApp());
  try {
    await _startServices();
  } finally {
    appReady.value = true;
  }
}

/// Todo lo que necesita la pantalla principal (ver el punto 2 de arriba).
Future<void> _startServices() async {
  userData = UserData();
  await userData.init();
  audioFx = AudioFx(settings.prefs);

  // iPhone: la música vive en la carpeta de la app (visible en Archivos).
  await Library.prepareAppleFolder();
  // Mac: la app no usa "sandbox" (lee las carpetas que el usuario elija, como
  // en Windows), así que el selector de carpetas no necesita los permisos
  // especiales que si no exige.
  if (Platform.isMacOS) {
    try {
      await FilePicker.skipEntitlementsChecks();
    } catch (_) {}
  }

  AppAudio handler;
  // Servicio de audio del sistema: notificación en Android; en iPhone y Mac,
  // los controles de la pantalla bloqueada / Centro de control, los
  // auriculares y las teclas multimedia.
  if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
    try {
      handler = await AudioService.init(
        builder: () => AppAudio(library, settings, userData),
        config: AudioServiceConfig(
          androidNotificationChannelId: 'app.musica.nube.audio',
          androidNotificationChannelName: tr('Reproducción'),
          androidNotificationChannelDescription: tr('Controles de la música que está sonando'),
          androidNotificationIcon: 'drawable/ic_stat_music',
          androidNotificationOngoing: true,
          androidStopForegroundOnPause: true,
          notificationColor: const Color(0xFF3B82F6),
        ),
      );
    } catch (_) {
      // Si el servicio no se pudiera iniciar, la app igual reproduce (sin notificación).
      handler = AppAudio(library, settings, userData);
    }
  } else {
    handler = AppAudio(library, settings, userData);
  }
  audio = handler;
  audioFx.attach(audio.player); // ecualizador, normalización y velocidad guardados
  // El color de acento sigue a la carátula de la canción que suena.
  // Sin carátula, el color sale de la carátula generada de esa canción.
  audio.changes.addListener(() {
    final t = audio.current;
    accentCtl.update(t?.coverPath, fallback: t == null ? null : GeneratedCover.accentFor(t.coverSeed));
  });

  // Música JB Nube: la conexión con la PC (pc_link.dart) antes que la
  // biblioteca, que según eso es la del aparato o la de la PC.
  await conexionPc.cargar();
  await library.init();
  await conexionPc.iniciarPc(); // (PC: si estaba compartiendo, vuelve a compartir)
  audio.restore();
  HomeWidgetBridge.instance.start(); // widget de la pantalla de inicio (Android)
  // PC: la X oculta la ventana y la música sigue en la bandeja del sistema.
  await DesktopTray.instance.init();
  // Windows: auriculares Bluetooth, teclas multimedia y cartel del sistema.
  startWindowsMedia();
}

class MusicApp extends StatelessWidget {
  const MusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // appLang: al cambiar el idioma se vuelve a dibujar todo.
      listenable: Listenable.merge([themeCtl, accentCtl, appLang]),
      builder: (context, _) {
        final p = themeCtl.palette;
        SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: p.dark ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: p.bg,
          systemNavigationBarIconBrightness: p.dark ? Brightness.light : Brightness.dark,
        ));
        return MaterialApp(
          title: kAppName,
          navigatorKey: DesktopTray.instance.navigatorKey,
          navigatorObservers: [routeWatch],
          debugShowCheckedModeBanner: false,
          // Barra arrastrable en el celular, botón arriba/abajo y rueda del medio
          // en PC, para TODAS las listas (ver scroll_extras.dart).
          scrollBehavior: const AppScrollBehavior(),
          theme: themeCtl.material,
          // La clave cambia con el idioma: la pantalla principal se arma de
          // nuevo entera (también las partes fijas) con los textos nuevos.
          // Mientras arrancan los servicios (ver main) sólo se ve la intro: la
          // pantalla principal se arma cuando están listos.
          home: ValueListenableBuilder<bool>(
            valueListenable: appReady,
            builder: (_, ready, __) =>
                ready ? HomeScreen(key: ValueKey('home-${appLang.value}')) : ColoredBox(color: p.bg),
          ),
          // Intro animada encima de todo mientras la app arranca.
          builder: (context, child) =>
              MouseNav(child: IntroGate(child: ThemeFade(child: child ?? const SizedBox()))),
        );
      },
    );
  }
}
