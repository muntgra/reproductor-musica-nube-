// PIEZAS REUTILIZABLES DE LA INTERFAZ
//
// AppLogo      → logo de la app (nota musical sobre las "capas" de los dashboards)
// CoverArt     → carátula con placeholder elegante si el archivo no trae imagen
// TrackTile    → fila de canción (resalta la que suena con la franja azul lateral,
//                como la franja de color de las tarjetas del Registro de Trabajo)
// SoftButton   → botón redondeado con borde sutil (estilo "Copia + respaldo")
// PrimaryButton→ botón principal invertido (estilo "Nueva Jornada")
// trackMenu()  → menú de acciones de una canción

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../i18n.dart';
import '../core.dart';
import '../models/track.dart';
import '../services/tag_url.dart' show Tag;
import 'accent.dart';
import 'actions.dart';
import 'goto.dart';
import 'section_icons.dart';
import 'theme.dart';
import 'esquinas.dart';

/// Paleta actual. Llama a Theme.of para que el widget se redibuje cuando cambia
/// el tema o el color de acento (cada cambio genera un ThemeData nuevo).
Palette pal(BuildContext context) {
  Theme.of(context);
  // (Nube: el reproductor grande usa SIEMPRE la paleta oscura —letras blancas
  // sobre el color de la carátula, como Apple Music—; ver PaletaForzada)
  final forzada = context.dependOnInheritedWidgetOfExactType<PaletaForzada>();
  return forzada?.paleta ?? themeCtl.palette;
}

/// Fuerza una paleta para todo lo de adentro (el reproductor grande: oscura).
class PaletaForzada extends InheritedWidget {
  const PaletaForzada({super.key, required this.paleta, required super.child});
  final Palette paleta;
  @override
  bool updateShouldNotify(PaletaForzada o) => o.paleta.dark != paleta.dark;
}

/// LOGO DE MÚSICA JB NUBE: el de Música JB sobre un cuadro BLANCO (el de Música JB
/// es negro) y con una NUBE chiquita arriba a la derecha (la música viene de la PC).
/// ACCENTDK = acento oscurecido (abajo del degradado, para que se lea sobre el blanco).
/// LOGO DE LA APP: nota maciza (dos corcheas unidas) con el color de acento
/// y un leve degradado, más tres ondas de sonido del mismo color que se van
/// apagando (los "ecos" del logo de los dashboards). Todo centrado en el cuadro
/// de 64×64, con un borde de luz muy tenue.
/// ACCENT y ACCENTLT (acento aclarado, arriba del degradado) se reemplazan por
/// el color de la carátula. El mismo dibujo en azul es el ícono del APK, del
/// .exe, de la bandeja, del iPhone y del Mac (assets/logo/logo.svg).
/// Geometría de las ondas (la usa también la intro animada): ver [kLogoWaves].
const _logoSvg = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset=".55" stop-color="#f4f6fa"/><stop offset="1" stop-color="#e4e8f0"/></linearGradient><radialGradient id="r" cx="0.42" cy="0.5" r="0.55"><stop offset="0" stop-color="ACCENT" stop-opacity=".16"/><stop offset=".6" stop-color="ACCENT" stop-opacity=".05"/><stop offset="1" stop-color="ACCENT" stop-opacity="0"/></radialGradient><linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".7"/><stop offset=".5" stop-color="#fff" stop-opacity="0"/></linearGradient><linearGradient id="w" gradientUnits="userSpaceOnUse" x1="0" y1="18" x2="0" y2="46"><stop offset="0" stop-color="ACCENTLT"/><stop offset="1" stop-color="ACCENTDK"/></linearGradient><linearGradient id="a" gradientUnits="userSpaceOnUse" x1="0" y1="14" x2="0" y2="51"><stop offset="0" stop-color="ACCENTLT"/><stop offset="1" stop-color="ACCENTDK"/></linearGradient><linearGradient id="n" gradientUnits="userSpaceOnUse" x1="0" y1="5" x2="0" y2="16"><stop offset="0" stop-color="ACCENTLT"/><stop offset="1" stop-color="ACCENT"/></linearGradient></defs><rect width="64" height="64" rx="15" fill="url(#g)"/><rect width="64" height="64" rx="15" fill="url(#r)"/><rect width="64" height="64" rx="15" fill="url(#s)"/><rect x=".5" y=".5" width="63" height="63" rx="14.5" fill="none" stroke="#0f172a" stroke-opacity=".10"/><g fill="url(#a)"><ellipse cx="13.58" cy="45.40" rx="6.0" ry="4.5" transform="rotate(-20 13.58 45.40)"/><ellipse cx="31.58" cy="41.40" rx="6.0" ry="4.5" transform="rotate(-20 31.58 41.40)"/><path d="M15.67 45.40V18.90L36.67 13.90V41.40H33.67V20.61L18.67 24.19V45.40Z" stroke="url(#a)" stroke-width=".6" stroke-linejoin="round"/></g><path d="M16.27 19.40L36.07 14.40" stroke="#fff" stroke-opacity=".45" stroke-width=".7" stroke-linecap="round"/><path d="M41.72 27.58A6.6 6.6 0 0 1 41.72 36.42" fill="none" stroke="url(#w)" stroke-opacity="1" stroke-width="3.3" stroke-linecap="round"/><path d="M45.88 23.84A12.2 12.2 0 0 1 45.88 40.16" fill="none" stroke="url(#w)" stroke-opacity=".72" stroke-width="3.3" stroke-linecap="round"/><path d="M50.05 20.09A17.8 17.8 0 0 1 50.05 43.91" fill="none" stroke="url(#w)" stroke-opacity=".45" stroke-width="3.3" stroke-linecap="round"/><path fill="url(#n)" d="M46.6 15.6h10.2a2.9 2.9 0 0 0 .25-5.79 4.1 4.1 0 0 0-7.85-1.06 3.2 3.2 0 0 0-2.6 6.85z"/></svg>''';

/// El azul del logo de Música JB Nube (fijo: no cambia con el acento de la app).
const kAzulLogo = Color(0xFF3B82F6);

/// Ondas del logo en el cuadro de 64: centro, radios, apertura y grosor.
const kLogoWaves = (cx: 36.81, cy: 32.0, radii: [6.6, 12.2, 17.8], sweepDeg: 84.0, stroke: 3.3, alphas: [1.0, 0.72, 0.45]);

/// El logo completo ya coloreado con [accent] (sin bordes ni efectos de
/// AppLogo): la intro lo usa, porque vive fuera del navegador y no puede tener
/// tooltip.
String logoSvg(Color accent) => _logoSvg
    .replaceAll('ACCENTLT', hex6(Color.lerp(accent, Colors.white, 0.25)!))
    .replaceAll('ACCENTDK', hex6(Color.lerp(accent, Colors.black, 0.18)!))
    .replaceAll('ACCENT', hex6(accent));

/// Sólo la nota del logo (sin el cuadro negro ni las ondas), en el mismo
/// cuadro de 64×64: la usa la intro animada, que dibuja las ondas aparte.
String logoNoteSvg(Color accent) {
  final light = Color.lerp(accent, Colors.white, 0.25)!;
  final i = _logoSvg.indexOf('<g fill');
  final j = _logoSvg.indexOf('</g>') + 4;
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs>'
          '<linearGradient id="a" gradientUnits="userSpaceOnUse" x1="0" y1="14" x2="0" y2="51">'
          '<stop offset="0" stop-color="ACCENTLT"/><stop offset="1" stop-color="ACCENT"/></linearGradient></defs>'
          '${_logoSvg.substring(i, j)}</svg>'
      .replaceAll('ACCENTLT', hex6(light))
      .replaceAll('ACCENT', hex6(accent));
}

class AppLogo extends StatefulWidget {
  const AppLogo({super.key, this.size = 46, this.onTap});
  final double size;

  /// Tocar el logo abre el panel lateral de ajustes (celular y PC).
  final VoidCallback? onTap;
  @override
  State<AppLogo> createState() => _AppLogoState();
}

class _AppLogoState extends State<AppLogo> {
  bool _hover = false;

  static String _hex(Color c) => hex6(c);

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    // (Nube: el logo es SIEMPRE azul, aunque la app use el rojo como acento)
    const accent = kAzulLogo;
    final size = widget.size;
    final r = size * 0.3;
    final light = Color.lerp(accent, Colors.white, 0.25)!;
    // Orden: primero el nombre más largo (ACCENTLT contiene "ACCENT").
    final svg = _logoSvg
        .replaceAll('ACCENTLT', _hex(light))
        .replaceAll('ACCENTDK', _hex(Color.lerp(accent, Colors.black, 0.18)!))
        .replaceAll('ACCENT', _hex(accent));
    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Tooltip(
        message: widget.onTap != null ? tr('Ajustes  (o deslizá desde el borde derecho)') : kAppName,
        waitDuration: const Duration(milliseconds: 600),
        child: AnimatedScale(
        scale: _hover ? 1.06 : 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(r),
            // Borde teñido con el acento: separa el cuadro negro del fondo oscuro
            // de la app (antes se fundía y el logo parecía "invisible").
            border: Border.all(
              // (Nube: el cuadro es BLANCO; el borde, gris claro teñido de acento)
              color: Color.lerp(p.dark ? const Color(0xFFE2E8F0) : const Color(0xFFCBD5E1), accent, 0.45)!,
              width: size >= 40 ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: p.dark ? 0.6 : 0.25), blurRadius: 10, offset: const Offset(0, 4)),
              // Halo del color de acento (más fuerte al pasar el mouse, como en los dashboards).
              BoxShadow(
                color: accent.withValues(alpha: _hover ? 0.6 : (p.dark ? 0.42 : 0.32)),
                blurRadius: _hover ? 26 : 18,
                spreadRadius: _hover ? 1 : -1,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(r - 1),
            child: SvgPicture.string(svg, width: size, height: size),
          ),
        ),
      ),
      ),
      ),
    );
  }
}

class CoverArt extends StatelessWidget {
  const CoverArt({super.key, required this.path, this.size = 48, this.radius = 10, this.iconSize, this.seed});
  final String? path;
  final double size;
  final double radius;
  final double? iconSize;

  /// Si no hay imagen, se genera una carátula propia a partir de este texto
  /// (álbum, o la ruta de una canción suelta): siempre el mismo color para lo
  /// mismo, y distinto para cosas distintas. Sin semilla: cuadro neutro.
  final String? seed;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    Widget placeholder() => seed != null
        ? GeneratedCover(seed: seed!, size: size)
        : Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: p.dark
                    ? const [Color(0xFF1E293B), Color(0xFF0A0A0B)]
                    : const [Color(0xFFE2E8F0), Color(0xFFCBD5E1)],
              ),
            ),
            child: Icon(Icons.music_note_rounded,
                size: iconSize ?? size * 0.42,
                color: p.dark ? const Color(0xFF475569) : const Color(0xFF94A3B8)),
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(kRedondeo ? (radius) : 0),
      child: SizedBox(
        width: size,
        height: size,
        child: path == null
            ? placeholder()
            : Image.file(
                File(path!),
                width: size,
                height: size,
                fit: BoxFit.cover,
                // Decodifica al tamaño en pantalla: listas largas sin gastar memoria.
                cacheWidth: (size * dpr).round().clamp(32, 1400),
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => placeholder(),
              ),
      ),
    );
  }
}

/// CARÁTULA GENERADA para canciones/álbumes sin imagen: degradado de dos
/// tonos elegidos a partir de la semilla, ondas de sonido como las del logo
/// saliendo de una esquina y una nota grande translúcida. Se dibuja al vuelo
/// (no ocupa espacio en disco) y no se parece a ninguna carátula real.
class GeneratedCover extends StatelessWidget {
  const GeneratedCover({super.key, required this.seed, required this.size});
  final String seed;
  final double size;

  static int hashOf(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0x7fffffff;
    }
    return h;
  }

  /// Reglas (no al azar): ver Track.coverSeed. Con una semilla simple (nombre
  /// de un artista, género o lista) todo sale de ese nombre; por eso la página
  /// de un artista sin fotos tiene el mismo color que sus canciones.
  // RENDIMIENTO: cada carátula generada se calculaba de nuevo en cada
  // redibujo (dos expresiones regulares + colores). Ahora se recuerda.
  static final _specCache = <String, ({Color c1, Color c2, int corner, String letter, double hue})>{};
  static final _leadingNumber = RegExp(r'^\s*\d+\s*[-.]?\s*');
  static final _firstLetter = RegExp(r'[\p{L}\p{N}]', unicode: true);

  static ({Color c1, Color c2, int corner, String letter, double hue}) _spec(String seed, bool dark) {
    final key = '${dark ? 1 : 0}$seed';
    final hit = _specCache[key];
    if (hit != null) return hit;
    if (_specCache.length > 6000) _specCache.clear();
    return _specCache[key] = _computeSpec(seed, dark);
  }

  static ({Color c1, Color c2, int corner, String letter, double hue}) _computeSpec(String seed, bool dark) {
    final parts = seed.split('\u0001');
    String hueKey, varKey, itemKey;
    if (parts.length == 3) {
      final unknownArtist = parts[0].isEmpty || parts[0] == 'Artista desconocido';
      hueKey = unknownArtist ? (parts[1].isNotEmpty ? parts[1] : parts[2]) : parts[0];
      varKey = parts[1].isNotEmpty ? parts[1] : parts[2];
      itemKey = parts[2];
    } else {
      hueKey = varKey = itemKey = seed;
    }
    final hue = (hashOf(hueKey.toLowerCase()) % 360).toDouble();
    final v = hashOf('a:${varKey.toLowerCase()}');
    final hue2 = (hue + 18 + v % 54) % 360;
    final light = (dark ? 0.36 : 0.50) + ((v >> 6) % 7) * 0.01;
    final c1 = HSLColor.fromAHSL(1, hue, 0.58, light).toColor();
    final c2 = HSLColor.fromAHSL(1, hue2, 0.62, dark ? 0.15 : 0.28).toColor();
    // Primera letra o número en cualquier idioma (también japonés, árabe…).
    final m = _firstLetter.firstMatch(itemKey.replaceFirst(_leadingNumber, ''));
    final letter = (m?.group(0) ?? '').toUpperCase();
    return (c1: c1, c2: c2, corner: hashOf('i:${itemKey.toLowerCase()}') % 4, letter: letter, hue: hue);
  }

  /// Color vivo de la carátula generada: el acento de la app cuando suena una
  /// canción sin carátula (antes la app quedaba siempre en azul).
  static Color accentFor(String seed) =>
      HSLColor.fromAHSL(1, _spec(seed, true).hue, 0.72, 0.56).toColor();

  /// Dibuja la carátula completa (fondo, ondas y nota) en un lienzo. La usa
  /// también android_extras.dart para guardarla como imagen.
  static void paintTo(Canvas canvas, String seed, Size size, {required bool dark}) {
    final sp = _spec(seed, dark);
    _GenCoverPainter(sp.c1, sp.c2, sp.corner, sp.letter).paint(canvas, size);
    final icon = Icons.music_note_rounded;
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size.width * 0.42,
          color: Colors.white.withValues(alpha: 0.82),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2));
    tp.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sp = _spec(seed, pal(context).dark);
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size),
        painter: _GenCoverPainter(sp.c1, sp.c2, sp.corner, sp.letter),
        child: SizedBox.square(
          dimension: size,
          child: Icon(Icons.music_note_rounded, size: size * 0.42, color: Colors.white.withValues(alpha: 0.82)),
        ),
      ),
    );
  }
}

class _GenCoverPainter extends CustomPainter {
  _GenCoverPainter(this.c1, this.c2, this.corner, this.letter);
  final Color c1, c2;
  final int corner;

  /// Inicial del disco o canción, grande y muy tenue, en la esquina opuesta a
  /// las ondas: ayuda a distinguir de un vistazo carátulas del mismo color.
  final String letter;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
        r, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c1, c2]).createShader(r));
    final origin = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft][corner];
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.045
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i <= 5; i++) {
      ring.color = Colors.white.withValues(alpha: 0.16 - i * 0.022);
      canvas.drawCircle(origin, size.width * 0.24 * i, ring);
    }
    if (letter.isNotEmpty && size.width >= 40) {
      final tp = TextPainter(
        text: TextSpan(
          text: letter,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w800,
            fontSize: size.width * 0.62,
            height: 1,
            color: Colors.white.withValues(alpha: 0.13),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      // Esquina opuesta a la de las ondas.
      final opp = (corner + 2) % 4;
      final dx = (opp == 1 || opp == 2) ? size.width - tp.width + size.width * 0.04 : -size.width * 0.04;
      final dy = (opp >= 2) ? size.height - tp.height + size.height * 0.08 : -size.height * 0.08;
      tp.paint(canvas, Offset(dx, dy));
      tp.dispose();
    }
    // Brillo suave arriba para dar volumen.
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.10), Colors.transparent],
        ).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_GenCoverPainter old) =>
      old.c1 != c1 || old.c2 != c2 || old.corner != corner || old.letter != letter;
}

/// Barras animadas que indican "esto está sonando".
class PlayingBars extends StatefulWidget {
  const PlayingBars({super.key, required this.playing, this.color});
  final bool playing;
  final Color? color;
  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<PlayingBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant PlayingBars old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_c.isAnimating) _c.repeat();
    if (!widget.playing && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Palette.accent;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        const phases = [0.0, 0.35, 0.7];
        return SizedBox(
          width: 16,
          height: 14,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final ph in phases)
                Container(
                  width: 3.5,
                  height: widget.playing
                      ? 4 + 10 * (0.5 + 0.5 * _wave((_c.value + ph) % 1.0))
                      : 5,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(kRedondeo ? (2) : 0)),
                ),
            ],
          ),
        );
      },
    );
  }

  double _wave(double t) => t < 0.5 ? (t * 4 - 1) : (3 - t * 4);
}

class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.showCover = true,
    this.leadingNumber,
    this.subtitle,
    this.playlistId,
    this.trailingExtra,
  });
  final Track track;
  final VoidCallback onTap;
  final bool showCover;
  final int? leadingNumber;
  final String? subtitle;
  final String? playlistId;

  /// Algo más a la derecha (p. ej. la agarradera para reordenar una lista).
  final Widget? trailingExtra;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ListenableBuilder(
      listenable: Listenable.merge([audio.changes, userData]),
      builder: (context, _) {
        final isCurrent = identical(audio.current, track) || audio.current?.path == track.path;
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            onLongPress: () => showTrackMenu(context, track, playlistId: playlistId),
            child: Container(
              height: 64,
              padding: const EdgeInsets.only(left: 12, right: 2),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: isCurrent ? Palette.accent : Colors.transparent, width: 4),
                ),
                color: isCurrent ? p.accentSoft : null,
              ),
              child: Row(
                children: [
                  if (leadingNumber != null)
                    SizedBox(
                      width: 30,
                      child: isCurrent
                          ? PlayingBars(playing: audio.isPlaying)
                          : Text('$leadingNumber',
                              style: TextStyle(color: p.faint, fontWeight: FontWeight.w600, fontSize: 13)),
                    ),
                  if (showCover && leadingNumber == null) ...[
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        CoverArt(path: track.coverPath, seed: track.coverSeed, size: 46, radius: 10),
                        if (isCurrent)
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                                color: const Color(0x99000000), borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0)),
                            alignment: Alignment.center,
                            child: PlayingBars(playing: audio.isPlaying, color: Colors.white),
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MarqueeText(track.title,
                            active: isCurrent,
                            style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                color: isCurrent ? p.accentInk : p.strong)),
                        const SizedBox(height: 2),
                        Text(subtitle ?? '${track.artist}  •  ${track.album}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
                      ],
                    ),
                  ),
                  if (track.durationMs != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(fmtDuration(Duration(milliseconds: track.durationMs!)),
                          style: TextStyle(
                              fontSize: 12,
                              color: p.faint,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                  if (userData.isFav(track.path))
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(Icons.favorite_rounded, size: 15, color: Palette.accent),
                    ),
                  IconButton(
                    icon: Icon(Icons.more_vert_rounded, color: p.faint, size: 20),
                    onPressed: () => showTrackMenu(context, track, playlistId: playlistId),
                    tooltip: tr('Opciones'),
                  ),
                  if (trailingExtra != null) trailingExtra!,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Menú de una canción (también se abre manteniendo presionada la fila).
Future<void> showTrackMenu(BuildContext context, Track t, {String? playlistId}) async {
  final p = pal(context);
  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      Widget item(IconData i, String label, VoidCallback f) => ListTile(
            leading: AppIcon(i, color: p.text),
            title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: p.text)),
            onTap: () {
              Navigator.pop(ctx);
              f();
            },
          );
      return SafeArea(
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Row(children: [
                CoverArt(path: t.coverPath, seed: t.coverSeed, size: 52, radius: 12),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    MarqueeText(t.title,
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: p.strong)),
                    const SizedBox(height: 2),
                    Text('${t.artist}  •  ${t.album}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.muted, fontSize: 13, fontWeight: FontWeight.w500)),
                  ]),
                ),
              ]),
            ),
            Divider(height: 1, color: p.line),
            item(Icons.playlist_play_rounded, tr('Reproducir a continuación'), () {
              audio.playNext(t);
              _toast(context, tr('Suena después de la actual'));
            }),
            item(Icons.queue_music_rounded, tr('Agregar a la cola'), () {
              audio.enqueue(t);
              _toast(context, tr('Agregada a la cola'));
            }),
            userData.isFav(t.path)
                ? item(Icons.favorite_rounded, tr('Quitar de favoritas'), () => userData.toggleFav(t.path))
                : item(Icons.favorite_border_rounded, tr('Agregar a favoritas'), () => userData.toggleFav(t.path)),
            item(Icons.playlist_add_rounded, tr('Agregar a una lista…'), () => addToPlaylist(context, [t])),
            if (playlistId != null)
              item(Icons.playlist_remove_rounded, tr('Quitar de esta lista'),
                  () => userData.removeFromPlaylist(playlistId, t.path)),
            item(Icons.mic_external_on_rounded, trf('Ir al artista: {0}', [t.artist]), () => goToArtist(context, t)),
            item(Icons.album_rounded, trf('Ir al álbum: {0}', [t.album]), () => goToAlbum(context, t)),
            if (genresOf(t.genre).isNotEmpty)
              item(Icons.style_rounded, trf('Ir al género: {0}', [genresOf(t.genre).first]), () => goToGenre(context, t)),
            item(Icons.info_outline_rounded, tr('Información del archivo'), () => showTrackInfo(context, t)),
            item(Icons.delete_outline_rounded, tr('Borrar del dispositivo…'), () => deleteTrackFromDevice(context, t)),
            const SizedBox(height: 8),
          ],
        )),
      );
    },
  );
}

void _toast(BuildContext context, String msg) => toast(context, msg, icon: Icons.queue_music_rounded);

/// Valor de una fila de Información. La valoración ("★★★★☆") se dibuja
/// con íconos de estrella: la letra de la app no trae esos símbolos.
class InfoValue extends StatelessWidget {
  const InfoValue(this.text, {super.key, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    if (text.isNotEmpty && RegExp(r'^[★☆]+$').hasMatch(text)) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        for (final c in text.runes)
          Icon(c == 0x2605 ? Icons.star_rounded : Icons.star_outline_rounded, size: 18, color: const Color(0xFFFFC94D)),
      ]);
    }
    return SelectableText(text, style: TextStyle(color: color, fontWeight: FontWeight.w500, fontSize: 13.5));
  }
}

/// Filas de "Información" de una canción (las usan el celular y la PC).
///
/// Muestra todo lo que trae la etiqueta, en el orden de un editor como Tag
/// Scanner: lo básico primero, después créditos (compositor, letrista…),
/// datos de la edición (discográfica, copyright), detalles (BPM, tonalidad,
/// valoración, comentario) y al final los del archivo. Los campos vacíos no
/// aparecen.
List<(String, String)> trackInfoRows(Track t) {
  String mb(int b) => '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  final e = t.extra;
  String? x(String k) => e[k];
  String ofTotal(int n, String? total) => total == null ? '$n' : trf('{0} de {1}', [n, total]);
  final rating = int.tryParse(x(Tag.rating) ?? '');
  return [
    (tr('Título'), t.title),
    (tr('Artista'), t.artist),
    (tr('Álbum'), t.album),
    if (t.albumArtist != t.artist) (tr('Artista del álbum'), t.albumArtist),
    if (x(Tag.subtitle) != null) (tr('Subtítulo'), x(Tag.subtitle)!),
    if (t.trackNo != null) (tr('Pista'), ofTotal(t.trackNo!, x(Tag.trackTotal))),
    // "Disco 1 de 1" no dice nada: sólo se muestra si hay más de un disco.
    if (t.discNo != null && !(t.discNo == 1 && (x(Tag.discTotal) ?? '1') == '1'))
      (tr('Disco'), ofTotal(t.discNo!, x(Tag.discTotal))),
    if (t.year != null) (tr('Año'), '${t.year}'),
    if (x(Tag.originalYear) != null && x(Tag.originalYear) != '${t.year}') (tr('Año original'), x(Tag.originalYear)!),
    if (t.genre != null) (tr('Género'), genresOf(t.genre).isEmpty ? t.genre! : genresOf(t.genre).join(', ')),
    if (x(Tag.composer) != null) (tr('Compositor'), x(Tag.composer)!),
    if (x(Tag.lyricist) != null) (tr('Letrista'), x(Tag.lyricist)!),
    if (x(Tag.conductor) != null) (tr('Director'), x(Tag.conductor)!),
    if (x(Tag.remixer) != null) (tr('Remix'), x(Tag.remixer)!),
    if (x(Tag.originalArtist) != null) (tr('Artista original'), x(Tag.originalArtist)!),
    if (x(Tag.publisher) != null) (tr('Discográfica'), x(Tag.publisher)!),
    if (x(Tag.copyright) != null) (tr('Copyright'), x(Tag.copyright)!),
    if (x(Tag.grouping) != null) (tr('Agrupación'), x(Tag.grouping)!),
    if (x(Tag.compilation) != null) (tr('Compilado'), tr('Sí')),
    if (x(Tag.bpm) != null) (tr('BPM'), x(Tag.bpm)!),
    if (x(Tag.key) != null) (tr('Tonalidad'), x(Tag.key)!),
    if (rating != null && rating > 0) (tr('Valoración'), '${'★' * rating.clamp(1, 5)}${'☆' * (5 - rating.clamp(1, 5))}'),
    if (x(Tag.comment) != null) (tr('Comentario'), x(Tag.comment)!),
    if (t.url != null) (tr('Enlace'), t.url!),
    if (t.durationMs != null) (tr('Duración'), fmtDuration(Duration(milliseconds: t.durationMs!))),
    (tr('Formato'), t.format),
    (tr('Tamaño'), mb(t.size)),
    if (x(Tag.encodedBy) != null) (tr('Codificado por'), x(Tag.encodedBy)!),
    (tr('Ubicación'), t.path),
  ];
}

void showTrackInfo(BuildContext context, Track t) {
  final p = pal(context);
  final rows = trackInfoRows(t);
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    // Con muchas etiquetas no entra en la pantalla: se desplaza (hasta el
    // 85 % del alto; si es corta, ocupa sólo lo necesario).
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
        child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('INFORMACIÓN'), style: labelStyle(p)),
            const SizedBox(height: 10),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                      width: 120,
                      child: Text(r.$1,
                          style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 13))),
                  Expanded(child: InfoValue(r.$2, color: p.text)),
                ]),
              ),
          ],
        ),
      ),
      ),
    ),
  );
}

class SoftButton extends StatelessWidget {
  const SoftButton({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Material(
      color: p.chip,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), side: BorderSide(color: p.lineStrong)),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AppIcon(icon, size: 18, color: p.text),
            const SizedBox(width: 8),
            // Flexible: si el texto no entra en el ancho (celular, panel
            // angosto) pasa a dos renglones en vez de desbordarse.
            Flexible(child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: p.text))),
          ]),
        ),
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    // (Nube, «Metro»: bloque macizo del color de acento —sigue a la carátula—,
    // plano, sin sombra, con letras blancas)
    return Material(
      color: metroBloque(Palette.accent),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0)),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AppIcon(icon, size: 20, color: Colors.white),
            const SizedBox(width: 8),
            Flexible(child: Text(label.toLowerCase(), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white))),
          ]),
        ),
      ),
    );
  }
}

/// Encabezado de sección "N CANCIONES" + acciones a la derecha.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.text, this.trailing = const []});
  final String text;
  final List<Widget> trailing;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
      child: Row(children: [
        // Un solo renglón: nunca se parte en varias líneas aunque falte lugar.
        Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle(pal(context)))),
        ...trailing,
      ]),
    );
  }
}

/// Envoltura para PC: centra el contenido y limita el ancho en ventanas anchas.
class MaxWidth extends StatelessWidget {
  const MaxWidth({super.key, required this.child, this.width = 860});
  final Widget child;
  final double width;
  @override
  Widget build(BuildContext context) =>
      Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: width), child: child));
}

// ── ÍCONOS ANIMADOS DE LAS SECCIONES ────────────────────────────────────────
//
// Cada sección (Canciones, Álbumes, Favoritas…) tiene su ícono, y cuando pasa a
// ser la sección activa hace su propia animación corta, distinta según qué es:
//   nota → salta · disco → gira · corazón → late · micrófono → se balancea ·
//   carpeta → se abre (se inclina) · listas/otros → "pop" con rebote.
// Se usa en las píldoras del celular y en la barra lateral de la PC.

enum _NavMotion { jump, spin, beat, sway, tilt, pop, rewind, rise }

_NavMotion _motionFor(IconData i) {
  if (i == Icons.music_note_rounded) return _NavMotion.jump;
  if (i == Icons.album_rounded) return _NavMotion.spin;
  if (i == Icons.favorite_rounded) return _NavMotion.beat;
  if (i == Icons.mic_external_on_rounded) return _NavMotion.sway;
  if (i == Icons.folder_rounded) return _NavMotion.tilt;
  if (i == Icons.history_rounded) return _NavMotion.rewind;
  if (i == Icons.trending_up_rounded) return _NavMotion.rise;
  return _NavMotion.pop;
}

class NavIcon extends StatefulWidget {
  const NavIcon(
      {super.key, required this.icon, required this.active, required this.color, this.size = 20, this.hover = false});
  final IconData icon;
  final bool active;
  final Color color;
  final double size;

  /// PC: con el mouse encima, el ícono hace su animación (sólo si no es la sección activa).
  final bool hover;
  @override
  State<NavIcon> createState() => _NavIconState();
}

class _NavIconState extends State<NavIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 720))
    ..value = 1;

  // Las secciones tienen dibujo propio (section_icons.dart); el resto usa el
  // ícono común con un movimiento genérico.
  late SectionGlyph? _glyph = glyphFor(widget.icon);

  @override
  void initState() {
    super.initState();
    if (_glyph != null) _c.duration = glyphDuration(_glyph!);
  }

  @override
  void didUpdateWidget(covariant NavIcon old) {
    super.didUpdateWidget(old);
    if (old.icon != widget.icon) {
      _glyph = glyphFor(widget.icon);
      if (_glyph != null) _c.duration = glyphDuration(_glyph!);
    }
    final becameActive = widget.active && (!old.active || old.icon != widget.icon);
    final hovered = widget.hover && !old.hover && !widget.active && !_c.isAnimating;
    if (becameActive || hovered) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = _glyph;
    if (g != null) {
      // Dibujo propio: el color cambia con transición y la animación es parte del dibujo.
      return RepaintBoundary(
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: widget.color),
          duration: const Duration(milliseconds: 220),
          builder: (context, col, _) => AnimatedBuilder(
            animation: _c,
            builder: (context, _) => CustomPaint(
              size: Size.square(widget.size),
              painter: GlyphPainter(g, _c.value, col ?? widget.color),
            ),
          ),
        ),
      );
    }
    final icon = AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: Icon(widget.icon, key: ValueKey(widget.color), size: widget.size, color: widget.color),
    );
    return AnimatedBuilder(
      animation: _c,
      child: icon,
      builder: (context, child) {
        final t = _c.value;
        if (t >= 1) return child!;
        // "Golpe" que sube y vuelve con rebote: base de casi todos los movimientos.
        final hit = math.sin(t * math.pi) * (1 - t * 0.35);
        final s = widget.size;
        switch (_motionFor(widget.icon)) {
          case _NavMotion.jump:
            return Transform.translate(
                offset: Offset(0, -s * 0.38 * hit), child: Transform.scale(scale: 1 + 0.12 * hit, child: child));
          case _NavMotion.spin:
            return Transform.rotate(
                angle: Curves.easeOutCubic.transform(t) * 2 * math.pi, child: Transform.scale(scale: 1 + 0.15 * hit, child: child));
          case _NavMotion.beat:
            // Dos latidos seguidos, como un corazón.
            final b = math.max(0.0, math.sin(t * 2 * math.pi * 2)) * (1 - t);
            return Transform.scale(scale: 1 + 0.38 * b, child: child);
          case _NavMotion.sway:
            return Transform.rotate(angle: math.sin(t * math.pi * 3) * 0.45 * (1 - t), child: child);
          case _NavMotion.tilt:
            return Transform.rotate(
                angle: -0.35 * hit, alignment: Alignment.bottomLeft, child: Transform.scale(scale: 1 + 0.1 * hit, child: child));
          case _NavMotion.rewind:
            return Transform.rotate(angle: -Curves.easeOutCubic.transform(t) * 2 * math.pi, child: child);
          case _NavMotion.rise:
            return Transform.translate(offset: Offset(s * 0.2 * hit, -s * 0.2 * hit), child: child);
          case _NavMotion.pop:
            return Transform.scale(scale: 1 + 0.35 * hit, child: child);
        }
      },
    );
  }
}

/// Botón play/pausa que no "salta": el ícono nuevo entra girando un cuarto de
/// vuelta y creciendo, el viejo sale achicándose.
class PlayPauseIcon extends StatelessWidget {
  const PlayPauseIcon({super.key, required this.playing, required this.size, required this.color});
  final bool playing;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (c, a) => RotationTransition(
          turns: Tween(begin: -0.25, end: 0.0).animate(a),
          child: ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
        ),
        child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            key: ValueKey(playing), size: size, color: color),
      );
}

// ═══════════════════════════════════════════════════════════════════════════
//  TEXTO DESLIZANTE (marquesina)
// ═══════════════════════════════════════════════════════════════════════════
//
// Para títulos y nombres que no entran en su lugar: en vez de cortarlos con
// "…", el texto queda SIEMPRE en un solo renglón y se desliza despacio hacia
// la izquierda hasta leerse entero; después vuelve a empezar sin saltos (lo
// que sale por la izquierda vuelve a entrar por la derecha, con un espacio).
//
// Reglas:
//  - Si el texto entra, es un Text normal: no se mueve ni gasta nada.
//  - Espera [delay] quieto al principio de cada vuelta, para leer el comienzo.
//  - Velocidad constante en píxeles por segundo (igual para textos cortos o
//    larguísimos), suave y lenta.
//  - Los bordes se desvanecen mientras se mueve (no se ve el texto "cortado").
//  - [active] = false: queda quieto con "…" (filas de listas largas: sólo se
//    mueven la canción que suena y, en PC, la fila con el mouse encima; si se
//    movieran miles de filas a la vez sería un mareo y gastaría batería).
//  - Se detiene solo cuando la pantalla no se ve (TickerMode).
//  - Funciona con cualquier idioma y escritura (japonés, árabe, emojis).
class MarqueeText extends StatefulWidget {
  const MarqueeText(
    this.text, {
    super.key,
    this.style,
    this.active = true,
    this.velocity = 32,
    this.delay = const Duration(milliseconds: 1600),
    this.gap = 56,
    this.textAlign = TextAlign.start,
  });

  final String text;
  final TextStyle? style;
  final bool active;

  /// Píxeles por segundo.
  final double velocity;
  final Duration delay;

  /// Espacio entre el final del texto y la vuelta del principio.
  final double gap;
  final TextAlign textAlign;

  @override
  State<MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<MarqueeText> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  double _distance = 0; // recorrido de una vuelta (ancho del texto + espacio)
  double _pauseFrac = 0; // parte de la vuelta en la que está quieto

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // El controlador se arranca/frena DESPUÉS del cuadro (no se puede tocar una
  // animación mientras se arma la pantalla).
  double? _pending; // recorrido pedido (0 = frenar)

  void _schedule(double distance) {
    final now = _c.isAnimating ? _distance : 0.0;
    if (distance == now || distance == _pending) return;
    _pending = distance;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final d = _pending;
      _pending = null;
      if (d == null) return;
      d == 0 ? _stop() : _configure(d);
    });
  }

  void _configure(double distance) {
    _distance = distance;
    final moveMs = distance / widget.velocity * 1000;
    final total = moveMs + widget.delay.inMilliseconds;
    _pauseFrac = widget.delay.inMilliseconds / total;
    _c
      ..stop()
      ..duration = Duration(milliseconds: total.round())
      ..value = 0
      ..repeat();
  }

  void _stop() {
    if (_c.isAnimating || _c.value != 0) {
      _c
        ..stop()
        ..value = 0;
    }
    _distance = 0;
  }

  @override
  Widget build(BuildContext context) {
    // RENDIMIENTO: quieto = un Text común, sin medir nada. En las listas largas
    // casi todas las filas están quietas; medir cada una al desplazarse
    // trababa el scroll.
    if (!widget.active) {
      if (_c.isAnimating || _distance != 0) _schedule(0);
      return Text(widget.text,
          maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: widget.style, textAlign: widget.textAlign);
    }
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    return LayoutBuilder(builder: (context, box) {
      final tp = TextPainter(
        text: TextSpan(text: widget.text, style: style),
        maxLines: 1,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final textW = tp.width;
      final lineH = tp.height;
      tp.dispose();
      final fits = !box.maxWidth.isFinite || textW <= box.maxWidth + 0.5;
      if (fits || !widget.active) {
        _schedule(0);
        return Text(widget.text,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: widget.style,
            textAlign: widget.textAlign);
      }
      _schedule(textW + widget.gap);
      final line = Text(widget.text, maxLines: 1, softWrap: false, style: widget.style);
      return Semantics(
        label: widget.text,
        // RENDIMIENTO: el texto que se mueve se redibuja solo, sin arrastrar al
        // resto de la pantalla (sobre todo al fondo desenfocado del reproductor).
        child: ExcludeSemantics(
          child: RepaintBoundary(
           child: SizedBox(
            width: box.maxWidth,
            height: lineH,
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, child) {
                final t = _c.value;
                final moving = t > _pauseFrac;
                final x = moving ? (t - _pauseFrac) / (1 - _pauseFrac) * _distance : 0.0;
                return ShaderMask(
                  shaderCallback: (r) => LinearGradient(
                    colors: [
                      moving ? Colors.transparent : Colors.black,
                      Colors.black,
                      Colors.black,
                      Colors.transparent,
                    ],
                    stops: const [0, 0.06, 0.92, 1],
                  ).createShader(r),
                  blendMode: BlendMode.dstIn,
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: 0,
                      maxWidth: double.infinity,
                      child: Transform.translate(offset: Offset(-x, 0), child: child),
                    ),
                  ),
                );
              },
              child: Row(mainAxisSize: MainAxisSize.min, children: [line, SizedBox(width: widget.gap), line]),
            ),
           ),
          ),
        ),
      );
    });
  }
}

// ── BOTÓN QUE SE PRENDE Y SE APAGA ──────────────────────────────────────────
//
// Aleatorio, repetir, temporizador, ecualizador, velocidad… Antes el único
// cambio era el color del ícono y, con una carátula clara y el tema claro, no
// se distinguía si estaba prendido. Ahora:
//  · PRENDIDO = círculo RELLENO con el color de la carátula, en su versión
//    con contraste garantizado contra el fondo (p.accentInk: 4,5:1), y el
//    ícono en blanco o negro según lo que se lea mejor encima, más un halo;
//  · APAGADO = sólo el ícono, gris;
//  · al cambiar, un "saltito" (como el corazón de favoritas).
// [activeColor] permite otro color de relleno (p. ej. sobre el fondo de vidrio).

/// Colores de un botón prendido: relleno con contraste y su tinta encima.
(Color, Color) toggleColors(Palette p) {
  final fill = p.accentInk;
  return (fill, onAccentColor(fill));
}

class ToggleIconButton extends StatelessWidget {
  const ToggleIconButton({
    super.key,
    required this.icon,
    required this.active,
    required this.onTap,
    required this.tooltip,
    this.diameter = 44,
    this.iconSize = 22,
    this.inactiveColor,
  });
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  final String tooltip;
  final double diameter;
  final double iconSize;
  final Color? inactiveColor;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final (fill, ink) = toggleColors(p);
    return Semantics(
      button: true,
      toggled: active,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkResponse(
          onTap: onTap,
          radius: diameter / 2 + 4,
          // El "saltito": se reinicia cada vez que cambia el estado.
          child: TweenAnimationBuilder<double>(
            key: ValueKey(active),
            tween: Tween(begin: active ? 0.72 : 0.9, end: 1),
            duration: Duration(milliseconds: active ? 420 : 220),
            curve: active ? Curves.elasticOut : Curves.easeOutCubic,
            builder: (_, k, child) => Transform.scale(scale: k, child: child),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: kAnimCurve,
              width: diameter,
              height: diameter,
              decoration: BoxDecoration(
                shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle),
                color: active ? fill : fill.withValues(alpha: 0),
                boxShadow: [
                  BoxShadow(color: fill.withValues(alpha: active ? 0.45 : 0), blurRadius: 14, spreadRadius: -2),
                ],
              ),
              child: Center(
                child: AnimatedSwitcher(
                  duration: kAnimFast,
                  transitionBuilder: fadeScaleTransition,
                  child: Icon(icon,
                      key: ValueKey('$icon$active'), size: iconSize, color: active ? ink : (inactiveColor ?? p.muted)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nombre de la app como firma: "Música" en el color del texto y "JB" en el
/// color de la carátula (o [markColor]). Se usa en la intro, la barra
/// lateral de la PC y el pie de Ajustes.
class AppWordmark extends StatelessWidget {
  const AppWordmark({super.key, required this.style, this.markColor, this.badge = true});
  final TextStyle style;
  final Color? markColor;
  /// La pastilla «☁ NUBE» al lado (false donde no hay lugar: la barra lateral de PC).
  final bool badge;
  @override
  Widget build(BuildContext context) {
    // (Nube: al lado de «Música JB», una pastillita con la nube)
    final mark = markColor ?? pal(context).accentInk;
    final fs = style.fontSize ?? 20;
    return Text.rich(
        TextSpan(text: kAppShort, style: style, children: [
          TextSpan(text: ' $kAppMark', style: style.copyWith(color: mark)),
          if (badge)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: EdgeInsets.only(left: fs * 0.28),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: fs * 0.22, vertical: fs * 0.08),
                decoration: BoxDecoration(
                  color: mark.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(kRedondeo ? (fs) : 0),
                  border: Border.all(color: mark.withValues(alpha: 0.35), width: fs >= 30 ? 1.5 : 1),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.cloud_rounded, size: fs * 0.42, color: mark),
                  SizedBox(width: fs * 0.1),
                  Text('NUBE', style: TextStyle(fontFamily: style.fontFamily, fontSize: fs * 0.3, height: 1.1, fontWeight: FontWeight.w900, letterSpacing: fs * 0.03, color: mark)),
                ]),
              ),
            ),
          ),
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
  }
}
