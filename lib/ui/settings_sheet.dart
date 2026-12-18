// AJUSTES — panel lateral (celular y PC) o ventana/hoja en pantallas secundarias.
//
// Orden:
//   Encabezado (logo + "Ajustes")
//   Accesos rápidos: Ecualizador · Nueva playlist · TEMA · Revisar
//     → el tema (Automático / Claro / Oscuro) se cambia SÓLO acá: cada toque
//       pasa al siguiente. Antes había además 3 pastillas abajo: duplicado.
//   Tarjetas: Apariencia · PC (sólo Windows) · Carpetas de música ·
//             Biblioteca · Segundo plano (sólo Android) · pie con el logo.

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../i18n.dart';
import '../core.dart';
import '../services/library.dart';
import '../services/system_extras.dart';
import '../services/year_summary.dart';
import 'actions.dart';
import 'duplicates_view.dart';
import 'home_dashboard.dart';
import 'add_music.dart';
import 'theme.dart';
import 'widgets.dart';
import 'year_summary_view.dart';
import '../services/pc_link.dart';
import 'pc_view.dart';
import 'esquinas.dart';

/// Página del proyecto (repositorio en GitHub, con las versiones para bajar).
const kProjectUrl = 'https://github.com/muntgra/reproductor-musica-nube-';

// ── PANEL LATERAL DE AJUSTES ────────────────────────────────────────────────
//
// Se abre de tres formas (celular y PC): tocando el logo, con el botón de
// ajustes del encabezado, o arrastrando desde el borde derecho de la pantalla
// hacia el centro (en PC, lo mismo con el mouse). Se cierra deslizándolo hacia
// la derecha, tocando afuera o con la X. Arriba tiene accesos rápidos; abajo,
// todos los ajustes de siempre (SettingsBody).

/// Abre el panel lateral de ajustes si la pantalla lo tiene; si no (alguna
/// pantalla secundaria), cae a la hoja/ventana de ajustes de siempre.
void openSettings(BuildContext context) {
  final sc = Scaffold.maybeOf(context);
  if (sc != null && sc.hasEndDrawer) {
    sc.openEndDrawer();
  } else if (MediaQuery.sizeOf(context).width >= 860) {
    showSettingsDialog(context);
  } else {
    showSettingsSheet(context);
  }
}

/// Ancho de la franja del borde derecho que "agarra" el arrastre para abrir.
const kSettingsEdgeDrag = 36.0;

/// Franja invisible en el borde derecho que abre el panel con el MOUSE.
/// (Con el dedo ya lo hace el propio Scaffold, siguiendo al dedo; pero el
/// Scaffold ignora los arrastres de mouse, así que en PC se detecta aparte:
/// apretar en el borde derecho y llevar el cursor hacia el centro.)
class SettingsEdge extends StatefulWidget {
  const SettingsEdge({super.key, required this.child});
  final Widget child;
  @override
  State<SettingsEdge> createState() => _SettingsEdgeState();
}

class _SettingsEdgeState extends State<SettingsEdge> {
  double _dx = 0;
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(child: widget.child),
      Positioned(
        top: 0,
        bottom: 0,
        right: 0,
        width: kSettingsEdgeDrag * 0.6,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          supportedDevices: const {PointerDeviceKind.mouse, PointerDeviceKind.trackpad},
          onHorizontalDragStart: (_) {
            _dx = 0;
            _done = false;
          },
          onHorizontalDragUpdate: (d) {
            _dx += d.primaryDelta ?? 0;
            if (!_done && _dx < -28) {
              _done = true;
              Scaffold.maybeOf(context)?.openEndDrawer();
            }
          },
          child: const MouseRegion(cursor: SystemMouseCursors.resizeLeft),
        ),
      ),
    ]);
  }
}

class SettingsDrawer extends StatelessWidget {
  const SettingsDrawer({super.key});
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final w = MediaQuery.sizeOf(context).width;
    // El panel arranca DEBAJO de la barra de estado (hora, batería): antes se
    // metía por detrás y el borde redondeado quedaba tapado por la hora.
    final top = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.only(top: top > 0 ? top + 4 : 0),
      child: MediaQuery.removePadding(
      context: context,
      removeTop: true,
      child: Drawer(
      width: w < 500 ? w * 0.88 : 420,
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(kRedondeo ? (22) : 0)),
        side: BorderSide(color: p.lineStrong),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 8, 6),
            child: Row(children: [
              const AppLogo(size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Ajustes'),
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: p.strong)),
                  Text(kAppName, style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
                ]),
              ),
              IconButton(
                icon: Icon(Icons.close_rounded, color: p.muted),
                tooltip: tr('Cerrar'),
                onPressed: () => Scaffold.of(context).closeEndDrawer(),
              ),
            ]),
          ),
          // Accesos rápidos (el tema se cambia acá).
          const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 14), child: SettingsQuickRow()),
          Divider(height: 1, color: p.line),
          const SizedBox(height: 14),
          const Expanded(child: SettingsBody(inDrawer: true)),
        ]),
      ),
    ),
      ),
    );
  }
}

/// Los 4 accesos rápidos de arriba del panel de ajustes.
class SettingsQuickRow extends StatelessWidget {
  const SettingsQuickRow({super.key});

  /// Cierra el panel lateral si los ajustes están en uno (si no, la ventana).
  static void _close(BuildContext context) {
    final sc = Scaffold.maybeOf(context);
    if (sc != null && sc.isEndDrawerOpen) {
      sc.closeEndDrawer();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      _Quick(icon: Icons.equalizer_rounded, label: tr('Ecualizador'), caption: tr('SONIDO'), onTap: () {
        _close(context);
        showEqualizer(context);
      }),
      _Quick(icon: Icons.playlist_add_rounded, label: tr('Nueva'), caption: tr('PLAYLIST'), onTap: () {
        _close(context);
        createListAndFill(context);
      }),
      // Tema: cada toque pasa a Automático → Claro → Oscuro. El ícono gira y
      // el nombre cambia con fundido. (Desactivado: ThemeController.temaCambiable)
      if (ThemeController.temaCambiable)
      ListenableBuilder(
        listenable: themeCtl,
        builder: (_, __) => _Quick(
          icon: themeCtl.icon,
          label: switch (themeCtl.mode) { 'auto' => tr('Automático'), 'light' => tr('Claro'), _ => tr('Oscuro') },
          caption: tr('TEMA'),
          tooltip: themeCtl.mode == 'auto'
              ? tr('Automático: claro de 7:00 a 18:59, oscuro de noche. Tocá para cambiar.')
              : tr('Tocá para cambiar el tema'),
          onTap: themeCtl.cycle,
        ),
      ),
      _Quick(icon: Icons.refresh_rounded, label: tr('Revisar'), caption: tr('MÚSICA'), onTap: () {
        library.rescan();
        toast(context, tr('Revisando la biblioteca…'), icon: Icons.refresh_rounded);
      }),
    ]);
  }
}

class _Quick extends StatelessWidget {
  const _Quick({required this.icon, required this.label, required this.onTap, this.caption, this.tooltip});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Texto chiquito arriba del nombre (p. ej. "TEMA").
  final String? caption;
  final String? tooltip;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: p.card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0), side: BorderSide(color: p.line)),
          child: InkWell(
            borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0),
            onTap: onTap,
            child: Tooltip(
              message: tooltip ?? label,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                child: Column(children: [
                  AnimatedSwitcher(
                    duration: kAnim,
                    transitionBuilder: (c, a) => RotationTransition(
                        turns: Tween(begin: 0.6, end: 1.0).animate(CurvedAnimation(parent: a, curve: kAnimCurve)),
                        child: FadeTransition(opacity: a, child: c)),
                    child: Icon(icon, key: ValueKey(icon), color: p.accentInk, size: 22),
                  ),
                  const SizedBox(height: 6),
                  // Los cuatro llevan rótulo chiquito + nombre, así quedan a la
                  // misma altura; si el nombre no entra (celular angosto) se
                  // achica un poco en vez de cortarse ("Ecualiza…").
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(caption ?? '',
                        maxLines: 1,
                        style: TextStyle(fontSize: 8.5, letterSpacing: 1, fontWeight: FontWeight.w800, color: p.faint)),
                  ),
                  AnimatedSwitcher(
                    duration: kAnimFast,
                    child: FittedBox(
                      key: ValueKey(label),
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          maxLines: 1,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.text)),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void showSettingsSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => const SettingsBody(),
  );
}

/// Versión PC: los mismos ajustes en una ventana centrada.
void showSettingsDialog(BuildContext context) {
  final p = themeCtl.palette;
  showSmoothDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (20) : 0), side: BorderSide(color: p.lineStrong)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: const Padding(padding: EdgeInsets.only(top: 24), child: SettingsBody()),
      ),
    ),
  );
}

class SettingsBody extends StatefulWidget {
  const SettingsBody({super.key, this.inDrawer = false});

  /// Dentro del panel lateral: sin título propio ni límite de alto (el panel
  /// ya tiene su encabezado y ocupa toda la altura).
  final bool inDrawer;
  @override
  State<SettingsBody> createState() => SettingsBodyState();
}

class SettingsBodyState extends State<SettingsBody> {
  // (la conexión con la PC cambia qué tarjetas se ven: «Tu música» no va con la de la PC)
  void _pc() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    conexionPc.addListener(_pc);
  }

  @override
  void dispose() {
    conexionPc.removeListener(_pc);
    super.dispose();
  }

  /// iPhone: elegir canciones con el selector del sistema y copiarlas a la
  /// carpeta de la app.
  Future<void> _importIos() async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    final paths = [for (final f in files) if (f.path != null) f.path!];
    if (paths.isEmpty) return;
    final n = await library.importFiles(paths);
    if (!mounted) return;
    toast(context, n == 1 ? tr('1 canción importada') : trf('{0} canciones importadas', [n]), icon: Icons.library_add_check_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final roots = library.scanRoots;
    return SafeArea(
      top: !widget.inDrawer,
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: widget.inDrawer ? double.infinity : MediaQuery.sizeOf(context).height * 0.85),
        child: ListView(
          shrinkWrap: !widget.inDrawer,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
          children: [
            if (!widget.inDrawer) ...[
              Row(children: [
                const AppLogo(size: 36),
                const SizedBox(width: 12),
                Text(tr('Ajustes'),
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: p.strong)),
              ]),
              const SizedBox(height: 14),
              const SettingsQuickRow(),
              const SizedBox(height: 18),
            ],

            // ── MÚSICA JB NUBE: la conexión con la PC (ui/pc_view.dart), lo
            // primero porque es lo que hace distinta a esta app.
            if (Platform.isWindows || Platform.isAndroid)
              _Card(
                palette: p,
                title: Platform.isWindows ? tr('COMPARTIR CON EL CELULAR') : tr('MÚSICA DE LA PC'),
                icon: Platform.isWindows ? Icons.wifi_tethering_rounded : Icons.desktop_windows_outlined,
                children: [PanelPc(palette: p)],
              ),

            // ── REPRODUCCIÓN
            _Card(palette: p, title: tr('REPRODUCCIÓN'), icon: Icons.play_circle_outline_rounded, children: [
              _SwitchRow(
                palette: p,
                title: tr('Reproducir al abrir la app'),
                subtitle: tr('Sigue sonando lo último que escuchabas, en el mismo punto.'),
                value: settings.autoPlayOnStart,
                onChanged: (v) => setState(() => settings.autoPlayOnStart = v),
              ),
              _SwitchRow(
                palette: p,
                title: tr('Sin pausas entre canciones'),
                subtitle: tr('Une las canciones sin silencio en el medio (discos en vivo, mezclas, óperas).'),
                value: settings.gapless,
                onChanged: (v) {
                  setState(() => settings.gapless = v);
                  audio.applyGapless();
                },
              ),
              _FadeRow(palette: p, onChanged: () => setState(() {})),
              if (Platform.isAndroid) ...[
                _SwitchRow(
                  palette: p,
                  title: tr('Sonar junto a otras apps'),
                  subtitle: tr('Si otra app reproduce audio (un video, un juego), ninguna de las dos se pausa.'),
                  value: settings.mixWithOthers,
                  onChanged: (v) {
                    setState(() => settings.mixWithOthers = v);
                    audio.applyMixWithOthers();
                  },
                ),
                _SwitchRow(
                  palette: p,
                  title: tr('Seguir después de una llamada'),
                  subtitle: tr('Al cortar una llamada o una alarma, la música vuelve a sonar sola.'),
                  value: settings.resumeAfterInterruption,
                  enabled: !settings.mixWithOthers,
                  onChanged: (v) => setState(() => settings.resumeAfterInterruption = v),
                ),
              ],
              const SizedBox(height: 4),
              Wrap(spacing: 8, runSpacing: 8, children: [
                SoftButton(
                  icon: Icons.equalizer_rounded,
                  label: tr('Ecualizador, velocidad y volumen parejo'),
                  onTap: () {
                    SettingsQuickRow._close(context);
                    showEqualizer(context);
                  },
                ),
              ]),
            ]),

            // ── AURICULARES Y BLUETOOTH (Android)
            if (Platform.isAndroid)
              _Card(palette: p, title: tr('AURICULARES Y BLUETOOTH'), icon: Icons.headphones_rounded, children: [
                _SwitchRow(
                  palette: p,
                  title: tr('Pausar al desconectar'),
                  subtitle: tr('Si se desenchufan los auriculares o se corta el Bluetooth, la música se pausa (no sale por el parlante).'),
                  value: settings.pauseOnUnplug,
                  onChanged: (v) => setState(() => settings.pauseOnUnplug = v),
                ),
                _SwitchRow(
                  palette: p,
                  title: tr('Seguir al conectar auriculares con cable'),
                  subtitle: tr('Al enchufarlos, vuelve a sonar lo que estaba en pausa.'),
                  value: settings.resumeOnWired,
                  onChanged: (v) => setState(() => settings.resumeOnWired = v),
                ),
                _SwitchRow(
                  palette: p,
                  title: tr('Seguir al conectar Bluetooth'),
                  subtitle: tr('Auriculares, parlante o auto: al conectarse, vuelve a sonar lo que estaba en pausa.'),
                  value: settings.resumeOnBluetooth,
                  onChanged: (v) => setState(() => settings.resumeOnBluetooth = v),
                ),
                _Hint(
                    palette: p,
                    text: tr('Los botones de los auriculares (play/pausa, siguiente, anterior) funcionan siempre. “Seguir al conectar” funciona con la app abierta o en segundo plano.')),
              ]),

            // ── NOTIFICACIÓN (Android)
            if (Platform.isAndroid)
              _Card(palette: p, title: tr('NOTIFICACIÓN'), icon: Icons.notifications_none_rounded, children: [
                const _NotifStatus(),
                _SwitchRow(
                  palette: p,
                  title: tr('Botones de favorita y aleatorio'),
                  subtitle: tr('En el panel de música de la cortina y de la pantalla bloqueada.'),
                  value: settings.notifExtraButtons,
                  onChanged: (v) {
                    setState(() => settings.notifExtraButtons = v);
                    audio.refreshControls();
                  },
                ),
              ]),

            // ── APARIENCIA
            _Card(palette: p, title: tr('APARIENCIA'), icon: Icons.palette_outlined, children: [
              ListenableBuilder(
                listenable: accentCtl,
                builder: (_, __) => _SwitchRow(
                  palette: p,
                  title: tr('Color según la carátula'),
                  subtitle: tr('El logo, los botones y los detalles toman el color de la carátula que suena.'),
                  value: accentCtl.enabled,
                  onChanged: (v) => setState(() => accentCtl.enabled = v),
                ),
              ),
              _Hint(palette: p, text: tr('El tema (claro, oscuro o automático) se cambia con el botón “Tema” de arriba.')),
              const SizedBox(height: 14),
              Text(tr('Idioma'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
              const SizedBox(height: 8),
              // Cada idioma con su nombre en ese idioma (así se encuentra aunque
              // la app esté en uno que no se entiende).
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (k, label) in [('auto', tr('Automático')), ('es', 'Español'), ('en', 'English')])
                  ChoiceChip(
                    label: Text(label),
                    selected: settings.language == k,
                    showCheckmark: false,
                    labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: settings.language == k ? p.onAccent : p.text),
                    selectedColor: Palette.accent,
                    backgroundColor: p.chip,
                    side: BorderSide(color: settings.language == k ? Colors.transparent : p.lineStrong),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0)),
                    onSelected: (_) {
                      if (settings.language == k) return;
                      setState(() => settings.language = k);
                      // Se vuelve a dibujar toda la app con el idioma nuevo.
                      applyLanguage(k);
                    },
                  ),
              ]),
              const SizedBox(height: 6),
              _Hint(palette: p, text: tr('Automático: el mismo idioma del sistema.')),
            ]),

            // ── INICIO
            _Card(palette: p, title: tr('INICIO'), icon: Icons.home_outlined, children: [
              _Hint(palette: p, text: tr('Elegí qué secciones se ven en la pantalla de inicio y en qué orden.')),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                SoftButton(
                  icon: Icons.tune_rounded,
                  label: tr('Personalizar inicio'),
                  onTap: () {
                    SettingsQuickRow._close(context);
                    showHomeCustomizer(context);
                  },
                ),
                // Resumen del año: en enero (hasta el 15) el del año que
                // terminó; el resto del año, lo que va del actual.
                SoftButton(
                  icon: Icons.auto_awesome_rounded,
                  label: tr('Tu resumen del año'),
                  onTap: () {
                    final now = DateTime.now();
                    SettingsQuickRow._close(context);
                    openYearSummary(context, summaryYearFor(now) ?? now.year);
                  },
                ),
              ]),
            ]),

            // ── PC (Windows y Mac)
            if (Platform.isWindows || Platform.isMacOS)
              _Card(palette: p, title: tr('PC'), icon: Icons.desktop_windows_outlined, children: [
                _SwitchRow(
                  palette: p,
                  title: tr('Seguir sonando al cerrar la ventana'),
                  subtitle: Platform.isMacOS
                      ? tr('La app queda en el Dock: tocá su ícono para volver a abrirla. Para salir del todo: Cmd+Q.')
                      : tr('La app queda en la bandeja, junto al reloj. Para salir del todo: clic derecho en su ícono → Salir.'),
                  value: settings.closeToTray,
                  onChanged: (v) => setState(() => settings.closeToTray = v),
                ),
              ]),

            // ── iPHONE: la música vive en la carpeta de la app (el iPhone no
            // deja que una app recorra el resto del teléfono).
            if (Platform.isIOS)
              _Card(palette: p, title: tr('TU MÚSICA EN EL IPHONE'), icon: Icons.folder_outlined, children: [
                _Hint(
                    palette: p,
                    text: tr('Copiá tus canciones (o carpetas enteras) a la app Archivos → En mi iPhone → Música JB, o desde la compu con el Finder (Mac) o iTunes (Windows). Aparecen solas al volver a la app.')),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  SoftButton(icon: Icons.library_add_rounded, label: tr('Importar canciones…'), onTap: _importIos),
                ]),
              ])
            else if (!conexionPc.usando)
            // ── CARPETAS (con la música de la PC no hay carpetas de este aparato)
            _Card(palette: p, title: tr('TU MÚSICA'), icon: Icons.library_music_outlined, children: [
              // UNA sola lista con todo lo que forma la biblioteca (carpetas y
              // canciones sueltas) y UN solo botón para sumar más: el
              // explorador de «Agregar música» (add_music.dart) ve solo si lo
              // elegido es una carpeta o una canción. Los lugares de siempre
              // (Descargas, Escritorio, discos…) están adentro del explorador.
              if (roots.isEmpty && settings.files.isEmpty)
                _Hint(palette: p, text: tr('Todavía no elegiste nada: agregá una carpeta o algunas canciones.'))
              else
                // (las cantidades se actualizan solas mientras se lee la música)
                ListenableBuilder(
                  listenable: library,
                  builder: (_, __) => Container(
                  decoration: BoxDecoration(color: p.input, borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0), border: Border.all(color: p.line)),
                  child: Column(children: [
                    for (final (i, s) in [
                      for (final f in roots) (f, false),
                      for (final f in settings.files) (f, true),
                    ].indexed) ...[
                      if (i > 0) Divider(height: 1, indent: 56, color: p.line),
                      _SourceRow(
                        palette: p,
                        path: s.$1,
                        file: s.$2,
                        onRemove: () {
                          library.removeSource(s.$1);
                          setState(() {});
                        },
                      ),
                    ],
                  ]),
                ),
                ),
              const SizedBox(height: 12),
              Row(children: [
                PrimaryButton(
                  icon: Icons.add_rounded,
                  label: tr('Agregar música…'),
                  onTap: () async {
                    await openAddMusic(context);
                    if (mounted) setState(() {});
                  },
                ),
                const Spacer(),
                if (settings.foldersSet)
                  TextButton(
                    onPressed: () {
                      library.resetFolders();
                      setState(() {});
                    },
                    child: Text(tr('Restablecer'), style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
                  ),
              ]),
              if (Platform.isAndroid)
                FutureBuilder<bool>(
                  future: library.hasFullAccess(),
                  builder: (_, snap) => snap.data == false
                      ? Container(
                          margin: const EdgeInsets.only(top: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0)),
                          child: Row(children: [
                            Expanded(
                              child: Text(
                                  tr('Acceso limitado: algunos formatos poco comunes (APE, WMA, WavPack…) pueden no aparecer.'),
                                  style: TextStyle(fontSize: 12.5, color: p.text, fontWeight: FontWeight.w600)),
                            ),
                            TextButton(
                              onPressed: () async {
                                await library.requestPermission();
                                if (mounted) setState(() {});
                              },
                              child: Text(tr('Dar acceso total'),
                                  style: TextStyle(color: p.accentInk, fontWeight: FontWeight.w800)),
                            ),
                          ]),
                        )
                      : const SizedBox.shrink(),
                ),
            ]),

            // ── BIBLIOTECA
            _Card(palette: p, title: tr('BIBLIOTECA'), icon: Icons.library_music_outlined, children: [
              ListenableBuilder(
                listenable: library,
                builder: (_, __) => library.scanning
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                            library.scanTotal == 0
                                ? tr('Buscando música…')
                                : trf('Leyendo {0} de {1}…', [library.scanDone, library.scanTotal]),
                            style: TextStyle(fontSize: 13, color: p.text, fontWeight: FontWeight.w700)),
                      )
                    : Row(children: [
                        _Stat(palette: p, value: library.tracks.length, label: tr('canciones')),
                        _Stat(palette: p, value: library.albums.length, label: tr('álbumes')),
                        _Stat(palette: p, value: library.artists.length, label: tr('artistas')),
                      ]),
              ),
              const SizedBox(height: 10),
              _Hint(
                  palette: p,
                  text: conexionPc.usando
                      ? tr('Es la biblioteca de la PC: se actualiza sola al abrir la app, al volver a ella y cada 10 minutos. Para sumar canciones, copialas a la carpeta de música de la PC.')
                      : Platform.isAndroid
                      ? tr('Se actualiza sola: al volver a la app y cada 10 minutos busca canciones nuevas, borradas o con etiquetas cambiadas.')
                      : tr('Se actualiza sola: al instante cuando agregás, borrás o editás canciones (también con programas de etiquetas).')),
              // Apagado de fábrica: la biblioteca es SÓLO música.
              if (!conexionPc.usando)
              _SwitchRow(
                palette: p,
                title: tr('Incluir audios de WhatsApp y grabaciones'),
                subtitle: tr('Notas de voz, audios de WhatsApp y Telegram y grabaciones. Aparecen aparte, en la lista Audios, nunca mezclados con la música.'),
                value: settings.includePersonalAudios,
                onChanged: (v) {
                  setState(() => settings.includePersonalAudios = v);
                  library.rescan();
                },
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                SoftButton(icon: Icons.refresh_rounded, label: tr('Revisar ahora'), onTap: () => library.rescan()),
                Tooltip(
                  message: tr('Vuelve a leer las etiquetas y carátulas de todas las canciones (tarda más).'),
                  child: SoftButton(icon: Icons.sync_rounded, label: tr('Releer todo'), onTap: () => library.rescan(full: true)),
                ),
                // Sólo a pedido: no avisa ni aparece sola.
                SoftButton(
                  icon: Icons.copy_all_rounded,
                  label: tr('Canciones repetidas'),
                  onTap: () {
                    SettingsQuickRow._close(context);
                    showDuplicates(context);
                  },
                ),
              ]),
            ]),

            // ── SEGUNDO PLANO (Android)
            if (Platform.isAndroid)
              _Card(palette: p, title: tr('QUE NO SE CORTE LA MÚSICA'), icon: Icons.battery_saver_outlined, children: [
                Text(
                  tr('Algunos celulares cierran las apps en segundo plano para ahorrar batería. Si la música se detiene sola con la pantalla apagada:\n1. Mantené presionado el ícono de Música → Información de la app.\n2. Batería → “Sin restricciones” (según la marca: “No optimizar” o “Permitir actividad en segundo plano”).\n3. Si tu celular tiene “Inicio automático”, activalo también.'),
                  style: TextStyle(fontSize: 13, height: 1.5, color: p.text, fontWeight: FontWeight.w500),
                ),
              ]),

            // ── Pie: tocar el logo (o el nombre) abre la página del proyecto en
            // GitHub con el navegador predeterminado (PC y celular). Ahí están
            // las versiones nuevas para descargar.
            const SizedBox(height: 10),
            Center(
              child: Tooltip(
                message: tr('Abrir la página del proyecto en GitHub'),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(kRedondeo ? (16) : 0),
                    onTap: () => openLink(context, kProjectUrl),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                      child: Column(children: [
                        const AppLogo(size: 34),
                        const SizedBox(height: 6),
                        AppWordmark(style: TextStyle(fontSize: 14, color: p.text, fontWeight: FontWeight.w800)),
                        Text(trf('de {0}', [kAuthor]),
                            style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600)),
                        Text(tr('Sin anuncios  •  sin cuentas  •  solo en el Wi-Fi de tu casa'),
                            style: TextStyle(fontSize: 11.5, color: p.faint, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(tr('Página del proyecto'),
                              style: TextStyle(fontSize: 11.5, color: p.accentInk, fontWeight: FontWeight.w700)),
                          const SizedBox(width: 3),
                          Icon(Icons.open_in_new_rounded, size: 12, color: p.accentInk),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta de una sección de ajustes.
class _Card extends StatelessWidget {
  const _Card({required this.palette, required this.title, required this.icon, required this.children});
  final Palette palette;
  final String title;
  final IconData icon;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(kRedondeo ? (18) : 0),
        border: Border.all(color: p.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, size: 17, color: p.accentInk),
          const SizedBox(width: 8),
          Text(title, style: labelStyle(p)),
        ]),
        const SizedBox(height: 10),
        ...children,
      ]),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.palette, required this.text});
  final Palette palette;
  final String text;
  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(fontSize: 12.5, height: 1.4, color: palette.muted, fontWeight: FontWeight.w500));
}

class _Stat extends StatelessWidget {
  const _Stat({required this.palette, required this.value, required this.label});
  final Palette palette;
  final int value;
  final String label;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0)),
        child: Column(children: [
          FittedBox(
            child: Text('$value',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: p.strong)),
          ),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.muted)),
        ]),
      ),
    );
  }
}

/// Carpeta elegida: nombre en grande, ruta completa abajo (en un renglón).
/// Una carpeta o canción de «Tu música»: nombre, cuántas canciones aporta y
/// de dónde es (la ruta, deslizándose si es larga); la ✕ la quita de la
/// biblioteca (el archivo o la carpeta NO se borran).
class _SourceRow extends StatelessWidget {
  const _SourceRow({required this.palette, required this.path, required this.onRemove, this.file = false});
  final Palette palette;
  final String path;
  final VoidCallback onRemove;
  final bool file;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    final parts = path.split(RegExp(r'[\\/]')).where((x) => x.isNotEmpty).toList();
    final name = parts.isEmpty ? path : parts.last;
    final n = file ? 0 : library.countUnder(path);
    final info = file ? tr('Canción suelta') : (n == 1 ? tr('1 canción') : trf('{0} canciones', [n]));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 2, 8),
      child: Row(children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (9) : 0)),
          child: Icon(file ? Icons.music_note_rounded : Icons.folder_rounded, size: 18, color: p.accentInk),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, color: p.text, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),
              Text(info, style: TextStyle(fontSize: 11.5, color: p.accentInk, fontWeight: FontWeight.w700)),
            ]),
            MarqueeText(path, style: TextStyle(fontSize: 11, color: p.muted, fontWeight: FontWeight.w500)),
          ]),
        ),
        IconButton(
          icon: Icon(Icons.close_rounded, size: 18, color: p.faint),
          tooltip: file ? tr('Quitar esta canción (no se borra el archivo)') : tr('Quitar esta carpeta (no se borra nada)'),
          onPressed: onRemove,
        ),
      ]),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.palette,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });
  final Palette palette;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// Apagado (gris): depende de otro ajuste.
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    return AnimatedOpacity(
     duration: kAnimFast,
     opacity: enabled ? 1 : 0.45,
     child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
          ]),
        ),
        const SizedBox(width: 12),
        Switch(
          value: value,
          onChanged: enabled ? onChanged : null,
          activeThumbColor: p.onAccent,
          activeTrackColor: Palette.accent,
        ),
      ]),
     ),
    );
  }
}

/// Fundido entre canciones: de 0 (apagado) a 12 segundos.
class _FadeRow extends StatelessWidget {
  const _FadeRow({required this.palette, required this.onChanged});
  final Palette palette;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    final n = settings.fadeSeconds;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(tr('Fundido entre canciones'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text))),
          AnimatedSwitcher(
            duration: kAnimFast,
            child: Text(n == 0 ? tr('Apagado') : '$n s',
                key: ValueKey(n),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: n == 0 ? p.muted : p.accentInk)),
          ),
        ]),
        const SizedBox(height: 2),
        Text(tr('El final de cada canción baja de a poco y la siguiente entra subiendo.'),
            style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: Palette.accent,
            thumbColor: Palette.accent,
            inactiveTrackColor: p.lineStrong,
            overlayColor: Palette.accent.withValues(alpha: 0.15),
          ),
          child: Slider(
            value: n.toDouble(),
            min: 0,
            max: 12,
            divisions: 12,
            onChanged: (v) {
              settings.fadeSeconds = v.round();
              onChanged();
            },
          ),
        ),
      ]),
    );
  }
}

/// Estado real de las notificaciones de la app (Android). Sin ellas no se ven
/// los controles de música en la cortina ni en la pantalla bloqueada.
class _NotifStatus extends StatefulWidget {
  const _NotifStatus();
  @override
  State<_NotifStatus> createState() => _NotifStatusState();
}

class _NotifStatusState extends State<_NotifStatus> {
  bool? _on;
  // Al volver de la pantalla de ajustes del sistema se vuelve a mirar.
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: _check);
    _check();
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final on = await SystemExtras.notificationsEnabled();
    if (mounted) setState(() => _on = on);
  }

  Future<void> _enable() async {
    // Primero el permiso (Android 13+); si ya se negó antes, Android no lo
    // vuelve a preguntar: se abre la pantalla de notificaciones de la app.
    final st = await Permission.notification.request();
    if (!st.isGranted || !(await SystemExtras.notificationsEnabled())) {
      await SystemExtras.openNotificationSettings();
    }
    _check();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final on = _on;
    if (on == null) return const SizedBox(height: 8);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: on ? p.chip : p.accentSoft,
        borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
      ),
      child: Row(children: [
        Icon(on ? Icons.notifications_active_rounded : Icons.notifications_off_rounded,
            size: 20, color: on ? p.accentInk : p.text),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
              on
                  ? tr('Activadas: los controles de música se ven en la cortina y en la pantalla bloqueada.')
                  : tr('Desactivadas: no vas a ver los controles de música en la cortina ni en la pantalla bloqueada.'),
              style: TextStyle(fontSize: 12.5, color: p.text, fontWeight: FontWeight.w600, height: 1.35)),
        ),
        TextButton(
          onPressed: on ? SystemExtras.openNotificationSettings : _enable,
          child: Text(on ? tr('Ajustes') : tr('Activar'), style: TextStyle(color: p.accentInk, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}
