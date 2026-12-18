// ═══════════════════════════════════════════════════════════════════════════
//  INTERFAZ DE PC (Windows) — se usa cuando la ventana tiene ≥ 860 px de ancho
// ═══════════════════════════════════════════════════════════════════════════
//
//  ┌──────────────┬──────────────────────────────────────────┬─────────────┐
//  │ BARRA LATERAL│ ÁREA PRINCIPAL                           │ COLA        │
//  │ logo, nombre │  encabezado de sección (título grande,   │ (se abre y  │
//  │ buscador     │  totales, Reproducir / Aleatorio)        │  cierra con │
//  │ secciones    │  tabla de canciones ordenable / grillas  │  el botón o │
//  │ estado       │  de álbumes y artistas / carpetas        │  Ctrl+Q)    │
//  │ tema, ajustes│  detalle de álbum/artista/carpeta        │             │
//  ├──────────────┴──────────────────────────────────────────┴─────────────┤
//  │ BARRA DE REPRODUCCIÓN: carátula + datos │ controles + progreso │ cola, │
//  │                                         │                      │volumen│
//  └────────────────────────────────────────────────────────────────────────┘
//
//  El diseño de celular (home.dart) NO se toca: esta es una implementación
//  aparte que comparte los mismos servicios (library, audio, themeCtl).
//
//  ATAJOS DE TECLADO (no actúan mientras se escribe en el buscador):
//   Espacio          reproducir / pausa (si no hay nada, reproduce todo)
//   Ctrl+→ / Ctrl+←  siguiente / anterior
//   Ctrl+↑ / Ctrl+↓  volumen ±5
//   Ctrl+1…9         Canciones, Álbumes, Artistas, Géneros, Carpetas, Favoritas,
//                    Recientes, Más escuchadas, Recién agregadas      Ctrl+,  ajustes
//   Ctrl+F           buscar          Ctrl+Q  cola          Ctrl+T  tema
//   Ctrl+L           letra           Ctrl+E  ecualizador   Ctrl+D  favorita (lo que suena)
//   Esc              volver / limpiar búsqueda
//   Teclas multimedia del teclado (play, siguiente, anterior)

import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../i18n.dart';
import '../core.dart';
import '../models/track.dart';
import '../services/cover_colors.dart';
import '../services/library.dart';
import '../services/media_buttons.dart';
import 'actions.dart';
import 'color_sort.dart';
import 'goto.dart';
import 'home_dashboard.dart';
import 'view_prefs.dart';
import 'now_playing.dart';
import 'add_music.dart';
import 'queue_view.dart';
import 'settings_sheet.dart';
import 'sleep_timer.dart';
import 'seek_bar.dart';
import 'section_icons.dart';
import 'theme.dart';
import 'widgets.dart';
import 'nube_style.dart';
import 'esquinas.dart';

enum Section { home, songs, albums, artists, genres, folders, favorites, recent, mostPlayed, recentlyAdded, audios, playlist }

/// Panel de la derecha: nada, la cola o la letra de lo que suena.
enum SidePanel { none, queue, lyrics }

/// Datos de una vista de detalle (álbum, artista o carpeta).
class DetailData {
  final String kind;
  final String title;
  final String subtitle;
  final String? coverPath;
  final List<Track> tracks;
  final bool numbered;
  final bool round;
  const DetailData(this.kind, this.title, this.subtitle, this.coverPath, this.tracks,
      {this.numbered = false, this.round = false});

  factory DetailData.album(Album a) => DetailData(
      tr('ÁLBUM'), a.name, [a.artist, if (a.year != null) '${a.year}'].join('  •  '), a.coverPath, a.tracks,
      numbered: true);

  factory DetailData.artist(Artist a) {
    final list = [...a.tracks]..sort((x, y) {
        final c = x.album.toLowerCase().compareTo(y.album.toLowerCase());
        if (c != 0) return c;
        final d = (x.discNo ?? 1).compareTo(y.discNo ?? 1);
        return d != 0 ? d : (x.trackNo ?? 999).compareTo(y.trackNo ?? 999);
      });
    return DetailData(
        tr('ARTISTA'),
        a.name,
        '${a.albumCount} ${a.albumCount == 1 ? tr('álbum') : tr('álbumes')}',
        a.tracks.firstWhere((t) => t.coverPath != null, orElse: () => a.tracks.first).coverPath,
        list,
        round: true);
  }

  factory DetailData.genre(Genre g) => DetailData(tr('GÉNERO'), g.name,
      trf('{0} artistas', [g.tracks.map((t) => t.artist).toSet().length]), g.coverPath,
      [...g.tracks]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase())));

  factory DetailData.folder(Folder f) => DetailData(tr('CARPETA'), f.name, f.path,
      f.tracks.firstWhere((t) => t.coverPath != null, orElse: () => f.tracks.first).coverPath, f.tracks);
}

/// Controlador de navegación de la interfaz de PC: sección, detalle, búsqueda y cola.
class DesktopNav extends ChangeNotifier {
  /// Al abrir la app desde cero, siempre en Inicio.
  Section section = Section.home;
  String? playlistId;
  final List<DetailData> stack = [];
  String query = '';
  SidePanel panel = SidePanel.none;
  bool get queueOpen => panel == SidePanel.queue;
  final searchFocus = FocusNode();
  final searchCtl = TextEditingController();

  DetailData? get detail => stack.isEmpty ? null : stack.last;

  // ── HISTORIAL (botones Atrás / Adelante del mouse) ──────────────────────
  // Cada cambio de pantalla (sección, lista, álbum/artista/género abierto)
  // guarda cómo estaba antes, igual que un navegador web. Atrás vuelve a la
  // pantalla anterior y Adelante rehace. Se guardan como máximo 60 pasos.
  final List<_NavState> _hist = [];
  final List<_NavState> _fwd = [];
  static const _maxHist = 60;

  _NavState get _now => _NavState(section, playlistId, List.of(stack));

  void _record() {
    _hist.add(_now);
    if (_hist.length > _maxHist) _hist.removeAt(0);
    _fwd.clear();
  }

  void _restore(_NavState st) {
    section = st.section;
    playlistId = st.playlistId;
    stack
      ..clear()
      ..addAll(st.stack);
    clearSearch(notify: false);
    notifyListeners();
  }

  bool get canGoBack => query.isNotEmpty || _hist.isNotEmpty;
  bool get canGoForward => _fwd.isNotEmpty;

  /// Botón Atrás del mouse: primero borra una búsqueda escrita; si no, vuelve
  /// a la pantalla anterior. Devuelve false si no había adónde volver.
  bool historyBack() {
    if (query.isNotEmpty) {
      clearSearch();
      return true;
    }
    if (_hist.isEmpty) return false;
    _fwd.add(_now);
    _restore(_hist.removeLast());
    return true;
  }

  /// Botón Adelante del mouse: rehace lo que deshizo Atrás.
  bool historyForward() {
    if (_fwd.isEmpty) return false;
    _hist.add(_now);
    _restore(_fwd.removeLast());
    return true;
  }

  void go(Section s, {String? playlist}) {
    // Volver a tocar la sección en la que ya se está no es un paso nuevo.
    if (s != section || playlist != playlistId || stack.isNotEmpty) _record();
    section = s;
    playlistId = playlist;
    stack.clear();
    clearSearch(notify: false);
    notifyListeners();
  }

  void open(DetailData d) {
    _record();
    clearSearch(notify: false);
    stack.add(d);
    notifyListeners();
  }

  /// Esc / flecha "volver" de un detalle: borra la búsqueda o cierra el
  /// detalle (que es exactamente volver un paso del historial).
  void back() {
    if (query.isNotEmpty) {
      clearSearch();
      return;
    }
    if (stack.isEmpty) return;
    if (_hist.isNotEmpty && _hist.last.section == section && _hist.last.stack.length == stack.length - 1) {
      historyBack();
    } else {
      _record();
      stack.removeLast();
      notifyListeners();
    }
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  void clearSearch({bool notify = true}) {
    query = '';
    searchCtl.clear();
    if (notify) notifyListeners();
  }

  /// Último panel lateral abierto: se sigue mostrando MIENTRAS se cierra (antes,
  /// al cerrar la letra se veía la cola durante la animación de cierre).
  SidePanel lastPanel = SidePanel.queue;

  void toggleQueue() {
    panel = panel == SidePanel.queue ? SidePanel.none : SidePanel.queue;
    if (panel != SidePanel.none) lastPanel = panel;
    notifyListeners();
  }

  void toggleLyrics() {
    panel = panel == SidePanel.lyrics ? SidePanel.none : SidePanel.lyrics;
    if (panel != SidePanel.none) lastPanel = panel;
    notifyListeners();
  }
}

final desktopNav = DesktopNav();

/// Una "foto" de dónde estaba la interfaz de PC, para el historial.
class _NavState {
  final Section section;
  final String? playlistId;
  final List<DetailData> stack;
  const _NavState(this.section, this.playlistId, this.stack);
}

/// Sabe qué pantalla está arriba de todo, para que los atajos de teclado:
///  - no actúen con un cartel o menú abierto (ahí las teclas son del cartel);
///  - sí actúen con el reproductor a pantalla completa abierto (Esc lo cierra).
class RouteWatch extends NavigatorObserver {
  Route<dynamic>? top;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => top = route;
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => top = previousRoute;
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (identical(route, top)) top = previousRoute;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (identical(oldRoute, top)) top = newRoute;
  }

  bool get popupOpen => top is PopupRoute;
  bool get fullPlayerOpen => top?.settings.name == 'now-playing';
}

final routeWatch = RouteWatch();

String _plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

String _totalTime(List<Track> list) {
  final ms = list.fold<int>(0, (s, t) => s + (t.durationMs ?? 0));
  if (ms == 0) return '';
  final d = Duration(milliseconds: ms);
  if (d.inHours > 0) return trf('{0} h {1} min', [d.inHours, d.inMinutes.remainder(60)]);
  // (Menos de un minuto —p. ej. unas notas de voz—: en segundos, no "0 min".)
  if (d.inMinutes == 0) return trf('{0} s', [d.inSeconds]);
  return trf('{0} min', [d.inMinutes]);
}

// ═══════════════════════════════════════════════════════════════════════════
//  CASCARÓN
// ═══════════════════════════════════════════════════════════════════════════

class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});
  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  final _scaffold = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _typing() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText || ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// Atajos globales. Devuelve true si el atajo se usó (y la tecla no sigue de largo).
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return false;
    if (!mounted || routeWatch.popupOpen) return false;
    final k = e.logicalKey;
    // Con el panel de ajustes abierto, Esc lo cierra.
    if (k == LogicalKeyboardKey.escape && (_scaffold.currentState?.isEndDrawerOpen ?? false)) {
      _scaffold.currentState!.closeEndDrawer();
      return true;
    }
    final kb = HardwareKeyboard.instance;
    // Ctrl se detecta por tecla lógica y física: algunos teclados/macros solo informan una de las dos.
    // En la Mac también vale ⌘ (salvo ⌘Q, ⌘W, ⌘H y ⌘M, que son del sistema:
    // salir, cerrar, ocultar y minimizar). Ctrl sigue funcionando igual.
    final macCmd = Platform.isMacOS &&
        kb.isMetaPressed &&
        ![LogicalKeyboardKey.keyQ, LogicalKeyboardKey.keyW, LogicalKeyboardKey.keyH, LogicalKeyboardKey.keyM].contains(k);
    final ctrl = macCmd ||
        kb.isControlPressed ||
        kb.physicalKeysPressed.contains(PhysicalKeyboardKey.controlLeft) ||
        kb.physicalKeysPressed.contains(PhysicalKeyboardKey.controlRight);

    // Teclas multimedia: pasan por el mismo despachador que los auriculares
    // y el sistema (evita que una sola pulsación actúe dos veces).
    if (k == LogicalKeyboardKey.mediaPlayPause) return _do(() => mediaButton('toggle'));
    if (k == LogicalKeyboardKey.mediaPlay) return _do(() => mediaButton('play'));
    if (k == LogicalKeyboardKey.mediaPause) return _do(() => mediaButton('pause'));
    if (k == LogicalKeyboardKey.mediaStop) return _do(() => mediaButton('stop'));
    if (k == LogicalKeyboardKey.mediaTrackNext) return _do(() => mediaButton('next'));
    if (k == LogicalKeyboardKey.mediaTrackPrevious) return _do(() => mediaButton('previous'));

    if (k == LogicalKeyboardKey.escape) {
      if (routeWatch.fullPlayerOpen) {
        Navigator.of(context).maybePop();
        return true;
      }
      if (_typing()) FocusManager.instance.primaryFocus?.unfocus();
      desktopNav.back();
      return true;
    }
    if (routeWatch.fullPlayerOpen && ctrl && k != LogicalKeyboardKey.space) {
      // Con el reproductor grande abierto, las secciones/buscar no aplican.
      if (k == LogicalKeyboardKey.keyF || _sections.containsKey(k)) return false;
    }
    if (ctrl && k == LogicalKeyboardKey.keyF) {
      desktopNav.searchFocus.requestFocus();
      return true;
    }
    if (_typing()) return false;

    if (e is KeyDownEvent && k == LogicalKeyboardKey.space && !ctrl) return _playPause();
    if (!ctrl) return false;
    if (k == LogicalKeyboardKey.arrowRight) return _do(audio.skipToNext);
    if (k == LogicalKeyboardKey.arrowLeft) return _do(audio.skipToPrevious);
    // Ctrl+↑/↓ parten del nivel real (aunque esté silenciado) y quitan el silencio.
    if (k == LogicalKeyboardKey.arrowUp) return _do(() => audio.setVolume(audio.level + 5));
    if (k == LogicalKeyboardKey.arrowDown) return _do(() => audio.setVolume(audio.level - 5));
    if (e is! KeyDownEvent) return false;
    if (_sections.containsKey(k)) {
      desktopNav.go(_sections[k]!);
      return true;
    }
    if (k == LogicalKeyboardKey.comma) {
      _scaffold.currentState?.openEndDrawer();
      return true;
    }
    if (k == LogicalKeyboardKey.keyQ) {
      // Con el reproductor grande abierto, Ctrl+Q abre/cierra SU cola lateral.
      if (routeWatch.fullPlayerOpen) return _do(() => nowPlayingQueue.value = !nowPlayingQueue.value);
      return _do(desktopNav.toggleQueue);
    }
    if (k == LogicalKeyboardKey.keyL) return _do(desktopNav.toggleLyrics);
    if (k == LogicalKeyboardKey.keyE) return _do(() => showEqualizer(context));
    if (k == LogicalKeyboardKey.keyD) {
      final t = audio.current;
      if (t != null) userData.toggleFav(t.path);
      return true;
    }
    if (k == LogicalKeyboardKey.keyT) return _do(themeCtl.cycle);
    return false;
  }

  /// Ctrl + número: cada sección de la barra lateral, en el mismo orden.
  static final _sections = {
    for (final (keys, sec) in [
      ([LogicalKeyboardKey.digit0, LogicalKeyboardKey.numpad0], Section.home),
      ([LogicalKeyboardKey.digit1, LogicalKeyboardKey.numpad1], Section.songs),
      ([LogicalKeyboardKey.digit2, LogicalKeyboardKey.numpad2], Section.albums),
      ([LogicalKeyboardKey.digit3, LogicalKeyboardKey.numpad3], Section.artists),
      ([LogicalKeyboardKey.digit4, LogicalKeyboardKey.numpad4], Section.genres),
      ([LogicalKeyboardKey.digit5, LogicalKeyboardKey.numpad5], Section.folders),
      ([LogicalKeyboardKey.digit6, LogicalKeyboardKey.numpad6], Section.favorites),
      ([LogicalKeyboardKey.digit7, LogicalKeyboardKey.numpad7], Section.recent),
      ([LogicalKeyboardKey.digit8, LogicalKeyboardKey.numpad8], Section.mostPlayed),
      ([LogicalKeyboardKey.digit9, LogicalKeyboardKey.numpad9], Section.recentlyAdded),
    ])
      for (final k in keys) k: sec,
  };

  bool _do(void Function() f) {
    f();
    return true;
  }

  bool _playPause() {
    if (audio.current == null) {
      if (library.tracks.isNotEmpty) audio.playTracks(library.tracks, 0);
    } else {
      audio.playPause();
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Scaffold(
      key: _scaffold,
      // (Nube: el fondo es el cielo de nube_style.dart; todo flota encima)
      backgroundColor: p.bg,
      // Panel de ajustes: engranaje, logo o Ctrl+,. (En PC ya no se abre
      // arrastrando desde el borde derecho: ahí está la barra de
      // desplazamiento, y al querer bajar se abría el panel por error.)
      endDrawer: const SettingsDrawer(),
      drawerEdgeDragWidth: 0,
      endDrawerEnableOpenDragGesture: false,
      body: Builder(
        builder: (context) => ListenableBuilder(
        listenable: Listenable.merge([desktopNav, library, userData]),
        builder: (context, _) => Stack(children: [
          const Positioned.fill(child: CieloFondo()),
          Column(children: [
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Sin "const": así se redibujan cada vez que cambia la biblioteca o la navegación.
              _Sidebar(),
              Expanded(child: _Main(key: ValueKey(library.state))),
              // Panel lateral (letra o cola): se abre deslizándose y, si se
              // cambia de uno al otro, el contenido se funde en el lugar.
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: kAnimCurve,
                width: desktopNav.panel == SidePanel.none ? 0 : 380,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    minWidth: 380,
                    maxWidth: 380,
                    child: AnimatedSwitcher(
                      duration: kAnim,
                      transitionBuilder: fadeScaleTransition,
                      child: desktopNav.lastPanel == SidePanel.lyrics
                          ? const _LyricsPanel(key: ValueKey('panel-letra'))
                          : const _QueuePanel(key: ValueKey('panel-cola')),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          const _PlayerBar(),
        ]),
        ]),
      ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  BARRA LATERAL
// ═══════════════════════════════════════════════════════════════════════════

class _Sidebar extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  _Sidebar();
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final nav = desktopNav;
    Widget item(Section s, IconData icon, String label, int count, String keyHint, {String? playlist}) {
      final inSection = nav.section == s && nav.query.isEmpty && (playlist == null || nav.playlistId == playlist);
      final sel = inSection && nav.detail == null;
      return _Hover(
        builder: (hover) => GestureDetector(
          onTap: () => nav.go(s, playlist: playlist),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                // (Nube, rediseño «Metro»: la sección elegida es un bloque macizo
                // del color de acento —que cambia con la canción— con letras
                // blancas, como la selección de Windows Phone; al pasar el mouse,
                // apenas teñido)
                color: inSection ? metroBloque(Palette.accent) : (hover ? Palette.accent.withValues(alpha: 0.08) : Colors.transparent),
                borderRadius: BorderRadius.circular(kRedondeo ? (8) : 0),
                border: Border.all(color: Colors.transparent),
              ),
              child: Row(children: [
                NavIcon(icon: icon, active: inSection, hover: hover, size: 20, color: inSection ? Colors.white : Palette.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: sel || inSection ? FontWeight.w600 : FontWeight.w400,
                          fontSize: 15,
                          color: inSection ? Colors.white : p.strong)),
                ),
                Text(hover && keyHint.isNotEmpty ? keyHint : (count < 0 ? '' : '$count'),
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: inSection ? Colors.white.withValues(alpha: 0.75) : p.faint,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
          ),
        ),
      );
    }

    // (Nube, estilo Apple Music: barra lateral gris clarito, pegada al borde, con una línea finita)
    return Container(
      width: 272,
      // (Nube, rediseño «Metro»: barra blanca; las secciones van de borde a
      // borde y la elegida es un bloque del color de acento)
      decoration: barraApple(p, derecha: true, fondo: p.bg),
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(children: [
          AppLogo(size: 54, onTap: () => openSettings(context)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AppWordmark(badge: false, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: -0.4, color: p.strong)),
              const SizedBox(height: 2),
              // (Nube: «☁ NUBE» delante del autor)
              Row(children: [
                Icon(Icons.cloud_rounded, size: 12, color: p.accentInk),
                const SizedBox(width: 4),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                        TextSpan(text: 'NUBE', style: TextStyle(color: p.accentInk), children: [TextSpan(text: '  ·  ${kAuthor.toUpperCase()}', style: TextStyle(color: p.muted))]),
                        maxLines: 1,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                  ),
                ),
              ]),
            ]),
          ),
          // Todo lo que es configuración (tema, carpetas, sonido…) vive en el
          // panel de Ajustes: se abre con este engranaje, con el logo o Ctrl+,.
          IconButton(
            tooltip: tr('Ajustes  (Ctrl+,)'),
            icon: Icon(Icons.settings_rounded, color: p.muted),
            onPressed: () => openSettings(context),
          ),
        ])),
        const SizedBox(height: 20),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _SearchBox(palette: p)),
        const SizedBox(height: 22),
        Expanded(
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: ListView(padding: EdgeInsets.zero, children: [
              item(Section.home, Icons.home_rounded, tr('Inicio'), -1, 'Ctrl+0'),
              const SizedBox(height: 16),
              Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 6), child: Text(tr('LIBRERÍA').toLowerCase(), style: metroEtiqueta(p))),
              item(Section.songs, Icons.music_note_rounded, tr('Canciones'), library.tracks.length, 'Ctrl+1'),
              item(Section.albums, Icons.album_rounded, tr('Álbumes'), library.albums.length, 'Ctrl+2'),
              item(Section.artists, Icons.mic_external_on_rounded, tr('Artistas'), library.artists.length, 'Ctrl+3'),
              item(Section.genres, Icons.style_rounded, tr('Géneros'), library.genres.length, 'Ctrl+4'),
              item(Section.folders, Icons.folder_rounded, tr('Carpetas'), library.folders.length, 'Ctrl+5'),
              const SizedBox(height: 16),
              Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 6), child: Text(tr('PLAYLISTS').toLowerCase(), style: metroEtiqueta(p))),
              item(Section.favorites, Icons.favorite_rounded, tr('Favoritas'), userData.favTracks(library).length, 'Ctrl+6'),
              item(Section.recent, Icons.history_rounded, tr('Recientes'), userData.recent(library).length, 'Ctrl+7'),
              item(Section.mostPlayed, Icons.trending_up_rounded, tr('Más escuchadas'), userData.mostPlayed(library).length, 'Ctrl+8'),
              item(Section.recentlyAdded, Icons.new_releases_outlined, tr('Recién agregadas'),
                  library.tracks.length.clamp(0, 300), 'Ctrl+9'),
              // Notas de voz / WhatsApp / grabaciones: sólo si hay alguno.
              if (library.audios.isNotEmpty)
                item(Section.audios, Icons.keyboard_voice_rounded, tr('Audios'), library.audios.length, ''),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: Padding(
                      padding: const EdgeInsets.only(left: 20), child: Text(tr('MIS PLAYLISTS').toLowerCase(), style: metroEtiqueta(p))),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: tr('Nueva playlist'),
                  icon: Icon(Icons.add_rounded, size: 20, color: p.muted),
                  onPressed: () => createListAndFill(context, onCreated: (id) => nav.go(Section.playlist, playlist: id)),
                ),
              ]),
              if (userData.playlists.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
                  child: Text(tr('Creá listas con el + o desde el menú de cualquier canción.'),
                      style: TextStyle(fontSize: 12, color: p.faint, fontWeight: FontWeight.w500)),
                ),
              for (final pl in userData.playlists)
                item(Section.playlist, Icons.queue_music_rounded, pl.name, pl.paths.length, '', playlist: pl.id),
              const SizedBox(height: 10),
            ]),
          ),
        ),
        if (library.scanning)
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
              library.scanTotal == 0
                  ? tr('Buscando música…')
                  : trf('Leyendo {0} de {1}', [library.scanDone, library.scanTotal]),
              style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(kRedondeo ? (4) : 0),
            child: LinearProgressIndicator(
              value: library.scanTotal == 0 ? null : library.scanDone / library.scanTotal,
              minHeight: 3,
              color: Palette.accent,
              backgroundColor: p.lineStrong,
            ),
          ),
          const SizedBox(height: 14),
          ])),
        // La nube: compartiendo o no, y cuántos celulares escuchan
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: EstadoNube(onTap: () => openSettings(context))),
      ]),
    );
  }
}


class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.palette});
  final Palette palette;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    return TextField(
      controller: desktopNav.searchCtl,
      focusNode: desktopNav.searchFocus,
      onChanged: desktopNav.setQuery,
      style: TextStyle(fontSize: 14, color: p.text, fontWeight: FontWeight.w500),
      decoration: InputDecoration(
        isDense: true,
        hintText: tr('Buscar en todo…'),
        hintStyle: TextStyle(color: p.muted, fontWeight: FontWeight.w500),
        filled: true,
        fillColor: p.input,
        prefixIcon: Icon(Icons.search_rounded, size: 20, color: p.muted),
        suffixIcon: desktopNav.query.isEmpty
            ? Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Center(
                  widthFactor: 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                        color: p.dark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(kRedondeo ? (5) : 0)),
                    child: Text('Ctrl F',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: p.muted)),
                  ),
                ),
              )
            : IconButton(
                icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
                onPressed: desktopNav.clearSearch,
                tooltip: tr('Limpiar'),
              ),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), borderSide: BorderSide(color: p.lineStrong)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), borderSide: BorderSide(color: Palette.accent, width: 1.5)),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  ÁREA PRINCIPAL
// ═══════════════════════════════════════════════════════════════════════════

class _Main extends StatelessWidget {
  const _Main({super.key});

  Widget _autoList(String key, String kind, String title, List<Track> list, String empty, {bool showPlays = false}) =>
      TrackTable(
        key: ValueKey(key),
        tracks: list,
        emptyText: empty,
        showPlays: showPlays,
        header: _PageHeader(
          kind: kind,
          title: title,
          subtitle: [_plural(list.length, tr('canción'), tr('canciones')), _totalTime(list)]
              .where((s) => s.isNotEmpty)
              .join('  •  '),
          tracks: list,
        ),
      );
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    if (library.state == LibraryState.needsPermission) {
      return Center(
        child: PrimaryButton(
            icon: Icons.folder_open_rounded, label: tr('Permitir acceso'), onTap: library.requestPermission),
      );
    }
    if (library.tracks.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(library.scanning ? Icons.manage_search_rounded : Icons.library_music_outlined, size: 52, color: p.faint),
          const SizedBox(height: 14),
          Text(library.scanning ? tr('Buscando tu música…') : tr('No se encontraron canciones'),
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: p.strong)),
          if (!library.scanning) ...[
            const SizedBox(height: 6),
            Text(tr('Agregá una carpeta entera o algunas canciones sueltas.'),
                style: TextStyle(color: p.muted, fontWeight: FontWeight.w500)),
            const SizedBox(height: 18),
            PrimaryButton(icon: Icons.add_rounded, label: tr('Agregar música…'), onTap: () => openAddMusic(context)),
          ],
        ]),
      );
    }

    final nav = desktopNav;
    Widget child;
    if (nav.query.trim().isNotEmpty) {
      final res = library.search(nav.query);
      child = TrackTable(
        key: ValueKey('q:${nav.query}'),
        tracks: res,
        header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _PageHeader(
            kind: tr('BÚSQUEDA EN TODO'),
            title: '“${nav.query.trim()}”',
            subtitle: res.isEmpty ? tr('Sin canciones') : _plural(res.length, tr('canción'), tr('canciones')),
            tracks: res,
          ),
          _SearchMatches(query: nav.query),
        ]),
      );
    } else if (nav.detail != null) {
      final d = nav.detail!;
      child = TrackTable(
        key: ValueKey('d:${nav.stack.length}:${d.kind}:${d.title}'),
        tracks: d.tracks,
        numbered: d.numbered,
        header: _DetailHeader(data: d),
      );
    } else {
      switch (nav.section) {
        case Section.home:
          child = const HomeDashboard(key: ValueKey('home'), wide: true);
        case Section.songs:
          final list = library.tracks;
          child = TrackTable(
            key: const ValueKey('songs'),
            tracks: list,
            header: _PageHeader(
              kind: tr('LIBRERÍA'),
              title: tr('Canciones'),
              subtitle: [_plural(list.length, tr('canción'), tr('canciones')), _totalTime(list)]
                  .where((s) => s.isNotEmpty)
                  .join('  •  '),
              tracks: list,
            ),
          );
        case Section.albums:
          child = const _AlbumsGrid(key: ValueKey('albums'));
        case Section.artists:
          child = const _ArtistsGrid(key: ValueKey('artists'));
        case Section.folders:
          child = const _FoldersList(key: ValueKey('folders'));
        case Section.genres:
          child = const _GenresGrid(key: ValueKey('genres'));
        case Section.favorites:
          child = _autoList('favorites', tr('PLAYLISTS'), tr('Favoritas'), userData.favTracks(library),
              tr('Tocá el corazón de una canción para guardarla acá.'));
        case Section.recent:
          child = _autoList('recent', tr('PLAYLISTS'), tr('Recientes'), userData.recent(library),
              tr('Acá aparece lo último que escuchaste.'));
        case Section.mostPlayed:
          child = _autoList('most', tr('PLAYLISTS'), tr('Más escuchadas'), userData.mostPlayed(library),
              tr('Se completa sola a medida que escuchás música.'), showPlays: true);
        case Section.recentlyAdded:
          child = _autoList('added', tr('PLAYLISTS'), tr('Recién agregadas'), userData.recentlyAdded(library),
              tr('Las canciones descargadas o copiadas más nuevas.'));
        case Section.audios:
          final list = library.audios;
          child = TrackTable(
            key: const ValueKey('audios'),
            tracks: list,
            emptyText: tr('No hay audios: acá aparecen las notas de voz, los audios de WhatsApp y las grabaciones.'),
            header: _PageHeader(
              kind: tr('PLAYLISTS'),
              title: tr('Audios'),
              subtitle: [
                _plural(list.length, tr('audio'), tr('audios')),
                _totalTime(list),
                tr('notas de voz, WhatsApp y grabaciones'),
              ].where((s) => s.isNotEmpty).join('  •  '),
              tracks: list,
              extra: [
                if (list.isNotEmpty)
                  _SmallAction(
                    icon: Icons.delete_sweep_outlined,
                    tooltip: tr('Borrar todos los audios (a la Papelera)'),
                    onTap: () => deleteManyFromDevice(context, list, what: trf('los {0} audios', [list.length])),
                  ),
              ],
            ),
          );
        case Section.playlist:
          final pl = userData.playlist(nav.playlistId ?? '');
          if (pl == null) {
            child = const SizedBox.shrink();
          } else {
            final list = userData.playlistTracks(library, pl.id);
            child = TrackTable(
              key: ValueKey('pl:${pl.id}'),
              tracks: list,
              playlistId: pl.id,
              emptyText: tr('Lista vacía. Usá el botón “Agregar canciones” de arriba (al lado de renombrar), o clic derecho en cualquier canción → “Agregar a una lista…”.'),
              onReorder: (a, b) => userData.movePlaylistItem(pl.id, a, b),
              header: _PageHeader(
                kind: tr('LISTA'),
                title: pl.name,
                subtitle: [_plural(list.length, tr('canción'), tr('canciones')), _totalTime(list)]
                    .where((s) => s.isNotEmpty)
                    .join('  •  '),
                tracks: list,
                extra: [
                  _SmallAction(
                    icon: Icons.playlist_add_rounded,
                    tooltip: tr('Agregar canciones'),
                    onTap: () => pickSongsFor(context, pl.id),
                  ),
                  _SmallAction(
                    icon: Icons.edit_outlined,
                    tooltip: tr('Renombrar'),
                    onTap: () async {
                      final n = await askName(context, title: tr('Renombrar lista'), initial: pl.name);
                      if (n != null) userData.renamePlaylist(pl.id, n);
                    },
                  ),
                  _SmallAction(
                    icon: Icons.delete_outline_rounded,
                    tooltip: tr('Borrar lista'),
                    onTap: () async {
                      final ok = await confirm(context,
                          title: trf('Borrar “{0}”', [pl.name]),
                          message: tr('Se borra la lista, no las canciones (siguen en tu biblioteca).'));
                      if (ok) {
                        userData.deletePlaylist(pl.id);
                        nav.go(Section.songs);
                      }
                    },
                  ),
                ],
              ),
            );
          }
      }
    }
    // Cambio de sección: la nueva entra subiendo un poco y apenas agrandándose,
    // mientras la anterior se desvanece rápido (sensación de "capa" que llega).
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 140),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topCenter, children: [...prev, if (cur != null) cur]),
      transitionBuilder: (c, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.025), end: Offset.zero).animate(a),
          child: ScaleTransition(scale: Tween(begin: 0.985, end: 1.0).animate(a), child: c),
        ),
      ),
      child: child,
    );
  }
}

/// Resultados de la búsqueda general que NO son canciones: artistas, álbumes
/// y géneros cuyo nombre coincide. Cada uno lleva a su página.
class _SearchMatches extends StatelessWidget {
  const _SearchMatches({required this.query});
  final String query;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final ar = library.searchArtists(query);
    final al = library.searchAlbums(query);
    final ge = library.searchGenres(query);
    if (ar.isEmpty && al.isEmpty && ge.isEmpty) return const SizedBox.shrink();
    Widget group(String label, List<Widget> chips) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 90, child: Padding(padding: const EdgeInsets.only(top: 9), child: Text(label, style: labelStyle(p)))),
            Expanded(child: Wrap(spacing: 8, runSpacing: 8, children: chips)),
          ]),
        );
    Widget chip(String? cover, String seed, String text, String sub, VoidCallback onTap, {bool round = false}) =>
        _Hover(
          builder: (h) => GestureDetector(
            onTap: onTap,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.fromLTRB(5, 5, 12, 5),
                decoration: BoxDecoration(
                  color: h ? p.cardHover : p.card,
                  borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
                  border: Border.all(color: h ? p.lineStrong : p.line),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  CoverArt(path: cover, seed: seed, size: 32, radius: round ? 16 : 7),
                  const SizedBox(width: 9),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.strong)),
                      Text(sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: p.muted)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (ar.isNotEmpty)
          group(tr('ARTISTAS'), [
            for (final a in ar.take(12))
              chip(a.tracks.map((t) => t.coverPath).whereType<String>().firstOrNull, a.name, a.name,
                  _plural(a.tracks.length, tr('canción'), tr('canciones')), () => desktopNav.open(DetailData.artist(a)),
                  round: true),
          ]),
        if (al.isNotEmpty)
          group(tr('ÁLBUMES'), [
            for (final a in al.take(12))
              chip(a.coverPath, a.tracks.first.coverSeed, a.name, a.artist, () => desktopNav.open(DetailData.album(a))),
          ]),
        if (ge.isNotEmpty)
          group(tr('GÉNEROS'), [
            for (final g in ge.take(12))
              chip(g.coverPath, g.name, g.name, _plural(g.tracks.length, tr('canción'), tr('canciones')),
                  () => desktopNav.open(DetailData.genre(g))),
          ]),
        Text(tr('CANCIONES'), style: labelStyle(p)),
      ]),
    );
  }
}

/// Encabezado de sección: etiqueta, título grande, totales y botones.
class _PageHeader extends StatelessWidget {
  const _PageHeader(
      {required this.kind, required this.title, required this.subtitle, required this.tracks, this.extra = const []});
  final String kind;
  final String title;
  final String subtitle;
  final List<Track> tracks;
  final List<Widget> extra;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 28, 32, 20),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (desktopNav.stack.isNotEmpty || desktopNav.query.isNotEmpty) const _BackLink(),
            // (Nube, «Metro»: rótulo en el color de acento y título grande, finito y en minúscula)
            Text(kind, style: labelStyle(p).copyWith(color: p.accentInk, letterSpacing: 2)),
            const SizedBox(height: 2),
            MarqueeText(title.toLowerCase(), style: metroTitulo(p, size: 54)),
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.muted)),
          ]),
        ),
        ...extra,
        if (extra.isNotEmpty) const SizedBox(width: 10),
        if (tracks.isNotEmpty) _PlayButtons(tracks: tracks),
      ]),
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: IconButton.outlined(
        tooltip: tooltip,
        onPressed: onTap,
        style: IconButton.styleFrom(side: BorderSide(color: p.lineStrong)),
        icon: AppIcon(icon, size: 20, color: p.text),
      ),
    );
  }
}

class _PlayButtons extends StatelessWidget {
  const _PlayButtons({required this.tracks});
  final List<Track> tracks;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        PrimaryButton(
            icon: Icons.play_arrow_rounded,
            label: tr('Reproducir'),
            onTap: () => audio.playTracks(tracks, 0, shuffle: false)),
        const SizedBox(width: 10),
        SoftButton(
            icon: Icons.shuffle_rounded,
            label: tr('Aleatorio'),
            onTap: () => audio.playTracks(tracks, Random().nextInt(tracks.length), shuffle: true)),
      ]);
}

class _BackLink extends StatelessWidget {
  const _BackLink();
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _Hover(
        builder: (h) => GestureDetector(
          onTap: desktopNav.back,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.arrow_back_rounded, size: 18, color: h ? p.strong : p.muted),
              const SizedBox(width: 6),
              Text(tr('Volver'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: h ? p.strong : p.muted)),
              const SizedBox(width: 8),
              Text('Esc', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.faint)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Encabezado de álbum / artista / carpeta: carátula grande y datos.
class _DetailHeader extends StatelessWidget {
  const _DetailHeader({required this.data});
  final DetailData data;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final d = data;
    final meta = [_plural(d.tracks.length, tr('canción'), tr('canciones')), _totalTime(d.tracks)]
        .where((s) => s.isNotEmpty)
        .join('  •  ');
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Palette.accent.withValues(alpha: p.dark ? 0.14 : 0.09), Colors.transparent],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _BackLink(),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(kRedondeo ? (d.round ? 200 : 18) : 0),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: p.dark ? 0.55 : 0.2),
                    blurRadius: 30,
                    offset: const Offset(0, 12)),
              ],
            ),
            child: CoverArt(path: d.coverPath, seed: d.kind == tr('ÁLBUM') && d.tracks.isNotEmpty ? d.tracks.first.coverSeed : d.title, size: 210, radius: d.round ? 200 : 18),
          ),
          const SizedBox(width: 28),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.kind, style: labelStyle(p).copyWith(color: p.accentInk, letterSpacing: 2)),
              const SizedBox(height: 4),
              // (Nube, «Metro»: título grande y finito)
              MarqueeText(d.title, style: metroTitulo(p, size: 52)),
              const SizedBox(height: 10),
              Text(d.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.accentInk)),
              const SizedBox(height: 4),
              Text(meta, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.muted)),
              const SizedBox(height: 18),
              _PlayButtons(tracks: d.tracks),
            ]),
          ),
        ]),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  TABLA DE CANCIONES (ordenable, con hover, clic derecho y la actual resaltada)
// ═══════════════════════════════════════════════════════════════════════════

enum _Sort { none, title, artist, album, format, duration, added, year, plays, color }

Map<_Sort, String> get _sortLabels => {
  _Sort.none: tr('Original'),
  _Sort.title: tr('Título'),
  _Sort.artist: tr('Artista'),
  _Sort.album: tr('Álbum'),
  _Sort.added: tr('Agregadas'),
  _Sort.duration: tr('Duración'),
  _Sort.year: tr('Año'),
  _Sort.plays: tr('Más escuchadas'),
  _Sort.format: tr('Formato'),
  _Sort.color: tr('Color'),
};

// ── FILTRAR Y ORDENAR (PC) ──────────────────────────────────────────────────
//
// Cada vista (Canciones, Álbumes, Artistas, Géneros, Carpetas, cada álbum o
// lista abierta…) tiene arriba una barra con:
//   · un buscador propio que filtra SÓLO esa vista (en Canciones busca por
//     título; en Álbumes, por nombre del álbum; etc.). El buscador general
//     (Ctrl+F) en cambio busca en todo a la vez;
//   · "Ordenar por" con todas las opciones de esa vista, y el botón ↑/↓ para
//     invertir el orden.
// Lo elegido se recuerda por vista mientras la app está abierta.
/// Barra "buscar en esta vista + ordenar por".
class _ViewToolbar extends StatefulWidget {
  const _ViewToolbar({required this.view, required this.hint, required this.options, required this.defaultSort, this.defaultDesc = const {}});

  /// A partir de las opciones compartidas (view_prefs.dart); la primera es la de por defecto.
  factory _ViewToolbar.of({required String view, required String hint, required Map<String, SortOption> sorts}) =>
      _ViewToolbar(
        view: view,
        hint: hint,
        defaultSort: sorts.keys.first,
        options: {for (final e in sorts.entries) e.key: e.value.label},
        defaultDesc: {for (final e in sorts.entries) if (e.value.descByDefault) e.key},
      );
  final String view;
  final String hint;

  /// clave → etiqueta, en el orden en que se muestran.
  final Map<String, String> options;
  final String defaultSort;

  /// Órdenes que por defecto van de mayor a menor (recientes, más escuchadas…).
  final Set<String> defaultDesc;
  @override
  State<_ViewToolbar> createState() => _ViewToolbarState();
}

class _ViewToolbarState extends State<_ViewToolbar> {
  late final _ctl = TextEditingController(text: viewPrefs.filterOf(widget.view));

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final v = widget.view;
    final cur = viewPrefs.sortOf(v, widget.defaultSort);
    final desc = viewPrefs.descOf(v, def: widget.defaultDesc.contains(cur));
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 14),
      child: Row(children: [
        SizedBox(
          width: 300,
          height: 38,
          child: TextField(
            controller: _ctl,
            onChanged: (q) => viewPrefs.setFilter(v, q),
            style: TextStyle(fontSize: 13.5, color: p.text, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: TextStyle(color: p.faint, fontWeight: FontWeight.w500),
              prefixIcon: Icon(Icons.filter_list_rounded, size: 19, color: p.muted),
              suffixIcon: _ctl.text.isEmpty
                  ? null
                  : IconButton(
                      icon: Icon(Icons.close_rounded, size: 17, color: p.muted),
                      tooltip: tr('Limpiar'),
                      onPressed: () {
                        _ctl.clear();
                        viewPrefs.setFilter(v, '');
                      },
                    ),
              filled: true,
              fillColor: p.input,
              contentPadding: EdgeInsets.zero,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0), borderSide: BorderSide.none),
            ),
          ),
        ),
        const Spacer(),
        Text(tr('Ordenar por'), style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w600)),
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          tooltip: tr('Elegir el orden'),
          initialValue: cur,
          onSelected: (k) {
            viewPrefs.setSort(v, k, descending: widget.defaultDesc.contains(k));
            // "Color": se elige el color enseguida.
            if (k == 'color') pickSortColor(context, v);
          },
          itemBuilder: (_) => [
            for (final e in widget.options.entries)
              PopupMenuItem(
                value: e.key,
                child: Row(children: [
                  Icon(e.key == cur ? Icons.check_rounded : (e.key == 'color' ? Icons.palette_outlined : Icons.sort_rounded),
                      size: 18, color: e.key == cur ? p.accentInk : p.muted),
                  const SizedBox(width: 10),
                  Text(e.value),
                ]),
              ),
          ],
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: p.chip,
              borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0),
              border: Border.all(color: p.lineStrong),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(widget.options[cur] ?? cur,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
              const SizedBox(width: 4),
              Icon(Icons.expand_more_rounded, size: 18, color: p.muted),
            ]),
          ),
        ),
        // Orden por color: el color elegido, al lado (tocarlo lo cambia).
        AnimatedSize(
          duration: kAnim,
          curve: kAnimCurve,
          child: cur == 'color'
              ? Padding(padding: const EdgeInsets.only(left: 8), child: ColorSortButton(view: v, size: 34))
              : const SizedBox.shrink(),
        ),
        const SizedBox(width: 6),
        IconButton.outlined(
          tooltip: cur == 'color'
              ? (desc ? tr('Empezar por el color opuesto') : tr('Empezar por el color elegido'))
              : (desc ? tr('De mayor a menor (Z→A)') : tr('De menor a mayor (A→Z)')),
          onPressed: () => viewPrefs.flip(v, def: widget.defaultDesc.contains(cur)),
          style: IconButton.styleFrom(side: BorderSide(color: p.lineStrong)),
          icon: Icon(desc ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded, size: 18, color: p.text),
        ),
      ]),
    );
  }
}


class TrackTable extends StatefulWidget {
  TrackTable({
    super.key,
    required this.tracks,
    required this.header,
    this.numbered = false,
    this.playlistId,
    this.onReorder,
    String? emptyText,
    this.showPlays = false,
  }) : emptyText = emptyText ?? tr('Nada por acá');
  final List<Track> tracks;
  final Widget header;
  final bool numbered;

  /// Si la tabla muestra una lista propia: permite "Quitar de esta lista".
  final String? playlistId;

  /// Si no es null, las filas se pueden arrastrar desde el número para reordenar.
  final void Function(int oldIndex, int newIndex)? onReorder;
  final String emptyText;

  /// Muestra cuántas veces se escuchó (lista "Más escuchadas").
  final bool showPlays;
  @override
  State<TrackTable> createState() => _TrackTableState();
}

class _TrackTableState extends State<TrackTable> {
  final _scroll = ScrollController();

  /// Nombre de la vista (para recordar su filtro y su orden).
  String get _view {
    final k = widget.key;
    return k is ValueKey ? '${k.value}' : 'tabla';
  }

  bool get _isLibrary => _view == 'songs';
  String get _defaultSort => _isLibrary ? 'title' : 'none';
  _Sort get _sort => _Sort.values.firstWhere((x) => x.name == viewPrefs.sortOf(_view, _defaultSort),
      orElse: () => _Sort.none);
  static const _descByDefault = {'added', 'plays', 'year', 'duration'};
  bool get _asc => !viewPrefs.descOf(_view, def: _descByDefault.contains(_sort.name));

  @override
  void initState() {
    super.initState();
    viewPrefs.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    viewPrefs.removeListener(_changed);
    _scroll.dispose();
    super.dispose();
  }

  List<Track> get _sorted {
    final q = viewPrefs.filterOf(_view).trim();
    var l = q.isEmpty ? widget.tracks : widget.tracks.where((t) => matchesQuery(t.title, q)).toList();
    final sort = _sort;
    if (sort == _Sort.none) return _asc ? l : l.reversed.toList();
    if (sort == _Sort.color) {
      l = [...l];
      sortByColor<Track>(l, _view, trackColor);
      return _asc ? l : l.reversed.toList();
    }
    // Rendimiento: el texto "plegado" (sin tildes) se calcula UNA vez por
    // canción y no en cada comparación (con 4000 canciones eran ~100.000).
    final fold = <Track, String>{};
    String k(Track t, String Function(Track) f) => fold[t] ??= foldText(f(t));
    int c(Track a, Track b, String Function(Track) f) => k(a, f).compareTo(k(b, f));
    l = [...l];
    l.sort((a, b) {
      final r = switch (sort) {
        _Sort.title => c(a, b, (t) => t.title),
        _Sort.artist => c(a, b, (t) => '${t.artist}\u0001${t.title}'),
        _Sort.album => c(a, b, (t) => t.album) != 0 ? c(a, b, (t) => t.album) : (a.trackNo ?? 999).compareTo(b.trackNo ?? 999),
        _Sort.format => a.format.compareTo(b.format),
        _Sort.duration => (a.durationMs ?? 0).compareTo(b.durationMs ?? 0),
        _Sort.added => a.modified.compareTo(b.modified),
        _Sort.year => (a.year ?? 0).compareTo(b.year ?? 0),
        _Sort.plays => (userData.playCount[a.path] ?? 0).compareTo(userData.playCount[b.path] ?? 0),
        _Sort.none || _Sort.color => 0,
      };
      return _asc ? r : -r;
    });
    return l;
  }

  /// Clic en el título de una columna: ordena por esa columna; otro clic invierte.
  void _tapSort(_Sort s) {
    if (_sort == s) {
      viewPrefs.flip(_view, def: _descByDefault.contains(s.name));
    } else {
      viewPrefs.setSort(_view, s.name, descending: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final list = _sorted;
    return Scrollbar(
      controller: _scroll,
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(child: widget.header),
          if (!_view.startsWith('q:'))
          SliverToBoxAdapter(
            child: _ViewToolbar(
              view: _view,
              hint: tr('Buscar por título en esta lista'),
              defaultSort: _defaultSort,
              defaultDesc: _descByDefault,
              options: {
                if (!_isLibrary) 'none': widget.numbered ? tr('Orden del álbum') : tr('Orden original'),
                for (final e in _sortLabels.entries)
                  if (e.key != _Sort.none) e.key.name: e.value,
              },
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _TableHeaderDelegate(
              palette: p,
              child: _TableHeader(
                  sort: _sort, asc: _asc, onTap: _tapSort, numbered: widget.numbered, plays: widget.showPlays),
            ),
          ),
          if (list.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Center(
                    child: Text(widget.emptyText,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.muted, fontWeight: FontWeight.w600))),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            sliver: widget.onReorder != null && _sort == _Sort.none && _asc && viewPrefs.filterOf(_view).isEmpty
                // Lista propia: se reordena arrastrando desde el número de la fila.
                ? SliverReorderableList(
                    itemCount: list.length,
                    onReorderItem: (a, b) => widget.onReorder!(a, b >= a ? b + 1 : b),
                    proxyDecorator: (child, _, __) => Material(
                      color: p.card,
                      elevation: 8,
                      borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0),
                      child: child,
                    ),
                    itemBuilder: (context, i) => SizedBox(
                      key: ValueKey('${list[i].path}#$i'),
                      height: 58,
                      child: _TrackRow(
                        track: list[i],
                        number: i + 1,
                        dragIndex: i,
                        playlistId: widget.playlistId,
                        onPlay: () => audio.playTracks(list, i),
                      ),
                    ),
                  )
                : SliverFixedExtentList(
                    itemExtent: 58,
                    delegate: SliverChildBuilderDelegate(
                      (context, i) => _TrackRow(
                        track: list[i],
                        number: widget.numbered ? (list[i].trackNo ?? i + 1) : i + 1,
                        playlistId: widget.playlistId,
                        plays: widget.showPlays ? userData.playCount[list[i].path] : null,
                        onPlay: () => audio.playTracks(list, i),
                      ),
                      childCount: list.length,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Anchos de columna compartidos por encabezado y filas.
const _wNum = 44.0;
const _wFormat = 76.0;
const _wDur = 70.0;
const _wMenu = 44.0;

class _TableHeader extends StatelessWidget {
  const _TableHeader(
      {required this.sort, required this.asc, required this.onTap, required this.numbered, this.plays = false});
  final bool plays;
  final _Sort sort;
  final bool asc;
  final ValueChanged<_Sort> onTap;
  final bool numbered;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    Widget col(String label, _Sort s, {TextAlign align = TextAlign.left}) {
      final active = sort == s;
      return _Hover(
        builder: (h) => GestureDetector(
          onTap: () => onTap(s),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: align == TextAlign.right ? MainAxisAlignment.end : MainAxisAlignment.start,
              children: [
                Text(label,
                    style: labelStyle(p).copyWith(color: active ? p.accentInk : (h ? p.text : p.muted))),
                if (active)
                  Icon(asc ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
                      size: 18, color: p.accentInk),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      // (Nube: encabezado fijo de vidrio, se lee sobre el cielo y tapa las filas que pasan abajo)
      decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.line))),
      child: Row(children: [
        SizedBox(width: _wNum, child: Center(child: Text('#', style: labelStyle(p)))),
        const SizedBox(width: 8),
        Expanded(flex: 5, child: Align(alignment: Alignment.centerLeft, child: col(tr('TÍTULO'), _Sort.title))),
        Expanded(flex: 3, child: Align(alignment: Alignment.centerLeft, child: col(tr('ARTISTA'), _Sort.artist))),
        Expanded(flex: 3, child: Align(alignment: Alignment.centerLeft, child: col(tr('ÁLBUM'), _Sort.album))),
        if (plays) SizedBox(width: 64, child: Text(tr('VECES'), style: labelStyle(p))),
        const SizedBox(width: 40), // corazón
        SizedBox(width: _wFormat, child: Align(alignment: Alignment.centerLeft, child: col(tr('FORMATO'), _Sort.format))),
        SizedBox(
            width: _wDur,
            child: Align(
                alignment: Alignment.centerRight,
                child: col(tr('DURACIÓN'), _Sort.duration, align: TextAlign.right))),
        const SizedBox(width: _wMenu),
      ]),
    );
  }
}

class _TableHeaderDelegate extends SliverPersistentHeaderDelegate {
  _TableHeaderDelegate({required this.child, required this.palette});
  final Widget child;
  final Palette palette;
  @override
  double get minExtent => 40;
  @override
  double get maxExtent => 40;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => child;
  @override
  bool shouldRebuild(covariant _TableHeaderDelegate old) => true;
}

class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.track,
    required this.number,
    required this.onPlay,
    this.playlistId,
    this.dragIndex,
    this.plays,
  });
  final Track track;
  final int number;
  final VoidCallback onPlay;
  final String? playlistId;

  /// Si no es null, el número de la fila es la "agarradera" para arrastrar.
  final int? dragIndex;
  final int? plays;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final t = track;
    return ValueListenableBuilder<int>(
      valueListenable: audio.changes,
      builder: (context, _, __) {
        final cur = audio.current?.path == t.path;
        return _Hover(
          builder: (hover) => GestureDetector(
            onTap: onPlay,
            onSecondaryTapDown: (d) => _contextMenu(context, d.globalPosition, t, playlistId: playlistId),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 110),
                decoration: BoxDecoration(
                  color: cur ? p.accentSoft : (hover ? p.chip : Colors.transparent),
                  borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0),
                ),
                child: Row(children: [
                  SizedBox(
                    width: _wNum,
                    child: Center(
                      child: dragIndex != null && hover
                          ? ReorderableDragStartListener(
                              index: dragIndex!,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.grab,
                                child: Tooltip(
                                  message: tr('Arrastrá para reordenar'),
                                  child: Icon(Icons.drag_indicator_rounded, size: 22, color: p.muted),
                                ),
                              ),
                            )
                          : hover
                          ? Icon(cur && audio.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              size: 22, color: p.strong)
                          : cur
                              ? PlayingBars(playing: audio.isPlaying)
                              : Text('$number',
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: p.faint,
                                      fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 5,
                    child: Row(children: [
                      CoverArt(path: t.coverPath, seed: t.coverSeed, size: 40, radius: 8),
                      const SizedBox(width: 12),
                      Expanded(
                        child: MarqueeText(t.title,
                            active: cur || hover,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: cur ? p.accentInk : p.strong)),
                      ),
                      const SizedBox(width: 12),
                    ]),
                  ),
                  // Margen a la derecha de cada columna: con nombres larguísimos
                  // el "…" de una columna quedaba pegado al texto de la siguiente.
                  Expanded(
                    flex: 3,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: _LinkText(t.artist, onTap: () => goToArtist(context, t)),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: _LinkText(t.album, onTap: () => goToAlbum(context, t)),
                    ),
                  ),
                  if (plays != null)
                    SizedBox(
                      width: 64,
                      child: Text('$plays×',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.accentInk)),
                    ),
                  // Corazón: siempre visible si es favorita; si no, al pasar el mouse.
                  ListenableBuilder(
                    listenable: userData,
                    builder: (_, __) => SizedBox(
                      width: 40,
                      child: (hover || userData.isFav(t.path))
                          ? FavButton(track: t, size: 19)
                          : const SizedBox.shrink(),
                    ),
                  ),
                  SizedBox(
                    width: _wFormat,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(kRedondeo ? (6) : 0),
                          border: Border.all(color: p.lineStrong),
                        ),
                        child: Text(t.format,
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: p.muted)),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: _wDur,
                    child: Text(
                      t.durationMs == null ? '–' : fmtDuration(Duration(milliseconds: t.durationMs!)),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: p.muted,
                          fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
                  SizedBox(
                    width: _wMenu,
                    child: Opacity(
                      opacity: hover ? 1 : 0,
                      child: Builder(
                        builder: (bctx) => IconButton(
                          iconSize: 20,
                          icon: Icon(Icons.more_horiz_rounded, color: p.muted),
                          tooltip: tr('Más opciones'),
                          onPressed: () {
                            final box = bctx.findRenderObject() as RenderBox;
                            _contextMenu(context, box.localToGlobal(box.size.bottomLeft(Offset.zero)), t,
                                playlistId: playlistId);
                          },
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Texto que se subraya al pasar el mouse y abre el artista / álbum.
class _LinkText extends StatelessWidget {
  const _LinkText(this.text, {required this.onTap, this.fill = true});
  final String text;
  final VoidCallback onTap;

  /// false = ocupa sólo el ancho del texto (para poner varios en una fila).
  final bool fill;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: fill ? null : 1,
      child: _Hover(
        builder: (h) => GestureDetector(
          onTap: onTap,
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: h ? p.strong : p.muted,
                decoration: h ? TextDecoration.underline : null,
                decorationColor: p.strong,
              )),
        ),
      ),
    );
  }
}

Future<void> _contextMenu(BuildContext context, Offset at, Track t, {String? playlistId}) async {
  final p = pal(context);
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  PopupMenuItem<String> item(String v, IconData i, String label) => PopupMenuItem(
        value: v,
        height: 40,
        child: Row(children: [
          AppIcon(i, size: 19, color: p.muted),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: p.text)),
        ]),
      );
  final v = await showMenu<String>(
    context: context,
    position: RelativeRect.fromRect(at & const Size(1, 1), Offset.zero & overlay.size),
    items: [
      item('next', Icons.playlist_play_rounded, tr('Reproducir a continuación')),
      item('queue', Icons.queue_music_rounded, tr('Agregar a la cola')),
      const PopupMenuDivider(),
      userData.isFav(t.path)
          ? item('fav', Icons.favorite_rounded, tr('Quitar de favoritas'))
          : item('fav', Icons.favorite_border_rounded, tr('Agregar a favoritas')),
      item('list', Icons.playlist_add_rounded, tr('Agregar a una lista…')),
      if (playlistId != null) item('unlist', Icons.playlist_remove_rounded, tr('Quitar de esta lista')),
      const PopupMenuDivider(),
      item('artist', Icons.mic_external_on_rounded, tr('Ir al artista')),
      item('album', Icons.album_rounded, tr('Ir al álbum')),
      if (genresOf(t.genre).isNotEmpty) item('genre', Icons.style_rounded, trf('Ir al género: {0}', [genresOf(t.genre).first])),
      item('folder', Icons.folder_rounded, tr('Ir a la carpeta')),
      const PopupMenuDivider(),
      item('info', Icons.info_outline_rounded, tr('Información del archivo')),
      if (Platform.isWindows || Platform.isMacOS) item('reveal', Icons.folder_open_rounded, tr('Mostrar en la carpeta')),
      const PopupMenuDivider(),
      item('delete', Icons.delete_outline_rounded, tr('Borrar archivo (a la Papelera)…')),
    ],
  );
  if (!context.mounted) return;
  switch (v) {
    case 'fav':
      userData.toggleFav(t.path);
    case 'list':
      addToPlaylist(context, [t]);
    case 'unlist':
      userData.removeFromPlaylist(playlistId!, t.path);
    case 'reveal':
      revealInFolder(t.path);
    case 'next':
      audio.playNext(t);
    case 'queue':
      audio.enqueue(t);
    case 'artist':
      final a = library.artistOf(t);
      if (a != null) desktopNav.open(DetailData.artist(a));
    case 'album':
      final a = library.albums.where((x) => x.tracks.any((y) => y.path == t.path)).firstOrNull;
      if (a != null) desktopNav.open(DetailData.album(a));
    case 'genre':
      goToGenre(context, t);
    case 'folder':
      final f = library.folders.where((x) => x.path == t.folder).firstOrNull;
      if (f != null) desktopNav.open(DetailData.folder(f));
    case 'info':
      _infoDialog(context, t);
    case 'delete':
      deleteTrackFromDevice(context, t);
  }
}

void _infoDialog(BuildContext context, Track t) {
  final p = pal(context);
  final rows = trackInfoRows(t);
  showSmoothDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (20) : 0), side: BorderSide(color: p.lineStrong)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CoverArt(path: t.coverPath, seed: t.coverSeed, size: 72, radius: 12),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('INFORMACIÓN DEL ARCHIVO'), style: labelStyle(p)),
                  const SizedBox(height: 4),
                  MarqueeText(t.title,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.strong)),
                ]),
              ),
            ]),
            const SizedBox(height: 18),
            // Con muchas etiquetas, la lista se desplaza dentro de la ventana.
            Flexible(
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                      width: 140,
                      child: Text(r.$1, style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 13))),
                  Expanded(child: InfoValue(r.$2, color: p.text)),
                ]),
              ),
                ]),
              ),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: SoftButton(icon: Icons.check_rounded, label: tr('Cerrar'), onTap: () => Navigator.pop(ctx)),
            ),
          ]),
        ),
      ),
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  ÁLBUMES, ARTISTAS, CARPETAS
// ═══════════════════════════════════════════════════════════════════════════

class _AlbumsGrid extends StatelessWidget {
  const _AlbumsGrid({super.key});
  @override
  // Se redibuja SIEMPRE que cambia la biblioteca (aunque el widget sea "const").
  // Sin esto la lista quedaba congelada en lo que había al primer dibujo (p. ej. 40 canciones).
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge([library, viewPrefs]), builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    const v = 'v:albums';
    final list = viewAlbums(library.albums, v);
    final all = library.tracks;
    return _GridPage(
      header: Column(children: [
        _PageHeader(
            kind: tr('LIBRERÍA'),
            title: tr('Álbumes'),
            subtitle: _plural(list.length, tr('álbum'), tr('álbumes')),
            tracks: all),
        _ViewToolbar.of(view: v, hint: tr('Buscar álbum por nombre'), sorts: albumSorts),
      ]),
      maxExtent: 220,
      aspect: 0.76,
      count: list.length,
      builder: (i) {
        final a = list[i];
        return _MediaCard(
          coverPath: a.coverPath,
          seed: a.tracks.first.coverSeed,
          title: a.name,
          subtitle: [a.artist, if (a.year != null) '${a.year}'].join('  •  '),
          onOpen: () => desktopNav.open(DetailData.album(a)),
          onPlay: () => audio.playTracks(a.tracks, 0, shuffle: false),
        );
      },
    );
  }
}

class _ArtistsGrid extends StatelessWidget {
  const _ArtistsGrid({super.key});
  @override
  // Se redibuja SIEMPRE que cambia la biblioteca (aunque el widget sea "const").
  // Sin esto la lista quedaba congelada en lo que había al primer dibujo (p. ej. 40 canciones).
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge([library, viewPrefs]), builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    const v = 'v:artists';
    final list = viewArtists(library.artists, v);
    return _GridPage(
      header: Column(children: [
        _PageHeader(
            kind: tr('LIBRERÍA'),
            title: tr('Artistas'),
            subtitle: _plural(list.length, tr('artista'), tr('artistas')),
            tracks: library.tracks),
        _ViewToolbar.of(view: v, hint: tr('Buscar artista por nombre'), sorts: artistSorts),
      ]),
      maxExtent: 200,
      aspect: 0.8,
      count: list.length,
      builder: (i) {
        final a = list[i];
        return _MediaCard(
          coverPath: a.tracks.firstWhere((t) => t.coverPath != null, orElse: () => a.tracks.first).coverPath,
          title: a.name,
          subtitle:
              '${_plural(a.albumCount, tr('álbum'), tr('álbumes'))}  •  ${_plural(a.tracks.length, tr('canción'), tr('canciones'))}',
          round: true,
          onOpen: () => desktopNav.open(DetailData.artist(a)),
          onPlay: () => audio.playTracks(DetailData.artist(a).tracks, 0, shuffle: false),
        );
      },
    );
  }
}

class _GenresGrid extends StatelessWidget {
  const _GenresGrid({super.key});
  // Se redibuja SIEMPRE que cambia la biblioteca.
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge([library, viewPrefs]), builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final list = library.genres;
    if (list.isEmpty) {
      final p = pal(context);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Text(tr('Tus canciones no tienen el género cargado en sus etiquetas.'),
              style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
        ),
      );
    }
    const v = 'v:genres';
    final shown = viewGenres(list, v);
    return _GridPage(
      header: Column(children: [
        _PageHeader(
            kind: tr('LIBRERÍA'), title: tr('Géneros'), subtitle: _plural(shown.length, tr('género'), tr('géneros')), tracks: const []),
        _ViewToolbar.of(view: v, hint: tr('Buscar género'), sorts: genreSorts),
      ]),
      maxExtent: 220,
      aspect: 0.8,
      count: shown.length,
      builder: (i) {
        final g = shown[i];
        return _MediaCard(
          coverPath: g.coverPath,
          title: g.name,
          subtitle: _plural(g.tracks.length, tr('canción'), tr('canciones')),
          onOpen: () => desktopNav.open(DetailData.genre(g)),
          onPlay: () => audio.playTracks(DetailData.genre(g).tracks, 0, shuffle: false),
        );
      },
    );
  }
}

class _GridPage extends StatefulWidget {
  const _GridPage({
    required this.header,
    required this.maxExtent,
    required this.aspect,
    required this.count,
    required this.builder,
  });
  final Widget header;
  final double maxExtent;
  final double aspect;
  final int count;
  final Widget Function(int) builder;
  @override
  State<_GridPage> createState() => _GridPageState();
}

class _GridPageState extends State<_GridPage> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _scroll,
      child: CustomScrollView(controller: _scroll, slivers: [
        SliverToBoxAdapter(child: widget.header),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: widget.maxExtent,
              mainAxisSpacing: 20,
              crossAxisSpacing: 20,
              childAspectRatio: widget.aspect,
            ),
            delegate: SliverChildBuilderDelegate((_, i) => widget.builder(i), childCount: widget.count),
          ),
        ),
      ]),
    );
  }
}

/// Tarjeta de álbum / artista: al pasar el mouse se eleva y aparece el botón ▶.
class _MediaCard extends StatelessWidget {
  const _MediaCard({
    required this.coverPath,
    required this.title,
    required this.subtitle,
    required this.onOpen,
    required this.onPlay,
    this.round = false,
    this.seed,
  });
  final String? seed;
  final String? coverPath;
  final String title;
  final String subtitle;
  final VoidCallback onOpen;
  final VoidCallback onPlay;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return _Hover(
      builder: (h) => GestureDetector(
        onTap: onOpen,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: h ? p.cardHover : p.card,
              borderRadius: BorderRadius.circular(kRedondeo ? (18) : 0),
              border: Border.all(color: h ? p.lineStrong : p.line),
              boxShadow: h
                  ? [BoxShadow(color: Colors.black.withValues(alpha: p.dark ? 0.4 : 0.1), blurRadius: 20, offset: const Offset(0, 8))]
                  : const [],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LayoutBuilder(builder: (_, c) {
                final s = c.maxWidth;
                return Stack(children: [
                  CoverArt(path: coverPath, seed: seed ?? title, size: s, radius: round ? s : 12),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      opacity: h ? 1 : 0,
                      child: AnimatedSlide(
                        duration: const Duration(milliseconds: 160),
                        offset: h ? Offset.zero : const Offset(0, 0.25),
                        child: Material(
                          color: Palette.accent,
                          shape: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
                          elevation: 6,
                          child: InkWell(
                            customBorder: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
                            onTap: onPlay,
                            child: SizedBox(
                              width: 46,
                              height: 46,
                              child: Icon(Icons.play_arrow_rounded, color: p.onAccent, size: 28),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]);
              }),
              const SizedBox(height: 12),
              MarqueeText(title,
                  active: h,
                  textAlign: round ? TextAlign.center : TextAlign.left,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: p.strong)),
              const SizedBox(height: 3),
              Text(subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _FoldersList extends StatefulWidget {
  const _FoldersList({super.key});
  @override
  State<_FoldersList> createState() => _FoldersListState();
}

class _FoldersListState extends State<_FoldersList> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  // Se redibuja SIEMPRE que cambia la biblioteca (aunque el widget sea "const").
  // Sin esto la lista quedaba congelada en lo que había al primer dibujo (p. ej. 40 canciones).
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge([library, viewPrefs]), builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final p = pal(context);
    const v = 'v:folders';
    final list = viewFolders(library.folders, v);
    return Scrollbar(
      controller: _scroll,
      child: CustomScrollView(controller: _scroll, slivers: [
        SliverToBoxAdapter(
          child: _PageHeader(
              kind: tr('LIBRERÍA'),
              title: tr('Carpetas'),
              subtitle: _plural(list.length, tr('carpeta'), tr('carpetas')),
              tracks: library.tracks),
        ),
        SliverToBoxAdapter(child: _ViewToolbar.of(view: v, hint: tr('Buscar carpeta'), sorts: folderSorts)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          sliver: SliverFixedExtentList(
            itemExtent: 66,
            delegate: SliverChildBuilderDelegate(
              (context, i) {
                final f = list[i];
                return _Hover(
                  builder: (h) => GestureDetector(
                    onTap: () => desktopNav.open(DetailData.folder(f)),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                            color: h ? p.chip : Colors.transparent, borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0)),
                        child: Row(children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration:
                                BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0)),
                            child: Icon(Icons.folder_rounded, color: p.accentInk),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(f.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: p.strong)),
                                const SizedBox(height: 2),
                                Text(f.path,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                          Text(_plural(f.tracks.length, tr('canción'), tr('canciones')),
                              style: TextStyle(fontSize: 12.5, color: p.faint, fontWeight: FontWeight.w700)),
                          const SizedBox(width: 8),
                          Icon(Icons.chevron_right_rounded, color: p.faint),
                        ]),
                      ),
                    ),
                  ),
                );
              },
              childCount: list.length,
            ),
          ),
        ),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  BARRA DE REPRODUCCIÓN
// ═══════════════════════════════════════════════════════════════════════════

class _PlayerBar extends StatelessWidget {
  const _PlayerBar();
  static final _swipe = TrackSwipe();
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ValueListenableBuilder<int>(
      valueListenable: audio.changes,
      builder: (context, _, __) {
        final t = audio.current;
        // Arrastrar la barra hacia arriba con el mouse abre el reproductor
        // grande (y arrastrarlo hacia abajo lo vuelve a cerrar).
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragEnd: (d) {
            if (t != null && (d.primaryVelocity ?? 0) < -250) openNowPlaying(context);
          },
          // (Nube, estilo Apple Music: barra del reproductor clarita, pegada abajo, con una línea finita)
          child: Container(
          height: 88,
          decoration: barraApple(p, arriba: true),
          // (Nube, «Metro»: la carátula pegada al borde izquierdo, de alto completo)
          padding: const EdgeInsets.only(right: 20),
          child: Row(children: [
            // ── Izquierda: lo que suena
            Expanded(
              flex: 3,
              child: t == null
                  ? Padding(
                      padding: const EdgeInsets.only(left: 20),
                      child: Text(tr('Elegí una canción para empezar  •  Espacio reproduce todo'),
                          style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 13)))
                  : Row(children: [
                      // TODA la zona (carátula, título, hasta el corazón) abre el
                      // reproductor grande con un clic; antes sólo la carátula.
                      // El artista y el álbum, en cambio, llevan a su página.
                      Expanded(
                        child: _Hover(
                          builder: (h) => GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => openNowPlaying(context),
                            // Arrastrar a los costados con el mouse cambia de
                            // canción, pero sólo con un recorrido de verdad: un
                            // clic que se mueve un poquito sigue siendo un clic
                            // (antes podía volver a empezar la canción).
                            onHorizontalDragStart: _swipe.start,
                            onHorizontalDragUpdate: _swipe.update,
                            onHorizontalDragEnd: (d) {
                              final click = _swipe.end(d, next: audio.skipToNext, previous: audio.skipToPrevious);
                              if (click) openNowPlaying(context);
                            },
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: EdgeInsets.zero,
                                decoration: BoxDecoration(
                                  color: h ? p.chip : Colors.transparent,
                                  borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0),
                                ),
                                child: Row(children: [
                                  Stack(children: [
                                    Hero(
                                        tag: 'cover',
                                        child: CoverArt(path: t.coverPath, seed: t.coverSeed, size: 87, radius: 10)),
                                    if (h)
                                      Container(
                                        width: 87,
                                        height: 87,
                                        decoration: BoxDecoration(
                                            color: const Color(0x88000000), borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0)),
                                        child: const Icon(Icons.open_in_full_rounded, color: Colors.white, size: 22),
                                      ),
                                  ]),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        MarqueeText(t.title,
                                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: p.strong)),
                                        const SizedBox(height: 3),
                                        Row(children: [
                                          Flexible(
                                            child: _LinkText(t.artist,
                                                fill: false, onTap: () => goToArtist(context, t)),
                                          ),
                                          Text('  ·  ', style: TextStyle(color: p.faint, fontSize: 13)),
                                          Flexible(
                                            child: _LinkText(t.album,
                                                fill: false, onTap: () => goToAlbum(context, t)),
                                          ),
                                        ]),
                                        const SizedBox(height: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: p.accentSoft,
                                            borderRadius: BorderRadius.circular(kRedondeo ? (5) : 0),
                                          ),
                                          child: Text(t.format,
                                              style: TextStyle(
                                                  fontSize: 10, fontWeight: FontWeight.w800, color: p.accentInk)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ]),
                              ),
                            ),
                          ),
                        ),
                      ),
                      FavButton(track: t, size: 21),
                    ]),
            ),
            // ── Centro: controles y progreso
            Expanded(
              flex: 4,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      ToggleIconButton(
                        icon: Icons.shuffle_rounded,
                        active: audio.shuffleOn,
                        diameter: 34,
                        iconSize: 19,
                        tooltip: audio.shuffleOn ? tr('Aleatorio: activado') : tr('Aleatorio: desactivado'),
                        onTap: audio.toggleShuffle,
                      ),
                      const SizedBox(width: 10),
                      _BarIcon(
                          icon: Icons.skip_previous_rounded,
                          size: 28,
                          tooltip: tr('Anterior  (Ctrl+←)'),
                          onTap: audio.skipToPrevious),
                      const SizedBox(width: 12),
                      StreamBuilder<bool>(
                        stream: audio.player.stream.playing,
                        builder: (context, snap) {
                          final playing = snap.data ?? audio.isPlaying;
                          // (Nube, «Metro»: botón cuadrado macizo del color de la carátula)
                          return ListenableBuilder(listenable: accentCtl, builder: (context, _) => Tooltip(
                            message: playing ? tr('Pausa  (Espacio)') : tr('Reproducir  (Espacio)'),
                            child: Material(
                              color: metroBloque(Palette.accent),
                              shape: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
                              child: InkWell(
                                customBorder: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
                                canRequestFocus: false,
                                onTap: () {
                                  if (audio.current == null && library.tracks.isNotEmpty) {
                                    audio.playTracks(library.tracks, 0);
                                  } else {
                                    audio.playPause();
                                  }
                                },
                                child: SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: PlayPauseIcon(playing: playing, size: 28, color: Colors.white),
                                ),
                              ),
                            ),
                          ));
                        },
                      ),
                      const SizedBox(width: 12),
                      _BarIcon(
                          icon: Icons.skip_next_rounded, size: 28, tooltip: tr('Siguiente  (Ctrl+→)'), onTap: audio.skipToNext),
                      const SizedBox(width: 10),
                      ToggleIconButton(
                        icon: audio.repeatMode == 2 ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                        active: audio.repeatMode != 0,
                        diameter: 34,
                        iconSize: 19,
                        tooltip: [tr('Repetir: no'), tr('Repetir: toda la cola'), tr('Repetir: esta canción')][audio.repeatMode],
                        onTap: audio.cycleRepeat,
                      ),
                    ]),
                    const SizedBox(height: 4),
                    const SeekBar(compact: true),
                  ]),
                ),
              ),
            ),
            // ── Derecha: cola y volumen
            Expanded(
              flex: 3,
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                // Temporizador: sólo se ve mientras está andando (no es un
                // ícono fijo más en esta fila).
                const SleepIndicator(),
                ListenableBuilder(
                  listenable: audioFx,
                  builder: (_, __) => _BarIcon(
                    icon: Icons.equalizer_rounded,
                    active: audioFx.eqOn || audioFx.speed != 1.0 || audioFx.replayGain != 'no',
                    tooltip: tr('Ecualizador y sonido  (Ctrl+E)'),
                    onTap: () => showEqualizer(context),
                  ),
                ),
                ListenableBuilder(
                  listenable: desktopNav,
                  builder: (_, __) => _BarIcon(
                    icon: Icons.lyrics_outlined,
                    active: desktopNav.panel == SidePanel.lyrics,
                    tooltip: tr('Letra  (Ctrl+L)'),
                    onTap: desktopNav.toggleLyrics,
                  ),
                ),
                ListenableBuilder(
                  listenable: desktopNav,
                  builder: (_, __) => _BarIcon(
                    icon: Icons.queue_music_rounded,
                    active: desktopNav.queueOpen,
                    tooltip: tr('Cola de reproducción  (Ctrl+Q)'),
                    onTap: desktopNav.toggleQueue,
                  ),
                ),
                const SizedBox(width: 8),
                _BarIcon(
                  icon: audio.muted
                      ? Icons.volume_off_rounded
                      : (audio.volume < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded),
                  tooltip: audio.muted
                      ? trf('Silenciado: tocá para volver al {0} %', [audio.level > 0 ? audio.level.round() : 100])
                      : trf('Volumen {0} %  (tocá para silenciar · Ctrl+↑ / Ctrl+↓)', [audio.volume.round()]),
                  onTap: audio.toggleMute,
                ),
                SizedBox(
                  width: 130,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                    ),
                    child: Slider(value: audio.volume, max: 100, onChanged: audio.setVolume),
                  ),
                ),
              ]),
            ),
          ]),
        ),
        );
      },
    );
  }
}

class _BarIcon extends StatelessWidget {
  const _BarIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.size = 21,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final double size;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Tooltip(
      message: tooltip,
      child: _Hover(
        builder: (h) => GestureDetector(
          onTap: onTap,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Container(
              width: size + 16,
              height: size + 16,
              // Prendido (p. ej. la cola abierta): círculo relleno, como los
              // demás botones que se prenden (ToggleIconButton).
              decoration: BoxDecoration(
                color: active ? toggleColors(p).$1 : (h ? p.chip : Colors.transparent),
                shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle),
              ),
              child: Center(
                child: AppIcon(icon, size: size, color: active ? toggleColors(p).$2 : (h ? p.strong : p.muted)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  PANEL DE COLA
// ═══════════════════════════════════════════════════════════════════════════

class _QueuePanel extends StatelessWidget {
  const _QueuePanel({super.key});
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Container(
      decoration: barraApple(p, izquierda: true, fondo: p.bg),
      // Mismo diseño que la cola del reproductor grande (queue_view.dart).
      child: QueueView(onClose: desktopNav.toggleQueue, closeTooltip: tr('Cerrar  (Ctrl+Q)')),
    );
  }
}

class _LyricsPanel extends StatelessWidget {
  const _LyricsPanel({super.key});
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Container(
      decoration: barraApple(p, izquierda: true, fondo: p.bg),
      child: ValueListenableBuilder<int>(
        valueListenable: audio.changes,
        builder: (context, _, __) {
          final t = audio.current;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 10, 4),
              child: Row(children: [
                Expanded(
                  child: Text(tr('Letra'),
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: p.strong)),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: p.muted),
                  tooltip: tr('Cerrar  (Ctrl+L)'),
                  onPressed: desktopNav.toggleLyrics,
                ),
              ]),
            ),
            if (t != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Text('${t.title}  •  ${t.artist}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w600)),
              ),
            Expanded(
              child: t == null
                  ? Center(child: Text(tr('Nada sonando'), style: TextStyle(color: p.muted)))
                  : LyricsView(track: t),
            ),
          ]);
        },
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  AUXILIAR: detecta el mouse encima (hover) sin repetir código en cada widget
// ═══════════════════════════════════════════════════════════════════════════

class _Hover extends StatefulWidget {
  const _Hover({required this.builder});
  final Widget Function(bool hover) builder;
  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: widget.builder(_h),
      );
}
