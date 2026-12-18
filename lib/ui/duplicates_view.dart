// CANCIONES REPETIDAS (pantalla)
//
// Se abre SÓLO a pedido, desde Ajustes → Biblioteca → "Canciones repetidas":
// no avisa, no aparece sola y no borra nada por su cuenta. Muestra cada grupo
// de archivos que son la misma canción (ver services/duplicates.dart), con
// formato, tamaño, duración y carpeta de cada uno, para elegir cuál borrar.
// Borrar usa el mismo camino que el menú de la canción (con confirmación; en
// PC va a la Papelera). Al borrar, la lista se actualiza sola.

import 'package:flutter/material.dart';

import '../core.dart';
import '../i18n.dart';
import '../models/track.dart';
import '../services/duplicates.dart';
import 'actions.dart';
import 'theme.dart';
import 'widgets.dart';
import 'esquinas.dart';

Future<void> showDuplicates(BuildContext context) =>
    showPanel<void>(context, maxWidth: 640, builder: (_) => const _DuplicatesPanel());

class _DuplicatesPanel extends StatelessWidget {
  const _DuplicatesPanel();
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final groups = findDuplicates(library.tracks);
        final extra = groups.fold<int>(0, (n, g) => n + g.length - 1);
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          panelTitle(p, tr('BIBLIOTECA'), tr('Canciones repetidas')),
          Text(
            groups.isEmpty
                ? tr('No hay canciones repetidas en tu biblioteca.')
                : trf('{0} canciones están guardadas más de una vez ({1} archivos de más). Elegí cuál borrar; las demás quedan.',
                    [groups.length, extra]),
            style: TextStyle(fontSize: 13, height: 1.4, color: p.muted, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          if (groups.isNotEmpty)
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: groups.length,
                itemBuilder: (_, i) => _Group(tracks: groups[i]),
              ),
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(tr('Cerrar'), style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
            ),
          ),
        ]);
      },
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.tracks});
  final List<Track> tracks;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final first = tracks.first;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
      decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(kRedondeo ? (16) : 0), border: Border.all(color: p.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          CoverArt(path: first.coverPath, seed: first.coverSeed, size: 40, radius: 9),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              MarqueeText(first.title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: p.strong)),
              Text(first.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 6),
        for (final t in tracks) _FileRow(track: t),
      ]),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.track});
  final Track track;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final t = track;
    final mb = (t.size / (1024 * 1024)).toStringAsFixed(1);
    final dur = t.durationMs == null ? '' : '  ·  ${fmtDuration(Duration(milliseconds: t.durationMs!))}';
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (6) : 0)),
          child: Text(t.format, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: p.accentInk)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$mb MB$dur', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.text)),
            MarqueeText(t.path, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: p.faint)),
          ]),
        ),
        IconButton(
          tooltip: tr('Reproducir'),
          icon: Icon(Icons.play_arrow_rounded, size: 21, color: p.text),
          onPressed: () => audio.playTracks([t], 0),
        ),
        IconButton(
          tooltip: tr('Borrar este archivo…'),
          icon: Icon(Icons.delete_outline_rounded, size: 21, color: p.muted),
          onPressed: () => deleteTrackFromDevice(context, t),
        ),
      ]),
    );
  }
}
