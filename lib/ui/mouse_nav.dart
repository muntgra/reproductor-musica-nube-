// BOTONES LATERALES DEL MOUSE (Atrás / Adelante) — sólo PC.
//
// Envuelve toda la app (lo coloca MaterialApp.builder en main.dart) y escucha
// los botones extra del mouse, que Flutter informa como kBackMouseButton y
// kForwardMouseButton. Los mismos botones también pueden llegar desde Windows
// como comandos de ventana (media_controls.cpp → navButton); navButton()
// descarta el duplicado.
//
// Qué hace Atrás, en este orden (lo primero que aplique):
//  1. si hay algo abierto encima (reproductor grande, ajustes, un cartel o un
//     menú) lo cierra — es lo mismo que haría Esc o la flecha atrás de Android;
//  2. interfaz de PC: borra una búsqueda escrita o vuelve a la pantalla
//     anterior del historial (DesktopNav.historyBack);
//  3. ventana angosta (interfaz de celular): lo mismo que el botón atrás del
//     celular (cierra el reproductor, vuelve a Canciones…).
// Adelante rehace el último Atrás de la interfaz de PC.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../services/desktop_tray.dart';
import '../services/media_buttons.dart';
import 'desktop.dart';

class MouseNav extends StatefulWidget {
  final Widget child;
  const MouseNav({super.key, required this.child});

  @override
  State<MouseNav> createState() => _MouseNavState();
}

class _MouseNavState extends State<MouseNav> {
  @override
  void initState() {
    super.initState();
    onNavButton = _handle;
  }

  @override
  void dispose() {
    if (onNavButton == _handle) onNavButton = null;
    super.dispose();
  }

  bool get _desktopLayout => MediaQuery.sizeOf(context).width >= 860;

  void _handle(bool forward) {
    if (!mounted) return;
    final nav = DesktopTray.instance.navigatorKey.currentState;
    if (forward) {
      // Adelante sólo tiene sentido sin nada abierto encima.
      if (_desktopLayout && !_somethingOnTop()) desktopNav.historyForward();
      return;
    }
    if (_somethingOnTop()) {
      nav?.maybePop();
      return;
    }
    if (_desktopLayout) {
      desktopNav.historyBack();
    } else {
      nav?.maybePop();
    }
  }

  /// ¿Hay una pantalla, cartel, menú o panel de ajustes abierto encima?
  /// (el panel de ajustes se registra como paso "interno" de la ruta principal).
  bool _somethingOnTop() {
    final top = routeWatch.top;
    if (top == null) return false;
    return !top.isFirst || top.willHandlePopInternally;
  }

  void _onDown(PointerDownEvent e) {
    if (e.kind != PointerDeviceKind.mouse) return;
    if (e.buttons & kBackMouseButton != 0) navButton(false);
    if (e.buttons & kForwardMouseButton != 0) navButton(true);
  }

  @override
  Widget build(BuildContext context) =>
      Listener(behavior: HitTestBehavior.translucent, onPointerDown: _onDown, child: widget.child);
}
