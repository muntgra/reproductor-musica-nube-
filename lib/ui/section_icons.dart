// ÍCONOS DE LAS SECCIONES — dibujados a mano y animados
//
// Antes se usaban íconos genéricos de Material, y algunos no se entendían:
// Géneros era una "carpa", Más escuchadas una flecha que sube y Recién
// agregadas un sello con un signo de exclamación. Ahora cada sección tiene un
// dibujo propio (cuadrícula de 24×24, mismo grosor y puntas redondeadas) y su
// animación es parte del dibujo (no sólo mover el ícono entero):
//
//   Canciones        nota musical      salta, se aplasta al caer y suelta ondas
//   Álbumes          disco de vinilo   gira una vuelta con un brillo que recorre los surcos
//   Artistas         micrófono         se balancea y salen ondas de sonido a los costados
//   Géneros          guitarra          se sacude como un rasguido y vibran las ondas
//   Carpetas         carpeta           la tapa se abre y se vuelve a cerrar
//   Favoritas        corazón           late dos veces y suelta chispitas
//   Recientes        reloj             las agujas giran hacia atrás (historial)
//   Más escuchadas   llama             se aviva: crece y la lengua interna flamea
//   Recién agregadas destellos         las estrellas giran y titilan ("nuevo")
//   Listas           renglones + nota  los renglones entran uno tras otro
//   Inicio           casita            rebota, se enciende la ventana y sale una nota
//   Librería         estante de discos el disco inclinado se endereza y vuelve a apoyarse
//
// [t] va de 0 a 1 durante la animación; en 1 el dibujo queda en reposo (es la
// pose que se ve siempre). Cada animación termina suave, sin saltos.
//
// Uso: NavIcon (widgets.dart) elige el dibujo según el ícono de la sección.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'esquinas.dart';

enum SectionGlyph { note, disc, mic, guitar, folder, heart, clock, flame, sparkle, list, home, library }

/// Ícono de sección → dibujo propio (null = se usa el ícono común).
SectionGlyph? glyphFor(IconData i) {
  if (i == Icons.music_note_rounded) return SectionGlyph.note;
  if (i == Icons.album_rounded) return SectionGlyph.disc;
  if (i == Icons.mic_external_on_rounded) return SectionGlyph.mic;
  if (i == Icons.style_rounded) return SectionGlyph.guitar;
  if (i == Icons.folder_rounded) return SectionGlyph.folder;
  if (i == Icons.favorite_rounded) return SectionGlyph.heart;
  if (i == Icons.history_rounded) return SectionGlyph.clock;
  if (i == Icons.trending_up_rounded) return SectionGlyph.flame;
  if (i == Icons.new_releases_outlined) return SectionGlyph.sparkle;
  if (i == Icons.queue_music_rounded) return SectionGlyph.list;
  if (i == Icons.home_rounded) return SectionGlyph.home;
  if (i == Icons.library_music_rounded) return SectionGlyph.library;
  return null;
}

/// Duración de cada animación (las más "narrativas" duran un poco más).
Duration glyphDuration(SectionGlyph g) => switch (g) {
      SectionGlyph.disc || SectionGlyph.clock => const Duration(milliseconds: 1100),
      SectionGlyph.heart || SectionGlyph.flame => const Duration(milliseconds: 1000),
      _ => const Duration(milliseconds: 900),
    };

class GlyphPainter extends CustomPainter {
  GlyphPainter(this.glyph, this.t, this.color);
  final SectionGlyph glyph;
  final double t; // 0 → 1 (1 = reposo)
  final Color color;

  // Atajos de animación.
  double get _bump => math.sin(t * math.pi); // 0 → 1 → 0
  double _seg(double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
  static double _ease(double x) => Curves.easeInOutCubic.transform(x.clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 24;
    canvas.save();
    canvas.scale(u);
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    switch (glyph) {
      case SectionGlyph.note:
        _note(canvas, fill, stroke);
      case SectionGlyph.disc:
        _disc(canvas, fill, stroke);
      case SectionGlyph.mic:
        _mic(canvas, fill, stroke);
      case SectionGlyph.guitar:
        _guitar(canvas, fill, stroke);
      case SectionGlyph.folder:
        _folder(canvas, fill, stroke);
      case SectionGlyph.heart:
        _heart(canvas, fill, stroke);
      case SectionGlyph.clock:
        _clock(canvas, fill, stroke);
      case SectionGlyph.flame:
        _flame(canvas, fill, stroke);
      case SectionGlyph.sparkle:
        _sparkle(canvas, fill, stroke);
      case SectionGlyph.list:
        _list(canvas, fill, stroke);
      case SectionGlyph.home:
        _home(canvas, fill, stroke);
      case SectionGlyph.library:
        _library(canvas, fill, stroke);
    }
    canvas.restore();
  }

  Paint _alpha(Paint p, double a) => Paint()
    ..color = color.withValues(alpha: color.a * a.clamp(0.0, 1.0))
    ..style = p.style
    ..strokeWidth = p.strokeWidth
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  /// Arco de "onda de sonido" alrededor de (cx, cy).
  void _wave(Canvas c, Paint s, double cx, double cy, double r, double start, double sweep, double a) {
    if (a <= 0.01) return;
    c.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: r), start, sweep, false, _alpha(s, a)..strokeWidth = 1.6);
  }

  // ── Nota ─────────────────────────────────────────────────────────────────
  void _note(Canvas c, Paint f, Paint s) {
    // Salto (sube y baja) y aplastamiento al tocar el piso.
    final up = math.sin(_seg(0, 0.62) * math.pi);
    final land = math.sin(_seg(0.55, 0.85) * math.pi);
    c.save();
    c.translate(12, 21);
    c.scale(1 + 0.1 * land, 1 - 0.12 * land + 0.06 * up);
    c.translate(-12, -21 - 5.5 * up);
    // Cabeza
    c.save();
    c.translate(8, 17.6);
    c.rotate(-0.35);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: 8.8, height: 6.6), f);
    c.restore();
    // Plica y bandera
    final bold = Paint()
      ..color = s.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    c.drawLine(const Offset(11.8, 17), const Offset(11.8, 3), bold);
    final flag = Path()
      ..moveTo(11.8, 3)
      ..cubicTo(14.2, 3.8, 18.6, 5.4, 18, 10.6);
    c.drawPath(flag, bold);
    c.restore();
    // Ondas que salen al caer
    final w = _seg(0.5, 1);
    if (w > 0 && w < 1) {
      final a = math.sin(w * math.pi);
      _wave(c, s, 15, 15, 4 + 3 * w, -0.7, 1.4, a);
      _wave(c, s, 15, 15, 7 + 3 * w, -0.6, 1.2, a * 0.6);
    }
  }

  // ── Disco ────────────────────────────────────────────────────────────────
  void _disc(Canvas c, Paint f, Paint s) {
    final turn = _ease(t) * 2 * math.pi;
    c.save();
    c.translate(12, 12);
    c.rotate(turn);
    // Disco con agujero (relleno par-impar).
    final disk = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(Rect.fromCircle(center: Offset.zero, radius: 10))
      ..addOval(Rect.fromCircle(center: Offset.zero, radius: 1.7));
    c.saveLayer(const Rect.fromLTWH(-12, -12, 24, 24), Paint());
    c.drawPath(disk, f);
    // Surcos (arcos parciales: así se nota el giro) y borde de la etiqueta.
    final cut = Paint()
      ..blendMode = BlendMode.dstOut
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.9
      ..color = const Color(0xB0000000);
    c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 7.8), -2.6, 1.9, false, cut);
    c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 6.2), 0.5, 1.7, false, cut);
    c.drawCircle(Offset.zero, 4.1, cut..strokeWidth = 1.1);
    c.restore();
    // Brillo que recorre el disco mientras gira.
    final shine = _bump;
    if (shine > 0.02) {
      c.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: 8.6),
          -1.2,
          1.1,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 1.2
            ..color = Colors.white.withValues(alpha: 0.55 * shine));
    }
    c.restore();
  }

  // ── Micrófono ────────────────────────────────────────────────────────────
  void _mic(Canvas c, Paint f, Paint s) {
    final sway = math.sin(t * math.pi * 3) * (1 - t) * 0.32;
    c.save();
    c.translate(12, 21);
    c.rotate(sway);
    c.translate(-12, -21);
    // Cápsula con rejilla
    final head = RRect.fromLTRBR(8.6, 2, 15.4, 13.2, const Radius.circular(kRedondeo ? (3.4) : 0));
    c.saveLayer(const Rect.fromLTWH(0, 0, 24, 24), Paint());
    c.drawRRect(head, f);
    final grill = Paint()
      ..blendMode = BlendMode.dstOut
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xA0000000);
    c.drawLine(const Offset(10.2, 5.6), const Offset(13.8, 5.6), grill);
    c.drawLine(const Offset(10.2, 8.2), const Offset(13.8, 8.2), grill);
    c.restore();
    // Horquilla, pie y base
    c.drawArc(Rect.fromCircle(center: const Offset(12, 10.6), radius: 6), 0.15, math.pi - 0.3, false, s);
    c.drawLine(const Offset(12, 16.8), const Offset(12, 21), s);
    c.drawLine(const Offset(8.5, 21.2), const Offset(15.5, 21.2), s);
    c.restore();
    // Ondas a los dos lados
    final a = math.sin(_seg(0.15, 1) * math.pi);
    _wave(c, s, 12, 7.5, 8.6 + 1.5 * t, -0.55, 1.1, a);
    _wave(c, s, 12, 7.5, 8.6 + 1.5 * t, math.pi - 0.55, 1.1, a);
  }

  // ── Guitarra ─────────────────────────────────────────────────────────────
  void _guitar(Canvas c, Paint f, Paint s) {
    // Rasguido: sacudida amortiguada.
    final shake = math.sin(t * math.pi * 5) * (1 - t) * 0.16;
    c.save();
    c.translate(12, 12);
    c.rotate(0.72 + shake); // guitarra inclinada
    c.translate(-12, -12);
    final body = Path.combine(
      PathOperation.union,
      Path()..addOval(Rect.fromCircle(center: const Offset(12, 16.8), radius: 5.9)),
      Path()..addOval(Rect.fromCircle(center: const Offset(12, 11), radius: 4.4)),
    );
    final neck = Path()..addRRect(RRect.fromLTRBR(10.8, 1.6, 13.2, 10, const Radius.circular(kRedondeo ? (0.9) : 0)));
    final headstock = Path()..addRRect(RRect.fromLTRBR(10.2, 0.6, 13.8, 3.4, const Radius.circular(kRedondeo ? (1) : 0)));
    var g = Path.combine(PathOperation.union, body, neck);
    g = Path.combine(PathOperation.union, g, headstock);
    g = Path.combine(PathOperation.difference, g, Path()..addOval(Rect.fromCircle(center: const Offset(12, 14.6), radius: 1.8)));
    c.drawPath(g, f);
    c.restore();
    // Ondas de la cuerda
    final a = math.sin(_seg(0.1, 1) * math.pi);
    _wave(c, s, 9, 15, 5.5 + 2 * t, 2.2, 1.2, a);
    _wave(c, s, 9, 15, 8 + 2 * t, 2.3, 1.0, a * 0.6);
  }

  // ── Carpeta ──────────────────────────────────────────────────────────────
  void _folder(Canvas c, Paint f, Paint s) {
    final open = math.sin(_seg(0, 0.9) * math.pi); // 0 → 1 → 0
    // Fondo (con la pestaña), un poco más tenue.
    final back = Path()
      ..moveTo(2.5, 6.5)
      ..quadraticBezierTo(2.5, 4.5, 4.5, 4.5)
      ..lineTo(9, 4.5)
      ..lineTo(11, 6.5)
      ..lineTo(19.5, 6.5)
      ..quadraticBezierTo(21.5, 6.5, 21.5, 8.5)
      ..lineTo(21.5, 18)
      ..quadraticBezierTo(21.5, 20, 19.5, 20)
      ..lineTo(4.5, 20)
      ..quadraticBezierTo(2.5, 20, 2.5, 18)
      ..close();
    c.drawPath(back, _alpha(f, 1 - 0.45 * open));
    // Tapa delantera: su borde de arriba baja y se corre (se abre hacia el frente).
    final topY = 9.5 + 3.5 * open, shift = 2.6 * open;
    final front = Path()
      ..moveTo(2.5 + shift, topY + 1.4)
      ..quadraticBezierTo(2.5 + shift, topY, 4 + shift, topY)
      ..lineTo(20 + shift, topY)
      ..quadraticBezierTo(21.5 + shift, topY, 21.5 + shift * 0.6, topY + 1.4)
      ..lineTo(21.5, 18)
      ..quadraticBezierTo(21.5, 20, 19.5, 20)
      ..lineTo(4.5, 20)
      ..quadraticBezierTo(2.5, 20, 2.5, 18)
      ..close();
    c.drawPath(front, f);
  }

  // ── Corazón ──────────────────────────────────────────────────────────────
  static Path _heartPath() => Path()
    ..moveTo(12, 20.5)
    ..cubicTo(5, 15.6, 2.2, 12.2, 2.2, 8.6)
    ..cubicTo(2.2, 5.6, 4.6, 3.4, 7.4, 3.4)
    ..cubicTo(9.3, 3.4, 11, 4.5, 12, 6.1)
    ..cubicTo(13, 4.5, 14.7, 3.4, 16.6, 3.4)
    ..cubicTo(19.4, 3.4, 21.8, 5.6, 21.8, 8.6)
    ..cubicTo(21.8, 12.2, 19, 15.6, 12, 20.5)
    ..close();

  void _heart(Canvas c, Paint f, Paint s) {
    // Dos latidos que se van apagando.
    final b1 = math.sin(_seg(0, 0.3) * math.pi), b2 = math.sin(_seg(0.3, 0.6) * math.pi) * 0.7;
    final k = 1 + 0.22 * math.max(b1, b2);
    c.save();
    c.translate(12, 12);
    c.scale(k);
    c.translate(-12, -12);
    c.drawPath(_heartPath(), f);
    c.restore();
    // Chispitas que salen en el primer latido.
    final sp = _seg(0.12, 0.8);
    if (sp > 0 && sp < 1) {
      final a = 1 - sp;
      for (var i = 0; i < 6; i++) {
        final ang = -math.pi / 2 + i * math.pi / 3;
        final r = 9 + 4.5 * Curves.easeOut.transform(sp);
        c.drawCircle(Offset(12 + r * math.cos(ang), 12 + r * math.sin(ang)), 1.1 * a + 0.2, _alpha(f, a));
      }
    }
  }

  // ── Reloj ────────────────────────────────────────────────────────────────
  void _clock(Canvas c, Paint f, Paint s) {
    final back = _ease(t); // gira hacia atrás y se detiene suave
    c.drawCircle(const Offset(12, 12), 9, s);
    final m = -math.pi / 2 + 0.0 - (1 - back) * 2 * math.pi; // minutero en las 12
    final h = -math.pi / 2 + 2.1 - (1 - back) * math.pi / 3; // horario en las 4
    c.drawLine(const Offset(12, 12), Offset(12 + 6 * math.cos(m), 12 + 6 * math.sin(m)), s);
    c.drawLine(const Offset(12, 12), Offset(12 + 4 * math.cos(h), 12 + 4 * math.sin(h)), s);
    c.drawCircle(const Offset(12, 12), 1.3, f);
    // Flechita de "volver" que aparece mientras gira.
    final a = _bump;
    if (a > 0.02) {
      final p = _alpha(s, a)..strokeWidth = 1.6;
      c.drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 11.4), math.pi * 0.85, 1.0, false, p);
    }
  }

  // ── Llama ────────────────────────────────────────────────────────────────
  void _flame(Canvas c, Paint f, Paint s) {
    // Se aviva: crece desde la base y la lengua interna flamea.
    final grow = math.sin(_seg(0, 0.7) * math.pi);
    final flick = math.sin(t * math.pi * 4) * (1 - t);
    c.save();
    c.translate(12, 21);
    c.scale(1 + 0.04 * grow, 1 + 0.16 * grow);
    c.translate(-12, -21);
    final outer = Path()
      ..moveTo(12, 21.4)
      ..cubicTo(7, 21.4, 4.6, 17.8, 4.8, 14.2)
      ..cubicTo(5, 10.4, 8, 8.6, 8.6, 5)
      ..cubicTo(10.8, 6.4, 11.6, 8.4, 11.6, 10.2)
      ..cubicTo(13.4, 8.4, 13.8, 5.2 + flick, 13.2 + flick * 0.6, 2.4)
      ..cubicTo(17.2, 4.8, 19.2, 9.6, 19.2, 14)
      ..cubicTo(19.2, 18, 16.6, 21.4, 12, 21.4)
      ..close();
    c.saveLayer(const Rect.fromLTWH(0, 0, 24, 24), Paint());
    c.drawPath(outer, f);
    // Lengua interna (hueco que deja ver el fondo).
    final inner = Path()
      ..moveTo(12, 19.6)
      ..cubicTo(9.8, 19.6, 8.8, 18, 9, 16.4)
      ..cubicTo(9.2, 14.8, 10.6, 13.9, 11.2 + flick * 0.5, 12.2)
      ..cubicTo(12.4, 13.4, 15, 14.6, 15, 16.6)
      ..cubicTo(15, 18.4, 13.6, 19.6, 12, 19.6)
      ..close();
    c.drawPath(inner, Paint()
      ..blendMode = BlendMode.dstOut
      ..color = const Color(0xC0000000));
    c.restore();
    c.restore();
  }

  // ── Destellos ────────────────────────────────────────────────────────────
  static Path _star(double cx, double cy, double r) {
    final k = r * 0.3;
    return Path()
      ..moveTo(cx, cy - r)
      ..quadraticBezierTo(cx + k * 0.35, cy - k * 0.35, cx + r, cy)
      ..quadraticBezierTo(cx + k * 0.35, cy + k * 0.35, cx, cy + r)
      ..quadraticBezierTo(cx - k * 0.35, cy + k * 0.35, cx - r, cy)
      ..quadraticBezierTo(cx - k * 0.35, cy - k * 0.35, cx, cy - r)
      ..close();
  }

  void _sparkle(Canvas c, Paint f, Paint s) {
    // Estrella grande: gira un cuarto de vuelta y "respira".
    final rot = _ease(t) * math.pi / 2;
    final big = 1 + 0.18 * _bump;
    c.save();
    c.translate(10, 13.5);
    c.rotate(rot);
    c.scale(big);
    c.drawPath(_star(0, 0, 8.2), f);
    c.restore();
    // Estrellas chicas: titilan con retraso.
    final s1 = 1 - 0.7 * math.sin(_seg(0.15, 0.6) * math.pi);
    final s2 = 1 - 0.7 * math.sin(_seg(0.35, 0.85) * math.pi);
    c.save();
    c.translate(19, 5);
    c.scale(s1);
    c.drawPath(_star(0, 0, 3.4), f);
    c.restore();
    c.save();
    c.translate(19.6, 17.6);
    c.scale(s2);
    c.drawPath(_star(0, 0, 2.3), f);
    c.restore();
  }

  // ── Listas ───────────────────────────────────────────────────────────────
  void _list(Canvas c, Paint f, Paint s) {
    // Los renglones entran desde la izquierda uno tras otro.
    for (var i = 0; i < 3; i++) {
      final k = Curves.easeOutBack.transform(_seg(i * 0.15, 0.45 + i * 0.15));
      final y = 5.5 + i * 5.5;
      final len = i == 2 ? 6.5 : 11.5;
      final x0 = 3.0 - 6 * (1 - k);
      c.drawLine(Offset(x0, y), Offset(x0 + len * (0.4 + 0.6 * k), y), _alpha(s, k));
    }
    // Nota a la derecha (aparece con un saltito al final).
    final n = Curves.easeOutBack.transform(_seg(0.45, 1));
    c.save();
    c.translate(16.5, 18 - 2 * math.sin(_seg(0.45, 1) * math.pi));
    c.scale(0.6 + 0.4 * n);
    c.translate(-16.5, -18);
    c.drawCircle(const Offset(15.4, 18.4), 2.6, f);
    c.drawLine(const Offset(17.6, 18.2), const Offset(17.6, 8.4), s);
    c.drawLine(const Offset(17.6, 8.4), const Offset(21, 9.8), s);
    c.restore();
  }

  // ── Inicio (casita) ──────────────────────────────────────────────────────
  void _home(Canvas c, Paint f, Paint s) {
    final hop = math.sin(_seg(0, 0.5) * math.pi);
    final land = math.sin(_seg(0.42, 0.7) * math.pi);
    c.save();
    c.translate(12, 21);
    c.scale(1 + 0.08 * land, 1 - 0.1 * land);
    c.translate(-12, -21 - 3 * hop);
    final house = Path()
      ..moveTo(3, 11)
      ..lineTo(12, 3.2)
      ..lineTo(21, 11)
      ..lineTo(19.2, 11)
      ..lineTo(19.2, 19)
      ..quadraticBezierTo(19.2, 21, 17.2, 21)
      ..lineTo(6.8, 21)
      ..quadraticBezierTo(4.8, 21, 4.8, 19)
      ..lineTo(4.8, 11)
      ..close();
    c.saveLayer(const Rect.fromLTWH(0, 0, 24, 24), Paint());
    c.drawPath(house, f..strokeJoin = StrokeJoin.round);
    c.drawPath(house, Paint()
      ..color = f.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round);
    // Puerta (hueco) y una ventanita que se "enciende".
    final hole = Paint()
      ..blendMode = BlendMode.dstOut
      ..color = const Color(0xFF000000);
    c.drawRRect(RRect.fromLTRBR(10, 14.5, 14, 21.5, const Radius.circular(kRedondeo ? (1.6) : 0)), hole);
    final light = math.sin(_seg(0.3, 1) * math.pi);
    c.drawCircle(const Offset(12, 10.6), 1.5, hole..color = Color.fromRGBO(0, 0, 0, 0.9 - 0.6 * light));
    c.restore();
    c.restore();
    // Nota que sale de la chimenea.
    final n = _seg(0.35, 1);
    if (n > 0 && n < 1) {
      final a = math.sin(n * math.pi);
      c.drawCircle(Offset(18.5 + 1.5 * n, 6 - 4 * n), 1.3, _alpha(f, a));
      c.drawLine(Offset(19.7 + 1.5 * n, 6 - 4 * n), Offset(19.7 + 1.5 * n, 2.4 - 4 * n), _alpha(s, a)..strokeWidth = 1.2);
    }
  }

  // ── Librería (estante con discos/libros) ─────────────────────────────────
  void _library(Canvas c, Paint f, Paint s) {
    // Dos lomos rectos y uno inclinado que se endereza y vuelve a apoyarse.
    final lean = 0.32 * (1 - 0.9 * math.sin(_seg(0.05, 0.85) * math.pi));
    c.drawRRect(RRect.fromLTRBR(3, 4, 7, 20, const Radius.circular(kRedondeo ? (1.4) : 0)), f);
    c.drawRRect(RRect.fromLTRBR(8.6, 6, 12.6, 20, const Radius.circular(kRedondeo ? (1.4) : 0)), f);
    c.save();
    c.translate(14.2, 20);
    c.rotate(lean);
    c.drawRRect(RRect.fromLTRBR(0, -15, 4.2, 0, const Radius.circular(kRedondeo ? (1.4) : 0)), f);
    c.restore();
    // Estante
    c.drawLine(const Offset(2, 21.2), const Offset(22, 21.2), s..strokeWidth = 1.8);
  }

  @override
  bool shouldRepaint(GlyphPainter old) => old.t != t || old.color != color || old.glyph != glyph;
}

/// Ícono "quieto" que usa el DIBUJO PROPIO de la sección cuando existe
/// (guitarra para Géneros, disco para Álbumes, micrófono para Artistas…) y el
/// ícono común si no. Así en los menús, en la información de la canción y en
/// el reproductor se ven los mismos dibujos que en las secciones (antes ahí
/// seguían los íconos viejos de Material, como la "carpa" para Géneros).
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.size = 24, this.color});
  final IconData icon;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final g = glyphFor(icon);
    final c = color ?? IconTheme.of(context).color ?? const Color(0xFF888888);
    if (g == null) return Icon(icon, size: size, color: c);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: GlyphPainter(g, 1, c)),
    );
  }
}
