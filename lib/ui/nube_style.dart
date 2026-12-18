// =============================================================================
//  ESTÉTICA «NUBE» — lo que distingue a Música JB Nube de Música JB a la vista
// =============================================================================
//  Misma estructura que Música JB (mismas pantallas, mismos botones, mismo lugar
//  para cada cosa), pero otra piel:
//   · CIELO DE FONDO ([CieloFondo]): en vez de un color liso, un cielo con luces
//     suaves (celeste, índigo y turquesa, teñidas con el color de lo que suena) y
//     nubes muy tenues. Cambia de color despacio cuando cambia la carátula.
//   · VIDRIO ([vidrio]): la barra lateral, la barra del reproductor, los paneles
//     y las pestañas del celular FLOTAN sobre ese cielo, con bordes redondeados,
//     fondo translúcido y un filo de luz arriba — como paneles de vidrio.
//   · NUBE CONECTADA ([EstadoNube]): el estado de la conexión PC ↔ celular
//     siempre a la vista (barra lateral de la PC, arriba en el celular).
//  Rendimiento: el cielo se dibuja UNA vez (capa propia) y solo se repinta al
//  cambiar el color o el tema; el vidrio no usa desenfoque en tiempo real.
// =============================================================================

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core.dart';
import '../i18n.dart';
import '../services/pc_link.dart';
import 'theme.dart';
import 'widgets.dart';
import 'esquinas.dart';

const _cielo = Color(0xFF38BDF8); // celeste
const _indigo = Color(0xFF6366F1);
const _turquesa = Color(0xFF22D3EE);

/// El cielo de fondo de toda la app.
class CieloFondo extends StatelessWidget {
  const CieloFondo({super.key});

  /// CIELO DE FONDO (primera estética de Nube). Con el rediseño tipo Apple Music
  /// (dic 2026) el fondo es blanco liso: queda apagado. Con true vuelve el cielo
  /// con luces y nubes (todo el código sigue acá).
  static const activo = false;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    if (!activo) return ColoredBox(color: p.bg);
    return ListenableBuilder(
      listenable: accentCtl,
      builder: (context, _) => TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: accentCtl.color),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, acento, _) => RepaintBoundary(
          child: CustomPaint(
            painter: _PintorCielo(dark: p.dark, base: p.bg, acento: acento ?? accentCtl.color),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _PintorCielo extends CustomPainter {
  _PintorCielo({required this.dark, required this.base, required this.acento});
  final bool dark;
  final Color base, acento;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..color = base);
    final lado = math.max(size.width, size.height);
    void luz(Offset centro, double radio, Color c, double alfa) {
      canvas.drawRect(
        r,
        Paint()
          ..shader = RadialGradient(colors: [c.withValues(alpha: alfa), c.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: centro, radius: radio)),
      );
    }

    final k = dark ? 1.0 : 0.85;
    // luz principal arriba a la izquierda: celeste teñido de lo que suena
    luz(Offset(size.width * 0.12, -lado * 0.08), lado * 0.75, Color.lerp(_cielo, acento, 0.45)!, 0.26 * k);
    // índigo a la derecha
    luz(Offset(size.width * 1.02, size.height * 0.18), lado * 0.6, Color.lerp(_indigo, acento, 0.25)!, 0.18 * k);
    // turquesa abajo
    luz(Offset(size.width * 0.45, size.height * 1.15), lado * 0.6, _turquesa, 0.12 * k);
    // nubes: tres manchas largas y muy tenues, arriba
    final nube = Paint()
      ..color = (dark ? Colors.white : Colors.white).withValues(alpha: dark ? 0.035 : 0.55)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, lado * 0.035);
    for (final (x, y, w, h) in const [(0.18, 0.06, 0.38, 0.07), (0.62, 0.11, 0.30, 0.055), (0.86, 0.035, 0.22, 0.05)]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(size.width * x, size.height * y), width: size.width * w, height: size.height * h), nube);
    }
  }

  @override
  bool shouldRepaint(_PintorCielo o) => o.dark != dark || o.base != base || o.acento != acento;
}

/// BARRAS «DE VIDRIO» al estilo Apple Music (rediseño dic 2026): casi blancas,
/// apenas translúcidas, con una línea finita del lado indicado. Las usan la barra
/// de pestañas, la barrita del reproductor, la barra lateral y la barra del
/// reproductor de la PC.
BoxDecoration barraApple(Palette p, {bool arriba = false, bool abajo = false, bool derecha = false, bool izquierda = false, Color? fondo}) {
  final l = BorderSide(color: p.lineStrong, width: 0.6);
  return BoxDecoration(
    color: fondo ?? (p.dark ? const Color(0xF21C1C1E) : const Color(0xF5F9F9F9)),
    border: Border(
      top: arriba ? l : BorderSide.none,
      bottom: abajo ? l : BorderSide.none,
      right: derecha ? l : BorderSide.none,
      left: izquierda ? l : BorderSide.none,
    ),
  );
}

/// Superficie de vidrio sobre el cielo (paneles que flotan; primera estética de Nube).
BoxDecoration vidrio(Palette p, {double radio = 22, bool sombra = true, bool fuerte = false}) => BoxDecoration(
      borderRadius: BorderRadius.circular(kRedondeo ? (radio) : 0),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: p.dark
            ? [Color.fromRGBO(30, 41, 59, fuerte ? 0.86 : 0.62), Color.fromRGBO(15, 23, 42, fuerte ? 0.9 : 0.66)]
            : [Color.fromRGBO(255, 255, 255, fuerte ? 0.94 : 0.80), Color.fromRGBO(255, 255, 255, fuerte ? 0.88 : 0.66)],
      ),
      border: Border.all(color: p.dark ? const Color(0x1FDCE8FF) : const Color(0x1A0F2A5A)),
      boxShadow: sombra
          ? [
              BoxShadow(color: (p.dark ? Colors.black : const Color(0xFF1E3A8A)).withValues(alpha: p.dark ? 0.35 : 0.08), blurRadius: 30, offset: const Offset(0, 12)),
            ]
          : null,
    );

/// El filo de luz de arriba de un panel de vidrio (va como primer hijo de un Stack).
class FiloDeLuz extends StatelessWidget {
  const FiloDeLuz({super.key, this.radio = 22});
  final double radio;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          height: 1.2,
          margin: EdgeInsets.symmetric(horizontal: radio * 0.9),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: pal(context).dark ? 0.22 : 0.9),
              Colors.white.withValues(alpha: 0),
            ]),
          ),
        ),
      );
}

/// El estado de la NUBE (conexión PC ↔ celular), siempre a la vista.
///  · PC: «Compartiendo con N celulares» / «Sin compartir».
///  · Celular: «PC-de-Javier» con un punto verde (conectada), ámbar (buscando)
///    o rojo (no responde); o «Música del celular».
/// Tocarlo abre Ajustes.
class EstadoNube extends StatelessWidget {
  const EstadoNube({super.key, this.compacto = false, required this.onTap});
  final bool compacto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: conexionPc,
        builder: (context, _) {
          final p = pal(context), c = conexionPc;
          late final String texto, detalle;
          late final Color punto;
          if (c.esPc) {
            final n = c.aparatos.length;
            texto = c.compartiendo ? tr('Compartiendo') : tr('Sin compartir');
            detalle = !c.compartiendo
                ? tr('Tocá para compartir con el celular')
                : n == 0
                    ? tr('Ningún celular conectado')
                    : (n == 1 ? tr('1 celular conectado') : trf('{0} celulares conectados', [n]));
            punto = c.compartiendo ? const Color(0xFF22C55E) : p.faint;
          } else if (c.usando) {
            texto = c.pcNombre ?? 'PC';
            detalle = switch (c.estado) {
              EstadoPc.sinRespuesta => tr('No responde'),
              EstadoPc.buscando => tr('Buscando…'),
              _ => c.trayendo ? tr('Actualizando…') : tr('Conectada'),
            };
            punto = switch (c.estado) {
              EstadoPc.sinRespuesta => const Color(0xFFEF4444),
              EstadoPc.buscando => const Color(0xFFF59E0B),
              _ => const Color(0xFF22C55E),
            };
          } else {
            texto = tr('Música del celular');
            detalle = c.conectado ? tr('La de la PC está apagada') : tr('Tocá para conectar tu PC');
            punto = p.faint;
          }
          final icono = Stack(clipBehavior: Clip.none, children: [
            Icon(c.esPc ? Icons.cloud_upload_rounded : Icons.cloud_rounded, size: compacto ? 22 : 20, color: p.accentInk),
            Positioned(
              right: -2,
              bottom: -1,
              child: _Latido(
                activo: punto == const Color(0xFF22C55E) && (c.compartiendo || c.usando),
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(color: punto, shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle), border: Border.all(color: p.card, width: 1.6)),
                ),
              ),
            ),
          ]);
          if (compacto) {
            return Tooltip(
              message: '$texto · $detalle',
              child: IconButton(onPressed: onTap, icon: icono),
            );
          }
          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(kRedondeo ? (16) : 0),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
                  color: p.dark ? const Color(0xFF2C2C2E) : Colors.white,
                  border: Border.all(color: p.line),
                ),
                child: Row(children: [
                  icono,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.strong)),
                      Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: p.muted)),
                    ]),
                  ),
                ]),
              ),
            ),
          );
        },
      );
}

/// El punto verde «late» despacio mientras la conexión está viva.
class _Latido extends StatefulWidget {
  const _Latido({required this.activo, required this.child});
  final bool activo;
  final Widget child;
  @override
  State<_Latido> createState() => _LatidoState();
}

class _LatidoState extends State<_Latido> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void initState() {
    super.initState();
    if (widget.activo) _c.repeat();
  }

  @override
  void didUpdateWidget(_Latido o) {
    super.didUpdateWidget(o);
    if (widget.activo && !_c.isAnimating) _c.repeat();
    if (!widget.activo && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          child: widget.child,
          builder: (context, child) {
            final t = widget.activo ? _c.value : 1.0;
            return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
              if (widget.activo)
                Transform.scale(
                  scale: 1 + t * 1.4,
                  child: Opacity(opacity: (1 - t) * 0.45, child: Container(width: 9, height: 9, decoration: const BoxDecoration(color: Color(0xFF22C55E), shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle)))),
                ),
              child!,
            ]);
          },
        ),
      );
}
