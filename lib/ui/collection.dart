// DETALLE DE ÁLBUM / ARTISTA / CARPETA
// Cabecera con carátula grande, datos y botones "Reproducir" / "Aleatorio";
// abajo la lista de canciones. Comparte el mini reproductor con la principal.

import 'dart:math';

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../core.dart';
import '../models/track.dart';
import 'actions.dart';
import 'player_host.dart';
import 'theme.dart';
import 'widgets.dart';
import 'nube_style.dart';
import 'esquinas.dart';

class CollectionScreen extends StatelessWidget {
  const CollectionScreen({
    super.key,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.coverPath,
    required this.tracks,
    this.numbered = false,
    this.roundCover = false,
    this.playlistId,
  }) : audiosMode = false;

  /// Lista automática "Audios" (notas de voz, WhatsApp, grabaciones): se lee
  /// en vivo de la biblioteca y tiene "Borrar todos del dispositivo".
  const CollectionScreen.audios({super.key})
      : kind = 'PLAYLIST',
        title = '',
        subtitle = '',
        coverPath = null,
        tracks = const [],
        numbered = false,
        roundCover = false,
        playlistId = null,
        audiosMode = true;

  final bool audiosMode;
  final String kind;
  final String title;
  final String subtitle;
  final String? coverPath;
  final List<Track> tracks;
  final bool numbered;
  final bool roundCover;

  /// Lista propia: los datos se leen en vivo (renombrar, borrar, reordenar, quitar).
  final String? playlistId;

  @override
  Widget build(BuildContext context) {
    if (audiosMode) {
      return ListenableBuilder(
        listenable: library,
        builder: (context, _) =>
            _build(context, tr('Audios'), tr('Notas de voz, WhatsApp y grabaciones'), null, library.audios),
      );
    }
    if (playlistId == null) return _build(context, title, subtitle, coverPath, tracks);
    return ListenableBuilder(
      listenable: Listenable.merge([userData, library]),
      builder: (context, _) {
        final pl = userData.playlist(playlistId!);
        if (pl == null) return _build(context, title, '', null, const []);
        final list = userData.playlistTracks(library, pl.id);
        return _build(context, pl.name, tr('Lista propia'), list.where((t) => t.coverPath != null).firstOrNull?.coverPath,
            list);
      },
    );
  }

  Widget _build(BuildContext context, String title, String subtitle, String? coverPath, List<Track> tracks) {
    final p = pal(context);
    final totalMs = tracks.fold<int>(0, (s, t) => s + (t.durationMs ?? 0));
    final wide = MediaQuery.sizeOf(context).width > 640;
    final coverSize = wide ? 200.0 : 150.0;
    return Scaffold(
      backgroundColor: p.bg,
      // (Nube: el mismo cielo de fondo que la pantalla principal)
      body: Stack(children: [
        const Positioned.fill(child: CieloFondo()),
        PlayerHost(
        child: SafeArea(
        bottom: false,
        child: Column(children: [
          Expanded(
            child: MaxWidth(
              child: CustomScrollView(slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                    child: Row(children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back_rounded, color: p.text),
                        onPressed: () => Navigator.pop(context),
                        tooltip: tr('Volver'),
                      ),
                      Text(kind, style: labelStyle(p)),
                    ]),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(kRedondeo ? (roundCover ? coverSize : 18) : 0),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: p.dark ? 0.5 : 0.18),
                                blurRadius: 24,
                                offset: const Offset(0, 10)),
                          ],
                        ),
                        child: CoverArt(path: coverPath, seed: kind == tr('ÁLBUM') && tracks.isNotEmpty ? tracks.first.coverSeed : title, size: coverSize, radius: roundCover ? coverSize : 18),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          MarqueeText(title,
                              style: TextStyle(
                                  fontSize: wide ? 26 : 21,
                                  height: 1.15,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                  color: p.strong)),
                          const SizedBox(height: 6),
                          MarqueeText(subtitle,
                              style: TextStyle(fontSize: 13, color: p.muted, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Text(
                              '${tracks.length} ${tracks.length == 1 ? tr('canción') : tr('canciones')}'
                              '${totalMs > 0 ? '  •  ${fmtDuration(Duration(milliseconds: totalMs))}' : ''}',
                              style: TextStyle(fontSize: 12, color: p.faint, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    ]),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(children: [
                      if (tracks.isNotEmpty) ...[
                        PrimaryButton(
                          icon: Icons.play_arrow_rounded,
                          label: tr('Reproducir'),
                          onTap: () => audio.playTracks(tracks, 0, shuffle: false),
                        ),
                        const SizedBox(width: 10),
                        SoftButton(
                          icon: Icons.shuffle_rounded,
                          label: tr('Aleatorio'),
                          onTap: () => audio.playTracks(tracks, Random().nextInt(tracks.length), shuffle: true),
                        ),
                      ],
                      const Spacer(),
                      if (audiosMode && tracks.isNotEmpty)
                        IconButton(
                          tooltip: tr('Borrar todos del dispositivo'),
                          icon: Icon(Icons.delete_sweep_outlined, color: p.text),
                          onPressed: () =>
                              deleteManyFromDevice(context, tracks, what: trf('los {0} audios', [tracks.length])),
                        ),
                      if (playlistId != null) ...[
                        IconButton(
                          tooltip: tr('Agregar canciones'),
                          icon: Icon(Icons.playlist_add_rounded, color: p.accentInk),
                          onPressed: () => pickSongsFor(context, playlistId!),
                        ),
                        IconButton(
                          tooltip: tr('Renombrar'),
                          icon: Icon(Icons.edit_outlined, color: p.text),
                          onPressed: () async {
                            final n = await askName(context, title: tr('Renombrar lista'), initial: title);
                            if (n != null) userData.renamePlaylist(playlistId!, n);
                          },
                        ),
                        IconButton(
                          tooltip: tr('Borrar lista'),
                          icon: Icon(Icons.delete_outline_rounded, color: p.text),
                          onPressed: () async {
                            final ok = await confirm(context,
                                title: trf('Borrar “{0}”', [title]),
                                message: tr('Se borra la lista, no las canciones (siguen en tu biblioteca).'));
                            if (ok) {
                              userData.deletePlaylist(playlistId!);
                              if (context.mounted) Navigator.pop(context);
                            }
                          },
                        ),
                      ],
                    ]),
                  ),
                ),
                if (playlistId != null && tracks.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(children: [
                        Text(tr('La lista está vacía.'),
                            textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 14),
                        PrimaryButton(
                          icon: Icons.playlist_add_rounded,
                          label: tr('Agregar canciones'),
                          onTap: () => pickSongsFor(context, playlistId!),
                        ),
                      ]),
                    ),
                  ),
                if (playlistId != null)
                  // Lista propia: arrastrá desde ≡ para cambiar el orden.
                  SliverReorderableList(
                    itemCount: tracks.length,
                    onReorderItem: (a, b) => userData.movePlaylistItem(playlistId!, a, _legacyIndex(a, b)),
                    proxyDecorator: (child, _, __) =>
                        Material(color: p.card, elevation: 8, borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0), child: child),
                    itemBuilder: (context, i) => SizedBox(
                      key: ValueKey('${tracks[i].path}#$i'),
                      height: 64,
                      child: TrackTile(
                        track: tracks[i],
                        playlistId: playlistId,
                        onTap: () => audio.playTracks(tracks, i),
                        trailingExtra: ReorderableDragStartListener(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Icon(Icons.drag_handle_rounded, color: p.faint),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverFixedExtentList(
                    itemExtent: 64,
                    delegate: SliverChildBuilderDelegate(
                      (context, i) {
                        final t = tracks[i];
                        return TrackTile(
                          track: t,
                          leadingNumber: numbered ? (t.trackNo ?? i + 1) : null,
                          subtitle: numbered ? t.artist : null,
                          onTap: () => audio.playTracks(tracks, i),
                        );
                      },
                      childCount: tracks.length,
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


/// onReorderItem da el destino ya corregido (como si el elemento ya se hubiera
/// quitado); las funciones de reordenar usan el índice "antes de quitar".
int _legacyIndex(int from, int to) => to >= from ? to + 1 : to;
