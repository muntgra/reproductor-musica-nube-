// INTRO ANIMADA AL ABRIR LA APP
//
// Se dibuja ENCIMA de la app mientras ésta arranca (la biblioteca y el audio
// se cargan por detrás en paralelo, así que la intro no demora nada). Hay dos
// versiones, una para cada aplicación:
//
// RENDIMIENTO (auditoría dic 2026, sobre todo celular):
//  · La intro se dibuja DESDE EL PRIMER INSTANTE: main.dart llama a runApp
//    antes de cargar audio y biblioteca (antes Android mostraba el ícono quieto
//    —"logo trabado"— mientras tanto). Si algo todavía no terminó de cargar
//    cuando la animación llega al final, espera quieta en la imagen completa
//    (appReady, core.dart) en vez de cerrarse sobre una pantalla vacía.
//  · Más corta y a velocidad real: 1,9 s en el celular (antes 2,9 s) y 2,6 s
//    en la PC (antes 3,2 s). Si un cuadro se demora, la animación avanza como
//    mucho 1/15 s en ese cuadro (antes 1/30: cada tirón la hacía ir en cámara
//    lenta y se sentía pesada).
//  · La app de abajo NO se dibuja mientras la intro la tapa entera (Offstage):
//    se arma igual por detrás, pero cada cuadro de la intro sólo pinta la
//    intro. Se muestra al empezar la salida.
//
// RENDIMIENTO, 2.ª auditoría (dic 2026, sobre todo PC: «la animación no es
// fluida»). Lo que la trababa y cómo quedó:
//  · PC: la intro arrancaba al mismo tiempo que se armaba la pantalla
//    principal (miles de canciones, carátulas, tema) y los primeros cuadros
//    salían a los tirones. Ahora en la PC la intro espera quieta en el fondo
//    liso hasta que la app está lista y su pantalla ya se armó por detrás
//    (como mucho [_maxWaitDesktop]); recién ahí arranca, con el equipo libre.
//  · La revisión de la carpeta de música (buscar canciones nuevas) arranca
//    cuando termina la intro, no durante (Library.init → afterIntro, core.dart).
//  · El halo del logo era una sombra con desenfoque de 70 px que cambiaba en
//    cada cuadro (de lo más caro que hay para dibujar): ahora es un degradé
//    pintado una vez, y sólo cambia su transparencia.
//  · El logo, el título y la viñeta se arman y se pintan UNA vez (cada uno en
//    su RepaintBoundary); en cada cuadro sólo se mueven/escalan/funden. Antes
//    se rearmaban enteros (SVG y texto incluidos) 60 veces por segundo.
//  · Las barras del ecualizador se pintan en su propia capa.
//
//  · CELULAR (vertical) — "Pulso": en la oscuridad nace un resplandor del color
//    de acento, aparece la nota, las tres ondas de sonido se dibujan una tras
//    otra y salen anillos expansivos como un parlante latiendo; abajo se
//    escribe "Música" letra por letra. Al final todo se acerca y se desvanece.
//
//  · PC (ancha) — "Ecualizador": una fila de barras de ecualizador recorre la
//    pantalla de lado a lado como una ola, el logo se enciende en el centro con
//    su halo, el título entra deslizándose a la derecha con un brillo que lo
//    atraviesa; al final las barras se apagan y la intro se abre hacia la app.
//
// Tocar / hacer clic la saltea. Sólo se ve al abrir el programa (no al volver
// de la bandeja ni al cambiar de pantalla).

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../i18n.dart';
import '../core.dart';
import 'widgets.dart';

class IntroGate extends StatefulWidget {
  const IntroGate({super.key, required this.child});
  final Widget child;
  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> {
  bool _done = false;

  /// La app de abajo se pinta recién cuando la intro empieza a irse (antes la
  /// tapa entera: pintarla en cada cuadro era trabajo tirado).
  bool _showApp = false;
  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Offstage(offstage: !_showApp, child: widget.child),
      if (!_done)
        Positioned.fill(
          child: IntroView(
            onReveal: () => setState(() => _showApp = true),
            onDone: () {
              setState(() => _done = true);
              introDone.value = true;
            },
          ),
        ),
    ]);
  }
}

class IntroView extends StatefulWidget {
  const IntroView({super.key, required this.onDone, this.onReveal, this.mobile});
  final VoidCallback onDone;

  /// Avisa cuando la intro empieza a irse (para mostrar la app de abajo).
  final VoidCallback? onReveal;

  /// Fuerza una versión (para las pruebas automáticas). Sin valor: según el equipo.
  final bool? mobile;
  @override
  State<IntroView> createState() => _IntroViewState();
}

class _IntroViewState extends State<IntroView> with SingleTickerProviderStateMixin {
  late final bool _desktop = !(widget.mobile ?? Platform.isAndroid || Platform.isIOS);

  late final double _total = _desktop ? 2.6 : 1.9; // segundos

  /// PC: cuánto espera como mucho a que la app esté lista antes de arrancar.
  static const _maxWaitDesktop = Duration(milliseconds: 1500);

  // Piezas fijas de la intro: se arman una sola vez (ver la auditoría arriba).
  Color? _piecesAccent;
  Size? _piecesSize;
  Widget? _logoPiece, _titlePiece, _notePiece;

  /// Punto donde empieza la salida (zoom + fundido).
  static const _exit = 0.86;

  // Reloj propio en vez de un AnimationController: el controller avanza con
  // la hora real, y al abrir la app el equipo está ocupado cargando la
  // biblioteca, así que los primeros cuadros llegan tarde y la intro "ya
  // había terminado" sin que se viera. Acá cada cuadro avanza como mucho 1/15
  // de segundo: un tirón suelto no se nota, y si el equipo se traba de verdad
  // la intro espera en vez de saltearse.
  late final Ticker _ticker = createTicker(_tick);
  final _t = ValueNotifier<double>(0);
  Duration _last = Duration.zero;
  bool _finished = false, _revealed = false;

  @override
  void initState() {
    super.initState();
    // Arranca después del primer cuadro dibujado (fondo liso mientras tanto).
    // En la PC, además, espera a que la app esté lista y su pantalla armada.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_desktop || appReady.value) {
        _startSoon();
      } else {
        appReady.addListener(_onReady);
        _waitTimer = Timer(_maxWaitDesktop, _start);
      }
    });
  }

  Timer? _waitTimer;

  void _onReady() {
    if (appReady.value) _startSoon();
  }

  /// Arranca dos cuadros después: el primero arma la pantalla principal por
  /// detrás (lo más pesado del arranque), el segundo ya sale liviano.
  void _startSoon() {
    appReady.removeListener(_onReady);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _start());
      WidgetsBinding.instance.scheduleFrame();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _start() {
    _waitTimer?.cancel();
    appReady.removeListener(_onReady);
    if (mounted && !_ticker.isActive && !_finished) _ticker.start();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    var t = (_t.value + dt.clamp(0.0, 1 / 15) / _total).clamp(0.0, 1.0);
    // Si la app todavía está cargando, la intro espera completa (quieta) justo
    // antes de irse; en cuanto termina, sigue sola.
    if (!appReady.value && t > _exit - 0.02) t = _exit - 0.02;
    _t.value = t;
    if (t >= _exit - 0.06 && !_revealed && appReady.value) {
      _revealed = true;
      widget.onReveal?.call();
    }
    if (_t.value >= 1 && !_finished) {
      _finished = true;
      _ticker.stop();
      widget.onDone();
    }
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    appReady.removeListener(_onReady);
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  void _skip() {
    _start();
    // Salta directo al tramo final (el desvanecimiento), no corta en seco.
    // (Si la app todavía está cargando, queda la imagen completa hasta que esté.)
    if (!appReady.value) {
      if (_t.value < _exit - 0.02) _t.value = _exit - 0.02;
      return;
    }
    if (_t.value < _exit) _t.value = _exit;
    if (!_revealed) {
      _revealed = true;
      widget.onReveal?.call();
    }
  }

  /// Arma (una vez, o si cambió el color) el logo y el título.
  void _buildPieces(Color accent, BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (_piecesAccent == accent && _piecesSize == size) return;
    _piecesAccent = accent;
    _piecesSize = size;
    if (_desktop) {
      final logo = math.min(size.height * 0.24, 200.0);
      _logoPiece = RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(logo * 0.234),
          child: SvgPicture.string(logoSvg(accent), width: logo, height: logo),
        ),
      );
      _titlePiece = RepaintBoundary(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          AppWordmark(
              markColor: accent,
              style: TextStyle(fontFamily: 'Inter', fontSize: logo * 0.42, height: 1, fontWeight: FontWeight.w800, letterSpacing: -2, color: _fg)),
          SizedBox(height: logo * 0.08),
          Text(trf('DE {0}  •  TU MÚSICA DE LA PC, EN EL CELULAR', [kAuthor.toUpperCase()]),
              style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 3, color: Color.lerp(_sub, accent, 0.4))),
        ]),
      );
    } else {
      final logo = math.min(size.width * 0.42, 190.0);
      _notePiece = RepaintBoundary(child: SvgPicture.string(logoNoteSvg(accent), width: logo, height: logo));
    }
  }

  @override
  Widget build(BuildContext context) {
    const accent = kAzulLogo; // (Nube: la intro con el azul del logo)
    _buildPieces(accent, context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _skip,
      child: Material(
        type: MaterialType.transparency,
        // La intro se dibuja a medida de la pantalla: NO sigue el tamaño de
        // letra del sistema (con la letra agrandada en el celular, el título y
        // el lema quedaban enormes, se pisaban y no se leían).
        child: MediaQuery.withNoTextScaling(
          child: AnimatedBuilder(
          animation: _t,
          builder: (context, _) {
            final t = _t.value;
            // Salida común: zoom suave + fundido en el último 14 %.
            final out = Curves.easeInCubic.transform(_seg(t, _exit, 1));
            final view = _desktop
                ? _DesktopIntro(t: t, accent: accent, logoPiece: _logoPiece!, titlePiece: _titlePiece!)
                : _MobileIntro(t: t, accent: accent, notePiece: _notePiece!);
            // (sin salida todavía: sin capas de transparencia ni escala)
            if (out <= 0) return view;
            return Opacity(
              opacity: 1 - out,
              child: Transform.scale(scale: 1 + out * 0.12, child: view),
            );
          },
        ),
        ),
      ),
    );
  }
}

/// Fracción 0..1 del tramo [a, b] de la animación.
double _seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

// Colores según el tema de la app (claro u oscuro): la intro ya no es
// siempre negra; con la app en claro arranca sobre fondo claro.
bool get _light => !themeCtl.palette.dark;
Color get _bg => themeCtl.palette.bg;
Color get _fg => themeCtl.palette.strong;
Color get _dim => _light ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
Color get _sub => _light ? const Color(0xFF64748B) : const Color(0xFF64748B);

// ── CELULAR: "PULSO" ─────────────────────────────────────────────────────────

class _MobileIntro extends StatelessWidget {
  const _MobileIntro({required this.t, required this.accent, required this.notePiece});
  final double t;
  final Color accent;
  final Widget notePiece;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final logo = math.min(size.width * 0.42, 190.0);
    final noteIn = Curves.easeOutBack.transform(_seg(t, 0.08, 0.38));
    final textIn = _seg(t, 0.42, 0.72);
    // Tamaños según el ancho de la pantalla (antes el título era fijo de 38
    // y se armaba letra por letra: perdía el espaciado natural de la fuente y
    // la tilde de la "ú" quedaba desalineada).
    final titleSize = (size.width * 0.085).clamp(26.0, 34.0);
    final tagSize = (size.width * 0.029).clamp(10.0, 11.5);
    return ColoredBox(
      color: _bg,
      child: Stack(children: [
        // Resplandor + anillos + ondas (pintado a mano).
        Positioned.fill(child: CustomPaint(painter: _PulsePainter(t: t, accent: accent, logo: logo))),
        Align(
          alignment: const Alignment(0, -0.12),
          child: Opacity(
            opacity: _seg(t, 0.08, 0.22),
            // La nota ya está en su lugar dentro del cuadro del logo (centrada
            // junto con las ondas, que se dibujan aparte).
            child: Transform.scale(
              scale: 0.55 + 0.45 * noteIn,
              child: notePiece,
            ),
          ),
        ),
        Align(
          alignment: const Alignment(0, 0.42),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _Reveal(
              progress: textIn,
              child: AppWordmark(
                  markColor: accent,
                  style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: titleSize,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: _fg)),
            ),
            const SizedBox(height: 12),
            // El lema nunca se sale de la pantalla: si no entra, se achica.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Opacity(
                  opacity: _seg(t, 0.6, 0.78),
                  child: Text(trf('DE {0}', [kAuthor.toUpperCase()]),
                      maxLines: 1,
                      style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: tagSize,
                          fontWeight: FontWeight.w700,
                          // Las letras se separan apenas mientras aparece.
                          letterSpacing: 1.6 + 1.2 * Curves.easeOut.transform(_seg(t, 0.6, 0.85)),
                          color: Color.lerp(_sub, accent, 0.35))),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _PulsePainter extends CustomPainter {
  _PulsePainter({required this.t, required this.accent, required this.logo});
  final double t;
  final Color accent;
  final double logo;

  @override
  void paint(Canvas canvas, Size size) {
    // Mismo punto que el centro de la nota (Align(0, -0.12) con el cuadro del
    // logo): así las ondas quedan exactamente donde van en el ícono.
    final center = Offset(size.width / 2, size.height / 2 - (size.height - logo) * 0.06);
    // 1. Resplandor del color de acento que crece desde el centro.
    final glow = Curves.easeOut.transform(_seg(t, 0, 0.5));
    canvas.drawCircle(
      center,
      size.shortestSide * (0.3 + 0.5 * glow),
      Paint()
        ..shader = RadialGradient(colors: [
          accent.withValues(alpha: 0.38 * glow),
          accent.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: center, radius: size.shortestSide * (0.3 + 0.5 * glow))),
    );
    // 2. Anillos que salen como el latido de un parlante (tres pulsos).
    for (var i = 0; i < 3; i++) {
      final k = _seg(t, 0.3 + i * 0.12, 0.8 + i * 0.06);
      if (k <= 0 || k >= 1) continue;
      canvas.drawCircle(
        center,
        logo * 0.4 + size.longestSide * 0.6 * Curves.easeOut.transform(k),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 * (1 - k) + 0.4
          ..color = accent.withValues(alpha: 0.5 * (1 - k)),
      );
    }
    // 3. Las tres ondas del logo, dibujándose una tras otra.
    _waves(canvas, center, logo, accent, t, 0.26);
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.t != t || old.accent != accent;
}

/// Ondas del logo, con la misma geometría que el ícono ([kLogoWaves]).
void _waves(Canvas canvas, Offset logoCenter, double logo, Color accent, double t, double start) {
  final unit = logo / 64;
  const w = kLogoWaves;
  final origin = logoCenter + Offset((w.cx - 32) * unit, (w.cy - 32) * unit);
  final sweep = w.sweepDeg * math.pi / 180;
  for (var i = 0; i < 3; i++) {
    final k = Curves.easeOutCubic.transform(_seg(t, start + i * 0.07, start + 0.16 + i * 0.07));
    if (k <= 0) continue;
    final r = w.radii[i] * unit;
    canvas.drawArc(
      Rect.fromCircle(center: origin, radius: r),
      -sweep / 2 * k,
      sweep * k,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w.stroke * unit
        ..color = accent.withValues(alpha: w.alphas[i]),
    );
  }
}

// ── PC: "ECUALIZADOR" ────────────────────────────────────────────────────────

class _DesktopIntro extends StatelessWidget {
  const _DesktopIntro({required this.t, required this.accent, required this.logoPiece, required this.titlePiece});
  final double t;
  final Color accent;
  final Widget logoPiece, titlePiece;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final logo = math.min(size.height * 0.24, 200.0);
    final logoIn = Curves.easeOutBack.transform(_seg(t, 0.18, 0.46));
    final titleIn = Curves.easeOutCubic.transform(_seg(t, 0.36, 0.62));
    final shine = _seg(t, 0.55, 0.85);
    return ColoredBox(
      color: _bg,
      child: Stack(children: [
        // Barras (su propia capa: se repintan solas) y viñeta (fija: se pinta una vez).
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _EqPainter(t: t, accent: accent)))),
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _VignettePainter(_bg)))),
        Center(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Opacity(
              opacity: _seg(t, 0.18, 0.3),
              child: Transform.scale(
                scale: 0.6 + 0.4 * logoIn,
                child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                  // Halo: degradé pintado una vez; sólo cambia su transparencia.
                  Positioned(
                    left: -logo * 0.55,
                    top: -logo * 0.55,
                    right: -logo * 0.55,
                    bottom: -logo * 0.55,
                    child: Opacity(
                      opacity: logoIn.clamp(0.0, 1.0),
                      child: RepaintBoundary(child: CustomPaint(painter: _HaloPainter(accent))),
                    ),
                  ),
                  logoPiece,
                ]),
              ),
            ),
            SizedBox(width: 36 * titleIn),
            ClipRect(
              child: Align(
                alignment: Alignment.centerLeft,
                widthFactor: titleIn,
                child: Opacity(
                  opacity: titleIn,
                  child: Transform.translate(
                    offset: Offset(-40 * (1 - titleIn), 0),
                    child: _Shine(progress: shine, accent: accent, child: titlePiece),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Halo del logo en la PC (reemplaza la sombra desenfocada, que costaba mucho).
class _HaloPainter extends CustomPainter {
  _HaloPainter(this.accent);
  final Color accent;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(size.shortestSide * 0.5)),
      Paint()
        ..shader = RadialGradient(colors: [
          accent.withValues(alpha: 0.5),
          accent.withValues(alpha: 0.22),
          accent.withValues(alpha: 0),
        ], stops: const [0.25, 0.48, 0.72])
            .createShader(r),
    );
  }

  @override
  bool shouldRepaint(_HaloPainter old) => old.accent != accent;
}

/// Viñeta de la PC: oscurece los bordes para que el centro resalte (fija).
class _VignettePainter extends CustomPainter {
  _VignettePainter(this.bg);
  final Color bg;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(radius: 0.9, colors: [bg.withValues(alpha: 0), bg.withValues(alpha: 0.9)]).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_VignettePainter old) => old.bg != bg;
}

class _EqPainter extends CustomPainter {
  _EqPainter({required this.t, required this.accent});
  final double t;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    // Barras finas a lo ancho de toda la ventana, abajo y reflejadas arriba.
    const n = 64;
    final gap = size.width / n;
    final w = gap * 0.42;
    final rise = _seg(t, 0, 0.3); // la ola entra de izquierda a derecha
    final fall = _seg(t, 0.76, 0.95); // al final se apagan
    final base = size.height * 0.5;
    for (var i = 0; i < n; i++) {
      final x = gap * (i + 0.5);
      final front = rise * 1.4 - i / n; // >0 cuando la ola ya pasó por esta barra
      if (front <= 0) continue;
      final appear = Curves.easeOut.transform(front.clamp(0.0, 1.0));
      // Altura "musical": mezcla de dos senos que se desplazan con el tiempo.
      final phase = t * 9;
      final h = (0.35 + 0.65 * (0.5 + 0.5 * math.sin(i * 0.45 + phase)) * (0.6 + 0.4 * math.sin(i * 0.13 - phase * 0.7)))
          .abs();
      final height = size.height * 0.36 * h * appear * (1 - fall);
      final mid = (i - n / 2).abs() / (n / 2); // más tenue hacia los costados
      final color = Color.lerp(accent, _dim, mid * 0.8)!.withValues(alpha: 0.75 - mid * 0.45);
      final paint = Paint()..color = color;
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x - w / 2, base - height, w, height), Radius.circular(w / 2)), paint);
      // Reflejo hacia abajo, más tenue.
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x - w / 2, base, w, height * 0.45), Radius.circular(w / 2)),
          Paint()..color = color.withValues(alpha: color.a * 0.25));
    }
  }

  @override
  bool shouldRepaint(_EqPainter old) => old.t != t || old.accent != accent;
}

// ── PIEZAS COMUNES ──────────────────────────────────────────────────────────

/// El título aparece de izquierda a derecha con un borde suave (como si se
/// encendiera), subiendo apenas. Es UN solo texto: conserva el espaciado y
/// las tildes de la fuente (antes se armaba letra por letra).
class _Reveal extends StatelessWidget {
  const _Reveal({required this.progress, required this.child});
  final double progress;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final k = Curves.easeOutCubic.transform(progress);
    if (k <= 0) return Opacity(opacity: 0, child: child);
    final edge = -0.25 + k * 1.5; // posición del borde que avanza
    return Transform.translate(
      offset: Offset(0, 10 * (1 - k)),
      child: k >= 1
          ? child
          : ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => LinearGradient(
                colors: const [Colors.black, Colors.transparent],
                stops: [(edge - 0.25).clamp(0.0, 1.0), edge.clamp(0.0, 1.0)],
              ).createShader(r),
              child: child,
            ),
    );
  }
}

/// Brillo que atraviesa el texto de izquierda a derecha.
class _Shine extends StatelessWidget {
  const _Shine({required this.progress, required this.accent, required this.child});
  final double progress;
  final Color accent;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (progress <= 0 || progress >= 1) return child;
    final c = -0.3 + progress * 1.6;
    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Colors.transparent, Color.lerp(_light ? accent : Colors.white, accent, 0.4)!.withValues(alpha: 0.9), Colors.transparent],
        stops: [(c - 0.15).clamp(0.0, 1.0), c.clamp(0.0, 1.0), (c + 0.15).clamp(0.0, 1.0)],
      ).createShader(r),
      child: child,
    );
  }
}
