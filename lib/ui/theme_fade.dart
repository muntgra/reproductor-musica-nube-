// CAMBIO DE TEMA SUAVE (claro ↔ oscuro)
//
// Antes el cambio era instantáneo: un golpe de luz. Ahora, justo antes de
// cambiar, se saca una "foto" de toda la pantalla (incluye ventanas y paneles
// abiertos), se aplica el tema nuevo por debajo y la foto se desvanece en
// ~1 segundo. Se ve como un fundido continuo de un tema al otro y no obliga a
// redibujar la app cuadro por cuadro (no consume casi nada).
// Vale para el botón de tema, Ctrl+T, los ajustes y el cambio automático por
// horario.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'theme.dart';

class ThemeFade extends StatefulWidget {
  const ThemeFade({super.key, required this.child});
  final Widget child;
  @override
  State<ThemeFade> createState() => _ThemeFadeState();
}

class _ThemeFadeState extends State<ThemeFade> with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  ui.Image? _shot;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _clear();
    });

  @override
  void initState() {
    super.initState();
    ThemeController.transition = _run;
  }

  @override
  void dispose() {
    if (ThemeController.transition == _run) ThemeController.transition = null;
    _c.dispose();
    _shot?.dispose();
    super.dispose();
  }

  void _clear() {
    final old = _shot;
    if (mounted) setState(() => _shot = null);
    old?.dispose();
  }

  Future<void> _run(VoidCallback change) async {
    ui.Image? img;
    try {
      final ro = _boundary.currentContext?.findRenderObject();
      if (ro is RenderRepaintBoundary && mounted) {
        // Resolución algo menor que la pantalla: es una foto que se desvanece,
        // no hace falta nitidez perfecta y así la captura es instantánea.
        final dpr = MediaQuery.devicePixelRatioOf(context);
        // (La mitad de la resolución: la foto se desvanece enseguida y así la
        // captura cuesta la cuarta parte.)
        img = await ro.toImage(pixelRatio: (dpr * 0.5).clamp(0.5, 1.5));
      }
    } catch (_) {
      img = null;
    }
    if (!mounted || img == null) {
      change();
      return;
    }
    _shot?.dispose();
    // 1) Primero se muestra la foto (el usuario ve la pantalla igual que antes).
    setState(() => _shot = img);
    await WidgetsBinding.instance.endOfFrame;
    // 2) Debajo de la foto quieta se cambia el tema: el cuadro "pesado" en el
    //    que se redibuja toda la app queda tapado y no se nota como tirón.
    change();
    await WidgetsBinding.instance.endOfFrame;
    // 3) Recién con todo ya dibujado empieza el fundido (fluido desde el
    //    primer cuadro, sin un salto al principio).
    if (mounted) _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      RepaintBoundary(key: _boundary, child: widget.child),
      if (_shot != null)
        Positioned.fill(
          child: IgnorePointer(
            child: FadeTransition(
              opacity: ReverseAnimation(CurvedAnimation(parent: _c, curve: Curves.easeInOutCubic)),
              child: RawImage(image: _shot, fit: BoxFit.fill),
            ),
          ),
        ),
    ]);
  }
}
