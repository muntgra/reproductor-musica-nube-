// ELEGIR EL COLOR PARA "ORDENAR POR COLOR" — PC y celular
//
// Una rueda de color "de pintor" (rojo arriba; cada color tiene enfrente a su
// opuesto: rojo↔verde, amarillo↔violeta, azul↔naranja) y 12 muestras rápidas.
// Se toca o se arrastra sobre la rueda; al soltar, la lista se reordena:
// primero el color elegido, después los vecinos y al final el opuesto (las
// carátulas sin color, al final de todo). La lógica de orden está en
// services/cover_colors.dart; el color elegido se guarda por vista en
// viewPrefs (view_prefs.dart).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../services/cover_colors.dart';
import 'actions.dart';
import 'theme.dart';
import 'view_prefs.dart';
import 'widgets.dart';
import 'esquinas.dart';

/// Nombres de los 12 colores de la rueda de pintor (cada 30°).
List<String> get _names => [
  tr('Rojo'), tr('Rojo anaranjado'), tr('Naranja'), tr('Ámbar'), tr('Amarillo'), tr('Lima'),
  tr('Verde'), tr('Verde azulado'), tr('Azul'), tr('Índigo'), tr('Violeta'), tr('Magenta'),
];

String colorNameAt(double ryb) => _names[((ryb % 360) / 30).round() % 12];

/// Abre el selector de color de la vista [view].
Future<void> pickSortColor(BuildContext context, String view) {
  return showPanel<void>(
    context,
    maxWidth: 440,
    builder: (ctx) => _ColorPanel(view: view),
  );
}

class _ColorPanel extends StatefulWidget {
  const _ColorPanel({required this.view});
  final String view;
  @override
  State<_ColorPanel> createState() => _ColorPanelState();
}

class _ColorPanelState extends State<_ColorPanel> {
  late double _ryb = viewPrefs.hueOf(widget.view);

  void _apply(double v) {
    setState(() => _ryb = v % 360);
    viewPrefs.setHue(widget.view, _ryb);
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final opposite = (_ryb + 180) % 360;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      panelTitle(p, tr('ORDENAR POR COLOR'), tr('Elegí un color')),
      Text(tr('Primero aparece el color que elijas, después los parecidos y al final el opuesto.'),
          style: TextStyle(fontSize: 12.5, height: 1.4, color: p.muted, fontWeight: FontWeight.w500)),
      const SizedBox(height: 16),
      Center(
        child: _Wheel(
          value: _ryb,
          // Mientras se arrastra sólo se mueve la rueda; al soltar se reordena
          // (reordenar miles de canciones en cada movimiento sería pesado).
          onChanged: (v) => setState(() => _ryb = v),
          onEnd: _apply,
        ),
      ),
      const SizedBox(height: 16),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < 12; i++)
            _Swatch(
              color: colorAtRyb(i * 30.0),
              selected: ((_ryb / 30).round() % 12) == i,
              tooltip: _names[i],
              onTap: () => _apply(i * 30.0),
            ),
        ],
      ),
      const SizedBox(height: 16),
      // Resumen: de qué color a qué color va la lista.
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0)),
        child: Row(children: [
          _Dot(colorAtRyb(_ryb)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(trf('Arriba: {0}', [colorNameAt(_ryb)]),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.text)),
          ),
          const Spacer(),
          Icon(Icons.south_rounded, size: 15, color: p.faint),
          const Spacer(),
          _Dot(colorAtRyb(opposite)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(trf('Abajo: {0}', [colorNameAt(opposite)]),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.text)),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(tr('Listo')),
        ),
      ),
    ]);
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) =>
      Container(width: 14, height: 14, decoration: BoxDecoration(color: color, shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle)));
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected, required this.tooltip, required this.onTap});
  final Color color;
  final bool selected;
  final String tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: AnimatedContainer(
            duration: kAnimFast,
            curve: kAnimCurve,
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color,
              shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle),
              border: Border.all(color: selected ? p.strong : Colors.transparent, width: 2.5),
              boxShadow: selected ? [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 10)] : const [],
            ),
          ),
        ),
      ),
    );
  }
}

/// Rueda de color: anillo de colores con una manija; el centro muestra el elegido.
class _Wheel extends StatelessWidget {
  const _Wheel({required this.value, required this.onChanged, required this.onEnd});
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onEnd;
  static const size = 210.0;

  double _angleAt(Offset local) {
    final d = local - const Offset(size / 2, size / 2);
    // 0° arriba, en el sentido de las agujas del reloj.
    return (math.atan2(d.dx, -d.dy) * 180 / math.pi + 360) % 360;
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return GestureDetector(
      onPanDown: (d) => onChanged(_angleAt(d.localPosition)),
      onPanUpdate: (d) => onChanged(_angleAt(d.localPosition)),
      onPanEnd: (_) => onEnd(value),
      onTapUp: (d) => onEnd(_angleAt(d.localPosition)),
      child: MouseRegion(
        cursor: SystemMouseCursors.precise,
        child: CustomPaint(
          size: const Size.square(size),
          painter: _WheelPainter(value, p.card, p.strong),
        ),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.value, this.bg, this.ink);
  final double value;
  final Color bg, ink;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 12;
    const ring = 26.0;
    // Anillo: 120 tramos con el color de cada punto de la rueda de pintor.
    const n = 120;
    final seg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ring;
    for (var i = 0; i < n; i++) {
      final a0 = i * 360 / n;
      seg.color = colorAtRyb(a0 + 180 / n);
      canvas.drawArc(Rect.fromCircle(center: c, radius: r - ring / 2), (a0 - 90) * math.pi / 180 - 0.004,
          (360 / n) * math.pi / 180 + 0.008, false, seg);
    }
    // Centro: el color elegido.
    final sel = colorAtRyb(value);
    canvas.drawCircle(c, r - ring - 12, Paint()..color = sel);
    canvas.drawCircle(
        c,
        r - ring - 12,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = bg);
    // Manija sobre el anillo.
    final a = (value - 90) * math.pi / 180;
    final h = c + Offset(math.cos(a), math.sin(a)) * (r - ring / 2);
    canvas.drawCircle(h, ring / 2 + 3, Paint()..color = Colors.black.withValues(alpha: 0.25));
    canvas.drawCircle(h, ring / 2 + 1.5, Paint()..color = Colors.white);
    canvas.drawCircle(h, ring / 2 - 2.5, Paint()..color = sel);
    // Marca del opuesto (chiquita, del otro lado).
    final o = c - Offset(math.cos(a), math.sin(a)) * (r - ring / 2);
    canvas.drawCircle(
        o,
        4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withValues(alpha: 0.9));
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.value != value || old.bg != bg;
}

/// Botoncito redondo con el color elegido (al lado de "Ordenar por" cuando
/// el orden es por color). Abre el selector.
class ColorSortButton extends StatelessWidget {
  const ColorSortButton({super.key, required this.view, this.size = 30});
  final String view;
  final double size;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final col = colorAtRyb(viewPrefs.hueOf(view));
    return Tooltip(
      message: trf('Color: {0} (tocá para cambiarlo)', [colorNameAt(viewPrefs.hueOf(view))]),
      child: GestureDetector(
        onTap: () => pickSortColor(context, view),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: AnimatedContainer(
            duration: kAnim,
            curve: kAnimCurve,
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle),
              // Aro con la rueda y el color elegido en el centro.
              gradient: SweepGradient(
                transform: const GradientRotation(-math.pi / 2),
                colors: [for (var i = 0; i <= 12; i++) colorAtRyb(i * 30.0)],
              ),
              border: Border.all(color: p.lineStrong),
            ),
            padding: const EdgeInsets.all(4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: col,
                shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle),
                border: Border.all(color: p.card, width: 2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
