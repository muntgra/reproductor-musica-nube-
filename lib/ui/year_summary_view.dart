// RESUMEN DEL AÑO — pantalla ("Tu 2026 en música")
//
// Cómo aparece:
//  · AVISO AUTOMÁTICO: del 1 de diciembre al 15 de enero, la primera vez que
//    se abre la app (y sólo si hay música suficiente: 10 reproducciones o
//    más), sale una tarjeta animada "Tu 2026 en música ya está listo" con
//    "Ver resumen" / "Ahora no". Sale UNA vez por año (userData.summaryShown).
//  · SIEMPRE A MANO: en esas fechas, una tarjeta en el Inicio; y todo el año,
//    en Ajustes → Inicio → "Tu resumen del año" (con lo que va del año).
//
// La pantalla: como "historias". Pasa de una a otra tocando los costados,
// deslizando, con las flechas del teclado o con los botones ‹ ›. Arriba, las
// rayitas que muestran en cuál vas; la X cierra. En PC es una tarjeta alta en
// el medio (la app se ve oscurecida atrás); en el celular, pantalla completa.
//
// Páginas (las que no tienen datos se saltean):
//   1 Portada · 2 Tiempo escuchado · 3 Canción del año (+ top 5) ·
//   4 Artista del año (+ top 5) · 5 Álbum y géneros · 6 Tu momento (hora y
//   mes) · 7 Tu biblioteca · 8 Cierre.
// Todo el contenido de cada página se achica solo si no entra (pantallas
// chicas): nunca se corta ni se superpone. Probado en test/year_summary_test.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core.dart';
import '../i18n.dart';
import '../models/track.dart';
import '../services/year_summary.dart';
import 'actions.dart';
import 'theme.dart';
import 'widgets.dart';
import 'esquinas.dart';

// ── AVISO Y ACCESOS ─────────────────────────────────────────────────────────

/// Al abrir la app: si corresponde, muestra el aviso del resumen (una vez).
Future<void> maybeShowYearSummaryTeaser(BuildContext context) async {
  final year = summaryYearFor(DateTime.now());
  if (year == null || userData.summaryShown == year || !yearHasData(userData, year)) return;
  final summary = computeYearSummary(year, library, userData);
  if (!summary.enough || !context.mounted) return;
  userData.markSummaryShown(year);
  final open = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Cerrar'),
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 520),
    pageBuilder: (_, __, ___) => _Teaser(summary: summary),
    transitionBuilder: (_, a, __, child) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: ScaleTransition(scale: Tween(begin: 0.82, end: 1.0).animate(c), child: child),
      );
    },
  );
  if (open == true && context.mounted) openYearSummary(context, year, summary: summary);
}

/// Abre el resumen de [year]. Si no hay música suficiente, avisa y no abre.
void openYearSummary(BuildContext context, int year, {YearSummary? summary}) {
  final s = summary ?? computeYearSummary(year, library, userData);
  if (!s.enough) {
    toast(context, tr('Todavía falta música escuchada este año. Cuenta cada canción que escuchás al menos 30 segundos.'),
        icon: Icons.hourglass_empty_rounded);
    return;
  }
  // Como ventana emergente (no como pantalla): así las teclas de la app
  // (espacio = pausa, flechas = cambiar de canción) no actúan mientras se ve.
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    // Fondo bien oscuro: la atención va al resumen, no a la app de atrás.
    barrierColor: Colors.black.withValues(alpha: 0.82),
    transitionDuration: const Duration(milliseconds: 420),
    pageBuilder: (_, __, ___) => YearSummaryView(summary: s),
    transitionBuilder: (_, a, __, child) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: c,
        child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(c), child: child),
      );
    },
  );
}

/// Colores de cada página (degradés oscuros: el texto blanco siempre se lee).
const _bgs = <List<Color>>[
  [Color(0xFF3B1D8F), Color(0xFF0F0A2E)],
  [Color(0xFF0E5E6F), Color(0xFF071A24)],
  [Color(0xFF8E1F4F), Color(0xFF1E0A1A)],
  [Color(0xFF6B2FA3), Color(0xFF140A26)],
  [Color(0xFF1F5FA8), Color(0xFF08142A)],
  [Color(0xFFA2541A), Color(0xFF231206)],
  [Color(0xFF237A4B), Color(0xFF07190F)],
  [Color(0xFF3B1D8F), Color(0xFF110A26)],
];

/// Sólo para las pruebas de pantalla: el aviso tal cual se ve.
@visibleForTesting
Widget debugYearSummaryTeaser(YearSummary s) => _Teaser(summary: s);

class _Teaser extends StatelessWidget {
  const _Teaser({required this.summary});
  final YearSummary summary;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(kRedondeo ? (28) : 0),
              child: Stack(children: [
                Positioned.fill(child: _Backdrop(colors: _bgs[0])),
                Padding(
                  padding: const EdgeInsets.fromLTRB(26, 30, 26, 22),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const _Rise(delay: 0, child: _Disc(size: 64)),
                    const SizedBox(height: 18),
                    _Rise(
                      delay: 120,
                      child: Text(trf('Tu {0} en música', [summary.year]),
                          style: const TextStyle(fontSize: 30, height: 1.05, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.6)),
                    ),
                    const SizedBox(height: 10),
                    _Rise(
                      delay: 220,
                      child: Text(tr('Tu resumen del año ya está listo: lo que más escuchaste, tus artistas, tus horarios y más.'),
                          style: const TextStyle(fontSize: 14.5, height: 1.4, fontWeight: FontWeight.w500, color: Color(0xDDFFFFFF))),
                    ),
                    const SizedBox(height: 22),
                    _Rise(
                      delay: 320,
                      child: Row(children: [
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF1A1033),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: (kRedondeo ? const StadiumBorder() : const RoundedRectangleBorder()),
                            ),
                            onPressed: () => Navigator.pop(context, true),
                            child: Text(tr('Ver resumen'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(tr('Ahora no'),
                              style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 6),
                    _Rise(
                      delay: 380,
                      child: Text(tr('Lo podés volver a ver desde el Inicio o en Ajustes.'),
                          style: const TextStyle(fontSize: 11.5, color: Colors.white54, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ── PANTALLA ────────────────────────────────────────────────────────────────

class YearSummaryView extends StatefulWidget {
  const YearSummaryView({super.key, required this.summary});
  final YearSummary summary;
  @override
  State<YearSummaryView> createState() => _YearSummaryViewState();
}

class _YearSummaryViewState extends State<YearSummaryView> {
  final _pc = PageController();
  final _focus = FocusNode();
  int _page = 0;
  late final List<Widget Function()> _pages = _buildPages();

  @override
  void dispose() {
    _pc.dispose();
    _focus.dispose();
    super.dispose();
  }

  List<Widget Function()> _buildPages() {
    final s = widget.summary;
    return [
      () => _Cover(s: s),
      () => _Time(s: s),
      if (s.topSongs.isNotEmpty) () => _TopSong(s: s),
      if (s.topArtists.isNotEmpty) () => _TopArtist(s: s),
      if (s.topAlbums.isNotEmpty || s.topGenres.isNotEmpty) () => _AlbumsGenres(s: s),
      if (s.peakHour != null) () => _Moment(s: s),
      () => _LibraryPage(s: s),
      () => _Closing(s: s, onClose: () => Navigator.of(context).maybePop()),
    ];
  }

  void _go(int d) {
    final n = (_page + d).clamp(0, _pages.length - 1);
    if (n == _page) {
      if (d > 0) Navigator.of(context).maybePop();
      return;
    }
    _pc.animateToPage(n, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) =>
      // Se decide con el lugar REAL disponible (no con el tamaño de la
      // pantalla): así nunca se arma la versión PC en un espacio angosto.
      LayoutBuilder(builder: (context, c) => _build(context, c.biggest));

  Widget _build(BuildContext context, Size size) {
    final desktop = size.width >= 700;
    // PC: tarjeta alta en el medio; celular: pantalla completa.
    final w = desktop ? math.min(430.0, size.width - 80) : size.width;
    final h = desktop ? math.min(820.0, size.height - 60) : size.height;
    final card = SizedBox(
      width: w,
      height: h,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kRedondeo ? (desktop ? 28 : 0) : 0),
        child: Stack(children: [
          // Tocar a la izquierda: anterior; en el resto: siguiente (como las
          // historias). Los botones de adentro (Cerrar) siguen funcionando.
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapUp: (d) => _go(d.localPosition.dx < w / 3 ? -1 : 1),
            child: PageView.builder(
            controller: _pc,
            itemCount: _pages.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => Stack(children: [
              Positioned.fill(child: _Backdrop(colors: _bgs[i % _bgs.length])),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(26, 54, 26, 30),
                  child: _Fit(child: _pages[i]()),
                ),
              ),
            ]),
          ),
          ),
          // Rayitas de avance + cerrar.
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 0),
              child: Row(children: [
                for (var i = 0; i < _pages.length; i++)
                  Expanded(
                    child: Container(
                      height: 3.5,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(kRedondeo ? (9) : 0)),
                      alignment: Alignment.centerLeft,
                      child: AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 380),
                        curve: Curves.easeOutCubic,
                        widthFactor: i <= _page ? 1 : 0,
                        child: Container(
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(kRedondeo ? (9) : 0)),
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: tr('Cerrar'),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        if (e.logicalKey == LogicalKeyboardKey.arrowRight || e.logicalKey == LogicalKeyboardKey.space) {
          _go(1);
          return KeyEventResult.handled;
        }
        if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
          _go(-1);
          return KeyEventResult.handled;
        }
        if (e.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).maybePop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Material(
        color: Colors.transparent,
        child: desktop
            ? Stack(children: [
                // Tocar afuera de la tarjeta la cierra.
                Positioned.fill(child: GestureDetector(onTap: () => Navigator.of(context).maybePop())),
                Center(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    _Arrow(icon: Icons.chevron_left_rounded, enabled: _page > 0, onTap: () => _go(-1)),
                    const SizedBox(width: 18),
                    card,
                    const SizedBox(width: 18),
                    _Arrow(icon: Icons.chevron_right_rounded, enabled: true, onTap: () => _go(1)),
                  ]),
                ),
              ])
            : card,
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.enabled, required this.onTap});
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        duration: kAnimFast,
        opacity: enabled ? 1 : 0.25,
        child: Material(
          color: Colors.white.withValues(alpha: 0.12),
          shape: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
          child: InkWell(
            customBorder: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
            onTap: enabled ? onTap : null,
            child: Padding(padding: const EdgeInsets.all(10), child: Icon(icon, color: Colors.white, size: 30)),
          ),
        ),
      );
}

// ── PIEZAS ──────────────────────────────────────────────────────────────────

/// Achica TODO el contenido si no entra (pantallas chicas); si entra, queda
/// a tamaño normal, centrado en alto.
class _Fit extends StatelessWidget {
  const _Fit({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: SizedBox(width: c.maxWidth, child: child),
          ),
        ),
      );
}

/// Entrada escalonada: aparece subiendo y con fundido, [delay] ms después.
class _Rise extends StatelessWidget {
  const _Rise({required this.delay, required this.child});
  final int delay;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    const dur = 620;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: dur + delay),
      curve: Interval(delay / (dur + delay), 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 22 * (1 - v)), child: c),
      ),
    );
  }
}

/// Número que cuenta desde 0 (tiempo, reproducciones).
class _Count extends StatelessWidget {
  const _Count({required this.value, required this.style});
  final int value;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: const Duration(milliseconds: 1500),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text(_thousands(v.round()), style: style),
      );
}

String _thousands(int n) {
  final s = '$n';
  final sep = isEnglish ? ',' : '.';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(sep);
    b.write(s[i]);
  }
  return b.toString();
}

/// Fondo: degradé con dos manchas de luz que se mueven despacio.
class _Backdrop extends StatefulWidget {
  const _Backdrop({required this.colors});
  final List<Color> colors;
  @override
  State<_Backdrop> createState() => _BackdropState();
}

class _BackdropState extends State<_Backdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.colors[0], b = widget.colors[1];
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = _c.value * 2 * math.pi;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b]),
            ),
            child: Stack(children: [
              Align(
                alignment: Alignment(0.7 * math.cos(t), -0.6 + 0.25 * math.sin(t)),
                child: _Glow(color: Color.lerp(a, Colors.white, 0.35)!, size: 340),
              ),
              Align(
                alignment: Alignment(-0.8 * math.sin(t * 0.8), 0.7 + 0.2 * math.cos(t)),
                child: _Glow(color: Color.lerp(a, Colors.pinkAccent, 0.35)!, size: 300),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle),
            gradient: RadialGradient(colors: [color.withValues(alpha: 0.45), color.withValues(alpha: 0)]),
          ),
        ),
      );
}

/// Disco que gira (portada y aviso).
class _Disc extends StatefulWidget {
  const _Disc({required this.size});
  final double size;
  @override
  State<_Disc> createState() => _DiscState();
}

class _DiscState extends State<_Disc> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: const BoxDecoration(
            shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle),
            gradient: SweepGradient(colors: [Color(0xFF111111), Color(0xFF3A3A3A), Color(0xFF111111), Color(0xFF2A2A2A), Color(0xFF111111)]),
            boxShadow: [BoxShadow(color: Colors.black45, blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: Center(
            child: Container(
              width: widget.size * 0.36,
              height: widget.size * 0.36,
              decoration: BoxDecoration(shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle), color: Palette.accent),
              child: Center(
                child: Container(
                  width: widget.size * 0.08,
                  height: widget.size * 0.08,
                  decoration: const BoxDecoration(shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle), color: Color(0xFF111111)),
                ),
              ),
            ),
          ),
        ),
      );
}

const _white = Colors.white;
const _soft = Color(0xCCFFFFFF);
TextStyle _kicker() => const TextStyle(fontSize: 13, letterSpacing: 1.6, fontWeight: FontWeight.w800, color: _soft);
TextStyle _big(double size) =>
    TextStyle(fontSize: size, height: 1.02, fontWeight: FontWeight.w800, color: _white, letterSpacing: -1);
TextStyle _body() => const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600, color: _soft);

/// Fila de un "top" (número, carátula, nombre, dato).
class _RankRow extends StatelessWidget {
  const _RankRow({required this.n, required this.title, required this.sub, this.cover, this.round = false});
  final int n;
  final String title;
  final String sub;
  final Track? cover;
  final bool round;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          SizedBox(
            width: 26,
            child: Text('$n', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _soft)),
          ),
          if (cover != null) ...[
            CoverArt(path: cover!.coverPath, seed: cover!.coverSeed, size: 44, radius: round ? 22 : 9),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: _white)),
              Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xAAFFFFFF))),
            ]),
          ),
        ]),
      );
}

String _playsText(int n) => n == 1 ? tr('1 reproducción') : trf('{0} reproducciones', [_thousands(n)]);

String _hoursText(int ms) {
  final min = ms ~/ 60000;
  if (min < 60) return trf('{0} min', [min]);
  return trf('{0} h {1} min', [_thousands(min ~/ 60), min % 60]);
}

// ── PÁGINAS ─────────────────────────────────────────────────────────────────

class _Cover extends StatelessWidget {
  const _Cover({required this.s});
  final YearSummary s;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _Rise(delay: 0, child: _Disc(size: 120)),
        const SizedBox(height: 34),
        _Rise(delay: 150, child: Text(tr('TU RESUMEN'), style: _kicker())),
        const SizedBox(height: 8),
        _Rise(delay: 250, child: Text('${s.year}', style: _big(84))),
        _Rise(delay: 330, child: Text(tr('en música'), style: _big(40))),
        const SizedBox(height: 22),
        _Rise(
          delay: 450,
          child: Text(tr('Un repaso de lo que más sonó este año. Tocá o deslizá para seguir.'), style: _body()),
        ),
      ]);
}

class _Time extends StatelessWidget {
  const _Time({required this.s});
  final YearSummary s;
  @override
  Widget build(BuildContext context) {
    final hours = s.totalMs ~/ 3600000;
    final mins = s.totalMs ~/ 60000;
    final days = s.totalMs / 86400000;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Rise(delay: 0, child: Text(tr('ESTE AÑO ESCUCHASTE'), style: _kicker())),
      const SizedBox(height: 12),
      _Rise(
        delay: 100,
        child: _Count(value: hours >= 2 ? hours : mins, style: _big(96)),
      ),
      _Rise(delay: 180, child: Text(hours >= 2 ? tr('horas de música') : tr('minutos de música'), style: _big(30))),
      const SizedBox(height: 22),
      if (days >= 1)
        _Rise(
          delay: 300,
          child: Text(trf('Es como tener música sonando {0} días seguidos, día y noche.', [isEnglish ? days.toStringAsFixed(days >= 10 ? 0 : 1) : days.toStringAsFixed(days >= 10 ? 0 : 1).replaceAll('.', ',')]),
              style: _body()),
        ),
      const SizedBox(height: 18),
      _Rise(
        delay: 400,
        child: Wrap(spacing: 10, runSpacing: 10, children: [
          _Stat(value: s.plays, label: tr('reproducciones')),
          _Stat(value: s.songs, label: tr('canciones distintas')),
          _Stat(value: s.artistsCount, label: tr('artistas')),
          if (s.activeDays > 0) _Stat(value: s.activeDays, label: tr('días con música')),
        ]),
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final int value;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(kRedondeo ? (16) : 0)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          _Count(value: value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _white)),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _soft)),
        ]),
      );
}

class _TopSong extends StatelessWidget {
  const _TopSong({required this.s});
  final YearSummary s;
  @override
  Widget build(BuildContext context) {
    final top = s.topSongs.first;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Rise(delay: 0, child: Text(tr('TU CANCIÓN DEL AÑO'), style: _kicker())),
      const SizedBox(height: 16),
      _Rise(
        delay: 120,
        child: Container(
          decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 30, offset: Offset(0, 14))]),
          child: CoverArt(path: top.item.coverPath, seed: top.item.coverSeed, size: 190, radius: 20),
        ),
      ),
      const SizedBox(height: 18),
      _Rise(
        delay: 220,
        child: Text(top.item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: _big(32)),
      ),
      const SizedBox(height: 4),
      _Rise(
        delay: 260,
        child: Text('${top.item.artist}  ·  ${_playsText(top.plays)}',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: _body()),
      ),
      if (s.topSongs.length > 1) ...[
        const SizedBox(height: 20),
        for (var i = 1; i < s.topSongs.length; i++)
          _Rise(
            delay: 340 + i * 70,
            child: _RankRow(
              n: i + 1,
              title: s.topSongs[i].item.title,
              sub: '${s.topSongs[i].item.artist}  ·  ${_playsText(s.topSongs[i].plays)}',
              cover: s.topSongs[i].item,
            ),
          ),
      ],
    ]);
  }
}

class _TopArtist extends StatelessWidget {
  const _TopArtist({required this.s});
  final YearSummary s;
  @override
  Widget build(BuildContext context) {
    final top = s.topArtists.first;
    final img = s.artistTrack[top.item];
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Rise(delay: 0, child: Text(tr('TU ARTISTA DEL AÑO'), style: _kicker())),
      const SizedBox(height: 16),
      if (img != null)
        _Rise(
          delay: 120,
          child: Container(
            decoration: const BoxDecoration(
                shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle), boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 30, offset: Offset(0, 14))]),
            child: CoverArt(path: img.coverPath, seed: img.coverSeed, size: 170, radius: 85),
          ),
        ),
      const SizedBox(height: 18),
      _Rise(delay: 220, child: Text(top.item, maxLines: 2, overflow: TextOverflow.ellipsis, style: _big(36))),
      const SizedBox(height: 4),
      _Rise(
        delay: 260,
        child: Text('${_playsText(top.plays)}  ·  ${_hoursText(top.ms)}', style: _body()),
      ),
      if (s.topArtists.length > 1) ...[
        const SizedBox(height: 20),
        for (var i = 1; i < s.topArtists.length; i++)
          _Rise(
            delay: 340 + i * 70,
            child: _RankRow(
              n: i + 1,
              title: s.topArtists[i].item,
              sub: _playsText(s.topArtists[i].plays),
              cover: s.artistTrack[s.topArtists[i].item],
              round: true,
            ),
          ),
      ],
    ]);
  }
}

class _AlbumsGenres extends StatelessWidget {
  const _AlbumsGenres({required this.s});
  final YearSummary s;
  @override
  Widget build(BuildContext context) {
    final totalG = s.topGenres.fold<int>(0, (a, g) => a + g.plays);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (s.topAlbums.isNotEmpty) ...[
        _Rise(delay: 0, child: Text(tr('TU ÁLBUM DEL AÑO'), style: _kicker())),
        const SizedBox(height: 14),
        _Rise(
          delay: 100,
          child: Row(children: [
            CoverArt(
                path: s.topAlbums.first.item.coverPath, seed: s.topAlbums.first.item.tracks.first.coverSeed, size: 110, radius: 16),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.topAlbums.first.item.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: _big(26)),
                const SizedBox(height: 4),
                Text(s.topAlbums.first.item.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: _body()),
                Text(_playsText(s.topAlbums.first.plays),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xAAFFFFFF))),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 30),
      ],
      if (s.topGenres.isNotEmpty) ...[
        _Rise(delay: 260, child: Text(tr('TUS GÉNEROS'), style: _kicker())),
        const SizedBox(height: 14),
        for (var i = 0; i < s.topGenres.length; i++)
          _Rise(
            delay: 340 + i * 90,
            child: _GenreBar(
              name: s.topGenres[i].item,
              share: totalG == 0 ? 0 : s.topGenres[i].plays / totalG,
              delay: 340 + i * 90,
            ),
          ),
      ],
    ]);
  }
}

class _GenreBar extends StatelessWidget {
  const _GenreBar({required this.name, required this.share, required this.delay});
  final String name;
  final double share;
  final int delay;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _white)),
            ),
            // (Un género que sonó poco muestra "<1 %", no un "0 %" raro.)
            Text(share > 0 && share < 0.005 ? '<1 %' : '${(share * 100).round()} %', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _soft)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(kRedondeo ? (9) : 0),
            child: Container(
              height: 9,
              color: Colors.white12,
              alignment: Alignment.centerLeft,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: share.clamp(0.02, 1.0)),
                duration: Duration(milliseconds: 1100 + delay),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => FractionallySizedBox(
                  widthFactor: v,
                  child: Container(decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(kRedondeo ? (9) : 0))),
                ),
              ),
            ),
          ),
        ]),
      );
}

List<String> get _monthNames => [
      tr('enero'), tr('febrero'), tr('marzo'), tr('abril'), tr('mayo'), tr('junio'),
      tr('julio'), tr('agosto'), tr('septiembre'), tr('octubre'), tr('noviembre'), tr('diciembre'),
    ];

class _Moment extends StatelessWidget {
  const _Moment({required this.s});
  final YearSummary s;

  static String _partOfDay(int h) {
    if (h < 6) return tr('de madrugada');
    if (h < 12) return tr('a la mañana');
    if (h < 19) return tr('a la tarde');
    return tr('a la noche');
  }

  @override
  Widget build(BuildContext context) {
    final h = s.peakHour!;
    final maxH = s.hours.reduce(math.max).clamp(1, 1 << 62);
    final m = s.peakMonth;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Rise(delay: 0, child: Text(tr('TU MOMENTO'), style: _kicker())),
      const SizedBox(height: 12),
      _Rise(delay: 100, child: Text(trf('Escuchás más música {0}', [_partOfDay(h)]), style: _big(36))),
      const SizedBox(height: 8),
      _Rise(delay: 180, child: Text(trf('Tu hora favorita: las {0} h.', [h]), style: _body())),
      const SizedBox(height: 22),
      // Barras de las 24 horas (la de tu hora, resaltada).
      _Rise(
        delay: 260,
        child: SizedBox(
          height: 120,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < 24; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: s.hours[i] / maxH),
                    duration: Duration(milliseconds: 700 + i * 30),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => FractionallySizedBox(
                      heightFactor: math.max(0.03, v),
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        decoration: BoxDecoration(
                          color: i == h ? _white : Colors.white38,
                          borderRadius: BorderRadius.circular(kRedondeo ? (4) : 0),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('0 h', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0x99FFFFFF))),
        Text('12 h', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0x99FFFFFF))),
        Text('23 h', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0x99FFFFFF))),
      ]),
      if (m != null) ...[
        const SizedBox(height: 26),
        _Rise(
          delay: 420,
          child: Text(trf('El mes con más música fue {0}.', [_monthNames[m]]), style: _body()),
        ),
      ],
    ]);
  }
}

class _LibraryPage extends StatelessWidget {
  const _LibraryPage({required this.s});
  final YearSummary s;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Rise(delay: 0, child: Text(tr('TU BIBLIOTECA'), style: _kicker())),
        const SizedBox(height: 12),
        _Rise(delay: 100, child: _Count(value: s.newInLibrary, style: _big(90))),
        _Rise(delay: 180, child: Text(tr('canciones nuevas entraron a tu música este año'), style: _big(28))),
        const SizedBox(height: 22),
        _Rise(
          delay: 300,
          child: Text(trf('Hoy tenés {0} canciones de {1} artistas, sin anuncios y sin cuentas.',
              [_thousands(s.librarySongs), _thousands(s.libraryArtists)]), style: _body()),
        ),
      ]);
}

class _Closing extends StatelessWidget {
  const _Closing({required this.s, required this.onClose});
  final YearSummary s;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    Widget line(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 112,
              child: Text(k, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xAAFFFFFF), letterSpacing: 0.6)),
            ),
            Expanded(
              child: Text(v, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _white)),
            ),
          ]),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Rise(delay: 0, child: Text(trf('TU {0}', [s.year]), style: _kicker())),
      const SizedBox(height: 10),
      _Rise(delay: 80, child: Text(tr('¡Gracias por escuchar!'), style: _big(38))),
      const SizedBox(height: 22),
      _Rise(
        delay: 180,
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(kRedondeo ? (20) : 0)),
          child: Column(children: [
            line(tr('TIEMPO'), _hoursText(s.totalMs)),
            if (s.topSongs.isNotEmpty) line(tr('CANCIÓN'), s.topSongs.first.item.title),
            if (s.topArtists.isNotEmpty) line(tr('ARTISTA'), s.topArtists.first.item),
            if (s.topAlbums.isNotEmpty) line(tr('ÁLBUM'), s.topAlbums.first.item.name),
            if (s.topGenres.isNotEmpty) line(tr('GÉNERO'), s.topGenres.first.item),
            if (s.peakHour != null) line(tr('TU HORA'), trf('las {0} h', [s.peakHour])),
          ]),
        ),
      ),
      const SizedBox(height: 22),
      _Rise(
        delay: 300,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF1A1033),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 28),
            shape: (kRedondeo ? const StadiumBorder() : const RoundedRectangleBorder()),
          ),
          onPressed: onClose,
          child: Text(tr('Cerrar'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        ),
      ),
    ]);
  }
}

// ── TARJETA DEL INICIO ──────────────────────────────────────────────────────

/// Tarjeta "Tu 2026 en música" del Inicio. Sólo aparece en la época del
/// resumen (diciembre y primera quincena de enero) y si hay música suficiente.
/// Tarjeta del resumen en Inicio (diciembre y primera quincena de enero).
///
/// SIEMPRE se ve en esas fechas: si todavía faltan reproducciones aparece
/// "bloqueada", con una barrita de progreso y cuántas canciones faltan, para
/// que se entienda cómo conseguirlo. Escucha los cambios de [userData]: en el
/// momento en que se alcanza el mínimo se desbloquea sola y lanza la
/// presentación animada (una única vez por año).
class YearSummaryBanner extends StatefulWidget {
  const YearSummaryBanner({super.key, required this.pad});
  final double pad;
  @override
  State<YearSummaryBanner> createState() => _YearSummaryBannerState();
}

class _YearSummaryBannerState extends State<YearSummaryBanner> {
  bool? _wasReady;

  @override
  void initState() {
    super.initState();
    userData.addListener(_changed);
  }

  @override
  void dispose() {
    userData.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final year = summaryYearFor(DateTime.now());
    if (year == null) return;
    final ready = yearHasData(userData, year);
    if (_wasReady == false && ready) {
      // Se acaba de desbloquear mientras la app estaba abierta.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) maybeShowYearSummaryTeaser(context);
      });
    }
    if (_wasReady != ready) setState(() {});
    _wasReady = ready;
  }

  @override
  Widget build(BuildContext context) {
    final year = summaryYearFor(DateTime.now());
    if (year == null) return const SizedBox.shrink();
    final count = yearPlayCount(userData, year);
    final ready = count >= kSummaryMinPlays;
    _wasReady ??= ready;
    final left = kSummaryMinPlays - count;
    return Padding(
      padding: EdgeInsets.fromLTRB(widget.pad, 0, widget.pad, 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(kRedondeo ? (22) : 0),
          onTap: () => openYearSummary(context, year),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(kRedondeo ? (22) : 0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 92),
              child: Stack(children: [
                Positioned.fill(child: _Backdrop(colors: _bgs[0])),
                if (!ready) const Positioned.fill(child: ColoredBox(color: Color(0x55000000))),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Row(children: [
                    Opacity(opacity: ready ? 1 : 0.55, child: const _Disc(size: 52)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(trf('Tu {0} en música', [year]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.3)),
                        const SizedBox(height: 2),
                        Text(
                            ready
                                ? tr('Lo que más escuchaste este año')
                                : (left == 1
                                    ? tr('Escuchá 1 canción más para desbloquearlo')
                                    : trf('Escuchá {0} canciones más para desbloquearlo', [left])),
                            // Dos renglones: en el celular el texto no entra en uno.
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xCCFFFFFF))),
                        if (!ready) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(kRedondeo ? (3) : 0),
                            child: LinearProgressIndicator(
                              value: (count / kSummaryMinPlays).clamp(0.0, 1.0),
                              minHeight: 5,
                              backgroundColor: const Color(0x33FFFFFF),
                              valueColor: const AlwaysStoppedAnimation(Colors.white),
                            ),
                          ),
                        ],
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Icon(ready ? Icons.play_circle_fill_rounded : Icons.lock_rounded,
                        color: ready ? Colors.white : const Color(0xCCFFFFFF), size: ready ? 36 : 28),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
