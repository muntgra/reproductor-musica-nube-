// REPRODUCTOR ARRASTRABLE (diseño de celular; en ventana angosta de PC funciona con el mouse)
//
// Envuelve una pantalla (inicio, álbum, búsqueda) y le agrega abajo la barrita
// del reproductor. El reproductor completo NO es otra pantalla: es un panel que
// sigue al dedo:
//   - arrastrar la barrita hacia arriba → se va agrandando con el dedo;
//   - arrastrar el reproductor grande hacia abajo → se achica;
//   - al soltar, termina de abrirse o cerrarse según cuánto/qué tan rápido se movió;
//   - tocar la barrita también lo abre; la flecha ⌄ o el botón "atrás" lo cierran;
//   - deslizar la barrita a los costados → canción siguiente / anterior.
// Los paneles que se abren desde el reproductor (ecualizador, cola, temporizador)
// aparecen por encima porque el panel vive dentro de la pantalla, debajo del
// Navigator.

import 'package:flutter/material.dart';

import '../core.dart';
import 'home.dart';
import 'now_playing.dart';
import 'theme.dart';
import 'esquinas.dart';

class PlayerHost extends StatefulWidget {
  const PlayerHost({super.key, required this.child, this.bottom});
  final Widget child;

  /// Algo fijo DEBAJO de la barrita del reproductor (la barra de pestañas de
  /// la pantalla principal). El reproductor grande, al abrirse, lo tapa.
  final Widget? bottom;

  @override
  State<PlayerHost> createState() => PlayerHostState();
}

class PlayerHostState extends State<PlayerHost> with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320))
    ..addStatusListener((_) {
      if (mounted) setState(() {});
    });

  /// Alto disponible: convierte píxeles arrastrados en fracción 0..1.
  double _h = 800;

  /// ¿Está abierto (o abriéndose) el reproductor grande?
  bool get isOpen => _c.value > 0.01;

  void expand() => _c.animateTo(1, curve: Curves.easeOutCubic);
  void collapse() => _c.animateTo(0, curve: Curves.easeOutCubic);

  @override
  void dispose() {
    _c.dispose();
    _miniBack.dispose();
    _miniDx.dispose();
    super.dispose();
  }

  void _dragUpdate(DragUpdateDetails d) => _c.value = (_c.value - (d.primaryDelta ?? 0) / _h).clamp(0.0, 1.0);

  void _dragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v < -500) {
      expand();
    } else if (v > 500) {
      collapse();
    } else {
      _c.value > 0.4 ? expand() : collapse();
    }
  }

  // Deslizar la barrita a los costados cambia de canción (con recorrido real;
  // ver TrackSwipe en theme.dart). Un "arrastre" sin movimiento es un toque.
  final _swipe = TrackSwipe();
  // La barrita SIGUE AL DEDO mientras se desliza (antes quedaba quieta y el
  // cambio llegaba recién al soltar, con sensación de demora). Al soltar
  // vuelve a su lugar enseguida y, si alcanzó, la canción ya cambió.
  final _miniDx = ValueNotifier<double>(0);
  late final AnimationController _miniBack = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
    ..addListener(() => _miniDx.value = _miniFrom * (1 - Curves.easeOutCubic.transform(_miniBack.value)));
  double _miniFrom = 0;

  void _swipeStart(DragStartDetails d) {
    _miniBack.stop();
    _swipe.start(d);
  }

  void _swipeUpdate(DragUpdateDetails d) {
    _swipe.update(d);
    _miniDx.value += (d.primaryDelta ?? 0) * 0.8;
  }

  void _swipeTrack(DragEndDetails d) {
    _miniFrom = _miniDx.value;
    _miniBack.forward(from: 0);
    if (_swipe.end(d, next: audio.skipToNext, previous: audio.skipToPrevious)) expand();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: audio.changes,
      builder: (context, _, __) {
        final has = audio.current != null;
        if (!has && _c.value > 0) _c.value = 0;
        final open = has && _c.value > 0.01;
        return PopScope(
          // "Atrás" con el reproductor grande abierto: lo achica en vez de salir.
          canPop: !open,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) collapse();
          },
          child: LayoutBuilder(builder: (context, box) {
            _h = box.maxHeight;
            return Stack(children: [
              Column(children: [
                Expanded(child: widget.child),
                // Barrita: se desvanece a medida que sube el panel.
                AnimatedBuilder(
                  animation: _c,
                  builder: (context, child) => IgnorePointer(
                    ignoring: _c.value > 0.5,
                    child: Opacity(opacity: (1 - _c.value * 2.2).clamp(0.0, 1.0), child: child),
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragUpdate: has ? _dragUpdate : null,
                    onVerticalDragEnd: has ? _dragEnd : null,
                    onHorizontalDragStart: has ? _swipeStart : null,
                    onHorizontalDragUpdate: has ? _swipeUpdate : null,
                    onHorizontalDragEnd: has ? _swipeTrack : null,
                    // Con barra de pestañas abajo, el margen del sistema (gestos)
                    // lo pone la barra de pestañas, no la barrita.
                    child: MediaQuery.removePadding(
                      context: context,
                      removeBottom: widget.bottom != null,
                      // Capa propia: la barra de progreso se actualiza sin redibujar la pantalla.
                      child: ValueListenableBuilder<double>(
                        valueListenable: _miniDx,
                        child: RepaintBoundary(child: MiniPlayer(onOpen: expand)),
                        builder: (_, dx, c) => dx == 0
                            ? c!
                            : Transform.translate(
                                offset: Offset(dx, 0),
                                child: Opacity(opacity: (1 - dx.abs() / 400).clamp(0.4, 1.0), child: c),
                              ),
                      ),
                    ),
                  ),
                ),
                if (widget.bottom != null) widget.bottom!,
              ]),
              if (has)
                AnimatedBuilder(
                  animation: _c,
                  builder: (context, child) {
                    final t = _c.value;
                    if (t <= 0) return const SizedBox.shrink();
                    return Stack(children: [
                      // Fondo que se oscurece mientras sube el reproductor.
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ColoredBox(color: Colors.black.withValues(alpha: 0.4 * t)),
                        ),
                      ),
                      Positioned.fill(
                        child: Transform.translate(
                          offset: Offset(0, (1 - t) * box.maxHeight),
                          child: ClipRRect(
                            borderRadius: BorderRadius.vertical(top: Radius.circular(kRedondeo ? (22 * (1 - t)) : 0)),
                            child: child,
                          ),
                        ),
                      ),
                    ]);
                  },
                  // El panel se construye una sola vez por apertura; la animación
                  // sólo lo desplaza (no lo reconstruye en cada cuadro).
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onVerticalDragUpdate: _dragUpdate,
                    onVerticalDragEnd: _dragEnd,
                    child: RepaintBoundary(child: NowPlayingScreen(onClose: collapse)),
                  ),
                ),
            ]);
          }),
        );
      },
    );
  }
}
