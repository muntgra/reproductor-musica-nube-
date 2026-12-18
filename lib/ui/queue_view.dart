// COLA DE REPRODUCCIÓN — VERSIÓN PC (mouse)
//
// Un solo diseño de la cola para las dos partes de la interfaz de PC:
//  - el panel lateral de la ventana principal (Ctrl+Q, desktop.dart);
//  - el panel que se abre a la derecha del reproductor grande (botón "Cola",
//    now_playing.dart). Antes ahí se abría la hoja blanca del celular, que en
//    PC tapaba media pantalla y desentonaba con el fondo oscuro.
//
// Qué muestra:
//  - encabezado "Cola" con la cantidad de canciones y los botones
//    guardar como lista / limpiar / cerrar;
//  - "Sonando ahora": la canción actual destacada, con las barritas animadas;
//  - "A continuación" (con el tiempo que falta): filas numeradas con duración. Al pasar el mouse el
//    número se cambia por la agarradera para reordenar y la duración por una
//    X para quitarla. Un clic la hace sonar.
//
// En el celular se sigue usando la hoja inferior (showQueueSheet en
// now_playing.dart), pensada para el dedo: deslizar para quitar y arrastrar
// desde la agarradera.
import 'package:flutter/material.dart';

import '../i18n.dart';
import '../core.dart';
import '../models/track.dart';
import 'actions.dart';
import 'theme.dart';
import 'widgets.dart';
import 'esquinas.dart';

class QueueView extends StatelessWidget {
  QueueView({super.key, required this.onClose, String? closeTooltip}) : closeTooltip = closeTooltip ?? tr('Cerrar');
  final VoidCallback onClose;
  final String closeTooltip;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ValueListenableBuilder<int>(
      valueListenable: audio.changes,
      builder: (context, _, __) {
        final q = audio.queueTracks;
        final idx = audio.index;
        final cur = audio.current;
        final next = idx >= 0 && idx + 1 < q.length ? q.sublist(idx + 1) : const <Track>[];
        final leftMs = next.fold<int>(0, (s, t) => s + (t.durationMs ?? 0));
        final sub = cur == null ? tr('Vacía') : '${q.length} ${q.length == 1 ? tr('canción') : tr('canciones')}';
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // ── Encabezado
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 10, 10),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Cola'),
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: p.strong)),
                  const SizedBox(height: 2),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.muted)),
                ]),
              ),
              if (audio.shuffleOn)
                Container(
                  margin: const EdgeInsets.only(right: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.shuffle_rounded, size: 13, color: p.accentInk),
                    const SizedBox(width: 4),
                    Text(tr('Aleatorio'),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.accentInk)),
                  ]),
                ),
              IconButton(
                tooltip: tr('Guardar la cola como lista'),
                icon: Icon(Icons.playlist_add_rounded, size: 21, color: p.muted),
                onPressed: q.isEmpty
                    ? null
                    : () async {
                        final name = await askName(context, title: tr('Guardar la cola como lista'), action: tr('Guardar'));
                        if (name != null) {
                          userData.createPlaylist(name, [for (final t in q) t.path]);
                          if (context.mounted) toast(context, trf('Lista “{0}” creada', [name]), icon: Icons.playlist_add_check_rounded);
                        }
                      },
              ),
              IconButton(
                tooltip: tr('Limpiar la cola (deja solo lo que suena)'),
                icon: Icon(Icons.clear_all_rounded, size: 21, color: p.muted),
                onPressed: next.isEmpty ? null : audio.clearQueue,
              ),
              IconButton(
                tooltip: closeTooltip,
                icon: Icon(Icons.close_rounded, size: 21, color: p.muted),
                onPressed: onClose,
              ),
            ]),
          ),
          if (cur == null)
            Expanded(
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.queue_music_rounded, size: 34, color: p.faint),
                  const SizedBox(height: 8),
                  Text(tr('No hay nada en la cola'), style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
                ]),
              ),
            )
          else ...[
            // ── Sonando ahora
            _Label(tr('SONANDO AHORA'), p),
            _NowCard(track: cur),
            // ── A continuación
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 6),
              child: Row(children: [
                Text(tr('A CONTINUACIÓN'), style: labelStyle(p)),
                const SizedBox(width: 8),
                if (next.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0)),
                    child: Text('${next.length}',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: p.muted)),
                  ),
                const Spacer(),
                // Cuánto falta para que se termine la cola.
                if (leftMs > 0)
                  Text(_human(leftMs),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: p.faint)),
              ]),
            ),
            Expanded(
              child: next.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
                      child: Text(
                        tr('No hay más canciones después de esta.\nUsá “Agregar a la cola” o “Reproducir a continuación” desde cualquier canción.'),
                        style: TextStyle(fontSize: 12.5, height: 1.45, color: p.faint, fontWeight: FontWeight.w500),
                      ),
                    )
                  : ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(0, 0, 0, 18),
                      buildDefaultDragHandles: false,
                      itemCount: next.length,
                      // onReorderItem da el destino YA corregido; moveInQueue usa el índice
                      // "antes de quitar" (por eso el +1 cuando baja).
                      onReorderItem: (a, b) => audio.moveInQueue(idx + 1 + a, idx + 1 + (b >= a ? b + 1 : b)),
                      proxyDecorator: (child, _, __) => Material(
                        color: p.cardHover,
                        elevation: 10,
                        shadowColor: Colors.black54,
                        borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
                        child: child,
                      ),
                      itemBuilder: (_, i) => _NextRow(
                        key: ValueKey('${next[i].path}#${idx + 1 + i}'),
                        track: next[i],
                        number: i + 1,
                        queueIndex: idx + 1 + i,
                        dragIndex: i,
                      ),
                    ),
            ),
          ],
        ]);
      },
    );
  }

  static String _human(int ms) {
    final m = (ms / 60000).round();
    if (m < 60) return trf('{0} min', [m]);
    return trf('{0} h {1} min', [m ~/ 60, (m % 60).toString().padLeft(2, '0')]);
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, this.p);
  final String text;
  final Palette p;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(22, 4, 22, 8), child: Text(text, style: labelStyle(p)));
}

/// Canción que suena: tarjeta destacada con el color de acento.
class _NowCard extends StatelessWidget {
  const _NowCard({required this.track});
  final Track track;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.accentSoft,
        borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0),
        border: Border.all(color: p.accentInk.withValues(alpha: 0.22)),
      ),
      child: Row(children: [
        CoverArt(path: track.coverPath, seed: track.coverSeed, size: 52, radius: 10),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            MarqueeText(track.title,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: p.accentInk)),
            const SizedBox(height: 3),
            Text(track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
          ]),
        ),
        const SizedBox(width: 8),
        StreamBuilder<bool>(
          stream: audio.player.stream.playing,
          initialData: audio.isPlaying,
          builder: (_, s) => PlayingBars(playing: s.data ?? false),
        ),
        const SizedBox(width: 6),
      ]),
    );
  }
}

/// Fila de lo que sigue: número / agarradera, carátula, título, duración / quitar.
class _NextRow extends StatefulWidget {
  const _NextRow(
      {super.key, required this.track, required this.number, required this.queueIndex, required this.dragIndex});
  final Track track;
  final int number;
  final int queueIndex;
  final int dragIndex;
  @override
  State<_NextRow> createState() => _NextRowState();
}

class _NextRowState extends State<_NextRow> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final t = widget.track;
    final dur = t.durationMs == null ? '' : fmtDuration(Duration(milliseconds: t.durationMs!));
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => audio.jumpTo(widget.queueIndex),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 56,
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
          padding: const EdgeInsets.only(left: 4, right: 6),
          decoration: BoxDecoration(
            color: _h ? p.chip : Colors.transparent,
            borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
          ),
          child: Row(children: [
            // Número; con el mouse encima, la agarradera para reordenar.
            SizedBox(
              width: 30,
              child: _h
                  ? ReorderableDragStartListener(
                      index: widget.dragIndex,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: Tooltip(
                          message: tr('Arrastrá para cambiar el orden'),
                          child: Icon(Icons.drag_indicator_rounded, size: 18, color: p.muted),
                        ),
                      ),
                    )
                  : Text('${widget.number}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: p.faint,
                          fontFeatures: const [FontFeature.tabularFigures()])),
            ),
            const SizedBox(width: 6),
            CoverArt(path: t.coverPath, seed: t.coverSeed, size: 40, radius: 8),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MarqueeText(t.title,
                      active: _h,
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: p.strong)),
                  const SizedBox(height: 2),
                  Text(t.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w500)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 40,
              child: _h
                  ? IconButton(
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      tooltip: tr('Quitar de la cola'),
                      icon: Icon(Icons.close_rounded, color: p.muted),
                      onPressed: () => audio.removeFromQueue(widget.queueIndex),
                    )
                  : Text(dur,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontSize: 12,
                          color: p.faint,
                          fontWeight: FontWeight.w500,
                          fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ]),
        ),
      ),
    );
  }
}
