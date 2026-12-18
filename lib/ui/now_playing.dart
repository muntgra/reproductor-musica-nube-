// REPRODUCTOR A PANTALLA COMPLETA
//
// Carátula grande con la sombra de color del acento, título/artista/álbum,
// barra de progreso arrastrable, controles grandes para el pulgar y acceso a
// la cola. En ventanas anchas (PC) carátula y controles quedan lado a lado.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../core.dart';
import '../models/track.dart';
import 'actions.dart';
import 'goto.dart';
import 'queue_view.dart';
import 'sleep_timer.dart';
import 'section_icons.dart';
import 'theme.dart';
import 'seek_bar.dart';
import 'widgets.dart';
import 'esquinas.dart';

void openNowPlaying(BuildContext context) {
  Navigator.of(context).push(PageRouteBuilder(
    settings: const RouteSettings(name: 'now-playing'),
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    opaque: false, // al arrastrarlo hacia abajo se ve la pantalla de atrás
    pageBuilder: (_, __, ___) => const NowPlayingScreen(),
    transitionsBuilder: (_, a, __, child) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return SlideTransition(
        position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(c),
        child: FadeTransition(opacity: c, child: child),
      );
    },
  ));
}

/// Cola lateral del reproductor grande (PC) abierta o no. Ctrl+Q la alterna
/// cuando el reproductor grande está abierto (desktop.dart).
final nowPlayingQueue = ValueNotifier<bool>(false);

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key, this.onClose});

  /// Con valor: el reproductor vive embebido en el panel arrastrable
  /// (PlayerHost, celular) y cerrar = achicarlo. Sin valor: es una ruta
  /// (PC) y cerrar = volver atrás; además se puede bajar arrastrándolo.
  final VoidCallback? onClose;
  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  /// true = en lugar de la carátula se muestra la letra.
  bool _lyrics = false;

  /// PC: panel de la cola abierto a la derecha (en el celular la cola es una
  /// hoja inferior). Vive en [nowPlayingQueue] para que Ctrl+Q también lo abra.
  bool get _queue => nowPlayingQueue.value;
  set _queue(bool v) => nowPlayingQueue.value = v;

  void _onQueue() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    nowPlayingQueue.addListener(_onQueue);
  }

  @override
  void dispose() {
    nowPlayingQueue.removeListener(_onQueue);
    // Al cerrar el reproductor la cola lateral queda cerrada para la próxima vez.
    nowPlayingQueue.value = false;
    super.dispose();
  }

  /// Desplazamiento mientras se arrastra hacia abajo (sólo modo ruta / PC).
  double _drag = 0;

  bool get _embedded => widget.onClose != null;

  void _close() => _embedded ? widget.onClose!() : Navigator.maybePop(context);

  @override
  Widget build(BuildContext context) {
    // (el contenido se arma DEBAJO de PaletaForzada, para que tome la paleta oscura)
    Widget screen = PaletaForzada(paleta: const Palette(true), child: Builder(builder: _screen));
    // Con la cola abierta, Esc / Atrás (teclado, mouse) cierran primero la cola
    // y recién después el reproductor.
    screen = PopScope(
      canPop: !_queue,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _queue) _queue = false;
      },
      child: screen,
    );
    // (Nube, estilo Apple Music: el reproductor grande es OSCURO, con letras
    // blancas sobre el color de la carátula: ver PaletaForzada arriba)
    if (_embedded) return screen;
    // Modo ruta (PC): arrastrar con el mouse hacia abajo lo cierra, igual que
    // con el dedo en el celular. Si no se baja lo suficiente, vuelve a su lugar.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: (d) => setState(() => _drag = (_drag + (d.primaryDelta ?? 0)).clamp(0.0, 4000.0)),
      onVerticalDragEnd: (d) {
        final h = MediaQuery.sizeOf(context).height;
        if (_drag > h * 0.18 || (d.primaryVelocity ?? 0) > 700) {
          Navigator.maybePop(context);
        } else {
          setState(() => _drag = 0);
        }
      },
      child: AnimatedContainer(
        duration: Duration(milliseconds: _drag == 0 ? 220 : 0),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _drag, 0),
        child: screen,
      ),
    );
  }

  Widget _screen(BuildContext context) {
    final p = pal(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ValueListenableBuilder<int>(
          valueListenable: audio.changes,
          builder: (context, _, __) {
            final t = audio.current;
            if (t == null) {
              return Center(child: Text(tr('Nada sonando'), style: TextStyle(color: p.muted)));
            }
            return LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth > 760 && c.maxHeight < c.maxWidth;
              void toggleLyrics() => setState(() => _lyrics = !_lyrics);
              void toggleQueue() => _queue = !_queue;
              final top = _TopBar(
                palette: p,
                onClose: _close,
                lyricsOn: _lyrics,
                onLyrics: toggleLyrics,
                // En PC los botones de letra y cola van junto a los controles
                // (antes quedaban solos arriba, lejos de todo).
                compact: wide,
              );
              if (wide) {
                // PC: carátula grande a la izquierda, controles a la derecha y,
                // si hay lugar, la letra en una tercera columna (sin tapar la
                // carátula). Todo centrado y aprovechando la pantalla.
                // La cola de PC entra deslizándose por la derecha y el resto
                // se reacomoda (no tapa la carátula ni los controles).
                final queueW = (c.maxWidth * 0.3).clamp(340.0, 420.0);
                final threeCols = _lyrics && c.maxWidth - (_queue ? queueW + 16 : 0) >= 1280;
                return Stack(children: [
                  Positioned.fill(child: _Backdrop(track: t)),
                  Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                  child: Column(children: [
                    top,
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(48, 0, 48, 36),
                        // Medidas sobre el espacio REAL disponible: la carátula
                        // ocupa lo que sobra (hasta 640) y nunca empuja los
                        // controles fuera de la pantalla.
                        child: LayoutBuilder(builder: (context, box) {
                          final ctrlW = (box.maxWidth * 0.34).clamp(360.0, 500.0);
                          final lyricsW = (box.maxWidth * 0.27).clamp(320.0, 460.0);
                          final artMax = box.maxHeight.clamp(160.0, 640.0);
                          final artPanel = Flexible(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: artMax, maxHeight: artMax),
                              child: AspectRatio(
                                aspectRatio: 1,
                                // Carátula ↔ letra: se funden en el lugar (antes el
                                // cambio era instantáneo).
                                child: LayoutBuilder(
                                  builder: (context, a) => AnimatedSwitcher(
                                    duration: kAnim,
                                    reverseDuration: kAnimFast,
                                    transitionBuilder: fadeScaleTransition,
                                    child: _lyrics && !threeCols
                                        ? KeyedSubtree(
                                            key: const ValueKey('letra'), child: LyricsView(track: t, big: true))
                                        : KeyedSubtree(
                                            key: const ValueKey('caratula'),
                                            child: _Artwork(track: t, size: a.maxWidth, hero: !_embedded)),
                                  ),
                                ),
                              ),
                            ),
                          );
                          return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            artPanel,
                            const SizedBox(width: 56),
                            SizedBox(
                              width: ctrlW,
                              child: _Controls(
                                track: t,
                                palette: p,
                                onClose: widget.onClose,
                                wide: true,
                                lyricsOn: _lyrics,
                                onLyrics: toggleLyrics,
                                queueOn: _queue,
                                onQueue: toggleQueue,
                              ),
                            ),
                            // Tercera columna de la letra: entra con fundido.
                            if (threeCols) ...[
                              const SizedBox(width: 40),
                              _Appear(
                                key: const ValueKey('letra-col'),
                                child: Container(
                                  width: lyricsW,
                                  height: artMax,
                                  decoration: BoxDecoration(
                                    color: p.card.withValues(alpha: 0.55),
                                    borderRadius: BorderRadius.circular(kRedondeo ? (22) : 0),
                                    border: Border.all(color: p.line),
                                  ),
                                  child: LyricsView(track: t),
                                ),
                              ),
                            ],
                          ]);
                        }),
                      ),
                    ),
                  ]),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    width: _queue ? queueW + 16 : 0,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: queueW + 16,
                        maxWidth: queueW + 16,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 14, 16, 16),
                          child: _QueueGlass(
                            child: QueueView(
                              onClose: toggleQueue,
                              closeTooltip: tr('Cerrar la cola  (Esc)'),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  ]),
                ]);
              }
              // Ventana angosta: la cola lateral no entra (ahí se usa la hoja inferior).
              if (_queue) WidgetsBinding.instance.addPostFrameCallback((_) => _queue = false);
              final art = (c.maxWidth - 56).clamp(160.0, c.maxHeight * 0.46);
              return Stack(children: [
                Positioned.fill(child: _Backdrop(track: t)),
                Column(children: [
                top,
                const Spacer(),
                // Carátula ↔ letra con fundido de entrada (antes instantáneo).
                _lyrics
                    ? Expanded(flex: 6, child: _Appear(key: const ValueKey('letra'), child: LyricsView(track: t)))
                    : _Appear(key: const ValueKey('caratula'), child: _Artwork(track: t, size: art, hero: !_embedded)),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: _Controls(track: t, palette: p, onClose: widget.onClose),
                ),
                const SizedBox(height: 18),
              ]),
              ]);
            });
          },
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar(
      {required this.palette, required this.lyricsOn, required this.onLyrics, required this.onClose, this.compact = false});
  final bool compact;
  final Palette palette;
  final VoidCallback onClose;
  final bool lyricsOn;
  final VoidCallback onLyrics;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
      child: Row(children: [
        IconButton(
          icon: Icon(Icons.keyboard_arrow_down_rounded, size: 30, color: p.text),
          onPressed: onClose,
          tooltip: tr('Cerrar (o arrastrá hacia abajo)'),
        ),
        Expanded(child: Center(child: Text(lyricsOn ? tr('LETRA') : tr('REPRODUCIENDO'), style: labelStyle(p)))),
        if (compact) const SizedBox(width: 48),
        if (!compact) ...[
        IconButton(
          icon: AppIcon(lyricsOn ? Icons.album_rounded : Icons.lyrics_outlined, color: lyricsOn ? p.accentInk : p.text),
          onPressed: onLyrics,
          tooltip: lyricsOn ? tr('Ver carátula') : tr('Ver letra'),
        ),
        IconButton(
          icon: Icon(Icons.queue_music_rounded, color: p.text),
          onPressed: () => showQueueSheet(context),
          tooltip: tr('Cola de reproducción'),
        ),
        ],
      ]),
    );
  }
}


/// Entrada suave (fundido + crecer apenas) la primera vez que se construye.
/// Para contenido que cambia de forma de lugar (no sirve un AnimatedSwitcher).
class _Appear extends StatelessWidget {
  const _Appear({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: kAnim,
        curve: kAnimCurve,
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.scale(scale: 0.96 + 0.04 * v, child: c)),
        child: child,
      );
}

/// Transición de cambio de canción con DIRECCIÓN: con "siguiente" la carátula
/// vieja sale hacia la izquierda y la nueva entra desde la derecha (al revés
/// con "anterior"); una lista nueva aparece con un fundido. Sirve para la
/// carátula ([far] = recorrido largo) y para el título.
AnimatedSwitcherTransitionBuilder trackSwitch(Key current, {double far = 0.55, double scale = 0.9}) =>
    (child, anim) {
      final dir = audio.lastDir.toDouble();
      final a = CurvedAnimation(parent: anim, curve: kAnimCurve);
      if (dir == 0) {
        return FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.95, end: 1.0).animate(a), child: child),
        );
      }
      // La nueva entra por el lado de la dirección; la vieja (su animación va
      // de 1 a 0) se va por el lado contrario.
      final incoming = child.key == current;
      final from = Offset(incoming ? dir * far : -dir * far, 0);
      // La que se va no participa de la animación entre pantallas (Hero): así
      // nunca hay dos carátulas "compartidas" a la vez.
      if (!incoming) child = HeroMode(enabled: false, child: child);
      return SlideTransition(
        position: Tween(begin: from, end: Offset.zero).animate(a),
        child: FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: scale, end: 1.0).animate(a), child: child),
        ),
      );
    };

Widget _stackLayout(Widget? cur, List<Widget> prev, {Alignment alignment = Alignment.center}) =>
    Stack(alignment: alignment, clipBehavior: Clip.none, children: [...prev, if (cur != null) cur]);

class _Artwork extends StatefulWidget {
  const _Artwork({required this.track, required this.size, this.hero = true});
  final Track track;
  final double size;
  final bool hero;
  @override
  State<_Artwork> createState() => _ArtworkState();
}

class _ArtworkState extends State<_Artwork> with SingleTickerProviderStateMixin {
  // CARRUSEL QUE SIGUE AL DEDO (como Apple Music / Spotify):
  //  · Mientras arrastrás, la carátula se mueve EXACTAMENTE con el dedo y la
  //    de la canción siguiente (o anterior) entra desde el costado.
  //  · Al soltar: si alcanzó (un cuarto del ancho, o un "latigazo" rápido),
  //    termina de deslizarse SIGUIENDO LA VELOCIDAD del dedo y la canción
  //    cambia en ese mismo momento; si no, vuelve a su lugar.
  //  · Cuando el reproductor confirma el cambio, la carátula que ya quedó en
  //    el centro ES la nueva: no hay segunda animación ni espera.
  //  · Con los botones ⏮ ⏭ (o los auriculares) el carrusel se desliza solo.
  double _dx = 0;
  late final AnimationController _anim = AnimationController.unbounded(vsync: this)
    ..addListener(() => setState(() => _dx = _anim.value));
  String? _expect; // canción a la que se pasó deslizando (llega enseguida)
  double _expectAt = 0; // dónde queda esa canción (±un paso)

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  double get _step => widget.size + 28;

  /// Vecinas en la cola (con "repetir todo", de la punta se pasa a la otra).
  (Track?, Track?) _neighbors() {
    final q = audio.queueTracks;
    final i = audio.index;
    if (i < 0 || i >= q.length) return (null, null);
    final all = audio.repeatMode == 1;
    final prev = i > 0 ? q[i - 1] : (all && q.length > 1 ? q.last : null);
    final next = i < q.length - 1 ? q[i + 1] : (all && q.length > 1 ? q.first : null);
    return (prev, next);
  }

  @override
  void didUpdateWidget(covariant _Artwork old) {
    super.didUpdateWidget(old);
    if (old.track.path == widget.track.path) return;
    if (widget.track.path == _expect) {
      // Cambio hecho deslizando: la nueva ya está (o está llegando) al centro.
      // Se cambia la referencia SIN salto: lo que falta del recorrido sigue
      // desde donde está, con la misma suavidad.
      _expect = null;
      final cur = _anim.isAnimating ? _anim.value : _dx;
      final left = cur - _expectAt;
      _anim.stop();
      if (left.abs() < 1) {
        _anim.value = 0;
        _dx = 0;
      } else {
        _anim.value = left;
        _anim.animateTo(0, duration: Duration(milliseconds: (left.abs() / 3).clamp(80, 260).round()), curve: Curves.easeOutCubic);
      }
      return;
    }
    // Cambio por botón / auriculares / fin de canción: la nueva entra desde
    // el costado de la dirección (si se sabe) y la vieja se va.
    final dir = audio.lastDir;
    _anim.stop();
    if (dir == 0) {
      _dx = 0;
      return;
    }
    _anim.value = dir > 0 ? _step : -_step;
    _anim.animateTo(0, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  void _end(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final (prev, next) = _neighbors();
    var target = 0.0;
    final far = _dx.abs() > _step * 0.25;
    final flick = v.abs() > 650 && v.sign == _dx.sign;
    if ((far || flick) && _dx < 0 && next != null) target = -_step;
    if ((far || flick) && _dx > 0 && prev != null) target = _step;
    final dist = (target - _dx).abs();
    // Duración según lo que falta y la velocidad del dedo (rápido = rápido).
    final speed = v.abs().clamp(900.0, 4000.0);
    final ms = (dist / speed * 1000).clamp(140.0, 320.0).round();
    _anim.value = _dx;
    if (target == 0) {
      _anim.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOutBack);
      return;
    }
    // Cambia de canción YA (sin esperar a que termine el deslizamiento).
    _expect = (target < 0 ? next : prev)?.path;
    _expectAt = target;
    target < 0 ? audio.skipToNext() : audio.skipToPrevious();
    // (Si el reproductor tardara, al terminar se queda mostrando la nueva;
    // didUpdateWidget pone todo en su lugar cuando llega.)
    _anim.animateTo(target, duration: Duration(milliseconds: ms), curve: Curves.easeOutCubic);
    // Red de seguridad: si el cambio nunca llega (p. ej. no había adónde ir),
    // la carátula vuelve a su lugar en vez de quedarse corrida.
    final want = _expect;
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (mounted && _expect != null && _expect == want) {
        _expect = null;
        _anim.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
      }
    });
  }

  Widget _cover(Palette p, Track t, {bool hero = false}) {
    final size = widget.size;
    final cover = CoverArt(path: t.coverPath, seed: t.coverSeed, size: size, radius: 24);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(kRedondeo ? (24) : 0),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 40, offset: const Offset(0, 18)),
          BoxShadow(color: Colors.black.withValues(alpha: p.dark ? 0.55 : 0.2), blurRadius: 28, offset: const Offset(0, 14)),
        ],
      ),
      child: hero ? Hero(tag: 'cover', child: cover) : cover,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final size = widget.size;
    final (prev, next) = _neighbors();
    final moving = _dx != 0;
    // Más lejos del centro = un poco más chica y transparente (profundidad).
    Widget place(Widget child, double x) {
      final k = (x.abs() / _step).clamp(0.0, 1.0);
      return Transform.translate(
        offset: Offset(x, 0),
        child: Opacity(opacity: 1 - 0.35 * k, child: Transform.scale(scale: 1 - 0.1 * k, child: child)),
      );
    }

    return GestureDetector(
      onHorizontalDragStart: (_) {
        _anim.stop();
        _expect = null;
      },
      onHorizontalDragUpdate: (d) {
        var nx = _dx + (d.primaryDelta ?? 0);
        // Sin canción de ese lado: se estira poquito (resistencia).
        if ((nx > 0 && prev == null) || (nx < 0 && next == null)) nx = _dx + (d.primaryDelta ?? 0) * 0.3;
        setState(() => _dx = nx);
      },
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: () => _end(DragEndDetails(primaryVelocity: 0)),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(clipBehavior: Clip.none, children: [
          // Las vecinas están siempre armadas (así su imagen ya está cargada
          // al empezar a deslizar), pero sólo se ven mientras se mueve.
          if (prev != null) Opacity(opacity: moving ? 1 : 0, child: place(_cover(p, prev), _dx - _step)),
          if (next != null) Opacity(opacity: moving ? 1 : 0, child: place(_cover(p, next), _dx + _step)),
          place(KeyedSubtree(key: ValueKey(widget.track.path), child: _cover(p, widget.track, hero: widget.hero)), _dx),
        ]),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls(
      {required this.track,
      required this.palette,
      this.onClose,
      this.wide = false,
      this.lyricsOn = false,
      this.onLyrics,
      this.queueOn = false,
      this.onQueue});
  final Track track;
  final Palette palette;

  /// PC: título más grande y una fila de botones con nombre (Letra, Cola,
  /// Ecualizador, Agregar a lista, Velocidad) debajo de los controles.
  final bool wide;
  final bool lyricsOn;
  final VoidCallback? onLyrics;

  /// PC: abre/cierra el panel de la cola al costado (sin esto, la hoja inferior).
  final bool queueOn;
  final VoidCallback? onQueue;

  /// Para achicar el reproductor arrastrable (celular) antes de ir a otra página.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          // El título también cambia con dirección (acompaña a la carátula).
          Expanded(
            child: ClipRect(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                layoutBuilder: (c, prev) => _stackLayout(c, prev, alignment: Alignment.centerLeft),
                transitionBuilder: trackSwitch(ValueKey(track.path), far: 0.35, scale: 1),
                child: MarqueeText(track.title,
                    key: ValueKey(track.path),
                    style: TextStyle(
                        // (Nube, «Metro»: título grande y finito)
                        fontSize: wide ? 44 : 30,
                        height: 1.15,
                        fontWeight: FontWeight.w300,
                        letterSpacing: -1,
                        color: p.strong)),
              ),
            ),
          ),
          FavButton(track: track, size: 26),
        ]),
        const SizedBox(height: 4),
        // Artista, álbum y género se pueden tocar: llevan a su página.
        Align(
          alignment: Alignment.centerLeft,
          child: _Link(
            text: track.artist,
            icon: Icons.mic_external_on_rounded,
            tooltip: tr('Ir al artista'),
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.accentInk),
            onTap: () => goToArtist(context, track, closePlayer: onClose),
          ),
        ),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 2, runSpacing: 0, children: [
          _Link(
            text: track.album,
            icon: Icons.album_rounded,
            tooltip: tr('Ir al álbum'),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text),
            onTap: () => goToAlbum(context, track, closePlayer: onClose),
          ),
          if (genresOf(track.genre).isNotEmpty)
            _Link(
              text: genresOf(track.genre).first,
              icon: Icons.style_rounded,
              tooltip: tr('Ir al género'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.muted),
              onTap: () => goToGenre(context, track, closePlayer: onClose),
            ),
          if (track.format.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(track.format,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: p.faint)),
            ),
        ]),
        if (track.url != null) ...[
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: LinkButton(url: track.url!, compact: !wide)),
        ],
        SizedBox(height: wide ? 22 : 14),
        const SeekBar(),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ToggleIconButton(
              icon: Icons.shuffle_rounded,
              active: audio.shuffleOn,
              tooltip: audio.shuffleOn ? tr('Aleatorio: activado') : tr('Aleatorio: desactivado'),
              onTap: audio.toggleShuffle,
            ),
            IconButton(
              iconSize: 40,
              tooltip: tr('Anterior'),
              icon: Icon(Icons.skip_previous_rounded, color: p.strong),
              onPressed: audio.skipToPrevious,
            ),
            StreamBuilder<bool>(
              stream: audio.player.stream.playing,
              builder: (context, snap) {
                final playing = snap.data ?? audio.isPlaying;
                return Material(
                  color: p.primary,
                  shape: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
                  elevation: 6,
                  shadowColor: const Color(0x55000000),
                  child: InkWell(
                    customBorder: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
                    onTap: audio.playPause,
                    child: SizedBox(
                      width: 76,
                      height: 76,
                      child: PlayPauseIcon(playing: playing, size: 44, color: p.onPrimary),
                    ),
                  ),
                );
              },
            ),
            IconButton(
              iconSize: 40,
              tooltip: tr('Siguiente'),
              icon: Icon(Icons.skip_next_rounded, color: p.strong),
              onPressed: audio.skipToNext,
            ),
            ToggleIconButton(
              icon: audio.repeatMode == 2 ? Icons.repeat_one_rounded : Icons.repeat_rounded,
              active: audio.repeatMode != 0,
              tooltip: [tr('Repetir: no'), tr('Repetir: toda la cola'), tr('Repetir: esta canción')][audio.repeatMode],
              onTap: audio.cycleRepeat,
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (wide) ...[
          const SizedBox(height: 18),
          // PC: botones con nombre, juntos y a mano (antes la letra y la cola
          // estaban arriba de todo, lejos del resto).
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Pill(
              icon: lyricsOn ? Icons.album_rounded : Icons.lyrics_outlined,
              label: lyricsOn ? tr('Ocultar letra') : tr('Letra'),
              active: lyricsOn,
              onTap: onLyrics ?? () {},
            ),
            _Pill(
              icon: Icons.queue_music_rounded,
              label: queueOn ? tr('Ocultar cola') : tr('Cola'),
              active: queueOn,
              onTap: onQueue ?? () => showQueueSheet(context),
            ),
            ListenableBuilder(
              listenable: audioFx,
              builder: (_, __) => _Pill(
                icon: Icons.equalizer_rounded,
                label: tr('Ecualizador'),
                active: audioFx.eqOn || audioFx.replayGain != 'no',
                onTap: () => showEqualizer(context),
              ),
            ),
            _Pill(icon: Icons.playlist_add_rounded, label: tr('Agregar a lista'), onTap: () => addToPlaylist(context, [track])),
            ValueListenableBuilder(
              valueListenable: audio.sleep,
              builder: (_, st, __) => _Pill(
                icon: st == null ? Icons.bedtime_outlined : Icons.bedtime_rounded,
                label: st == null
                    ? tr('Temporizador')
                    : (st.endOfTrack ? tr('Para al terminar') : trf('Para en {0}', [sleepLeftText(st)])),
                active: st != null,
                onTap: () => showSleepTimer(context),
              ),
            ),
            ListenableBuilder(
              listenable: audioFx,
              builder: (_, __) => _Pill(
                icon: Icons.speed_rounded,
                label: trf('Velocidad {0}×', [audioFx.speed.toStringAsFixed(audioFx.speed == audioFx.speed.roundToDouble() ? 0 : 2)]),
                active: audioFx.speed != 1.0,
                onTap: () => showEqualizer(context),
              ),
            ),
          ]),
        ] else
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          ListenableBuilder(
            listenable: audioFx,
            builder: (_, __) => ToggleIconButton(
              icon: Icons.equalizer_rounded,
              active: audioFx.eqOn || audioFx.replayGain != 'no',
              tooltip: tr('Ecualizador y sonido'),
              diameter: 40,
              onTap: () => showEqualizer(context),
            ),
          ),
          IconButton(
            tooltip: tr('Agregar a una lista'),
            onPressed: () => addToPlaylist(context, [track]),
            icon: Icon(Icons.playlist_add_rounded, color: p.muted),
          ),
          // Temporizador: lunita gris como sus vecinos; prendido, con el tiempo.
          const SleepIconButton(),
          ListenableBuilder(
            listenable: audioFx,
            // Velocidad: distinta de 1× = píldora rellena (igual que los demás prendidos).
            builder: (_, __) {
              final on = audioFx.speed != 1.0;
              final (fill, ink) = toggleColors(p);
              return InkWell(
                borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
                onTap: () => showEqualizer(context),
                child: AnimatedContainer(
                  duration: kAnimFast,
                  curve: kAnimCurve,
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: on ? fill : Colors.transparent, borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0)),
                  child: Text('${audioFx.speed.toStringAsFixed(audioFx.speed == audioFx.speed.roundToDouble() ? 0 : 2)}×',
                      style: TextStyle(fontWeight: FontWeight.w800, color: on ? ink : p.muted)),
                ),
              );
            },
          ),
        ]),
      ],
    );
  }
}

/// Botón con ícono y nombre (fila de acciones del reproductor en PC).
class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, required this.onTap, this.active = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    // El estado activo/inactivo cambia de color e ícono con transición.
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
        onTap: onTap,
        child: AnimatedContainer(
          duration: kAnimFast,
          curve: kAnimCurve,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          // Prendido: RELLENO con el color de la carátula (con contraste
          // garantizado), no sólo un tinte suave que a veces no se notaba.
          decoration: BoxDecoration(
            color: active ? toggleColors(p).$1 : p.chip,
            borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
            border: Border.all(color: active ? toggleColors(p).$1 : p.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AnimatedSwitcher(
              duration: kAnimFast,
              transitionBuilder: fadeScaleTransition,
              child: AppIcon(icon, key: ValueKey('$icon$active'), size: 17, color: active ? toggleColors(p).$2 : p.text),
            ),
            const SizedBox(width: 7),
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: active ? toggleColors(p).$2 : p.text)),
          ]),
        ),
      ),
    );
  }
}

/// Panel "de vidrio" para la cola de PC sobre el fondo desenfocado del reproductor.
class _QueueGlass extends StatelessWidget {
  const _QueueGlass({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(kRedondeo ? (22) : 0),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          decoration: BoxDecoration(
            color: (p.dark ? const Color(0xFF0A101C) : Colors.white).withValues(alpha: p.dark ? 0.72 : 0.82),
            borderRadius: BorderRadius.circular(kRedondeo ? (22) : 0),
            border: Border.all(color: p.lineStrong),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Fondo del reproductor: la carátula muy desenfocada y oscurecida (o un
/// halo del color de acento si no hay carátula). Da profundidad y color.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.track});
  final Track track;
  @override
  Widget build(BuildContext context) {
    final path = track.coverPath;
    // RENDIMIENTO: el desenfoque es caro; en su propia capa se calcula una vez
    // y no en cada cuadro en que cambia algo del reproductor (barra, título).
    // (Nube, estilo Apple Music: fondo del color de la carátula, oscurecido, con
    // la carátula muy desenfocada encima y un velo para que se lea el blanco)
    final c = HSLColor.fromColor(accentCtl.colorCaratula.value);
    final base = c.withLightness(c.lightness.clamp(0.22, 0.34)).withSaturation(c.saturation.clamp(0.0, 0.55)).toColor();
    return RepaintBoundary(child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      child: Stack(key: ValueKey('${path ?? track.coverSeed}|${base.toARGB32()}'), fit: StackFit.expand, children: [
        ColoredBox(color: base),
        if (path != null)
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 70, sigmaY: 70, tileMode: TileMode.decal),
            child: Opacity(
              opacity: 0.42,
              child: Image.file(File(path), fit: BoxFit.cover, cacheWidth: 200, gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => const SizedBox()),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black.withValues(alpha: 0.05), Colors.black.withValues(alpha: 0.35)],
            ),
          ),
        ),
      ]),
    ));
  }
}

/// Texto tocable (artista / álbum / género) con su iconito; en PC se subraya
/// al pasar el mouse para que se note que lleva a algún lado.
class _Link extends StatefulWidget {
  const _Link({required this.text, required this.icon, required this.tooltip, required this.style, required this.onTap});
  final String text;
  final IconData icon;
  final String tooltip;
  final TextStyle style;
  final VoidCallback onTap;
  @override
  State<_Link> createState() => _LinkState();
}

class _LinkState extends State<_Link> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.style.color;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRedondeo ? (8) : 0),
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AppIcon(widget.icon, size: (widget.style.fontSize ?? 13) + 1, color: c?.withValues(alpha: 0.75)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(widget.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: widget.style.copyWith(
                      decoration: _hover ? TextDecoration.underline : null,
                      decorationColor: c,
                    )),
              ),
              Icon(Icons.chevron_right_rounded, size: (widget.style.fontSize ?? 13) + 2, color: c?.withValues(alpha: 0.5)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Barra de progreso: mientras se arrastra muestra la posición elegida y solo
/// salta al soltar (así no "tartamudea" el audio).
// ── COLA ───────────────────────────────────────────────────────────────────

void showQueueSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      builder: (ctx, scroll) => ValueListenableBuilder<int>(
        valueListenable: audio.changes,
        builder: (ctx, _, __) {
          final p = pal(ctx);
          final q = audio.queueTracks;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
              child: Row(children: [
                Expanded(child: Text(trf('COLA  •  {0} CANCIONES', [q.length]), style: labelStyle(p))),
                if (audio.shuffleOn)
                  Text(tr('ALEATORIO  '), style: labelStyle(p).copyWith(color: p.accentInk)),
                IconButton(
                  tooltip: tr('Guardar como lista'),
                  icon: Icon(Icons.playlist_add_rounded, color: p.muted),
                  onPressed: () async {
                    final name = await askName(ctx, title: tr('Guardar la cola como lista'), action: tr('Guardar'));
                    if (name != null) {
                      userData.createPlaylist(name, [for (final t in q) t.path]);
                      if (ctx.mounted) toast(ctx, trf('Lista “{0}” creada', [name]));
                    }
                  },
                ),
                IconButton(
                  tooltip: tr('Limpiar la cola'),
                  icon: Icon(Icons.clear_all_rounded, color: p.muted),
                  onPressed: q.length <= 1 ? null : audio.clearQueue,
                ),
              ]),
            ),
            Expanded(
              child: ReorderableListView.builder(
                scrollController: scroll,
                buildDefaultDragHandles: false,
                itemCount: q.length,
                onReorderItem: (a, b) => audio.moveInQueue(a, b >= a ? b + 1 : b),
                proxyDecorator: (child, _, __) =>
                    Material(color: p.card, elevation: 8, borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0), child: child),
                itemBuilder: (ctx, i) {
                  final t = q[i];
                  final isCur = i == audio.index;
                  return Dismissible(
                    key: ValueKey('${t.path}#$i'),
                    direction: isCur ? DismissDirection.none : DismissDirection.endToStart,
                    background: Container(
                      color: const Color(0xFFDC2626),
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      child: const Icon(Icons.remove_circle_outline_rounded, color: Colors.white),
                    ),
                    onDismissed: (_) => audio.removeFromQueue(i),
                    child: SizedBox(
                      height: 64,
                      child: TrackTile(
                        track: t,
                        subtitle: t.artist,
                        onTap: () => audio.jumpTo(i),
                        trailingExtra: ReorderableDragStartListener(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Icon(Icons.drag_handle_rounded, color: p.faint),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ]);
        },
      ),
    ),
  );
}
