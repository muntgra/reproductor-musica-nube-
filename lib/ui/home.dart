// PANTALLA PRINCIPAL (celular, o PC con la ventana angosta)
//
// Estructura:
//   ┌ Arriba: buscador (abre la búsqueda) + engranaje de ajustes
//   ├ Contenido de la pestaña principal:
//   │   · Inicio     → home_dashboard.dart (mezcla del día, accesos, filas)
//   │   · Librería   → sub-pestañas que se deslizan: Canciones ·
//   │                  Álbumes · Artistas · Géneros · Carpetas (recuerda la última)
//   │   · Playlists  → automáticas en tarjetas de color + las propias
//   ├ Barrita del reproductor (se arrastra hacia arriba: reproductor completo)
//   └ Barra de pestañas: Inicio · Librería · Playlists
// Al abrir la app desde cero siempre arranca en Inicio. "Atrás" desde otra
// pestaña vuelve a Inicio.

import 'dart:io';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../i18n.dart';
import '../core.dart';
import '../models/track.dart';
import '../services/cover_colors.dart';
import '../services/library.dart';
import 'actions.dart';
import 'collection.dart';
import 'color_sort.dart';
import 'desktop.dart';
import 'home_dashboard.dart';
import 'now_playing.dart';
import 'add_music.dart';
import 'player_host.dart';
import 'search.dart';
import 'settings_sheet.dart';
import 'theme.dart';
import 'view_prefs.dart';
import 'widgets.dart';
import 'year_summary_view.dart';
import 'section_icons.dart';
import '../services/pc_link.dart';
import 'pc_view.dart';
import 'nube_style.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Pestañas principales del celular (barra de abajo).
List<(IconData, String)> get _mainTabs => [
  (Icons.home_rounded, tr('Inicio')),
  (Icons.library_music_rounded, tr('Librería')),
  (Icons.queue_music_rounded, tr('Playlists')),
];

class _HomeScreenState extends State<HomeScreen> {
  // TODO EL CELULAR ES UNA SOLA TIRA QUE SE DESLIZA CON EL DEDO:
  //   0 Inicio · 1 Canciones · 2 Álbumes · 3 Artistas · 4 Géneros · 5 Carpetas · 6 Playlists
  // Las páginas 1–5 forman "Librería". Deslizando se pasa de una a la otra
  // de corrido (desde Carpetas, un deslizamiento más lleva a Playlists; desde
  // Canciones, hacia atrás, a Inicio). La barra de abajo y la tira de íconos
  // de Librería siguen al dedo.
  // Al abrir la app desde cero SIEMPRE arranca en Inicio; tocar "Librería"
  // abre la sub-pestaña en la que se dejó (se guarda en los ajustes).
  final _pages = PageController();
  final _host = GlobalKey<PlayerHostState>();
  int _main = 0;

  static int _mainOf(double page) => page < 0.5 ? 0 : (page > 5.5 ? 2 : 1);

  @override
  void initState() {
    super.initState();
    // Resumen del año (diciembre / principios de enero): el aviso sale una
    // sola vez, unos segundos después de abrir (cuando ya pasó la intro).
    Future<void>.delayed(const Duration(milliseconds: 3200), () {
      if (mounted) maybeShowYearSummaryTeaser(context);
    });
    _pages.addListener(() {
      final m = _mainOf(_pages.page ?? 0);
      if (m != _main) setState(() => _main = m);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Navegación por botón en curso: las páginas por las que se PASA no
  /// cuentan como "la sub-pestaña donde quedé" (antes, ir de Inicio a
  /// Playlists dejaba guardada Géneros, que estaba en el camino).
  bool _auto = false;

  Future<void> _go(int page) async {
    if (!_pages.hasClients) return;
    final from = (_pages.page ?? 0).round();
    _auto = true;
    try {
      // Saltos largos (Inicio ↔ Playlists): directo, sin pasar por todas las páginas.
      if ((page - from).abs() > 2) {
        _pages.jumpToPage(page > from ? page - 1 : page + 1);
      }
      await _pages.animateToPage(page, duration: const Duration(milliseconds: 340), curve: kAnimCurve);
    } finally {
      _auto = false;
    }
    if (page >= 1 && page <= 5) settings.libraryTab = page - 1;
  }

  void _goMain(int i) => _go(switch (i) {
        0 => 0,
        2 => 6,
        _ => 1 + settings.libraryTab.clamp(0, _libTabs.length - 1),
      });

  @override
  Widget build(BuildContext context) {
    // En PC con ventana ancha se usa la interfaz de escritorio (desktop.dart).
    // Si la ventana se achica, vuelve sola al diseño de celular de abajo.
    final desktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    if (desktop && MediaQuery.sizeOf(context).width >= 860) return const DesktopShell();
    final p = pal(context);
    return PopScope(
      // "Atrás" fuera de Inicio vuelve a Inicio (y recién ahí sale de la app).
      // Con el reproductor grande abierto, "atrás" sólo lo achica.
      canPop: _main == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || (_host.currentState?.isOpen ?? false)) return;
        _go(0);
      },
      child: Scaffold(
        backgroundColor: p.bg,
        // Panel de ajustes: logo, engranaje o arrastrar desde el borde derecho.
        endDrawer: const SettingsDrawer(),
        drawerEdgeDragWidth: kSettingsEdgeDrag,
        // CADA LISTA CON SU PROPIO CONTROL DE DESPLAZAMIENTO. En el celular
        // Flutter les da a todas las listas verticales de un Scaffold el MISMO
        // controlador (el «principal»), y acá hay varias vivas a la vez (las
        // páginas vecinas del deslizamiento, el reproductor grande con la
        // letra y la cola). Con un controlador compartido por varias listas,
        // la barrita de la derecha se veía pero no se podía agarrar y el
        // botón «ir abajo/arriba» no hacía nada (no sabían a cuál mover). En
        // la PC no pasaba porque allá Flutter no comparte el controlador.
        body: PrimaryScrollController.none(
          child: Stack(children: [
          // (Nube: el cielo de fondo; todo lo demás flota encima)
          const Positioned.fill(child: CieloFondo()),
          SettingsEdge(
          // PlayerHost agrega abajo la barrita del reproductor (que se arrastra
          // hacia arriba para abrir el reproductor) y, debajo, las pestañas.
          child: PlayerHost(
            key: _host,
            bottom: _BottomNav(index: _main, onTap: _goMain),
            child: SafeArea(
              bottom: false,
              child: ListenableBuilder(
                listenable: library,
                builder: (context, _) => Column(children: [
                  const _TopBar(),
                  const AvisoPc(), // (Nube: la PC no responde)
                  if (library.state == LibraryState.needsPermission)
                    const Expanded(child: _PermissionView())
                  else ...[
                    if (library.scanning) const _ScanBar(),
                    if (library.tracks.isEmpty)
                      Expanded(child: _EmptyView(scanning: library.scanning))
                    else ...[
                      // La tira de íconos de Librería va ENCIMA de las páginas (no
                      // empuja nada): las de Librería dejan su lugar arriba y la
                      // tira entra/sale sólo con fundido y desplazamiento. Antes
                      // cambiaba de alto al deslizar y toda la pantalla se
                      // "achicaba y agrandaba" (y se recalculaba en cada cuadro).
                      Expanded(
                        child: Stack(children: [
                          Positioned.fill(
                            child: PageView(
                              controller: _pages,
                              // Arma de antemano la página vecina: el deslizamiento arranca fluido.
                              allowImplicitScrolling: true,
                              // También con el mouse (PC con la ventana angosta).
                              scrollBehavior: ScrollConfiguration.of(context)
                                  .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
                              onPageChanged: (i) {
                                if (!_auto && i >= 1 && i <= 5) settings.libraryTab = i - 1;
                              },
                              children: const [
                                _Page(key: PageStorageKey('p-inicio'), child: HomeDashboard()),
                                _LibPage(key: PageStorageKey('p-canciones'), child: _SongsView()),
                                _LibPage(key: PageStorageKey('p-albumes'), child: _AlbumsView()),
                                _LibPage(key: PageStorageKey('p-artistas'), child: _ArtistsView()),
                                _LibPage(key: PageStorageKey('p-generos'), child: _GenresView()),
                                _LibPage(key: PageStorageKey('p-carpetas'), child: _FoldersView()),
                                _Page(key: PageStorageKey('p-playlists'), child: _PlaylistsView()),
                              ],
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            top: 0,
                            child: _LibStrip(pages: _pages, onTap: (i) => _go(i + 1)),
                          ),
                        ]),
                      ),
                    ],
                  ],
                ]),
              ),
            ),
          ),
          ),
          ]),
        ),
      ),
    );
  }
}

// ── BARRA DE ARRIBA: LOGO + BUSCAR + AJUSTES ───────────────────────────────

class _TopBar extends StatelessWidget {
  const _TopBar();
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
      child: MaxWidth(
        width: 1100,
        child: Row(children: [
          // El logo siempre a la vista (toma el color de lo que suena);
          // tocarlo abre los ajustes.
          AppLogo(size: 42, onTap: () => openSettings(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Material(
              color: p.dark ? const Color(0x99172033) : const Color(0xCCFFFFFF),
              shape: StadiumBorder(side: BorderSide(color: p.lineStrong)),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => Navigator.of(context).push(fadeRoute(const SearchScreen())),
                child: SizedBox(
                  height: 46,
                  child: Row(children: [
                    const SizedBox(width: 16),
                    Icon(Icons.search_rounded, size: 21, color: p.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(tr('Buscar en tu música'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14.5, color: p.muted, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          // (Nube: la PC conectada, con su punto de estado)
          EstadoNube(compacto: true, onTap: () => openSettings(context)),
          IconButton(
            tooltip: tr('Ajustes'),
            icon: Icon(Icons.settings_rounded, size: 25, color: p.text),
            onPressed: () => openSettings(context),
          ),
        ]),
      ),
    );
  }
}

// ── BARRA DE PESTAÑAS DE ABAJO ─────────────────────────────────────────────

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    // (Nube: las pestañas flotan abajo en una barra de vidrio redondeada)
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 4, 12, 10 + MediaQuery.paddingOf(context).bottom),
      child: Container(
      decoration: vidrio(p, radio: 26, fuerte: true),
      child: SizedBox(
        height: 64,
        child: Row(children: [
          for (var i = 0; i < _mainTabs.length; i++)
            Expanded(child: _NavItem(icon: _mainTabs[i].$1, label: _mainTabs[i].$2, selected: i == index, onTap: () => onTap(i))),
        ]),
      ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return InkWell(
      onTap: onTap,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        // Píldora de color detrás del ícono de la pestaña activa.
        AnimatedContainer(
          duration: kAnim,
          curve: kAnimCurve,
          width: selected ? 60 : 44,
          height: 32,
          // (Nube: la pestaña elegida brilla con el color de lo que suena)
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(colors: [Palette.accent.withValues(alpha: p.dark ? 0.32 : 0.22), Palette.accent.withValues(alpha: p.dark ? 0.12 : 0.08)])
                : null,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected ? [BoxShadow(color: Palette.accent.withValues(alpha: 0.25), blurRadius: 14, spreadRadius: -4)] : null,
          ),
          alignment: Alignment.center,
          child: NavIcon(icon: icon, active: selected, size: 24, color: selected ? p.accentInk : p.faint),
        ),
        const SizedBox(height: 4),
        AnimatedDefaultTextStyle(
          duration: kAnimFast,
          style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? p.accentInk : p.faint),
          child: Text(label),
        ),
      ]),
    );
  }
}

/// Página de Librería: deja arriba el lugar de la tira de íconos.
class _LibPage extends StatelessWidget {
  const _LibPage({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: _LibStrip.height), child: _Page(child: child));
}

class _Page extends StatefulWidget {
  const _Page({super.key, required this.child});
  final Widget child;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  // RENDIMIENTO: las pestañas que no se ven NO quedan vivas (antes las 7
  // seguían armadas y se redibujaban con cada cambio). El lugar de cada lista
  // igual se recuerda (PageStorageKey en HomeScreen).
  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: Palette.accent,
      backgroundColor: pal(context).card,
      onRefresh: () async {
        if (!library.scanning) library.rescan();
        // La barra de progreso de arriba sigue mostrando el escaneo; el
        // circulito sólo confirma que el gesto se registró.
        await Future<void>.delayed(const Duration(milliseconds: 700));
      },
      child: widget.child,
    );
  }
}

// ── LIBRERÍA: TIRA DE ÍCONOS (Canciones · Álbumes · Artistas · Géneros · Carpetas)
//
// Siempre se ven los 5 íconos. El de la sub-pestaña actual se "abre" y
// muestra su nombre; al deslizar, el anterior se cierra y el siguiente se
// abre SIGUIENDO AL DEDO (el ancho depende de la posición exacta de la
// página, no de un salto). Fuera de Librería (Inicio, Playlists) la tira se
// achica hasta desaparecer, también en forma continua.

List<(IconData, String)> get _libTabs => [
  (Icons.music_note_rounded, tr('Canciones')),
  (Icons.album_rounded, tr('Álbumes')),
  (Icons.mic_external_on_rounded, tr('Artistas')),
  (Icons.style_rounded, tr('Géneros')),
  (Icons.folder_rounded, tr('Carpetas')),
];

double _measure(String text, TextStyle style, TextScaler scaler) {
  final tp = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
    ..layout();
  final w = tp.width;
  tp.dispose();
  return w;
}

class _LibStrip extends StatelessWidget {
  const _LibStrip({required this.pages, required this.onTap});
  final PageController pages;
  final ValueChanged<int> onTap;

  static const height = 62.0;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    // Estilo COMPLETO y fijo (sin heredar espaciado de letras ni nada del
    // tema): así lo que se mide es exactamente lo que se dibuja. Antes el
    // texto heredaba otro espaciado, quedaba unos píxeles más ancho que lo
    // medido y se cortaba la última letra ("Álbume|s").
    final style = TextStyle(
        fontFamily: 'Inter',
        fontSize: 14,
        fontWeight: FontWeight.w800,
        letterSpacing: 0,
        height: 1.15,
        color: p.onAccent,
        decoration: TextDecoration.none);
    // Respeta la letra grande del celular, pero con un tope para que las
    // cinco secciones siempre entren en la tira.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.25);
    // Ancho de cada nombre: sólo sirve para repartir el lugar entre las
    // secciones; la píldora toma su ancho del contenido real.
    final labelW = [
      for (final t in _libTabs) _measure(t.$2, style, scaler),
    ];
    return AnimatedBuilder(
      animation: pages,
      builder: (context, _) {
        final page = pages.hasClients && pages.positions.length == 1 ? (pages.page ?? 0) : pages.initialPage.toDouble();
        // 0 fuera de Librería, 1 dentro (continuo entre Inicio↔Canciones y Géneros↔Playlists).
        final vis = page < 1 ? page.clamp(0.0, 1.0) : (page > 5 ? (6 - page).clamp(0.0, 1.0) : 1.0);
        if (vis <= 0.001) return const SizedBox.shrink();
        final sel = (page - 1).round().clamp(0, 4);
        // Sólo se mueve y se desvanece: NO cambia de alto (no empuja la pantalla).
        return IgnorePointer(
          ignoring: vis < 0.6,
          child: Transform.translate(
            offset: Offset(0, -12 * (1 - vis)),
            child: SizedBox(
              height: height,
              child: Opacity(
                opacity: vis,
                // Más aire: la píldora ya no queda pegada a los bordes de la
                // pantalla ni el texto a los bordes de la píldora.
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  child: Container(
                    decoration: vidrio(p, radio: 999, fuerte: true, sombra: false),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                    child: Row(children: [
                      for (var i = 0; i < _libTabs.length; i++) ...[
                        // Cuánto está "abierta" esta píldora (0 = sólo ícono, 1 = ícono + nombre).
                        Builder(builder: (_) {
                          final open = Curves.easeInOut.transform((1 - (page - 1 - i).abs()).clamp(0.0, 1.0));
                          final w = 44 + (labelW[i] + 22) * open;
                          return Expanded(
                            // Cada lugar mide lo que necesita su píldora (el sobrante se reparte).
                            flex: (w * 10).round(),
                            child: Semantics(
                              button: true,
                              selected: i == sel,
                              label: _libTabs[i].$2,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => onTap(i),
                                // La píldora se dibuja con su ancho natural aunque el
                                // lugar calculado sea un poco menor: nunca se aprieta
                                // ni se corta el nombre.
                                child: OverflowBox(
                                  minWidth: 0,
                                  maxWidth: double.infinity,
                                  child: Container(
                                    height: 38,
                                    // Margen interno: ícono y nombre lejos del borde
                                    // de la píldora (11 cerrada = círculo de 44).
                                    padding: EdgeInsets.symmetric(horizontal: 11 + 5 * open),
                                    decoration: BoxDecoration(
                                      color: Color.lerp(Colors.transparent, Palette.accent, open),
                                      borderRadius: BorderRadius.circular(999),
                                      boxShadow: open > 0.5
                                          ? [
                                              BoxShadow(
                                                  color: Palette.accent.withValues(alpha: 0.35 * open),
                                                  blurRadius: 10,
                                                  offset: const Offset(0, 3))
                                            ]
                                          : const [],
                                    ),
                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                      NavIcon(
                                        icon: _libTabs[i].$1,
                                        active: i == sel && vis > 0.5,
                                        size: 22,
                                        color: Color.lerp(p.muted, p.onAccent, open)!,
                                      ),
                                      if (open > 0.02) ...[
                                        SizedBox(width: 8 * open),
                                        // El nombre se "despliega" (widthFactor) desde su
                                        // ancho REAL: abierta del todo se ve completo.
                                        ClipRect(
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            widthFactor: open,
                                            child: Opacity(
                                              opacity: open,
                                              child: Text(_libTabs[i].$2,
                                                  maxLines: 1,
                                                  softWrap: false,
                                                  textScaler: scaler,
                                                  style: style),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScanBar extends StatelessWidget {
  const _ScanBar();
  @override
  // Se redibuja SIEMPRE que cambia la biblioteca (aunque el widget sea "const").
  // Sin esto la lista quedaba congelada en lo que había al primer dibujo (p. ej. 40 canciones).
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: library, builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final p = pal(context);
    final total = library.scanTotal;
    final v = total == 0 ? null : library.scanDone / total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Row(children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
                value: v, minHeight: 3, color: Palette.accent, backgroundColor: p.lineStrong),
          ),
        ),
        const SizedBox(width: 10),
        Text(total == 0 ? tr('Buscando música…') : trf('Leyendo {0} de {1}', [library.scanDone, total]),
            style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

// ── ESTADOS ESPECIALES ─────────────────────────────────────────────────────

class _PermissionView extends StatelessWidget {
  const _PermissionView();
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return MaxWidth(
      width: 520,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(20),
              border: Border(
                left: BorderSide(color: Palette.accent, width: 6),
                top: BorderSide(color: p.line),
                right: BorderSide(color: p.line),
                bottom: BorderSide(color: p.line),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('PRIMER PASO'), style: labelStyle(p)),
                const SizedBox(height: 8),
                Text(tr('Conectá tu PC'),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.strong, letterSpacing: -0.3)),
                const SizedBox(height: 10),
                Text(
                  tr('Escuchá en este celular la música de tu PC, sin copiar nada al teléfono: en la PC abrí Música JB Nube → Ajustes → «Conectar un celular» y escaneá el QR.\n\n¿Preferís la música guardada en este celular? Usá el último botón (Android pide «Acceso a todos los archivos»).'),
                  style: TextStyle(fontSize: 14, height: 1.5, color: p.muted, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 18),
                // (Música JB Nube: lo principal es la música de la PC)
                PrimaryButton(
                  icon: Icons.qr_code_scanner_rounded,
                  label: tr('Escanear el QR de mi PC'),
                  onTap: () => escanearYConectar(context),
                ),
                const SizedBox(height: 10),
                SoftButton(
                  icon: Icons.wifi_find_rounded,
                  label: tr('Buscar mi PC (con el código)'),
                  onTap: () => buscarYConectar(context),
                ),
                const SizedBox(height: 10),
                SoftButton(
                  icon: Icons.folder_open_rounded,
                  label: tr('Usar la música de este celular'),
                  onTap: () => library.requestPermission(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.scanning});
  final bool scanning;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(scanning ? Icons.manage_search_rounded : Icons.library_music_outlined, size: 40, color: p.faint),
          const SizedBox(height: 12),
          Text(scanning ? tr('Buscando tu música…') : tr('No se encontraron canciones'),
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: p.text)),
          if (!scanning) ...[
            const SizedBox(height: 6),
            // iPhone: no hay carpetas para elegir; la música se copia a la de la app.
            Text(
                conexionPc.usando
                    ? tr('La PC todavía no mandó su música (o no tiene canciones). Revisá que esté prendida, con la app abierta y compartiendo.')
                    : Platform.isIOS
                    ? tr('Copiá canciones a Archivos → En mi iPhone → Música JB, o importalas desde Ajustes.')
                    : tr('Agregá una carpeta entera o algunas canciones sueltas.'),
                textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontWeight: FontWeight.w500)),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
              // Una o varias canciones sueltas, sin agregar su carpeta entera.
              if (conexionPc.usando)
                SoftButton(icon: Icons.sync_rounded, label: tr('Traer de la PC'), onTap: () => conexionPc.sincronizar(forzar: true))
              else ...[
                if (Platform.isAndroid && !conexionPc.conectado)
                  SoftButton(icon: Icons.qr_code_scanner_rounded, label: tr('Escanear el QR de mi PC'), onTap: () => escanearYConectar(context)),
                if (!Platform.isIOS)
                  SoftButton(icon: Icons.add_rounded, label: tr('Agregar música…'), onTap: () => openAddMusic(context)),
              ],
              SoftButton(icon: Icons.tune_rounded, label: tr('Ajustes'), onTap: () => showSettingsSheet(context)),
            ]),
          ],
        ]),
      ),
    );
  }
}

// ── LIBRERÍA › CANCIONES ───────────────────────────────────────────────────

class _SongsView extends StatelessWidget {
  const _SongsView();
  static const _v = 'm:songs';

  /// Con orden "Agregadas recientemente", la lista se separa por fecha: Hoy,
  /// Ayer, Esta semana, Este mes, Este año y luego por año (2025, 2024…).
  static String _dateGroup(int ms, DateTime now) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return tr('HOY');
    if (diff == 1) return tr('AYER');
    if (diff < 7) return tr('ESTA SEMANA');
    if (d.year == now.year && d.month == now.month) return tr('ESTE MES');
    if (d.year == now.year) return tr('ESTE AÑO');
    return '${d.year}';
  }

  @override
  // Se redibuja SIEMPRE que cambia la biblioteca o el orden.
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge([library, viewPrefs]), builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final p = pal(context);
    // El orden es el mismo sistema que Álbumes, Artistas, etc. (view_prefs.dart).
    final list = viewSongs(library.tracks, _v);
    final byDate = viewPrefs.sortOf(_v, 'title') == 'added' && viewPrefs.descOf(_v, def: true);
    // Elementos de la lista: String = título de grupo de fecha, int = índice de canción.
    final items = <Object>[];
    if (byDate) {
      final now = DateTime.now();
      String? last;
      for (var i = 0; i < list.length; i++) {
        final g = _dateGroup(list[i].modified, now);
        if (g != last) {
          items.add(g);
          last = g;
        }
        items.add(i);
      }
    } else {
      for (var i = 0; i < list.length; i++) {
        items.add(i);
      }
    }
    return MaxWidth(
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _MobileTools(
              view: _v,
              count: _n(list.length, tr('canción'), tr('canciones')),
              hint: tr('Filtrar por título'),
              sorts: songSorts,
              // Reproducir a la izquierda y Aleatorio a la DERECHA (bajo el pulgar
              // derecho, el que más se usa), igual que en álbumes, artistas y listas.
              actions: Row(children: [
                Expanded(
                  child: _WideButton(
                    icon: Icons.play_arrow_rounded,
                    label: tr('Reproducir'),
                    filled: true,
                    onTap: list.isEmpty ? null : () => audio.playTracks(list, 0, shuffle: false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _WideButton(
                    icon: Icons.shuffle_rounded,
                    label: tr('Aleatorio'),
                    onTap: list.isEmpty ? null : () => audio.playTracks(list, Random().nextInt(list.length), shuffle: true),
                  ),
                ),
              ]),
            ),
          ),
          SliverVariedExtentList.builder(
            itemCount: items.length,
            itemExtentBuilder: (i, _) => i < items.length && items[i] is String ? 40 : 64,
            itemBuilder: (context, i) {
              final it = items[i];
              if (it is String) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                  child: Row(children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Text(it, style: labelStyle(p).copyWith(color: p.accentInk)),
                    const SizedBox(width: 10),
                    Expanded(child: Divider(color: p.line, height: 1)),
                  ]),
                );
              }
              final idx = it as int;
              return TrackTile(track: list[idx], onTap: () => audio.playTracks(list, idx));
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }
}

/// Botón ancho (Aleatorio / Reproducir) del encabezado de Canciones.
class _WideButton extends StatelessWidget {
  const _WideButton({required this.icon, required this.label, required this.onTap, this.filled = false});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final fg = filled ? p.onAccent : p.text;
    return Material(
      color: filled ? Palette.accent : p.chip,
      shape: StadiumBorder(side: BorderSide(color: filled ? Palette.accent : p.lineStrong)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            AppIcon(icon, size: 21, color: fg),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: fg)),
          ]),
        ),
      ),
    );
  }
}

// ── PLAYLISTS ──────────────────────────────────────────────────────────────
//
// Arriba, las playlists automáticas en tarjetas de color (Mezcla del día,
// Favoritas, Agregadas recientemente, Recientes, Más escuchadas); abajo, las
// tuyas, con "Crear nueva playlist" y un menú ⋮ en cada una.

class _PlaylistsView extends StatelessWidget {
  const _PlaylistsView();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([library, userData]),
        builder: (context, _) {
          final p = pal(context);
          final mine = userData.playlists;
          Widget auto(String title, List<Track> tracks, List<Color> colors, IconData icon, String kind, String sub) =>
              GradientTile(
                colors: colors,
                icon: icon,
                radius: 20,
                onTap: () => openTrackList(context, kind: kind, title: title, subtitle: sub, tracks: tracks),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        maxLines: 2,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 17, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                    const Spacer(),
                    Text('${tracks.length} ${tracks.length == 1 ? tr('canción') : tr('canciones')}',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ]),
                ),
              );
          const h = 112.0, gap = 12.0;
          return MaxWidth(
            child: ListView(padding: const EdgeInsets.only(bottom: 16), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 6, 12),
                child: Row(children: [
                  Expanded(
                    child: Text(trf('{0} playlists', [mine.length + 5]),
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: p.strong)),
                  ),
                  IconButton(
                    tooltip: tr('Crear nueva playlist'),
                    icon: Icon(Icons.add_rounded, size: 28, color: p.text),
                    onPressed: () => createListAndFill(context),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(children: [
                  SizedBox(
                    height: h * 2 + gap,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: MixCard(tracks: dailyMix())),
                      const SizedBox(width: gap),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(
                              child: auto(tr('Favoritas'), userData.favTracks(library), TileColors.favorites,
                                  Icons.favorite_rounded, tr('FAVORITAS'), tr('Las que marcaste con el corazón'))),
                          const SizedBox(height: gap),
                          Expanded(
                              child: auto(tr('Agregadas recientemente'), userData.recentlyAdded(library), TileColors.recentlyAdded,
                                  Icons.new_releases_outlined, tr('BIBLIOTECA'), tr('Lo último que entró a tu biblioteca'))),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(height: gap),
                  SizedBox(
                    height: h,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(
                          child: auto(tr('Recientes'), userData.recent(library), TileColors.recent, Icons.history_rounded,
                              tr('HISTORIAL'), tr('Lo último que escuchaste'))),
                      const SizedBox(width: gap),
                      Expanded(
                          child: auto(tr('Más escuchadas'), userData.mostPlayed(library), TileColors.mostPlayed,
                              Icons.trending_up_rounded, tr('HISTORIAL'), tr('Las que más veces sonaron'))),
                    ]),
                  ),
                ]),
              ),
              // Audios (notas de voz, WhatsApp, grabaciones): sólo si hay.
              if (library.audios.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, gap, 16, 0),
                  child: SizedBox(
                    height: 76,
                    child: GradientTile(
                      colors: const [Color(0xFF2E7D6B), Color(0xFF1B4D5C)],
                      icon: Icons.keyboard_voice_rounded,
                      radius: 20,
                      onTap: () => Navigator.of(context).push(slideRoute(const CollectionScreen.audios())),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(children: [
                          Expanded(
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(tr('Audios'),
                                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                              Text(
                                  trf('{0} · notas de voz, WhatsApp y grabaciones', [
                                    library.audios.length == 1 ? tr('1 audio') : trf('{0} audios', [library.audios.length])
                                  ]),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, fontWeight: FontWeight.w600)),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 26, 16, 8),
                child: Text(trf('Mis playlists ({0})', [mine.length]),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: p.muted)),
              ),
              SizedBox(
                height: 68,
                child: _RowTile(
                  leading: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.lineStrong)),
                    child: Icon(Icons.add_rounded, color: p.text, size: 26),
                  ),
                  title: tr('Crear nueva playlist'),
                  subtitle: tr('Ponele un nombre y elegí las canciones'),
                  palette: p,
                  trailing: const SizedBox.shrink(),
                  onTap: () => createListAndFill(context),
                ),
              ),
              for (final pl in mine)
                SizedBox(
                  height: 68,
                  child: _RowTile(
                    leading: CoverArt(
                      path: userData.playlistTracks(library, pl.id).where((t) => t.coverPath != null).firstOrNull?.coverPath,
                      seed: pl.name,
                      size: 48,
                      radius: 12,
                    ),
                    title: pl.name,
                    subtitle: '${pl.paths.length} ${pl.paths.length == 1 ? tr('canción') : tr('canciones')}',
                    palette: p,
                    trailing: _PlaylistMenu(id: pl.id),
                    onTap: () => Navigator.of(context).push(slideRoute(CollectionScreen(
                          kind: tr('PLAYLIST'),
                          title: pl.name,
                          subtitle: '',
                          coverPath: null,
                          tracks: const [],
                          playlistId: pl.id,
                        ))),
                  ),
                ),
            ]),
          );
        },
      );
}

/// Menú ⋮ de una playlist propia: reproducir, aleatorio, renombrar, eliminar.
class _PlaylistMenu extends StatelessWidget {
  const _PlaylistMenu({required this.id});
  final String id;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return PopupMenuButton<String>(
      tooltip: tr('Opciones'),
      icon: Icon(Icons.more_vert_rounded, color: p.muted),
      onSelected: (k) async {
        final tracks = userData.playlistTracks(library, id);
        switch (k) {
          case 'play':
            if (tracks.isNotEmpty) audio.playTracks(tracks, 0, shuffle: false);
          case 'shuffle':
            if (tracks.isNotEmpty) audio.playTracks(tracks, Random().nextInt(tracks.length), shuffle: true);
          case 'add':
            final pl = userData.playlist(id);
            if (pl != null) await pickSongsFor(context, pl.id);
          case 'rename':
            final n = await askName(context,
                title: tr('Renombrar playlist'), initial: userData.playlist(id)?.name ?? '', action: tr('Guardar'));
            if (n != null) userData.renamePlaylist(id, n);
          case 'delete':
            final ok = await confirm(context,
                title: trf('¿Eliminar “{0}”?', [userData.playlist(id)?.name]),
                message: tr('Se borra la playlist; las canciones siguen en tu biblioteca.'),
                action: tr('Eliminar'));
            if (ok) userData.deletePlaylist(id);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'play', child: Text(tr('Reproducir'))),
        PopupMenuItem(value: 'shuffle', child: Text(tr('Aleatorio'))),
        PopupMenuItem(value: 'add', child: Text(tr('Agregar canciones…'))),
        PopupMenuItem(value: 'rename', child: Text(tr('Renombrar'))),
        PopupMenuItem(value: 'delete', child: Text(tr('Eliminar'))),
      ],
    );
  }
}

// ── PESTAÑA: GÉNEROS ───────────────────────────────────────────────────────

class _GenresView extends StatelessWidget {
  const _GenresView();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([library, viewPrefs]),
        builder: (context, _) {
          final p = pal(context);
          const v = 'm:genres';
          final list = viewGenres(library.genres, v);
          if (library.genres.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(30),
                child: Text(tr('Tus canciones no tienen el género cargado en sus etiquetas.'),
                    textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
              ),
            );
          }
          return MaxWidth(
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: _MobileTools(view: v, count: _n(list.length, tr('género'), tr('géneros')), hint: tr('Buscar género'), sorts: genreSorts),
              ),
              SliverFixedExtentList(
                itemExtent: 68,
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final g = list[i];
                    return _RowTile(
                      leading: CoverArt(path: g.coverPath, seed: g.name, size: 48, radius: 12),
                      title: g.name,
                      subtitle: '${g.tracks.length} ${g.tracks.length == 1 ? tr('canción') : tr('canciones')}',
                      palette: p,
                      onTap: () => openGenre(context, g),
                    );
                  },
                  childCount: list.length,
                ),
              ),
            ]),
          );
        },
      );
}

// ── PESTAÑA: ÁLBUMES ───────────────────────────────────────────────────────

class _AlbumsView extends StatelessWidget {
  const _AlbumsView();
  @override
  // Se redibuja SIEMPRE que cambia la biblioteca (aunque el widget sea "const").
  // Sin esto la lista quedaba congelada en lo que había al primer dibujo (p. ej. 40 canciones).
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge([library, viewPrefs]), builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final p = pal(context);
    const v = 'm:albums';
    final list = viewAlbums(library.albums, v);
    return MaxWidth(
      width: 1100,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _MobileTools(
                view: v, count: _n(list.length, tr('álbum'), tr('álbumes')), hint: tr('Buscar álbum por nombre'), sorts: albumSorts),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 200,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.8,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) {
                  final a = list[i];
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => openAlbum(context, a),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: p.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LayoutBuilder(
                            builder: (_, c) => CoverArt(path: a.coverPath, seed: a.tracks.first.coverSeed, size: c.maxWidth, radius: 12),
                          ),
                          const SizedBox(height: 8),
                          Text(a.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: p.strong)),
                          const SizedBox(height: 1),
                          Text(a.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                  );
                },
                childCount: list.length,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── PESTAÑA: ARTISTAS ──────────────────────────────────────────────────────

class _ArtistsView extends StatelessWidget {
  const _ArtistsView();
  @override
  // Se redibuja SIEMPRE que cambia la biblioteca (aunque el widget sea "const").
  // Sin esto la lista quedaba congelada en lo que había al primer dibujo (p. ej. 40 canciones).
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge([library, viewPrefs]), builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final p = pal(context);
    const v = 'm:artists';
    final list = viewArtists(library.artists, v);
    return MaxWidth(
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: _MobileTools(
              view: v, count: _n(list.length, tr('artista'), tr('artistas')), hint: tr('Buscar artista por nombre'), sorts: artistSorts),
        ),
        SliverFixedExtentList(
          itemExtent: 68,
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              final a = list[i];
              final cover = a.tracks.firstWhere((t) => t.coverPath != null, orElse: () => a.tracks.first).coverPath;
              return _RowTile(
                leading: CoverArt(path: cover, seed: a.name, size: 48, radius: 24),
                title: a.name,
                subtitle:
                    '${a.albumCount} ${a.albumCount == 1 ? tr('álbum') : tr('álbumes')}  •  ${a.tracks.length} ${a.tracks.length == 1 ? tr('canción') : tr('canciones')}',
                palette: p,
                onTap: () => openArtist(context, a),
              );
            },
            childCount: list.length,
          ),
        ),
      ]),
    );
  }
}

// ── PESTAÑA: CARPETAS ──────────────────────────────────────────────────────

class _FoldersView extends StatelessWidget {
  const _FoldersView();
  @override
  // Se redibuja SIEMPRE que cambia la biblioteca (aunque el widget sea "const").
  // Sin esto la lista quedaba congelada en lo que había al primer dibujo (p. ej. 40 canciones).
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge([library, viewPrefs]), builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final p = pal(context);
    const v = 'm:folders';
    final list = viewFolders(library.folders, v);
    return MaxWidth(
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: _MobileTools(view: v, count: _n(list.length, tr('carpeta'), tr('carpetas')), hint: tr('Buscar carpeta'), sorts: folderSorts),
        ),
        SliverFixedExtentList(
          itemExtent: 68,
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              final f = list[i];
              return _RowTile(
                leading: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.folder_rounded, color: p.accentInk),
                ),
                title: f.name,
                subtitle: '${f.tracks.length} ${f.tracks.length == 1 ? tr('canción') : tr('canciones')}  •  ${f.path}',
                palette: p,
                onTap: () => openFolder(context, f),
              );
            },
            childCount: list.length,
          ),
        ),
      ]),
    );
  }
}

// ── CELULAR: ENCABEZADO, FILTRO Y ORDEN DE CADA SUB-PESTAÑA ────────────────
//
// Arriba de cada lista de la Librería: la cantidad ("3778 canciones"), un
// botón para filtrar esa lista y el botón de orden (abre un panel con todas
// las formas de ordenar y la dirección). Las reglas de orden son las
// compartidas de view_prefs.dart, así la PC y el celular ordenan igual, y
// "Agregadas recientemente" o "Color" están en todas las vistas.

/// Buscador que filtra SÓLO la pestaña actual.
class _FilterField extends StatefulWidget {
  const _FilterField({required this.view, required this.hint});
  final String view;
  final String hint;
  @override
  State<_FilterField> createState() => _FilterFieldState();
}

class _FilterFieldState extends State<_FilterField> {
  late final _ctl = TextEditingController(text: viewPrefs.filterOf(widget.view));
  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return SizedBox(
      height: 42,
      child: TextField(
        controller: _ctl,
        autofocus: viewPrefs.filterOf(widget.view).isEmpty,
        onChanged: (q) => setState(() => viewPrefs.setFilter(widget.view, q)),
        textInputAction: TextInputAction.search,
        style: TextStyle(fontSize: 14, color: p.text, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: TextStyle(color: p.faint, fontWeight: FontWeight.w500),
          prefixIcon: Icon(Icons.filter_list_rounded, size: 19, color: p.muted),
          suffixIcon: _ctl.text.isEmpty
              ? null
              : IconButton(
                  icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
                  tooltip: tr('Limpiar'),
                  onPressed: () {
                    _ctl.clear();
                    setState(() => viewPrefs.setFilter(widget.view, ''));
                  },
                ),
          filled: true,
          fillColor: p.input,
          contentPadding: EdgeInsets.zero,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
      ),
    );
  }
}

class _MobileTools extends StatefulWidget {
  const _MobileTools(
      {required this.view, required this.count, required this.hint, required this.sorts, this.actions});
  final String view;
  final String count;
  final String hint;
  final Map<String, SortOption> sorts;

  /// Botones extra debajo (Canciones: Aleatorio / Reproducir).
  final Widget? actions;
  @override
  State<_MobileTools> createState() => _MobileToolsState();
}

class _MobileToolsState extends State<_MobileTools> {
  late bool _filter = viewPrefs.filterOf(widget.view).isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final v = widget.view;
    return Padding(
      // Mismo margen a los dos lados (antes el botón de orden quedaba al ras).
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: MarqueeText(widget.count,
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: p.strong)),
          ),
          IconButton(
            tooltip: tr('Filtrar esta lista'),
            icon: Icon(_filter ? Icons.filter_list_off_rounded : Icons.filter_list_rounded,
                color: _filter ? p.accentInk : p.text),
            onPressed: () => setState(() {
              _filter = !_filter;
              if (!_filter) viewPrefs.setFilter(v, '');
            }),
          ),
          _SortButton(view: v, sorts: widget.sorts),
        ]),
        AnimatedSize(
          duration: kAnim,
          curve: kAnimCurve,
          child: _filter
              ? Padding(padding: const EdgeInsets.fromLTRB(0, 6, 0, 2), child: _FilterField(view: v, hint: widget.hint))
              : const SizedBox(width: double.infinity),
        ),
        if (widget.actions != null)
          Padding(padding: const EdgeInsets.fromLTRB(0, 10, 0, 6), child: widget.actions),
      ]),
    );
  }
}

/// Botón "orden actual ⌄" (con el color elegido si se ordena por color).
class _SortButton extends StatelessWidget {
  const _SortButton({required this.view, required this.sorts});
  final String view;
  final Map<String, SortOption> sorts;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final cur = viewPrefs.sortOf(view, sorts.keys.first);
    final desc = viewPrefs.descOf(view, def: sorts[cur]?.descByDefault ?? false);
    return Material(
      color: p.chip,
      shape: StadiumBorder(side: BorderSide(color: p.lineStrong)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => showSortSheet(context, view, sorts),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (cur == 'color')
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                    color: colorAtRyb(viewPrefs.hueOf(view)), shape: BoxShape.circle, border: Border.all(color: p.card, width: 1.5)),
              )
            else
              Icon(desc ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded, size: 15, color: p.accentInk),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Text(sorts[cur]?.label ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
            ),
            Icon(Icons.expand_more_rounded, size: 18, color: p.muted),
          ]),
        ),
      ),
    );
  }
}

/// Panel "Ordenar por": todas las opciones + la dirección.
Future<void> showSortSheet(BuildContext context, String view, Map<String, SortOption> sorts) => showPanel<void>(
      context,
      builder: (ctx) => ListenableBuilder(
        listenable: viewPrefs,
        builder: (ctx, _) {
          final p = pal(ctx);
          final cur = viewPrefs.sortOf(view, sorts.keys.first);
          final desc = viewPrefs.descOf(view, def: sorts[cur]?.descByDefault ?? false);
          final color = cur == 'color';
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            panelTitle(p, tr('LIBRERÍA'), tr('Ordenar por')),
            for (final e in sorts.entries)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  if (e.key == 'color') {
                    viewPrefs.setSort(view, 'color', descending: false);
                    Navigator.of(ctx).maybePop();
                    pickSortColor(context, view);
                  } else {
                    viewPrefs.setSort(view, e.key, descending: e.value.descByDefault);
                  }
                },
                child: AnimatedContainer(
                  duration: kAnimFast,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    color: e.key == cur ? p.accentSoft : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(children: [
                    if (e.key == 'color')
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(colors: [for (var i = 0; i <= 12; i++) colorAtRyb(i * 30.0)]),
                        ),
                      )
                    else
                      Icon(Icons.sort_rounded, size: 18, color: e.key == cur ? p.accentInk : p.muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(e.value.label,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: e.key == cur ? FontWeight.w800 : FontWeight.w600,
                              color: e.key == cur ? p.accentInk : p.text)),
                    ),
                    if (e.key == cur) Icon(Icons.check_rounded, color: p.accentInk),
                  ]),
                ),
              ),
            const SizedBox(height: 12),
            // Dirección del orden.
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.arrow_upward_rounded, size: 17),
                    label: Text(color ? tr('Elegido primero') : tr('Ascendente'))),
                ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.arrow_downward_rounded, size: 17),
                    label: Text(color ? tr('Opuesto primero') : tr('Descendente'))),
              ],
              selected: {desc},
              onSelectionChanged: (s) {
                if (s.first != desc) viewPrefs.flip(view, def: sorts[cur]?.descByDefault ?? false);
              },
            ),
            if (color) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).maybePop();
                  pickSortColor(context, view);
                },
                icon: const Icon(Icons.palette_outlined, size: 18),
                label: Text(trf('Cambiar color ({0})', [colorNameAt(viewPrefs.hueOf(view))])),
              ),
            ],
            const SizedBox(height: 6),
          ]);
        },
      ),
    );

/// "1 ÁLBUM" / "13 ÁLBUMES": singular o plural según la cantidad.
String _n(int c, String one, String many) => '$c ${c == 1 ? one : many}';

class _RowTile extends StatelessWidget {
  const _RowTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.palette,
    required this.onTap,
    this.trailing,
  });

  /// A la derecha (por defecto, una flechita ›).
  final Widget? trailing;
  final Widget leading;
  final String title;
  final String subtitle;
  final Palette palette;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          leading,
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: p.strong)),
                const SizedBox(height: 2),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          trailing ?? Icon(Icons.chevron_right_rounded, color: p.faint),
        ]),
      ),
    );
  }
}

// ── NAVEGACIÓN ─────────────────────────────────────────────────────────────

void openAlbum(BuildContext context, Album a) => Navigator.of(context).push(slideRoute(CollectionScreen(
      kind: tr('ÁLBUM'),
      title: a.name,
      subtitle: [a.artist, if (a.year != null) '${a.year}'].join('  •  '),
      coverPath: a.coverPath,
      tracks: a.tracks,
      numbered: true,
    )));

void openArtist(BuildContext context, Artist a) => Navigator.of(context).push(slideRoute(CollectionScreen(
      kind: tr('ARTISTA'),
      title: a.name,
      subtitle: '${a.albumCount} ${a.albumCount == 1 ? tr('álbum') : tr('álbumes')}',
      coverPath: a.tracks.firstWhere((t) => t.coverPath != null, orElse: () => a.tracks.first).coverPath,
      tracks: [...a.tracks]..sort((x, y) {
          final c = x.album.toLowerCase().compareTo(y.album.toLowerCase());
          return c != 0 ? c : (x.trackNo ?? 999).compareTo(y.trackNo ?? 999);
        }),
      roundCover: true,
    )));

void openGenre(BuildContext context, Genre g) => Navigator.of(context).push(slideRoute(CollectionScreen(
      kind: tr('GÉNERO'),
      title: g.name,
      subtitle: trf('{0} artistas', [g.tracks.map((t) => t.artist).toSet().length]),
      coverPath: g.coverPath,
      tracks: [...g.tracks]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase())),
    )));

void openFolder(BuildContext context, Folder f) => Navigator.of(context).push(slideRoute(CollectionScreen(
      kind: tr('CARPETA'),
      title: f.name,
      subtitle: f.path,
      coverPath: f.tracks.firstWhere((t) => t.coverPath != null, orElse: () => f.tracks.first).coverPath,
      tracks: f.tracks,
    )));

Route<T> slideRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return SlideTransition(
          position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(c),
          child: FadeTransition(opacity: c, child: child),
        );
      },
    );

Route<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    );

// ── MINI REPRODUCTOR ───────────────────────────────────────────────────────

/// Botón redondo de la barrita (zona táctil de 42 px, cómoda para el pulgar).
class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.icon, required this.size, required this.color, required this.tooltip, required this.onTap});
  final IconData icon;
  final double size;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkResponse(
          onTap: onTap,
          radius: 22,
          child: SizedBox(width: 42, height: 42, child: Icon(icon, size: size, color: color)),
        ),
      );
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, this.onOpen});

  /// Si viene, tocar la barrita abre el reproductor arrastrable (PlayerHost)
  /// en lugar de empujar la pantalla completa como ruta aparte.
  final VoidCallback? onOpen;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ValueListenableBuilder<int>(
      valueListenable: audio.changes,
      builder: (context, _, __) {
        final t = audio.current;
        // La barrita aparece/desaparece creciendo desde abajo (no de golpe).
        return AnimatedSize(
          duration: kAnim,
          curve: kAnimCurve,
          alignment: Alignment.bottomCenter,
          child: t == null ? SizedBox(width: double.infinity, height: MediaQuery.paddingOf(context).bottom) : _bar(context, t, p),
        );
      },
    );
  }

  /// Álbum de la canción; si no tiene uno propio (se armó con el nombre de la
  /// carpeta) o está vacío, el artista.
  static String _subtitle(Track t) => (t.album.trim().isEmpty || t.albumFromFolder) ? t.artist : t.album;

  Widget _bar(BuildContext context, Track t, Palette p) {
        // (Nube: la barrita del reproductor es una tarjeta de vidrio que flota, con brillo del color de lo que suena)
        return Container(
          margin: EdgeInsets.fromLTRB(12, 6, 12, 6 + MediaQuery.paddingOf(context).bottom),
          clipBehavior: Clip.antiAlias,
          decoration: vidrio(p, radio: 20, fuerte: true).copyWith(boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: p.dark ? 0.4 : 0.10), blurRadius: 24, offset: const Offset(0, 8)),
            BoxShadow(color: Palette.accent.withValues(alpha: p.dark ? 0.25 : 0.18), blurRadius: 30, spreadRadius: -10),
          ]),
          child: MaxWidth(
            width: 1100,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Barra de progreso fina en el borde superior.
                StreamBuilder<Duration>(
                  stream: audio.uiPosition,
                  builder: (context, snap) {
                    final pos = snap.data ?? audio.player.state.position;
                    final dur = audio.player.state.duration;
                    final v = dur.inMilliseconds == 0 ? 0.0 : pos.inMilliseconds / dur.inMilliseconds;
                    return LinearProgressIndicator(
                      value: v.clamp(0.0, 1.0),
                      minHeight: 2.5,
                      color: Palette.accent,
                      // Riel tenue: se entiende que es el avance de la canción.
                      backgroundColor: p.line,
                    );
                  },
                ),
                InkWell(
                  onTap: onOpen ?? () => openNowPlaying(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                    child: Row(children: [
                      // Con panel arrastrable no hay Hero: carátula grande y chica
                      // conviven en la misma pantalla y compartirían etiqueta.
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
                        ),
                        child: onOpen != null
                            ? CoverArt(path: t.coverPath, seed: t.coverSeed, size: 48, radius: 10)
                            : Hero(tag: 'cover', child: CoverArt(path: t.coverPath, seed: t.coverSeed, size: 48, radius: 10)),
                      ),
                      const SizedBox(width: 12),
                      // Título (se desliza si es largo) y, abajo, el ÁLBUM (si
                      // la canción no tiene álbum propio, el artista).
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            MarqueeText(t.title,
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: p.strong, height: 1.25)),
                            const SizedBox(height: 2),
                            MarqueeText(_subtitle(t),
                                style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w600, height: 1.25)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      // Anterior · Reproducir/Pausa · Siguiente.
                      // Anterior: con la canción ya empezada (más de 3 s) vuelve
                      // al principio; tocado de nuevo enseguida, va a la anterior
                      // (player.dart → skipToPrevious).
                      _MiniButton(
                        icon: Icons.skip_previous_rounded,
                        size: 28,
                        color: p.text,
                        tooltip: tr('Anterior (otra vez: la canción anterior)'),
                        onTap: audio.skipToPrevious,
                      ),
                      StreamBuilder<bool>(
                        stream: audio.player.stream.playing,
                        builder: (context, snap) {
                          final playing = snap.data ?? audio.isPlaying;
                          return Tooltip(
                            message: playing ? tr('Pausa') : tr('Reproducir'),
                            child: Material(
                              color: p.strong,
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: audio.playPause,
                                child: SizedBox(
                                  width: 42,
                                  height: 42,
                                  child: Center(child: PlayPauseIcon(playing: playing, size: 22, color: p.bg)),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      _MiniButton(
                        icon: Icons.skip_next_rounded,
                        size: 28,
                        color: p.text,
                        tooltip: tr('Siguiente'),
                        onTap: audio.skipToNext,
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        );
  }
}
