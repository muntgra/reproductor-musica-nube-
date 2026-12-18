// INICIO — la pantalla de bienvenida (celular: pestaña "Inicio"; PC: sección "Inicio")
//
// Es lo primero que se ve al abrir la app desde cero (después de la intro).
// Arriba un saludo según la hora; después accesos grandes y filas que se
// deslizan de costado:
//
//   ┌ Mezcla del día (tarjeta grande) ┬ Aleatorio ┐
//   │                                 └ Favoritas ┘
//   ├ Agregadas recientemente   (álbumes, lo último que entró a la biblioteca)
//   ├ Escuchadas hace poco      (canciones)
//   ├ Tus más escuchadas        (canciones, con su puesto)
//   ├ Tus artistas              (los que más escuchás)
//   └ Para redescubrir          (álbumes que hace mucho no suenan; cambian cada día)
//
// MEZCLA DEL DÍA: una lista nueva cada día, armada sola con tus favoritas,
// tus más escuchadas y canciones al azar de toda la biblioteca. Es la misma
// durante todo el día (se arma con la fecha como "semilla") y al día
// siguiente cambia.
//
// PERSONALIZAR (botón al final, o el ícono de arriba): mostrar u ocultar cada
// fila y elegir cuántas canciones trae la mezcla. Se guarda en los ajustes.
//
// Las filas que no tienen nada (p. ej. "Escuchadas hace poco" la primera vez)
// no se muestran: nada de bloques vacíos.
import 'dart:math';

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../core.dart';
import '../models/track.dart';
import 'actions.dart';
import 'collection.dart';
import 'desktop.dart';
import 'goto.dart';
import 'home.dart';
import 'theme.dart';
import 'widgets.dart';
import 'year_summary_view.dart';
import 'section_icons.dart';
import 'esquinas.dart';
import 'now_playing.dart';
import 'settings_sheet.dart';
import '../services/pc_link.dart';

// ── PREFERENCIAS DEL INICIO ──────────────────────────────────────────────────

/// Secciones del inicio que se pueden ocultar (clave → nombre).
Map<String, String> get homeSections => {
  'hero': tr('Mezcla del día y accesos rápidos'),
  'added': tr('Agregadas recientemente'),
  'recent': tr('Escuchadas hace poco'),
  'top': tr('Tus más escuchadas'),
  'artists': tr('Tus artistas'),
  'rediscover': tr('Para redescubrir'),
};

class HomePrefs extends ChangeNotifier {
  bool visible(String k) => !settings.homeHidden.contains(k);
  void setVisible(String k, bool v) {
    final s = {...settings.homeHidden};
    v ? s.remove(k) : s.add(k);
    settings.homeHidden = s.toList();
    notifyListeners();
  }

  int get mixSize => settings.mixSize;
  set mixSize(int v) {
    settings.mixSize = v;
    _mixKey = null;
    notifyListeners();
  }
}

final homePrefs = HomePrefs();

// ── MEZCLA DEL DÍA ───────────────────────────────────────────────────────────

String? _mixKey;
List<Track> _mix = const [];

/// Canciones de la mezcla de hoy (siempre las mismas durante el día).
List<Track> dailyMix() {
  final now = DateTime.now();
  final seed = now.year * 10000 + now.month * 100 + now.day;
  final key = '$seed|${library.tracks.length}|${userData.favorites.length}|${homePrefs.mixSize}';
  if (key == _mixKey) {
    // Misma mezcla, pero con las canciones ACTUALES de la biblioteca: mientras
    // se escanea, la misma canción se reemplaza por una versión con carátula
    // (antes el mosaico se quedaba con las carátulas generadas del primer
    // momento hasta el día siguiente).
    return _mix = [for (final t in _mix) library.byPath[t.path] ?? t];
  }
  final rnd = Random(seed);
  final n = min(homePrefs.mixSize, library.tracks.length);
  final picked = <String>{};
  final out = <Track>[];
  void take(List<Track> from, int count) {
    final l = [...from]..shuffle(rnd);
    for (final t in l) {
      if (out.length >= n || count <= 0) break;
      if (picked.add(t.path)) {
        out.add(t);
        count--;
      }
    }
  }

  take(userData.favTracks(library), (n * 0.3).round()); // ~30 % favoritas
  take(userData.mostPlayed(library, limit: 60), (n * 0.3).round()); // ~30 % de las que más escuchás
  take(library.tracks, n); // el resto, de toda la biblioteca
  out.shuffle(rnd);
  _mixKey = key;
  return _mix = out;
}

/// Hasta 4 carátulas distintas de una lista (para los mosaicos).
List<Track> _covers(List<Track> l, [int n = 4]) {
  final seen = <String>{};
  final out = <Track>[];
  for (final t in l) {
    final k = t.coverPath ?? t.coverSeed;
    if (seen.add(k)) out.add(t);
    if (out.length == n) break;
  }
  return out;
}

// ── ABRIR LISTAS (celular: pantalla nueva · PC: zona principal) ──────────────

void openTrackList(BuildContext context,
    {required String kind, required String title, required String subtitle, required List<Track> tracks, Section? section}) {
  if (isDesktopLayout(context)) {
    if (section != null) {
      desktopNav.go(section);
    } else {
      desktopNav.open(DetailData(kind, title, subtitle, _covers(tracks, 1).firstOrNull?.coverPath, tracks));
    }
    return;
  }
  Navigator.of(context).push(slideRoute(CollectionScreen(
    kind: kind,
    title: title,
    subtitle: subtitle,
    coverPath: _covers(tracks, 1).firstOrNull?.coverPath,
    tracks: tracks,
  )));
}

void openDailyMix(BuildContext context) => openTrackList(context,
    kind: tr('MEZCLA DEL DÍA'), title: tr('Mezcla del día'), subtitle: tr('Una lista nueva cada día'), tracks: dailyMix());

// ── PANTALLA ─────────────────────────────────────────────────────────────────

class HomeDashboard extends StatelessWidget {
  const HomeDashboard({super.key, this.wide = false});

  /// PC: más aire, tarjetas y carátulas más grandes.
  final bool wide;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        // audio.changes: para marcar en las filas la canción que está sonando.
        listenable: Listenable.merge([library, userData, homePrefs, audio.changes]),
        builder: (context, _) => _content(context),
      );

  Widget _content(BuildContext context) {
    final p = pal(context);
    final pad = wide ? 32.0 : 16.0;
    final item = wide ? 168.0 : 132.0;
    final vis = homePrefs.visible;

    final added = [...library.albums]
      ..sort((a, b) => _newest(b.tracks).compareTo(_newest(a.tracks)));
    final recent = userData.recent(library, limit: 20);
    final top = userData.mostPlayed(library, limit: 20);
    final artists = _topArtists();
    final rediscover = _rediscover();

    final sections = <Widget>[
      // (Nube, rediseño «Metro»: encabezado grande y finito + mosaicos; el
      // inicio anterior queda detrás de kInicioMetro)
      if (kInicioMetro) _MetroCabecera(wide: wide, pad: pad) else _Greeting(wide: wide, pad: pad),
      if (kInicioMetro && vis('hero')) _MetroMosaicos(wide: wide, pad: pad),
      // "Tu año en música": sólo en diciembre / primera quincena de enero.
      YearSummaryBanner(pad: pad),
      if (!kInicioMetro && vis('hero')) Padding(padding: EdgeInsets.symmetric(horizontal: pad), child: _Hero(wide: wide)),
      if (vis('added') && added.isNotEmpty)
        _Row(
          title: tr('Agregadas recientemente'),
          pad: pad,
          height: item + 52,
          onSeeAll: () => openTrackList(context,
              kind: tr('BIBLIOTECA'),
              title: tr('Recién agregadas'),
              subtitle: tr('Lo último que entró a tu biblioteca'),
              tracks: userData.recentlyAdded(library),
              section: Section.recentlyAdded),
          children: [
            for (final a in added.take(16))
              _CoverItem(
                size: item,
                coverPath: a.coverPath,
                seed: a.tracks.first.coverSeed,
                title: a.name,
                subtitle: a.artist,
                onTap: () => goToAlbum(context, a.tracks.first),
              ),
          ],
        ),
      if (vis('recent') && recent.isNotEmpty)
        _Row(
          title: tr('Escuchadas hace poco'),
          pad: pad,
          height: item + 52,
          onSeeAll: () => openTrackList(context,
              kind: tr('HISTORIAL'),
              title: tr('Recientes'),
              subtitle: tr('Lo último que escuchaste'),
              tracks: userData.recent(library),
              section: Section.recent),
          children: [
            for (var i = 0; i < recent.length; i++)
              _CoverItem(
                size: item,
                coverPath: recent[i].coverPath,
                seed: recent[i].coverSeed,
                title: recent[i].title,
                subtitle: recent[i].artist,
                playing: audio.current?.path == recent[i].path,
                onTap: () => audio.playTracks(recent, i),
              ),
          ],
        ),
      if (vis('top') && top.isNotEmpty)
        _Row(
          title: tr('Tus más escuchadas'),
          pad: pad,
          height: item + 52,
          onSeeAll: () => openTrackList(context,
              kind: tr('HISTORIAL'),
              title: tr('Más escuchadas'),
              subtitle: tr('Las que más veces sonaron'),
              tracks: userData.mostPlayed(library),
              section: Section.mostPlayed),
          children: [
            for (var i = 0; i < top.length; i++)
              _CoverItem(
                size: item,
                coverPath: top[i].coverPath,
                seed: top[i].coverSeed,
                title: top[i].title,
                subtitle: trf('{0} reproducciones', [userData.playCount[top[i].path] ?? 0]),
                rank: i + 1,
                playing: audio.current?.path == top[i].path,
                onTap: () => audio.playTracks(top, i),
              ),
          ],
        ),
      if (vis('artists') && artists.isNotEmpty)
        _Row(
          title: tr('Tus artistas'),
          pad: pad,
          height: (wide ? 120.0 : 96.0) + 40,
          children: [
            for (final a in artists)
              _ArtistItem(
                size: wide ? 120 : 96,
                artist: a,
                onTap: () => goToArtist(context, a.tracks.first),
              ),
          ],
        ),
      if (vis('rediscover') && rediscover.isNotEmpty)
        _Row(
          title: tr('Para redescubrir'),
          subtitle: tr('Álbumes que hace mucho no suenan · cambian cada día'),
          pad: pad,
          height: item + 52,
          children: [
            for (final a in rediscover)
              _CoverItem(
                size: item,
                coverPath: a.coverPath,
                seed: a.tracks.first.coverSeed,
                title: a.name,
                subtitle: a.artist,
                onTap: () => goToAlbum(context, a.tracks.first),
              ),
          ],
        ),
    ];
    // La lista ocupa TODO el ancho (así la barra de desplazamiento queda
    // pegada al borde derecho de la ventana, no flotando en el medio) y el
    // contenido se centra con márgenes laterales sólo cuando la ventana es
    // enorme. Antes la lista entera tenía un ancho máximo y quedaba centrada:
    // en PC sobraban franjas vacías a los costados y la barra quedaba al medio.
    return LayoutBuilder(builder: (context, c) {
      final maxW = wide ? 1640.0 : 860.0;
      final side = c.maxWidth > maxW ? (c.maxWidth - maxW) / 2 : 0.0;
      return _HomeScrollView(
        padding: EdgeInsets.fromLTRB(side, 0, side, wide ? 28 : 12),
        wide: wide,
        children: [
          for (final s in sections) s,
          if (sections.length <= 2)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(tr('Todo oculto: tocá “Personalizar” (arriba, junto al saludo) para elegir qué ver.'),
                  textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
            ),
        ],
      );
    });
  }

  static int _newest(List<Track> l) => l.fold(0, (m, t) => t.modified > m ? t.modified : m);

  /// Artistas que más escuchás (por reproducciones); si todavía no escuchaste
  /// nada, los que más canciones tienen.
  static List<Artist> _topArtists() {
    final plays = {
      for (final a in library.artists) a: a.tracks.fold<int>(0, (s, t) => s + (userData.playCount[t.path] ?? 0)),
    };
    final l = library.artists.where((a) => a.name.isNotEmpty).toList()
      ..sort((a, b) {
        final c = plays[b]!.compareTo(plays[a]!);
        return c != 0 ? c : b.tracks.length.compareTo(a.tracks.length);
      });
    return l.take(14).toList();
  }

  /// Álbumes que no sonaron en los últimos 14 días, elegidos al azar (cambian cada día).
  static List<Album> _rediscover() {
    final now = DateTime.now();
    final limit = now.subtract(const Duration(days: 14)).millisecondsSinceEpoch;
    final l = library.albums
        .where((a) => a.tracks.every((t) => (userData.lastPlayed[t.path] ?? 0) < limit))
        .toList()
      ..shuffle(Random(now.year * 1000 + now.month * 50 + now.day + 7));
    return l.take(12).toList();
  }
}

// ── SALUDO ───────────────────────────────────────────────────────────────────

/// Resplandor del color de acento arriba del Inicio (apagado en Nube).
const kResplandorInicio = false;

class _Greeting extends StatelessWidget {
  const _Greeting({required this.wide, required this.pad});
  final bool wide;
  final double pad;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final h = DateTime.now().hour;
    final hi = h < 6 ? tr('Buenas noches') : (h < 13 ? tr('Buen día') : (h < 20 ? tr('Buenas tardes') : tr('Buenas noches')));
    final n = library.tracks.length;
    return _Parallax(
     child: Padding(
      padding: EdgeInsets.fromLTRB(pad, wide ? 28 : 14, wide ? pad : pad - 6, 14),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Fecha chiquita arriba del saludo (como en Apple Music).
            // (Nube, estilo Apple Music: título grande «Escuchar ahora», y el
            // saludo con la cantidad de música abajo, en gris)
            Text(_today(),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: p.muted)),
            const SizedBox(height: 2),
            MarqueeText(tr('Escuchar ahora'),
                style: TextStyle(
                    fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1.0, height: 1.15, color: p.strong)),
            const SizedBox(height: 3),
            MarqueeText(
              trf('{0}  ·  {1} {2}  ·  {3} álbumes', [hi, n, n == 1 ? tr('canción') : tr('canciones'), library.albums.length]),
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: p.muted),
            ),
          ]),
        ),
        // "Personalizar inicio" vive acá, junto al saludo (antes había además
        // un botón al final de todo, difícil de encontrar: se quitó).
        // PC: botón con texto; celular: sólo el ícono (no hay lugar).
        if (wide)
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Tooltip(
              message: tr('Elegir y ordenar qué se ve en el inicio'),
              child: SoftButton(
                icon: Icons.tune_rounded,
                label: tr('Personalizar'),
                onTap: () => showHomeCustomizer(context),
              ),
            ),
          )
        else
          IconButton(
            tooltip: tr('Personalizar inicio'),
            icon: Icon(Icons.tune_rounded, color: p.muted),
            onPressed: () => showHomeCustomizer(context),
          ),
      ]),
     ),
    );
  }

  /// "MIÉRCOLES 3 DE DICIEMBRE" / "WEDNESDAY, DECEMBER 3".
  static String _today() {
    final d = DateTime.now();
    final days = [tr('lunes'), tr('martes'), tr('miércoles'), tr('jueves'), tr('viernes'), tr('sábado'), tr('domingo')];
    final months = [
      tr('enero'), tr('febrero'), tr('marzo'), tr('abril'), tr('mayo'), tr('junio'),
      tr('julio'), tr('agosto'), tr('septiembre'), tr('octubre'), tr('noviembre'), tr('diciembre'),
    ];
    return trf('{0} {1} DE {2}', [days[d.weekday - 1], d.day, months[d.month - 1]]).toUpperCase();
  }
}

// ── TARJETAS GRANDES ─────────────────────────────────────────────────────────

/// Tarjeta con degradé, ícono grande de fondo y texto blanco. Al tocarla se
/// hunde apenas (se nota que respondió).
class GradientTile extends StatefulWidget {
  const GradientTile({
    super.key,
    required this.colors,
    required this.child,
    required this.onTap,
    this.icon,
    this.radius = 12,
    this.marca,
  });
  final List<Color> colors;

  /// (Nube, estilo Apple Music) palabra GIGANTE y translúcida de fondo,
  /// como «Hits» o «Chill» en las tarjetas de estaciones.
  final String? marca;
  final Widget child;
  final VoidCallback onTap;

  /// Ícono de sección (dibujo propio) grande y translúcido en la esquina.
  final IconData? icon;
  final double radius;

  @override
  State<GradientTile> createState() => _GradientTileState();
}

class _GradientTileState extends State<GradientTile> {
  bool _down = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? 0.97 : (_hover ? 1.015 : 1),
          duration: kAnimFast,
          curve: kAnimCurve,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(kRedondeo ? (widget.radius) : 0),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: widget.colors,
              ),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, 4)),
              ],
            ),
            child: Stack(children: [
              if (widget.marca != null)
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, box) => Align(
                      alignment: const Alignment(-1.1, 1.25),
                      child: Text(
                        widget.marca!,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: box.maxHeight * 0.62,
                          height: 1,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -box.maxHeight * 0.03,
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.icon != null)
                Positioned(
                  right: -6,
                  bottom: -8,
                  child: Opacity(
                    opacity: 0.22,
                    child: NavIcon(icon: widget.icon!, active: _hover, size: 72, color: Colors.white),
                  ),
                ),
              Positioned.fill(child: widget.child),
            ]),
          ),
        ),
      ),
    );
  }
}

class _WavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.07);
    for (var i = 1; i <= 5; i++) {
      canvas.drawCircle(Offset(size.width * 1.05, size.height * 1.1), size.height * 0.28 * i, paint);
    }
  }

  @override
  bool shouldRepaint(_WavesPainter old) => false;
}

/// Colores de las tarjetas: saturados y con buen contraste para texto blanco,
/// en tema claro y oscuro.
class TileColors {
  // (Nube, estilo Apple Music: colores planos y alegres, como «Hits» y «Chill»)
  static const shuffle = [Color(0xFF6EDCCF), Color(0xFF3FC6B6)];
  static const favorites = [Color(0xFFFF6F86), Color(0xFFF2385A)];
  static const recentlyAdded = [Color(0xFFB18CFF), Color(0xFF8E62F5)];
  static const recent = [Color(0xFF6CC4FF), Color(0xFF3DA5F0)];
  static const mostPlayed = [Color(0xFFFFA25F), Color(0xFFF07D2E)];

  /// Mezcla del día: amarillo «Hits».
  static List<Color> mix() => const [Color(0xFFF8CF46), Color(0xFFEDB61C)];
}

const _white = TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: -0.3);

class _Hero extends StatelessWidget {
  const _Hero({required this.wide});
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final mix = dailyMix();
    final fav = userData.favTracks(library);
    final h = wide ? 230.0 : 188.0;
    return SizedBox(
        height: h,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            flex: wide ? 13 : 11,
            child: MixCard(tracks: mix, wide: wide),
          ),
          SizedBox(width: wide ? 16 : 12),
          Expanded(
            flex: 10,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: GradientTile(
                  colors: TileColors.shuffle,
                  marca: tr('Mezcla'),
                  onTap: () {
                    if (library.tracks.isNotEmpty) {
                      audio.playTracks(library.tracks, Random().nextInt(library.tracks.length), shuffle: true);
                    }
                  },
                  child: _TileLabel(icon: Icons.shuffle_rounded, title: tr('Aleatorio'), sub: tr('Toda tu música'), wide: wide),
                ),
              ),
              SizedBox(height: wide ? 16 : 12),
              Expanded(
                child: GradientTile(
                  colors: TileColors.favorites,
                  marca: tr('Amor'),
                  onTap: () => openTrackList(context,
                      kind: tr('FAVORITAS'),
                      title: tr('Favoritas'),
                      subtitle: tr('Las que marcaste con el corazón'),
                      tracks: fav,
                      section: Section.favorites),
                  child: _TileLabel(
                      icon: Icons.favorite_rounded,
                      title: tr('Favoritas'),
                      sub: '${fav.length} ${fav.length == 1 ? tr('canción') : tr('canciones')}',
                      wide: wide),
                ),
              ),
            ]),
          ),
        ]),
    );
  }
}

class _TileLabel extends StatelessWidget {
  const _TileLabel({required this.icon, required this.title, required this.sub, required this.wide});
  final IconData icon;
  final String title;
  final String sub;
  final bool wide;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: wide ? 20 : 14),
        child: Row(children: [
          AppIcon(icon, color: Colors.white, size: wide ? 26 : 22),
          SizedBox(width: wide ? 12 : 10),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              MarqueeText(title, style: _white.copyWith(fontSize: wide ? 20 : 17)),
              MarqueeText(sub,
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.82), fontSize: wide ? 13 : 11.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      );
}

/// Tarjeta "Mezcla del día": mosaico de carátulas y botón de reproducir.
class MixCard extends StatelessWidget {
  const MixCard({super.key, required this.tracks, this.wide = false});
  final List<Track> tracks;
  final bool wide;
  // Sólo esta tarjeta sigue al color de la app (antes se redibujaba toda la
  // pantalla en cada paso del cambio de color).
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: accentCtl, builder: (context, _) => _card(context));

  Widget _card(BuildContext context) {
    final covers = _covers(tracks);
    final c = wide ? 74.0 : 58.0;
    return GradientTile(
      colors: TileColors.mix(),
      marca: tr('Hoy'),
      onTap: () => openDailyMix(context),
      child: Padding(
        padding: EdgeInsets.all(wide ? 20 : 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(kRedondeo ? (9) : 0)),
              child: Icon(Icons.today_rounded, color: Colors.white, size: wide ? 20 : 17),
            ),
            const Spacer(),
            Text(tr('HOY'),
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
          ]),
          SizedBox(height: wide ? 12 : 8),
          MarqueeText(tr('Mezcla del día'), style: _white.copyWith(fontSize: wide ? 24 : 19)),
          MarqueeText(trf('{0} canciones para hoy', [tracks.length]),
              style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 12, fontWeight: FontWeight.w600)),
          const Spacer(),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            // Mosaico de hasta 3 carátulas encimadas.
            SizedBox(
              width: c + (min(covers.length, 3) - 1).clamp(0, 2) * c * 0.42,
              height: c,
              child: Stack(children: [
                for (var i = min(covers.length, 3) - 1; i >= 0; i--)
                  Positioned(
                    left: i * c * 0.42,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
                        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 10, offset: Offset(0, 4))],
                      ),
                      child: CoverArt(path: covers[i].coverPath, seed: covers[i].coverSeed, size: c, radius: 12),
                    ),
                  ),
              ]),
            ),
            const Spacer(),
            Material(
              color: Colors.white,
              shape: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
              elevation: 4,
              child: InkWell(
                customBorder: (kRedondeo ? const CircleBorder() : const RoundedRectangleBorder()),
                onTap: tracks.isEmpty ? null : () => audio.playTracks(tracks, 0),
                child: Padding(
                  padding: EdgeInsets.all(wide ? 12 : 9),
                  child: Icon(Icons.play_arrow_rounded, color: TileColors.mix().last, size: wide ? 30 : 26),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

// ── FILAS QUE SE DESLIZAN ────────────────────────────────────────────────────

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.pad,
    required this.height,
    required this.children,
    this.subtitle,
    this.onSeeAll,
  });
  final String title;
  final String? subtitle;
  final double pad;
  final double height;
  final List<Widget> children;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 0, pad - 8, 10),
          // (Nube, estilo Apple Music: «Título ›» en negrita; tocarlo abre todo)
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onSeeAll,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    // (Nube, rediseño «Metro»: título en minúscula, grande y finito)
                    Flexible(
                      child: Text(kInicioMetro ? title.toLowerCase() : title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: kInicioMetro
                              ? metroEtiqueta(p, size: 30).copyWith(color: p.strong)
                              : TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: p.strong)),
                    ),
                    if (onSeeAll != null) Icon(Icons.chevron_right_rounded, size: 26, color: Palette.accent),
                  ]),
                ),
                if (subtitle != null)
                  MarqueeText(subtitle!, style: TextStyle(fontSize: 13, color: p.muted, fontWeight: FontWeight.w500)),
              ]),
            ),
          ]),
        ),
        SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: pad),
            itemCount: children.length,
            separatorBuilder: (_, __) => const SizedBox(width: kInicioMetro ? 6 : 14),
            itemBuilder: (_, i) => children[i],
          ),
        ),
      ]),
    );
  }
}

class _CoverItem extends StatefulWidget {
  const _CoverItem({
    required this.size,
    required this.coverPath,
    required this.seed,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.rank,
    this.playing = false,
  });
  final double size;
  final String? coverPath;
  final String seed;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int? rank;
  final bool playing;

  @override
  State<_CoverItem> createState() => _CoverItemState();
}

class _CoverItemState extends State<_CoverItem> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final s = widget.size;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          width: s,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedScale(
              scale: _h ? 1.03 : 1,
              duration: kAnimFast,
              curve: kAnimCurve,
              child: Stack(children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(kRedondeo ? (16) : 0),
                    boxShadow: [
                      if (!kInicioMetro)
                        BoxShadow(
                            color: Colors.black.withValues(alpha: p.dark ? 0.4 : 0.12), blurRadius: 14, offset: const Offset(0, 6)),
                    ],
                  ),
                  child: CoverArt(path: widget.coverPath, seed: widget.seed, size: s, radius: 16),
                ),
                if (widget.rank != null)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
                      ),
                      child: Text('#${widget.rank}',
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                  ),
                if (widget.playing)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Palette.accent, borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0)),
                      child: PlayingBars(playing: audio.isPlaying, color: Colors.white),
                    ),
                  ),
                // PC: con el mouse encima aparece el botón de reproducir.
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: AnimatedOpacity(
                    opacity: _h && !widget.playing ? 1 : 0,
                    duration: kAnimFast,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(color: Palette.accent, shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle), boxShadow: const [
                        BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 3)),
                      ]),
                      child: Icon(Icons.play_arrow_rounded, color: p.onAccent, size: 22),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            MarqueeText(widget.title,
                active: _h || widget.playing,
                style: TextStyle(fontSize: 14, fontWeight: kInicioMetro ? FontWeight.w500 : FontWeight.w700, color: widget.playing ? p.accentInk : p.strong)),
            const SizedBox(height: 1),
            Text(widget.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}

class _ArtistItem extends StatelessWidget {
  const _ArtistItem({required this.size, required this.artist, required this.onTap});
  final double size;
  final Artist artist;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final cover = artist.tracks.where((t) => t.coverPath != null).firstOrNull?.coverPath;
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: SizedBox(
          width: size,
          child: Column(children: [
            CoverArt(path: cover, seed: artist.name, size: size, radius: size),
            const SizedBox(height: 8),
            Text(artist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.strong)),
          ]),
        ),
      ),
    );
  }
}

// ── PERSONALIZAR ─────────────────────────────────────────────────────────────

Future<void> showHomeCustomizer(BuildContext context) => showPanel<void>(
      context,
      builder: (ctx) => ListenableBuilder(
        listenable: homePrefs,
        builder: (ctx, _) {
          final p = pal(ctx);
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            panelTitle(p, tr('INICIO'), tr('Personalizar')),
            Text(tr('Elegí qué ver en la pantalla de inicio.'),
                style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                child: Column(children: [
                  for (final e in homeSections.entries)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.value, style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 14)),
                      value: homePrefs.visible(e.key),
                      onChanged: (v) => homePrefs.setVisible(e.key, v),
                    ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: Text(tr('Canciones en la Mezcla del día'),
                          style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 14)),
                    ),
                    SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 20, label: Text('20')),
                        ButtonSegment(value: 30, label: Text('30')),
                        ButtonSegment(value: 50, label: Text('50')),
                      ],
                      selected: {homePrefs.mixSize},
                      onSelectionChanged: (s) => homePrefs.mixSize = s.first,
                    ),
                  ]),
                ]),
              ),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(onPressed: () => Navigator.of(ctx).maybePop(), child: Text(tr('Listo'))),
            ),
          ]);
        },
      ),
    );

// ── EFECTOS AL DESPLAZAR (estilo Apple Music) ───────────────────────────────
//
//  · Luz de fondo: un resplandor suave arriba, del color de la app (que sigue
//    a la carátula que suena), que se apaga a medida que bajás.
//  · Saludo con "parallax": al bajar se mueve más lento que el resto y se
//    desvanece, en vez de cortarse de golpe contra el borde.
//  · Entrada de secciones: cada sección aparece subiendo y con fundido la
//    PRIMERA vez que entra en pantalla (al abrir, las de arriba en cascada).
//    Después quedan quietas: volver a subir no las anima de nuevo.
// Todo se mueve con el desplazamiento, sin redibujar el Inicio entero: sólo
// las piezas que cambian escuchan la posición.

class _HomeScrollView extends StatefulWidget {
  const _HomeScrollView({required this.children, required this.padding, required this.wide});
  final List<Widget> children;
  final EdgeInsets padding;
  final bool wide;
  @override
  State<_HomeScrollView> createState() => _HomeScrollViewState();
}

class _HomeScrollViewState extends State<_HomeScrollView> {
  final _c = ScrollController();
  final _offset = ValueNotifier<double>(0);
  final _revealed = <int>{};

  @override
  void initState() {
    super.initState();
    _c.addListener(() => _offset.value = _c.hasClients ? _c.offset : 0);
  }

  @override
  void dispose() {
    _c.dispose();
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return _HomeScroll(
      offset: _offset,
      revealed: _revealed,
      child: Stack(children: [
        // Resplandor de fondo (no recibe toques). (Nube, estilo Apple Music:
        // apagado —fondo blanco limpio—; poner kResplandorInicio en true lo vuelve)
        if (kResplandorInicio) Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: widget.wide ? 420 : 340,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: ListenableBuilder(
                listenable: Listenable.merge([_offset, accentCtl]),
                builder: (_, __) {
                  final k = (1 - _offset.value / 320).clamp(0.0, 1.0);
                  if (k == 0) return const SizedBox.shrink();
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-0.7, -1.1),
                        radius: 1.25,
                        colors: [
                          Palette.accent.withValues(alpha: (p.dark ? 0.22 : 0.13) * k),
                          Palette.accent.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        ListView(
          controller: _c,
          padding: widget.padding,
          children: [
            for (var i = 0; i < widget.children.length; i++) _Reveal(index: i, child: widget.children[i]),
          ],
        ),
      ]),
    );
  }
}

class _HomeScroll extends InheritedWidget {
  const _HomeScroll({required this.offset, required this.revealed, required super.child});
  final ValueNotifier<double> offset;
  final Set<int> revealed;
  static _HomeScroll? of(BuildContext c) => c.getInheritedWidgetOfExactType<_HomeScroll>();
  @override
  bool updateShouldNotify(_HomeScroll old) => false;
}

/// El saludo: al bajar, se queda un poco atrás y se desvanece.
class _Parallax extends StatelessWidget {
  const _Parallax({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = _HomeScroll.of(context);
    if (s == null) return child;
    return ValueListenableBuilder<double>(
      valueListenable: s.offset,
      child: child,
      builder: (_, off, c) {
        final o = off.clamp(0.0, 200.0);
        return Opacity(
          opacity: (1 - o / 110).clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, o * 0.25), child: c),
        );
      },
    );
  }
}

/// Aparece subiendo y con fundido la primera vez que entra en pantalla.
class _Reveal extends StatefulWidget {
  const _Reveal({required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
  late final Animation<double> _t = CurvedAnimation(parent: _a, curve: Curves.easeOutCubic);
  _HomeScroll? _scope;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check(first: true));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = _HomeScroll.of(context);
    if (s != _scope) {
      _scope?.offset.removeListener(_check);
      _scope = s;
      if (s != null && s.revealed.contains(widget.index)) {
        _a.value = 1; // ya se mostró antes: sin animar
      } else {
        s?.offset.addListener(_check);
      }
    }
    if (s == null) _a.value = 1;
  }

  void _check({bool first = false}) {
    if (!mounted || _a.value == 1 || _a.isAnimating) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final screen = MediaQuery.sizeOf(context).height;
    if (top < screen * 0.94) {
      _scope?.offset.removeListener(_check);
      _scope?.revealed.add(widget.index);
      // Al abrir: en cascada (una tras otra); al bajar: enseguida.
      final delay = first ? Duration(milliseconds: 70 * widget.index.clamp(0, 6)) : Duration.zero;
      Future<void>.delayed(delay, () {
        if (mounted) _a.forward();
      });
    }
  }

  @override
  void dispose() {
    _scope?.offset.removeListener(_check);
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _t,
        child: widget.child,
        builder: (_, c) {
          final v = _t.value;
          if (v == 1) return c!;
          return Opacity(
            opacity: v,
            child: Transform.translate(
              offset: Offset(0, 26 * (1 - v)),
              child: Transform.scale(scale: 0.98 + 0.02 * v, alignment: Alignment.topCenter, child: c),
            ),
          );
        },
      );
}

// ═══════════════════════════════════════════════════════════════════════════
//  INICIO «METRO» (Música JB Nube)
// ═══════════════════════════════════════════════════════════════════════════
//
// Rediseño pedido por Javier: mosaicos cuadrados, macizos y PEGADOS entre sí,
// de distintos tamaños, como la pantalla de inicio de Windows Phone, con la
// limpieza (fondo blanco, título grande) de Apple Music.
//
// Cómo funciona:
//  • _MetroMosaicos arma una lista de mosaicos (_Pieza: ancho × alto en
//    celdas) y los acomoda con "primer hueco libre" en una grilla de N
//    columnas (N sale del ancho disponible). Los de 1×1 rellenan los huecos.
//  • El color de los mosaicos sale del ACENTO (metroBloque en theme.dart), que
//    sigue a la carátula que suena: al cambiar de canción, el inicio entero
//    cambia de color, con transición suave.
//  • "Sonando ahora" es un mosaico VIVO: al cambiar de canción la carátula
//    entra desde abajo, como los live tiles.
//
// El inicio anterior (saludo + tarjetas + filas) se conserva: kInicioMetro en
// false lo vuelve a mostrar.

/// Inicio con mosaicos (true) o el de tarjetas anterior (false).
const kInicioMetro = true;

/// Encabezado: fecha chiquita, «escuchar ahora» grande y finito, y totales.
class _MetroCabecera extends StatelessWidget {
  const _MetroCabecera({required this.wide, required this.pad});
  final bool wide;
  final double pad;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final n = library.tracks.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, wide ? 26 : 14, pad, wide ? 20 : 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_Greeting._today(),
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 2.2, color: p.accentInk)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(tr('Escuchar ahora').toLowerCase(), style: metroTitulo(p, size: wide ? 68 : 44)),
            ),
            const SizedBox(height: 4),
            MarqueeText(
              trf('{0} {1}  ·  {2} álbumes  ·  {3} artistas',
                  [n, n == 1 ? tr('canción') : tr('canciones'), library.albums.length, library.artists.length]),
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w400, color: p.muted),
            ),
          ]),
        ),
        if (wide)
          _MetroBoton(icon: Icons.tune_rounded, label: tr('Personalizar'), onTap: () => showHomeCustomizer(context))
        else
          IconButton(
            tooltip: tr('Personalizar inicio'),
            icon: Icon(Icons.tune_rounded, color: p.muted),
            onPressed: () => showHomeCustomizer(context),
          ),
      ]),
    );
  }
}

/// Botón rectangular con borde finito (estilo Metro).
class _MetroBoton extends StatelessWidget {
  const _MetroBoton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(side: BorderSide(color: p.lineStrong, width: 1.5)),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: p.strong),
            const SizedBox(width: 8),
            Text(label.toLowerCase(), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.strong)),
          ]),
        ),
      ),
    );
  }
}

/// Un mosaico a acomodar: ancho y alto en celdas, y cómo dibujarlo.
class _Pieza {
  const _Pieza(this.w, this.h, this.build);
  final int w, h;
  final Widget Function(double ancho, double alto) build;
}

/// Grilla de mosaicos pegados (separación mínima, como Windows Phone).
class _MetroMosaicos extends StatelessWidget {
  const _MetroMosaicos({required this.wide, required this.pad});
  final bool wide;
  final double pad;

  static const _sep = 6.0;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ListenableBuilder(
          // El acento cambia con la canción: los mosaicos se repintan con él.
          listenable: accentCtl,
          builder: (context, _) => LayoutBuilder(builder: (context, c) => _grilla(context, c.maxWidth - pad * 2)),
        ),
      );

  Widget _grilla(BuildContext context, double ancho) {
    // Celdas de ~120 px en PC y 4 columnas en el celular (como Windows Phone).
    final cols = wide ? max(4, ((ancho + _sep) / (124 + _sep)).floor()) : 4;
    final celda = (ancho - _sep * (cols - 1)) / cols;
    final piezas = _piezas(context, cols);

    // Acomodo "primer hueco libre": recorre la grilla fila por fila y pone
    // cada mosaico en el primer lugar donde entra entero.
    final ocupado = <List<bool>>[];
    bool libre(int f, int c2, int w, int h) {
      if (c2 + w > cols) return false;
      for (var y = f; y < f + h; y++) {
        while (ocupado.length <= y) {
          ocupado.add(List<bool>.filled(cols, false));
        }
        for (var x = c2; x < c2 + w; x++) {
          if (ocupado[y][x]) return false;
        }
      }
      return true;
    }

    final hijos = <Widget>[];
    var filas = 0;
    for (final pz in piezas) {
      final w = min(pz.w, cols);
      var puesto = false;
      for (var f = 0; !puesto; f++) {
        for (var x = 0; x < cols && !puesto; x++) {
          if (!libre(f, x, w, pz.h)) continue;
          for (var y = f; y < f + pz.h; y++) {
            for (var xx = x; xx < x + w; xx++) {
              ocupado[y][xx] = true;
            }
          }
          final aw = celda * w + _sep * (w - 1), ah = celda * pz.h + _sep * (pz.h - 1);
          hijos.add(Positioned(
            left: x * (celda + _sep),
            top: f * (celda + _sep),
            width: aw,
            height: ah,
            child: pz.build(aw, ah),
          ));
          filas = max(filas, f + pz.h);
          puesto = true;
        }
      }
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pad),
      child: SizedBox(
        height: filas * celda + (filas - 1).clamp(0, 999) * _sep,
        child: Stack(children: hijos),
      ),
    );
  }

  List<_Pieza> _piezas(BuildContext context, int cols) {
    final acento = Palette.accent;
    Color tono(double d) => metroBloque(acento, desplazar: d);
    final fav = userData.favTracks(library);
    final mix = dailyMix();
    final top = userData.mostPlayed(library, limit: 1);
    final albums = [...library.albums]..sort((a, b) => HomeDashboard._newest(b.tracks).compareTo(HomeDashboard._newest(a.tracks)));
    final artistas = HomeDashboard._topArtists();
    final n = library.tracks.length;

    void aleatorio() {
      if (library.tracks.isNotEmpty) {
        audio.playTracks(library.tracks, Random().nextInt(library.tracks.length), shuffle: true);
      }
    }

    final l = <_Pieza>[
      // 1. Sonando ahora (vivo), ancho.
      _Pieza(4, 2, (w, h) => _MosaicoSonando(color: tono(0), alAleatorio: aleatorio)),
      // 2. Aleatorio.
      _Pieza(2, 2, (w, h) => _Mosaico(
            color: tono(-0.10),
            onTap: aleatorio,
            child: _MetroRotulo(icono: Icons.shuffle_rounded, titulo: tr('Aleatorio'), grande: true),
          )),
      // 3. Mezcla del día: 4 carátulas en cuadrícula.
      _Pieza(2, 2, (w, h) => _Mosaico(
            color: tono(0.06),
            onTap: () => openDailyMix(context),
            child: Stack(fit: StackFit.expand, children: [
              _Collage(tracks: _covers(mix), lado: w),
              _Sombra(),
              _MetroRotulo(icono: Icons.today_rounded, titulo: tr('Mezcla del día'), detalle: trf('{0} canciones para hoy', [mix.length])),
            ]),
          )),
      // 4. Favoritas, con el número grande y finito.
      _Pieza(2, 1, (w, h) => _Mosaico(
            color: tono(-0.04),
            onTap: () => openTrackList(context,
                kind: tr('FAVORITAS'),
                title: tr('Favoritas'),
                subtitle: tr('Las que marcaste con el corazón'),
                tracks: fav,
                section: Section.favorites),
            child: _MetroNumero(numero: '${fav.length}', icono: Icons.favorite_rounded, titulo: tr('Favoritas')),
          )),
      // 5. La nube: estado de la conexión PC ↔ celular.
      _Pieza(2, 1, (w, h) => _MosaicoNube(color: tono(0.12))),
    ];

    // 6. Atajos a la biblioteca (PC).
    if (wide) {
      l.add(_Pieza(1, 1, (w, h) => _Mosaico(
            color: tono(0.02),
            onTap: () => desktopNav.go(Section.songs),
            child: _MetroNumero(numero: '$n', titulo: tr('Canciones'), chico: true),
          )));
      l.add(_Pieza(1, 1, (w, h) => _Mosaico(
            color: tono(-0.12),
            onTap: () => desktopNav.go(Section.albums),
            child: _MetroNumero(numero: '${library.albums.length}', titulo: tr('Álbumes'), chico: true),
          )));
    }

    // 7. Más escuchada: carátula a la izquierda y datos a la derecha.
    if (top.isNotEmpty) {
      final t = top.first;
      l.add(_Pieza(2, 1, (w, h) => _Mosaico(
            color: tono(-0.16),
            onTap: () => audio.playTracks(top, 0),
            child: Row(children: [
              CoverArt(path: t.coverPath, seed: t.coverSeed, size: h, radius: 0),
              Expanded(child: _MetroRotulo(titulo: t.title, detalle: tr('Tu más escuchada'))),
            ]),
          )));
    }

    // 8. Álbumes recién agregados: carátulas a pantalla completa, alternando
    //    tamaños (2×2, 1×1, 1×1…) para que el mosaico se vea vivo.
    for (var i = 0; i < min(albums.length, wide ? 9 : 5); i++) {
      final a = albums[i];
      final g = i % 3 == 0;
      l.add(_Pieza(g ? 2 : 1, g ? 2 : 1, (w, h) => _Mosaico(
            color: tono(0),
            onTap: () => goToAlbum(context, a.tracks.first),
            child: Stack(fit: StackFit.expand, children: [
              CoverArt(path: a.coverPath, seed: a.tracks.first.coverSeed, size: w, radius: 0),
              if (g) ...[_Sombra(), _MetroRotulo(titulo: a.name, detalle: a.artist)],
            ]),
          )));
    }

    // 9. Artistas: inicial gigante y finita, en variantes del acento.
    for (var i = 0; i < min(artistas.length, wide ? 4 : 2); i++) {
      final a = artistas[i];
      l.add(_Pieza(1, 1, (w, h) => _Mosaico(
            color: tono(i.isEven ? 0.08 : -0.08),
            onTap: () => goToArtist(context, a.tracks.first),
            child: Stack(fit: StackFit.expand, children: [
              Positioned(
                right: -w * 0.06,
                top: -w * 0.16,
                child: Text(a.name.characters.first.toUpperCase(),
                    style: TextStyle(fontSize: w * 0.95, fontWeight: FontWeight.w200, color: Colors.white.withValues(alpha: 0.28), height: 1)),
              ),
              _MetroRotulo(titulo: a.name, chico: true),
            ]),
          )));
    }
    return l;
  }
}

/// Mosaico macizo: se hunde y se inclina apenas al tocarlo (como Windows Phone).
class _Mosaico extends StatefulWidget {
  const _Mosaico({required this.color, required this.onTap, required this.child});
  final Color color;
  final VoidCallback onTap;
  final Widget child;
  @override
  State<_Mosaico> createState() => _MosaicoState();
}

class _MosaicoState extends State<_Mosaico> {
  bool _abajo = false, _encima = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _encima = true),
        onExit: (_) => setState(() => _encima = false),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _abajo = true),
          onTapCancel: () => setState(() => _abajo = false),
          onTapUp: (_) => setState(() => _abajo = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _abajo ? 0.95 : 1,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOut,
              color: widget.color,
              foregroundDecoration: BoxDecoration(
                border: Border.all(color: Colors.white.withValues(alpha: _encima ? 0.55 : 0), width: 3),
              ),
              child: ClipRect(child: widget.child),
            ),
          ),
        ),
      );
}

/// Degradé oscuro abajo, para que el texto blanco se lea sobre una carátula.
class _Sombra extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.45, 1],
            colors: [Color(0x00000000), Color(0xB0000000)],
          ),
        ),
      );
}

/// Texto de un mosaico: ícono arriba a la izquierda y nombre abajo, en blanco.
class _MetroRotulo extends StatelessWidget {
  const _MetroRotulo({this.icono, required this.titulo, this.detalle, this.grande = false, this.chico = false});
  final IconData? icono;
  final String titulo;
  final String? detalle;
  final bool grande, chico;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.all(chico ? 8 : 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (icono != null) Icon(icono, color: Colors.white, size: grande ? 34 : 22),
          const Spacer(),
          Text(titulo,
              maxLines: chico ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: Colors.white,
                  fontSize: chico ? 12.5 : (grande ? 20 : 15),
                  fontWeight: grande ? FontWeight.w300 : FontWeight.w500,
                  height: 1.15)),
          if (detalle != null)
            Text(detalle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 12, fontWeight: FontWeight.w400)),
        ]),
      );
}

/// Número grande y finito (contadores), con su nombre abajo.
class _MetroNumero extends StatelessWidget {
  const _MetroNumero({required this.numero, required this.titulo, this.icono, this.chico = false});
  final String numero, titulo;
  final IconData? icono;
  final bool chico;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.all(chico ? 8 : 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: Text(numero,
                    style: TextStyle(color: Colors.white, fontSize: chico ? 34 : 44, fontWeight: FontWeight.w200, height: 1)),
              ),
            ),
            if (icono != null) Icon(icono, color: Colors.white, size: 22),
          ]),
          const Spacer(),
          Text(titulo.toLowerCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white, fontSize: chico ? 12.5 : 15, fontWeight: FontWeight.w500)),
        ]),
      );
}

/// Cuatro carátulas en cuadrícula de 2×2, pegadas.
class _Collage extends StatelessWidget {
  const _Collage({required this.tracks, required this.lado});
  final List<Track> tracks;
  final double lado;
  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const SizedBox.shrink();
    final m = lado / 2;
    return Wrap(children: [
      for (var i = 0; i < 4; i++)
        CoverArt(path: tracks[i % tracks.length].coverPath, seed: tracks[i % tracks.length].coverSeed, size: m, radius: 0),
    ]);
  }
}

/// Mosaico VIVO «sonando ahora»: carátula a la izquierda y datos a la derecha.
/// Al cambiar de canción, lo nuevo entra desde abajo (como un live tile).
class _MosaicoSonando extends StatelessWidget {
  const _MosaicoSonando({required this.color, required this.alAleatorio});
  final Color color;
  final VoidCallback alAleatorio;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: audio.changes,
        builder: (context, _, __) {
          final t = audio.current;
          return _Mosaico(
            color: color,
            onTap: t == null ? alAleatorio : () => openNowPlaying(context),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 520),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, a) => SlideTransition(
                position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(a),
                child: child,
              ),
              child: LayoutBuilder(
                key: ValueKey(t?.path),
                builder: (context, c) {
                  if (t == null) {
                    return _MetroRotulo(
                        icono: Icons.play_arrow_rounded, titulo: tr('Tocá para escuchar todo'), detalle: tr('En orden aleatorio'), grande: true);
                  }
                  return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    CoverArt(path: t.coverPath, seed: t.coverSeed, size: c.maxHeight, radius: 0),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            PlayingBars(playing: audio.isPlaying, color: Colors.white),
                            const SizedBox(width: 8),
                            Text(tr('Sonando ahora').toLowerCase(),
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13, fontWeight: FontWeight.w400)),
                          ]),
                          const Spacer(),
                          Text(t.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w300, height: 1.1)),
                          const SizedBox(height: 4),
                          Text(t.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13, fontWeight: FontWeight.w500)),
                        ]),
                      ),
                    ),
                  ]);
                },
              ),
            ),
          );
        },
      );
}

/// Mosaico de la nube: si la PC comparte, o si el celular escucha la de la PC.
class _MosaicoNube extends StatelessWidget {
  const _MosaicoNube({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: conexionPc,
        builder: (context, _) {
          final c = conexionPc;
          final String titulo, detalle;
          if (c.esPc) {
            final n = c.aparatos.length;
            titulo = c.compartiendo ? tr('Compartiendo') : tr('Sin compartir');
            detalle = !c.compartiendo
                ? tr('Tocá para compartir con el celular')
                : n == 0
                    ? tr('Ningún celular conectado')
                    : (n == 1 ? tr('1 celular conectado') : trf('{0} celulares conectados', [n]));
          } else if (c.usando) {
            titulo = c.pcNombre ?? 'PC';
            detalle = switch (c.estado) {
              EstadoPc.sinRespuesta => tr('No responde'),
              EstadoPc.buscando => tr('Buscando…'),
              _ => c.trayendo ? tr('Actualizando…') : tr('Conectada'),
            };
          } else {
            titulo = tr('Música del celular');
            detalle = c.conectado ? tr('La de la PC está apagada') : tr('Tocá para conectar tu PC');
          }
          return _Mosaico(
            color: color,
            onTap: () => openSettings(context),
            child: _MetroRotulo(icono: c.esPc ? Icons.cloud_upload_rounded : Icons.cloud_rounded, titulo: titulo, detalle: detalle),
          );
        },
      );
}
