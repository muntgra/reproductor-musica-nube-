// BARRA DE AVANCE DE LA CANCIÓN (reproductor grande del celular y barra de PC)
//
// Problemas de la barra anterior (un Slider común):
//  · avanzaba "a saltitos": la posición llega 10 veces por segundo
//    (player.dart → uiPosition) y la barra se redibujaba sólo en esos avisos;
//  · había que agarrar justo el puntito; la zona táctil era baja;
//  · al SOLTAR volvía un instante a la posición vieja y recién después
//    saltaba a la nueva (el aviso siguiente del motor todavía era el viejo).
//
// Ahora:
//  · AVANCE FLUIDO: entre aviso y aviso la posición se calcula con el reloj
//    (posición del último aviso + tiempo transcurrido × velocidad), con un
//    Ticker que sólo repinta la línea (no reconstruye widgets) y sólo
//    mientras suena;
//  · se toca o se arrastra desde CUALQUIER punto de la línea (zona alta);
//    el dedo manda 1:1; al agarrarla se engrosa, el puntito crece y el tiempo
//    que se está eligiendo se resalta; vibración suave al empezar;
//  · al soltar queda FIRME en el punto elegido hasta que el motor confirma la
//    nueva posición (o pasan 1,5 s): no hay rebote.
//  · PC ([compact]): tiempos a los costados, puntito sólo con el mouse encima.
//
// CAPÍTULOS (como los videos de YouTube) — dic 2026:
//  · Si la letra de la canción viene POR PARTES (marcas "(1.2.52)" de Tag
//    Scanner, ver services/lyrics.dart), la línea se corta en tramos, uno por
//    parte. El tramo donde está el dedo/mouse se engrosa.
//  · Al arrastrar (y en la PC con sólo pasar el mouse) aparece arriba un
//    globito con el tiempo y el comienzo de esa parte de la letra.
//  · Al arrastrar cerca del comienzo de una parte, la posición "se pega" ahí
//    (con una vibración corta), para caer justo donde empieza.
//
// RENDIMIENTO
//  · Mientras suena, el reloj sólo repinta cuando la posición se movió al
//    menos medio píxel (en la PC, una canción de 4 minutos en una barra de
//    600 px se repintaba 60 veces por segundo para moverse 2,5 píxeles por
//    segundo). El tiempo escrito se actualiza una vez por segundo.
//  · Arrastrar y pasar el mouse sólo repintan la línea y el globito; nunca se
//    reconstruye el resto de la pantalla.

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core.dart';
import '../i18n.dart';
import '../models/track.dart';
import '../services/lyrics.dart';
import 'theme.dart';
import 'widgets.dart';
import 'esquinas.dart';

class SeekBar extends StatefulWidget {
  const SeekBar({super.key, this.compact = false});

  /// PC: una sola fila (tiempo · línea · duración) y puntito al pasar el mouse.
  final bool compact;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> with SingleTickerProviderStateMixin {
  /// Posición que se dibuja (ms). Cambia hasta 60 veces por segundo, pero sólo
  /// repinta la línea; el texto del tiempo se actualiza una vez por segundo.
  final _pos = ValueNotifier<double>(0);
  final _secs = ValueNotifier<int>(0);

  late final Ticker _ticker = createTicker(_tick);
  final _clock = Stopwatch()..start();
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<bool>? _playSub;

  double _baseMs = 0; // última posición informada por el motor
  int _baseAt = 0; // momento (reloj) de ese aviso

  double? _drag; // posición mientras se arrastra (ms)
  double? _hold; // posición elegida al soltar, hasta que el motor la confirme
  int _holdAt = 0;
  bool _hover = false;
  bool _hDrag = false; // hay un arrastre horizontal en curso

  /// PC: posición (ms) bajo el mouse, para el globito y el tramo engrosado.
  final _hoverMs = ValueNotifier<double?>(null);

  /// Capítulos de la canción que suena: (comienzo en ms, primer renglón de la
  /// parte). Vacío si la letra no viene por partes.
  List<(double, String)> _chapters = const [];
  String? _chaptersFor;

  /// Ancho de la línea (para no repintar por menos de medio píxel).
  double _width = 0;

  double get _dur => audio.player.state.duration.inMilliseconds.toDouble();

  @override
  void initState() {
    super.initState();
    _baseMs = audio.player.state.position.inMilliseconds.toDouble();
    _baseAt = _clock.elapsedMilliseconds;
    _set(_baseMs);
    _posSub = audio.uiPosition.listen((d) {
      _baseMs = d.inMilliseconds.toDouble();
      _baseAt = _clock.elapsedMilliseconds;
      if (_hold != null) {
        // El motor ya está en el punto elegido (o se cansó de esperar): se suelta.
        if ((_baseMs - _hold!).abs() < 1500 || _clock.elapsedMilliseconds - _holdAt > 1500) _hold = null;
      }
      if (!_ticker.isActive) _set(_current());
    });
    _playSub = audio.player.stream.playing.listen((_) => _syncTicker());
    _syncTicker();
    audio.changes.addListener(_loadChapters);
    _loadChapters();
  }

  /// Lee (de la caché de letras) las partes de la canción que suena.
  Future<void> _loadChapters() async {
    final Track? t = audio.current;
    final key = t == null ? null : '${t.path}#${t.modified}';
    if (key == _chaptersFor) return;
    _chaptersFor = key;
    if (_chapters.isNotEmpty) setState(() => _chapters = const []);
    if (t == null) return;
    final ly = await loadLyrics(t.path, stamp: t.modified);
    if (!mounted || key != _chaptersFor || ly == null || !ly.sections) return;
    final out = <(double, String)>[];
    for (final l in ly.lines) {
      if (l.head) out.add((l.time!.inMilliseconds.toDouble(), l.text));
    }
    // un solo tramo no es un capítulo
    if (out.length >= 2) setState(() => _chapters = out);
  }

  /// Capítulo que contiene [ms] (-1 si no hay capítulos).
  int _chapterAt(double ms) {
    var i = -1;
    for (var k = 0; k < _chapters.length; k++) {
      if (_chapters[k].$1 <= ms) i = k;
    }
    return _chapters.isEmpty ? -1 : (i < 0 ? 0 : i);
  }

  void _syncTicker() {
    final run = audio.isPlaying;
    if (run && !_ticker.isActive) _ticker.start();
    if (!run && _ticker.isActive) {
      _ticker.stop();
      _set(_current());
    }
  }

  double _current() {
    if (_drag != null) return _drag!;
    if (_hold != null) return _hold!;
    var ms = _baseMs;
    if (audio.isPlaying) {
      final rate = audio.player.state.rate;
      ms += (_clock.elapsedMilliseconds - _baseAt) * (rate > 0 ? rate : 1);
    }
    final d = _dur;
    return d > 0 ? ms.clamp(0.0, d) : 0;
  }

  void _tick(Duration _) {
    final ms = _current();
    // Repinta sólo si la línea se movió al menos medio píxel (ver arriba);
    // el tiempo escrito igual se actualiza al cambiar de segundo.
    final d = _dur;
    final perPx = (d > 0 && _width > 0) ? d / _width : 0.0;
    if (perPx > 0 && (ms - _pos.value).abs() < perPx * 0.5) {
      final s = ms ~/ 1000;
      if (s != _secs.value) _secs.value = s;
      return;
    }
    _set(ms);
  }

  void _set(double ms) {
    _pos.value = ms;
    final s = ms ~/ 1000;
    if (s != _secs.value) _secs.value = s;
  }

  @override
  void dispose() {
    audio.changes.removeListener(_loadChapters);
    _hoverMs.dispose();
    _posSub?.cancel();
    _playSub?.cancel();
    _ticker.dispose();
    _pos.dispose();
    _secs.dispose();
    super.dispose();
  }

  // ── Gestos ────────────────────────────────────────────────────────────────

  double _msAt(Offset local, double width) {
    final d = _dur;
    if (d <= 0 || width <= 0) return 0;
    return ((local.dx - _pad) / (width - _pad * 2)).clamp(0.0, 1.0) * d;
  }

  int _lastSnap = -1;

  /// Al arrastrar cerca (8 px) del comienzo de una parte, se pega ahí.
  double _snap(double ms, double width) {
    if (_chapters.isEmpty || width <= 0) return ms;
    final perPx = _dur / (width - _pad * 2);
    for (var k = 1; k < _chapters.length; k++) {
      final c = _chapters[k].$1;
      if ((ms - c).abs() <= perPx * 8) {
        if (_lastSnap != k) {
          _lastSnap = k;
          HapticFeedback.selectionClick();
        }
        return c;
      }
    }
    _lastSnap = -1;
    return ms;
  }

  double get _pad => widget.compact ? 6 : 10;

  void _start(Offset local, double width) {
    if (_dur <= 0) return;
    HapticFeedback.selectionClick();
    setState(() => _drag = _msAt(local, width));
    _set(_drag!);
  }

  void _move(Offset local, double width) {
    if (_drag == null) return;
    _drag = _snap(_msAt(local, width), width);
    _set(_drag!);
  }

  void _end() {
    final v = _drag;
    if (v == null) return;
    _hold = v;
    _holdAt = _clock.elapsedMilliseconds;
    _baseMs = v;
    _baseAt = _clock.elapsedMilliseconds;
    audio.seek(Duration(milliseconds: v.round()));
    setState(() => _drag = null);
    _set(v);
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final active = _drag != null;
    final compact = widget.compact;
    final ts = TextStyle(
        fontSize: compact ? 11.5 : 12,
        fontWeight: FontWeight.w600,
        color: p.muted,
        fontFeatures: const [FontFeature.tabularFigures()]);
    // Tiempo actual: mientras se arrastra, resaltado con el color de acento.
    final now = ValueListenableBuilder<int>(
      valueListenable: _secs,
      builder: (_, s, __) => AnimatedDefaultTextStyle(
        duration: kAnimFast,
        style: active ? ts.copyWith(color: p.accentInk, fontWeight: FontWeight.w800, fontSize: ts.fontSize! + 1) : ts,
        child: Text(fmtDuration(Duration(seconds: s)), textAlign: compact ? TextAlign.right : TextAlign.left),
      ),
    );
    final total = StreamBuilder<Duration>(
      stream: audio.player.stream.duration,
      builder: (_, __) => Text(_dur > 0 ? fmtDuration(Duration(milliseconds: _dur.round())) : '0:00', style: ts),
    );

    final line = LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      _width = w - _pad * 2;
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) {
          _hoverMs.value = null;
          setState(() => _hover = false);
        },
        // (sólo repinta la línea y el globito, no reconstruye)
        onHover: (e) => _hoverMs.value = _msAt(e.localPosition, w),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Tocar en cualquier punto salta ahí; arrastrar desde cualquier punto
          // mueve la posición con el dedo.
          onHorizontalDragStart: (d) {
            _hDrag = true;
            _start(d.localPosition, w);
          },
          onHorizontalDragUpdate: (d) => _move(d.localPosition, w),
          onHorizontalDragEnd: (_) {
            _hDrag = false;
            _end();
          },
          onHorizontalDragCancel: () {
            _hDrag = false;
            _end();
          },
          onTapDown: (d) => _start(d.localPosition, w),
          onTapUp: (_) => _end(),
          // El toque se cancela si el dedo se fue para arriba/abajo (cerrar el
          // reproductor): se descarta. Si se convirtió en arrastre, sigue.
          onTapCancel: () {
            if (!_hDrag && _drag != null) {
              setState(() => _drag = null);
              _set(_current());
            }
          },
          child: Semantics(
            slider: true,
            label: tr('Posición de la canción'),
            child: SizedBox(
              height: compact ? 22 : 40,
              width: w,
              child: CustomPaint(
                painter: _LinePainter(
                  pos: _pos,
                  hover: _hoverMs,
                  dragging: active,
                  chapters: [for (final c in _chapters) c.$1],
                  pad: _pad,
                  track: p.dark ? const Color(0x33FFFFFF) : const Color(0x1F000000),
                  fill: compact && !_hover && !active ? p.strong : Palette.accent,
                  thumb: compact ? (_hover || active ? 6.5 : 0) : (active ? 9 : 6),
                  thick: compact ? (_hover || active ? 5 : 4) : (active ? 7 : 4),
                ),
              ),
            ),
          ),
        ),
      );
    });

    // Globito arriba de la línea: tiempo (y parte de la letra) donde está el
    // dedo al arrastrar, o el mouse en la PC.
    final lineWithBubble = Stack(clipBehavior: Clip.none, children: [
      line,
      Positioned(
        left: 0,
        right: 0,
        bottom: (compact ? 22 : 40) - (compact ? 4 : 8),
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: Listenable.merge([_pos, _hoverMs]),
            builder: (_, __) {
              final ms = _drag ?? (compact ? _hoverMs.value : null);
              final d = _dur;
              if (ms == null || d <= 0) return const SizedBox.shrink();
              final k = (ms / d).clamp(0.0, 1.0);
              final ch = _chapterAt(ms);
              return Align(
                alignment: Alignment(k * 2 - 1, 1),
                child: _Bubble(
                  time: fmtDuration(Duration(milliseconds: ms.round())),
                  chapter: ch < 0 ? null : _chapters[ch].$2,
                ),
              );
            },
          ),
        ),
      ),
    ]);

    if (compact) {
      return Row(children: [
        SizedBox(width: 44, child: now),
        const SizedBox(width: 6),
        Expanded(child: lineWithBubble),
        const SizedBox(width: 6),
        SizedBox(width: 44, child: total),
      ]);
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      lineWithBubble,
      Padding(
        padding: EdgeInsets.symmetric(horizontal: _pad),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [now, total]),
      ),
    ]);
  }
}

/// Globito con el tiempo (y, si la letra viene por partes, el comienzo de la parte).
class _Bubble extends StatelessWidget {
  const _Bubble({required this.time, this.chapter});
  final String time;
  final String? chapter;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Container(
      constraints: const BoxConstraints(maxWidth: 240),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.dark ? const Color(0xF2232326) : const Color(0xF2FFFFFF),
        borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0),
        border: Border.all(color: p.lineStrong),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (chapter != null && chapter!.isNotEmpty)
          Text(chapter!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.text)),
        Text(time,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: p.accentInk,
                fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.pos,
    required this.hover,
    required this.dragging,
    required this.chapters,
    required this.pad,
    required this.track,
    required this.fill,
    required this.thumb,
    required this.thick,
  }) : super(repaint: Listenable.merge([pos, hover]));
  final ValueNotifier<double> pos;
  final ValueNotifier<double?> hover;
  final bool dragging;

  /// Comienzos de las partes (ms); el primero es el principio de la canción.
  final List<double> chapters;
  // La duración se lee en cada pintada: cambia con la canción sin reconstruir.
  double get dur => audio.player.state.duration.inMilliseconds.toDouble();
  final double pad;
  final Color track;
  final Color fill;
  final double thumb;
  final double thick;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final w = size.width - pad * 2;
    final d = dur;
    final k = d > 0 ? (pos.value / d).clamp(0.0, 1.0) : 0.0;
    final x = pad + w * k;
    final trackPaint = Paint()..color = track;
    final fillPaint = Paint()..color = fill;

    // Tramos: uno solo, o uno por parte de la letra (con un hueco entre tramos).
    final starts = <double>[0];
    if (d > 0) {
      for (final c in chapters) {
        final f = c / d;
        if (f > 0.002 && f < 0.998) starts.add(pad + w * f - pad);
      }
    }
    final edges = [for (final s in starts) pad + s, pad + w];
    const gap = 3.0;
    // tramo resaltado: donde está el mouse / el dedo
    final focusMs = dragging ? pos.value : hover.value;
    final focusX = (focusMs == null || d <= 0) ? null : pad + w * (focusMs / d).clamp(0.0, 1.0);
    for (var i = 0; i < edges.length - 1; i++) {
      final l = edges[i] + (i == 0 ? 0 : gap / 2);
      final r = edges[i + 1] - (i == edges.length - 2 ? 0 : gap / 2);
      if (r <= l) continue;
      final big = edges.length > 2 && focusX != null && focusX >= edges[i] && focusX <= edges[i + 1];
      final th = big ? thick + 3 : thick;
      final rad = Radius.circular(kRedondeo ? (th / 2) : 0);
      canvas.drawRRect(RRect.fromLTRBR(l, y - th / 2, r, y + th / 2, rad), trackPaint);
      if (x > l) {
        canvas.drawRRect(RRect.fromLTRBR(l, y - th / 2, x < r ? x : r, y + th / 2, rad), fillPaint);
      }
    }
    if (thumb > 0) {
      canvas.drawCircle(Offset(x, y + 1), thumb + 1, Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      canvas.drawCircle(Offset(x, y), thumb, Paint()..color = Colors.white);
      canvas.drawCircle(Offset(x, y), thumb - 2.5, fillPaint);
    }
  }

  @override
  bool shouldRepaint(_LinePainter o) =>
      o.fill != fill ||
      o.thumb != thumb ||
      o.thick != thick ||
      o.track != track ||
      o.pad != pad ||
      o.dragging != dragging ||
      !listEquals(o.chapters, chapters);
}
