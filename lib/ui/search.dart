// BÚSQUEDA GENERAL (celular): busca a la vez en título, artista, álbum,
// género y carpeta mientras se escribe (sin importar tildes ni mayúsculas).
// Arriba muestra los artistas, álbumes y géneros cuyo nombre coincide (cada
// uno lleva a su página) y abajo las canciones. Igual que Ctrl+F en la PC.

import 'dart:async';

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../core.dart';
import '../models/track.dart';
import 'home.dart';
import 'player_host.dart';
import 'theme.dart';
import 'widgets.dart';
import 'nube_style.dart';
import 'esquinas.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctl = TextEditingController();
  List<Track> _results = const [];

  /// Se busca al dejar de escribir un instante (no en cada letra).
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Scaffold(
      backgroundColor: p.bg,
      // (Nube: el mismo cielo de fondo que la pantalla principal)
      body: Stack(children: [
        const Positioned.fill(child: CieloFondo()),
        PlayerHost(
        child: SafeArea(
        bottom: false,
        child: Column(children: [
          Container(
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
            padding: const EdgeInsets.fromLTRB(4, 8, 12, 10),
            child: MaxWidth(
              child: Row(children: [
                IconButton(
                  icon: Icon(Icons.arrow_back_rounded, color: p.text),
                  onPressed: () => Navigator.pop(context),
                  tooltip: tr('Volver'),
                ),
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    autofocus: true,
                    style: TextStyle(fontSize: 16, color: p.text, fontWeight: FontWeight.w500),
                    decoration: InputDecoration(
                      hintText: tr('Canción, artista o álbum…'),
                      hintStyle: TextStyle(color: p.muted),
                      filled: true,
                      fillColor: p.input,
                      prefixIcon: Icon(Icons.search_rounded, color: p.muted),
                      suffixIcon: _ctl.text.isEmpty
                          ? null
                          : IconButton(
                              icon: Icon(Icons.close_rounded, color: p.muted),
                              onPressed: () => setState(() {
                                _debounce?.cancel();
                                _ctl.clear();
                                _results = const [];
                              }),
                            ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), borderSide: BorderSide(color: p.lineStrong)),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
                          borderSide: BorderSide(color: Palette.accent, width: 1.5)),
                    ),
                    onChanged: (v) {
                      _debounce?.cancel();
                      _debounce = Timer(const Duration(milliseconds: 140), () {
                        if (mounted) setState(() => _results = library.search(v));
                      });
                    },
                  ),
                ),
              ]),
            ),
          ),
          Expanded(
            child: MaxWidth(
              child: _ctl.text.trim().isEmpty
                  ? Center(
                      child: Text(trf('Escribí para buscar en {0} canciones', [library.tracks.length]),
                          style: TextStyle(color: p.muted, fontWeight: FontWeight.w500)))
                  : CustomScrollView(slivers: [
                      SliverToBoxAdapter(child: _Matches(query: _ctl.text)),
                      SliverToBoxAdapter(
                        child: SectionHeader(
                            text: _results.isEmpty
                                ? tr('NINGUNA CANCIÓN')
                                : '${_results.length} ${_results.length == 1 ? tr('CANCIÓN') : tr('CANCIONES')}'),
                      ),
                      SliverFixedExtentList(
                        itemExtent: 64,
                        delegate: SliverChildBuilderDelegate(
                          (context, i) => TrackTile(
                            track: _results[i],
                            onTap: () => audio.playTracks(_results, i),
                          ),
                          childCount: _results.length,
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                    ]),
            ),
          ),
        ]),
      ),
      ),
      ]),
    );
  }
}

/// Artistas, álbumes y géneros que coinciden con la búsqueda, en filas que
/// se deslizan a los costados.
class _Matches extends StatelessWidget {
  const _Matches({required this.query});
  final String query;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final ar = library.searchArtists(query);
    final al = library.searchAlbums(query);
    final ge = library.searchGenres(query);
    Widget row(String label, List<Widget> items) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionHeader(text: label),
          SizedBox(
            height: 56,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => items[i],
            ),
          ),
        ]);
    Widget chip(String? cover, String seed, String text, String sub, VoidCallback onTap, {bool round = false}) => Material(
          color: p.card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0), side: BorderSide(color: p.line)),
          child: InkWell(
            borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                CoverArt(path: cover, seed: seed, size: 40, radius: round ? 20 : 9),
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.strong)),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w500)),
                  ]),
                ),
              ]),
            ),
          ),
        );
    String n(int c) => '$c ${c == 1 ? tr('canción') : tr('canciones')}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (ar.isNotEmpty)
        row(tr('ARTISTAS'), [
          for (final a in ar.take(20))
            chip(a.tracks.map((t) => t.coverPath).whereType<String>().firstOrNull, a.name, a.name, n(a.tracks.length),
                () => openArtist(context, a), round: true),
        ]),
      if (al.isNotEmpty)
        row(tr('ÁLBUMES'), [
          for (final a in al.take(20))
            chip(a.coverPath, a.tracks.first.coverSeed, a.name, a.artist, () => openAlbum(context, a)),
        ]),
      if (ge.isNotEmpty)
        row(tr('GÉNEROS'), [
          for (final g in ge.take(20)) chip(g.coverPath, g.name, g.name, n(g.tracks.length), () => openGenre(context, g)),
        ]),
    ]);
  }
}
