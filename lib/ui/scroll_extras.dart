// DESPLAZAMIENTO CÓMODO EN LISTAS LARGAS (celular y PC)
//
// Se aplica SOLO, a todas las listas verticales de la app, desde el
// comportamiento de desplazamiento general ([AppScrollBehavior], puesto en
// MaterialApp). Así no hay que tocar cada pantalla y ninguna queda afuera.
//
//  · Celular: barra de desplazamiento ARRASTRABLE a la derecha. Aparece al
//    mover la lista; se agarra con el dedo y se lleva a cualquier punto
//    (antes no había barra y bajar hasta el final de 4000 canciones era
//    deslizar y deslizar).
//  · PC: la barra de siempre (ya se podía arrastrar con el mouse).
//  · Ambos: botón redondo chiquito "ir arriba / ir abajo" que aparece SOLO en
//    listas largas, mientras te movés, y apunta hacia donde ibas. Se esconde
//    solo a los pocos segundos o al llegar a la punta.
//  · PC: rueda del medio del mouse (como en el navegador). Un clic con la
//    rueda deja un ancla; mover el mouse hacia arriba/abajo desplaza la
//    lista, más rápido cuanto más lejos del ancla. Otro clic lo termina.
//    También funciona manteniendo la rueda apretada y soltándola.

import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../i18n.dart';
import 'theme.dart';
import 'widgets.dart';
import 'esquinas.dart';

bool get _desktop => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    final vertical = axisDirectionToAxis(details.direction) == Axis.vertical;
    if (_desktop || !vertical || details.controller == null) {
      return super.buildScrollbar(context, child, details);
    }
    // Celular: barra que se puede agarrar con el dedo (el área táctil es más
    // grande que la barra visible). Un poco separada del borde: en Android, con
    // la navegación por gestos, el sistema se queda con los toques que
    // empiezan pegados al borde (es el gesto de «atrás»). Queda visible 2,5 s
    // después de mover la lista (antes se iba enseguida y no daba tiempo a
    // agarrarla).
    final p = pal(context);
    return RawScrollbar(
      controller: details.controller,
      interactive: true,
      thickness: 7,
      radius: const Radius.circular(kRedondeo ? (8) : 0),
      crossAxisMargin: 5,
      minThumbLength: 56,
      timeToFade: const Duration(milliseconds: 2500),
      fadeDuration: const Duration(milliseconds: 250),
      thumbColor: p.text.withValues(alpha: 0.45),
      child: child,
    );
  }

  // Los extras (botón arriba/abajo, rueda del medio) se enganchan acá y no en
  // la barra: las pantallas que dibujan su propia barra apagan la automática,
  // y así igual los reciben.
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) {
    final inner = super.buildOverscrollIndicator(context, child, details);
    final c = details.controller;
    if (c == null || axisDirectionToAxis(details.direction) != Axis.vertical) return inner;
    return ScrollExtras(controller: c, reverse: axisDirectionIsReversed(details.direction), child: inner);
  }
}

class ScrollExtras extends StatefulWidget {
  const ScrollExtras({super.key, required this.controller, required this.child, this.reverse = false});
  final ScrollController controller;
  final Widget child;
  final bool reverse;
  @override
  State<ScrollExtras> createState() => _ScrollExtrasState();
}

class _ScrollExtrasState extends State<ScrollExtras> with SingleTickerProviderStateMixin {
  // ── Botón arriba/abajo
  /// 0 = escondido, 1 = "ir abajo", -1 = "ir arriba".
  int _jump = 0;
  Timer? _hide;

  // ── Rueda del medio
  /// Evento que ya tomó la lista más interna (si hay listas una dentro de otra,
  /// sólo la de más adentro responde al clic de la rueda).
  static PointerDownEvent? _claimed;
  late final Ticker _ticker = createTicker(_tick);
  Offset? _anchor;
  Offset _mouse = Offset.zero;
  bool _held = false; // la rueda sigue apretada desde que empezó
  bool _dragged = false; // se movió con la rueda apretada → al soltar termina
  Duration _last = Duration.zero;

  /// La lista que se movió por última vez (sacada de su aviso de desplazamiento).
  /// Sirve aunque el controlador lo compartan varias listas (en ese caso
  /// [widget.controller].position no sabe a cuál referirse).
  ScrollPosition? _seen;

  ScrollPosition? get _pos {
    final s = _seen;
    if (s != null && widget.controller.positions.contains(s)) return s;
    return widget.controller.positions.length == 1 ? widget.controller.position : null;
  }

  @override
  void dispose() {
    _hide?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  // Lista "larga": más de 3 pantallas. En las cortas el botón sobra.
  bool _long(ScrollMetrics m) => m.maxScrollExtent > m.viewportDimension * 3;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    final ctx = n.context;
    if (ctx != null) _seen = Scrollable.maybeOf(ctx)?.position ?? _seen;
    if (n is ScrollUpdateNotification && n.dragDetails != null || n is UserScrollNotification) {
      final m = n.metrics;
      if (!_long(m)) return false;
      int dir = 0;
      if (n is ScrollUpdateNotification) {
        final d = n.scrollDelta ?? 0;
        if (d.abs() > 0.5) dir = d > 0 ? 1 : -1;
      } else if (n is UserScrollNotification) {
        dir = switch (n.direction) {
          ScrollDirection.reverse => 1,
          ScrollDirection.forward => -1,
          ScrollDirection.idle => 0,
        };
      }
      if (widget.reverse) dir = -dir;
      if (dir != 0) {
        // Ya cerca de la punta hacia la que vas: no hace falta el botón.
        final near = dir > 0 ? m.extentAfter < m.viewportDimension : m.extentBefore < m.viewportDimension;
        final want = near ? 0 : dir;
        if (want != _jump) setState(() => _jump = want);
      }
      _hide?.cancel();
      _hide = Timer(const Duration(milliseconds: 2600), () {
        if (mounted && _jump != 0) setState(() => _jump = 0);
      });
    }
    return false;
  }

  void _doJump() {
    final pos = _pos;
    if (pos == null) return;
    final toEnd = (_jump > 0) != widget.reverse;
    pos.jumpTo(toEnd ? pos.maxScrollExtent : pos.minScrollExtent);
    setState(() => _jump = 0);
  }

  // ── Rueda del medio ──────────────────────────────────────────────────────

  void _down(PointerDownEvent e) {
    if (_anchor != null) {
      // Cualquier clic mientras está activo lo termina.
      _stop();
      return;
    }
    if (e.kind != PointerDeviceKind.mouse || e.buttons & kMiddleMouseButton == 0) return;
    if (identical(_claimed, e)) return;
    final pos = _pos;
    if (pos == null || pos.maxScrollExtent <= 0) return;
    _claimed = e;
    setState(() {
      _anchor = e.localPosition;
      _mouse = e.localPosition;
      _held = true;
      _dragged = false;
    });
    _last = Duration.zero;
    _ticker.start();
  }

  void _move(Offset p) {
    if (_anchor == null) return;
    _mouse = p;
    if (_held && (p - _anchor!).distance > 14) _dragged = true;
  }

  void _up(PointerUpEvent e) {
    if (_anchor == null) return;
    _held = false;
    // Mantuvo la rueda y arrastró: al soltar termina. Si fue un clic, sigue.
    if (_dragged) _stop();
  }

  void _stop() {
    _ticker.stop();
    if (mounted) setState(() => _anchor = null);
  }

  void _tick(Duration t) {
    final dt = (_last == Duration.zero ? 16 : (t - _last).inMicroseconds / 1000.0) / 1000.0;
    _last = t;
    final pos = _pos;
    final a = _anchor;
    if (pos == null || a == null) return _stop();
    final d = _mouse.dy - a.dy;
    const dead = 12.0;
    if (d.abs() <= dead) return;
    // Más lejos del ancla = más rápido (crece un poco más que en línea recta).
    final over = d.abs() - dead;
    final speed = (over * 7 + over * over * 0.06) * (d.sign) * (widget.reverse ? -1 : 1);
    final next = (pos.pixels + speed * dt).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (next != pos.pixels) pos.jumpTo(next);
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final a = _anchor;
    Widget child = NotificationListener<ScrollNotification>(onNotification: _onScroll, child: widget.child);
    if (_desktop) {
      child = Listener(
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerMove: (e) => _move(e.localPosition),
        onPointerHover: (e) => _move(e.localPosition),
        // Mientras está activo, el clic que lo termina no llega a la lista
        // (si no, además de frenar, reproducía la canción de abajo del mouse).
        child: MouseRegion(
          cursor: a != null ? SystemMouseCursors.allScroll : MouseCursor.defer,
          child: AbsorbPointer(absorbing: a != null, child: child),
        ),
      );
    }
    return Stack(children: [
      child,
      // Ancla de la rueda del medio (círculo con flechas, como en el navegador).
      if (a != null)
        Positioned(
          left: a.dx - 17,
          top: a.dy - 17,
          child: IgnorePointer(
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: p.card.withValues(alpha: 0.92),
                shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle),
                border: Border.all(color: p.lineStrong),
                boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8)],
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.keyboard_arrow_up_rounded, size: 15, color: p.text),
                Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: p.text),
              ]),
            ),
          ),
        ),
      // Botón ir arriba / ir abajo.
      Positioned(
        right: _desktop ? 22 : 14,
        bottom: 16,
        child: IgnorePointer(
          ignoring: _jump == 0,
          child: AnimatedOpacity(
            duration: kAnimFast,
            opacity: _jump == 0 ? 0 : 1,
            child: AnimatedScale(
              duration: kAnimFast,
              curve: kAnimCurve,
              scale: _jump == 0 ? 0.7 : 1,
              // (Semantics y no Tooltip: algunas listas viven fuera de la capa
              // de ventanas emergentes y el Tooltip ahí falla.)
              child: Semantics(
                button: true,
                label: _jump < 0 ? tr('Ir al principio') : tr('Ir al final'),
                child: Material(
                  color: p.card,
                  elevation: 3,
                  shadowColor: Colors.black54,
                  shape: (kRedondeo ? CircleBorder(side: BorderSide(color: p.lineStrong)) : RoundedRectangleBorder(side: BorderSide(color: p.lineStrong))),
                  child: InkWell(
                    customBorder: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
                    onTap: _doJump,
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: AnimatedRotation(
                        duration: kAnimFast,
                        turns: _jump < 0 ? 0.5 : 0,
                        child: Icon(Icons.vertical_align_bottom_rounded, size: 21, color: p.accentInk),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
