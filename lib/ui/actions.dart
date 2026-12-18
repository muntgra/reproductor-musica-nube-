// ACCIONES COMPARTIDAS (PC y celular)
//
// Cada acción se muestra como ventana centrada en la PC y como panel desde
// abajo en el celular, con la misma estética:
//   addToPlaylist()  → elegir lista (o crear una nueva) y agregar canciones
//   askName()        → pedir un nombre (nueva lista / renombrar)
//   confirm()        → confirmar algo que no se puede deshacer
//   showEqualizer()  → ecualizador, normalización y velocidad
//   FavButton / HeartIcon → corazón de favoritas con su animación
//   openLink() / LinkButton → abre el enlace (URL) de la canción
//   LyricsView       → letra (seleccionable) con la línea actual resaltada
//   revealInFolder() → (PC) abre el Explorador con el archivo marcado
//   pickSongsFor() / createListAndFill() → llenar una lista con un buscador

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../i18n.dart';
import '../core.dart';
import '../models/track.dart';
import '../services/audio_fx.dart';
import '../services/lyrics.dart';
import '../services/system_extras.dart';
import 'theme.dart';
import 'widgets.dart';
import '../services/pc_link.dart';
import 'esquinas.dart';

bool isDesktopLayout(BuildContext context) =>
    (Platform.isWindows || Platform.isLinux || Platform.isMacOS) && MediaQuery.sizeOf(context).width >= 860;

// ── AVISOS ─────────────────────────────────────────────────────────────────
// Reemplazan a la barra negra de abajo de todo (SnackBar), que se veía como
// una franja gris de lado a lado y tapaba los controles. Ahora es una cápsula
// chica, centrada ARRIBA de la ventana (lejos de los botones que se están
// usando), con un ícono de color de acento; entra con un fundido, dura 1,6 s
// y se va sola. No se puede tocar (no roba clics) y uno nuevo reemplaza al
// anterior. Igual en PC y en celular.
// Regla: si el propio botón puede mostrar el resultado (corazón, copiar
// letra), se usa eso y NO un aviso.

OverlayEntry? _aviso;

/// Muestra un aviso breve. [icon] cambia el símbolo (por defecto, tilde).
void toast(BuildContext context, String msg, {IconData icon = Icons.check_rounded}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _aviso?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Aviso(
      message: msg,
      icon: icon,
      onDone: () {
        if (identical(_aviso, entry)) _aviso = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _aviso = entry;
  overlay.insert(entry);
}

class _Aviso extends StatefulWidget {
  const _Aviso({required this.message, required this.icon, required this.onDone});
  final String message;
  final IconData icon;
  final VoidCallback onDone;
  @override
  State<_Aviso> createState() => _AvisoState();
}

class _AvisoState extends State<_Aviso> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 220), reverseDuration: const Duration(milliseconds: 260));
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _c.forward();
    _t = Timer(const Duration(milliseconds: 1600), () async {
      if (!mounted) return;
      await _c.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = themeCtl.palette;
    final top = MediaQuery.paddingOf(context).top + 16;
    final a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: IgnorePointer(
        child: Center(
          child: FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, -0.4), end: Offset.zero).animate(a),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Material(
                  type: MaterialType.transparency,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 8, 18, 8),
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
                      border: Border.all(color: p.lineStrong),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withValues(alpha: p.dark ? 0.45 : 0.14),
                            blurRadius: 24,
                            offset: const Offset(0, 8)),
                      ],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(color: p.accentSoft, shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle)),
                        child: Icon(widget.icon, size: 16, color: p.accentInk),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(widget.message,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontFamily: 'Inter', fontSize: 13.5, fontWeight: FontWeight.w600, color: p.strong)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón "copiar" que confirma en el lugar: el ícono pasa a una tilde con
/// "Copiada" durante 1,6 s (sin avisos aparte).
class CopyButton extends StatefulWidget {
  CopyButton({super.key, required this.text, String? tooltip, String? done})
      : tooltip = tooltip ?? tr('Copiar'),
        done = done ?? tr('Copiada');
  final String text;
  final String tooltip;
  final String done;
  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  bool _ok = false;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    setState(() => _ok = true);
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _ok = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Tooltip(
      message: _ok ? widget.done : widget.tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
        onTap: _copy,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(horizontal: _ok ? 12 : 9, vertical: 8),
          decoration: BoxDecoration(
            color: _ok ? p.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: a, child: c)),
            child: _ok
                ? Row(key: const ValueKey('ok'), mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_rounded, size: 18, color: p.accentInk),
                    const SizedBox(width: 6),
                    Text(widget.done,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.accentInk)),
                  ])
                : Icon(Icons.copy_rounded, key: const ValueKey('copy'), size: 19, color: p.muted),
          ),
        ),
      ),
    );
  }
}

/// Ventana (PC) o panel inferior (celular) con el mismo contenido.
Future<T?> showPanel<T>(BuildContext context, {required Widget Function(BuildContext) builder, double maxWidth = 520}) {
  final p = themeCtl.palette;
  if (isDesktopLayout(context)) {
    return showSmoothDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (20) : 0), side: BorderSide(color: p.lineStrong)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: MediaQuery.sizeOf(ctx).height * 0.86),
          child: Padding(padding: const EdgeInsets.fromLTRB(24, 22, 24, 18), child: builder(ctx)),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.88),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: builder(ctx),
        ),
      ),
    ),
  );
}

Widget panelTitle(Palette p, String label, String title) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: labelStyle(p)),
        const SizedBox(height: 4),
        MarqueeText(title,
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: p.strong)),
        const SizedBox(height: 14),
      ],
    );

// ── NOMBRE / CONFIRMAR ───────────────────────────────────────────────────────

Future<String?> askName(BuildContext context, {required String title, String initial = '', String? action}) {
  final act = action ?? tr('Guardar');
  final ctl = TextEditingController(text: initial);
  return showPanel<String>(
    context,
    maxWidth: 440,
    builder: (ctx) {
      final p = pal(ctx);
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        panelTitle(p, tr('LISTAS'), title),
        TextField(
          controller: ctl,
          autofocus: true,
          style: TextStyle(fontSize: 16, color: p.text, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: tr('Nombre de la lista'),
            filled: true,
            fillColor: p.input,
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), borderSide: BorderSide(color: p.lineStrong)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), borderSide: BorderSide(color: Palette.accent, width: 1.5)),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim().isEmpty ? null : v.trim()),
        ),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancelar'), style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
          PrimaryButton(
            icon: Icons.check_rounded,
            label: act,
            onTap: () => Navigator.pop(ctx, ctl.text.trim().isEmpty ? null : ctl.text.trim()),
          ),
        ]),
      ]);
    },
  );
}

Future<bool> confirm(BuildContext context, {required String title, required String message, String? action}) async {
  final act = action ?? tr('Borrar');
  final r = await showPanel<bool>(
    context,
    maxWidth: 440,
    builder: (ctx) {
      final p = pal(ctx);
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        panelTitle(p, tr('CONFIRMAR'), title),
        Text(message, style: TextStyle(color: p.text, fontWeight: FontWeight.w500, height: 1.45)),
        const SizedBox(height: 18),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancelar'), style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(act, style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      ]);
    },
  );
  return r == true;
}

// ── BORRAR UNA CANCIÓN DEL DISPOSITIVO ─────────────────────────────────────
//
// Pide confirmación; después borra el ARCHIVO (en PC va a la papelera, se
// puede recuperar; en Android, si hace falta, el sistema muestra además su
// propia ventana de permiso). Si estaba en la cola, sale de ella (si sonaba,
// pasa a la siguiente) y desaparece de la biblioteca al instante.

Future<void> deleteTrackFromDevice(BuildContext context, Track t) async {
  // (música de la PC: los archivos son de la PC y se manejan desde ahí)
  if (conexionPc.usando) {
    toast(context, tr('Las canciones de la PC se borran desde la PC'), icon: Icons.desktop_windows_outlined);
    return;
  }
  final ok = await confirm(
    context,
    title: trf('¿Borrar “{0}”?', [t.title]),
    message: Platform.isWindows
        ? trf('El archivo se manda a la Papelera de reciclaje de Windows (desde ahí se puede recuperar).\n\n{0}', [t.path])
        : Platform.isMacOS
            ? trf('El archivo se manda a la Papelera del Mac (desde ahí se puede recuperar).\n\n{0}', [t.path])
            : trf('Se borra el archivo del teléfono. No se puede deshacer.\n\n{0}', [t.path]),
    action: tr('Borrar archivo'),
  );
  if (!ok || !context.mounted) return;
  final done = await SystemExtras.deleteAudio(t.path);
  if (!context.mounted) return;
  if (done) {
    await audio.dropTrack(t.path);
    library.forget(t.path);
    if (context.mounted) toast(context, tr('Canción borrada'), icon: Icons.delete_outline_rounded);
  } else {
    toast(context, tr('No se pudo borrar el archivo'), icon: Icons.error_outline_rounded);
  }
}

/// Borra VARIOS archivos del dispositivo (p. ej. "Borrar todos" en Audios).
/// Una sola confirmación nuestra; en Android, si hace falta, una sola ventana
/// del sistema para todos. Lo borrado sale de la cola y de la biblioteca.
Future<void> deleteManyFromDevice(BuildContext context, List<Track> list, {required String what}) async {
  // (música de la PC: los archivos son de la PC y se manejan desde ahí)
  if (conexionPc.usando) {
    toast(context, tr('Las canciones de la PC se borran desde la PC'), icon: Icons.desktop_windows_outlined);
    return;
  }
  if (list.isEmpty) return;
  final ok = await confirm(
    context,
    title: trf('¿Borrar {0}?', [what]),
    message: Platform.isWindows
        ? tr('Los archivos se mandan a la Papelera de reciclaje de Windows (desde ahí se pueden recuperar).')
        : Platform.isMacOS
            ? tr('Los archivos se mandan a la Papelera del Mac (desde ahí se pueden recuperar).')
            : tr('Se borran los archivos del teléfono. No se puede deshacer.'),
    action: tr('Borrar todos'),
  );
  if (!ok || !context.mounted) return;
  final gone = await SystemExtras.deleteAudios([for (final t in list) t.path]);
  for (final p in gone) {
    await audio.dropTrack(p);
  }
  library.forgetMany(gone);
  if (!context.mounted) return;
  if (gone.length == list.length) {
    toast(context, trf('{0} archivos borrados', [gone.length]), icon: Icons.delete_outline_rounded);
  } else {
    toast(context, trf('Se borraron {0} de {1} archivos', [gone.length, list.length]), icon: Icons.error_outline_rounded);
  }
}

// ── AGREGAR A LISTA ──────────────────────────────────────────────────────────

Future<void> addToPlaylist(BuildContext context, List<Track> tracks) async {
  if (tracks.isEmpty) return;
  final paths = [for (final t in tracks) t.path];
  final id = await showPanel<String>(
    context,
    maxWidth: 460,
    builder: (ctx) {
      final p = pal(ctx);
      final lists = userData.playlists;
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        panelTitle(p, tr('AGREGAR A UNA LISTA'),
            tracks.length == 1 ? tracks.first.title : trf('{0} canciones', [tracks.length])),
        _ListOption(
          icon: Icons.add_rounded,
          title: tr('Nueva lista…'),
          subtitle: trf('Crear una lista con {0}', [tracks.length == 1 ? tr('esta canción') : tr('estas canciones')]),
          accent: true,
          onTap: () => Navigator.pop(ctx, '__new__'),
        ),
        if (lists.isNotEmpty) Divider(color: p.line, height: 16),
        Flexible(
          child: ListView(shrinkWrap: true, children: [
            for (final l in lists)
              _ListOption(
                icon: Icons.queue_music_rounded,
                title: l.name,
                subtitle: '${l.paths.length} ${l.paths.length == 1 ? tr('canción') : tr('canciones')}',
                onTap: () => Navigator.pop(ctx, l.id),
              ),
          ]),
        ),
      ]);
    },
  );
  if (id == null || !context.mounted) return;
  if (id == '__new__') {
    final name = await askName(context, title: tr('Nueva lista'), action: tr('Crear'));
    if (name == null) return;
    userData.createPlaylist(name, paths);
    if (context.mounted) toast(context, trf('Lista “{0}” creada', [name]));
    return;
  }
  final n = userData.addToPlaylist(id, paths);
  final name = userData.playlist(id)?.name ?? '';
  if (context.mounted) {
    toast(context, n == 0 ? trf('Ya estaba en “{0}”', [name]) : trf('Agregada{0} a “{1}”', [n == 1 ? '' : 's', name]),
        icon: Icons.playlist_add_check_rounded);
  }
}

class _ListOption extends StatelessWidget {
  const _ListOption(
      {required this.icon, required this.title, required this.subtitle, required this.onTap, this.accent = false});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool accent;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return InkWell(
      borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
                color: accent ? Palette.accent : p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0)),
            child: Icon(icon, color: accent ? p.onAccent : p.accentInk),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: p.strong)),
              Text(subtitle, style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ── FAVORITAS ────────────────────────────────────────────────────────────────

class FavButton extends StatelessWidget {
  const FavButton({super.key, required this.track, this.size = 22, this.showWhenOff = true});
  final Track? track;
  final double size;
  final bool showWhenOff;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: userData,
      builder: (context, _) {
        final p = pal(context);
        final t = track;
        final on = t != null && userData.isFav(t.path);
        if (!on && !showWhenOff) return SizedBox(width: size + 16);
        return IconButton(
          iconSize: size,
          tooltip: on ? tr('Quitar de favoritas') : tr('Agregar a favoritas'),
          // Sin cartel abajo: la respuesta es la animación del propio corazón.
          onPressed: t == null ? null : () => userData.toggleFav(t.path),
          // Clave por canción: al cambiar de tema que suena no se anima, sólo al tocarlo.
          icon: HeartIcon(key: ValueKey(t?.path), on: on, size: size, onColor: Palette.accent, offColor: p.muted),
        );
      },
    );
  }
}

/// Corazón animado de favoritas:
///  · al MARCAR: el corazón lleno crece desde el centro con un rebote y sale
///    un anillo que se expande y se desvanece (como un "latido");
///  · al DESMARCAR: el corazón lleno se encoge y se apaga mientras reaparece
///    el contorno.
class HeartIcon extends StatefulWidget {
  const HeartIcon({super.key, required this.on, required this.size, required this.onColor, required this.offColor});
  final bool on;
  final double size;
  final Color onColor, offColor;
  @override
  State<HeartIcon> createState() => _HeartIconState();
}

class _HeartIconState extends State<HeartIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))
    ..value = 1;

  @override
  void didUpdateWidget(covariant HeartIcon old) {
    super.didUpdateWidget(old);
    if (old.on != widget.on) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox.square(
      dimension: s,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          if (widget.on) {
            final pop = Curves.elasticOut.transform(t);
            final ring = Curves.easeOut.transform(t);
            return Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
              if (t < 1)
                Container(
                  width: s * (0.6 + 1.1 * ring),
                  height: s * (0.6 + 1.1 * ring),
                  decoration: BoxDecoration(
                    shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle),
                    border: Border.all(color: widget.onColor.withValues(alpha: 0.55 * (1 - ring)), width: 2),
                  ),
                ),
              Transform.scale(scale: 0.2 + 0.8 * pop, child: Icon(Icons.favorite_rounded, size: s, color: widget.onColor)),
            ]);
          }
          final k = Curves.easeIn.transform(t);
          return Stack(alignment: Alignment.center, children: [
            Opacity(opacity: k, child: Icon(Icons.favorite_border_rounded, size: s, color: widget.offColor)),
            if (t < 1)
              Opacity(
                opacity: 1 - k,
                child: Transform.scale(scale: 1 - 0.6 * k, child: Icon(Icons.favorite_rounded, size: s, color: widget.onColor)),
              ),
          ]);
        },
      ),
    );
  }
}

// ── ECUALIZADOR ──────────────────────────────────────────────────────────────

Future<void> showEqualizer(BuildContext context) => showPanel(context, maxWidth: 680, builder: (_) => const _EqPanel());

class _EqPanel extends StatelessWidget {
  const _EqPanel();
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: audioFx,
      builder: (context, _) {
        final p = pal(context);
        final fx = audioFx;
        final desktop = isDesktopLayout(context);
        Widget chip(String name) {
          final sel = fx.eqOn && fx.preset == name;
          return ChoiceChip(
            // [name] es la clave guardada (en español); se muestra traducida.
            label: Text(tr(name)),
            selected: sel,
            showCheckmark: false,
            selectedColor: Palette.accent,
            backgroundColor: p.chip,
            side: BorderSide(color: sel ? Palette.accent : p.lineStrong),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0)),
            labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: sel ? p.onAccent : p.text),
            onSelected: (_) => fx.applyPreset(name),
          );
        }

        return SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: panelTitle(p, tr('SONIDO'), tr('Ecualizador'))),
              Switch(
                value: fx.eqOn,
                onChanged: fx.setEq,
                activeThumbColor: p.onAccent,
                activeTrackColor: Palette.accent,
              ),
            ]),
            if (fx.engineOk == false)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0)),
                child: Text(tr('El motor de audio de este equipo no aceptó el ecualizador. El resto del sonido funciona igual.'),
                    style: TextStyle(fontSize: 12.5, color: p.text, fontWeight: FontWeight.w600)),
              ),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final name in eqPresets.keys) chip(name),
              if (fx.preset == 'Personalizado') chip('Personalizado'),
            ]),
            const SizedBox(height: 12),
            Opacity(
              opacity: fx.eqOn ? 1 : 0.45,
              child: SizedBox(
                height: desktop ? 220 : 200,
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var i = 0; i < eqBands.length; i++)
                    Expanded(
                      child: Column(children: [
                        Text('${fx.gains[i] > 0 ? '+' : ''}${fx.gains[i].round()}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: p.accentInk)),
                        Expanded(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 4,
                                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                              ),
                              child: Slider(
                                value: fx.gains[i],
                                min: -12,
                                max: 12,
                                divisions: 24,
                                onChanged: (v) => fx.setBand(i, v),
                              ),
                            ),
                          ),
                        ),
                        Text(eqBandLabel(eqBands[i]),
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: p.muted)),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            _SliderRow(
              palette: p,
              label: tr('Preamplificador'),
              value: fx.preamp,
              min: -12,
              max: 6,
              divisions: 36,
              text: '${fx.preamp >= 0 ? '+' : ''}${fx.preamp.toStringAsFixed(1)} dB',
              onChanged: fx.setPreamp,
            ),
            const SizedBox(height: 14),
            Text(tr('NORMALIZAR VOLUMEN'), style: labelStyle(p)),
            const SizedBox(height: 4),
            Text(tr('Iguala el volumen entre canciones que vienen más fuertes o más bajas (usa las etiquetas ReplayGain).'),
                style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final (v, l) in [('no', tr('Desactivado')), ('track', tr('Por canción')), ('album', tr('Por disco'))])
                ChoiceChip(
                  label: Text(l),
                  selected: fx.replayGain == v,
                  showCheckmark: false,
                  selectedColor: p.primary,
                  backgroundColor: p.chip,
                  side: BorderSide(color: fx.replayGain == v ? p.primary : p.lineStrong),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0)),
                  labelStyle: TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 12.5, color: fx.replayGain == v ? p.onPrimary : p.text),
                  onSelected: (_) => fx.setReplayGain(v),
                ),
            ]),
            const SizedBox(height: 14),
            _SliderRow(
              palette: p,
              label: tr('Velocidad'),
              value: fx.speed,
              min: 0.5,
              max: 2.0,
              divisions: 30,
              text: '${fx.speed.toStringAsFixed(2)}×',
              onChanged: fx.setSpeed,
            ),
            // Atajos de velocidad. "Volver a la original (1×)" está SIEMPRE a
            // la vista (antes sólo aparecía un "Normal" chiquito al costado).
            Padding(
              padding: EdgeInsets.only(left: isDesktopLayout(context) ? 118 : 0, top: 2),
              child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                _SpeedChip(
                  palette: p,
                  label: tr('Volver a la original (1×)'),
                  icon: Icons.restart_alt_rounded,
                  selected: fx.speed == 1.0,
                  onTap: () => fx.setSpeed(1.0),
                ),
                for (final v in const [0.75, 1.25, 1.5])
                  _SpeedChip(
                    palette: p,
                    label: '${v.toString().replaceAll('.', ',')}×',
                    selected: (fx.speed - v).abs() < 0.001,
                    onTap: () => fx.setSpeed(v),
                  ),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

/// Botón de velocidad prefijada (el elegido queda resaltado).
class _SpeedChip extends StatelessWidget {
  const _SpeedChip(
      {required this.palette, required this.label, required this.selected, required this.onTap, this.icon});
  final Palette palette;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
        onTap: selected ? null : onTap,
        child: AnimatedContainer(
          duration: kAnimFast,
          curve: kAnimCurve,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? p.accentSoft : p.chip,
            borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
            border: Border.all(color: selected ? p.accentInk.withValues(alpha: 0.45) : p.lineStrong),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: selected ? p.accentInk : p.text),
              const SizedBox(width: 5),
            ],
            Text(label,
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: selected ? p.accentInk : p.text)),
          ]),
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.palette,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.text,
    required this.onChanged,
  });
  final Palette palette;
  final String label;
  final double value, min, max;
  final int divisions;
  final String text;
  final ValueChanged<double> onChanged;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Row(children: [
      SizedBox(width: 118, child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: p.text))),
      Expanded(child: Slider(value: value.clamp(min, max), min: min, max: max, divisions: divisions, onChanged: onChanged)),
      SizedBox(
          width: 70,
          child: Text(text,
              textAlign: TextAlign.right,
              style: TextStyle(fontWeight: FontWeight.w800, color: p.accentInk, fontSize: 12.5))),
    ]);
  }
}

// ── ENLACE DE LA CANCIÓN ────────────────────────────────────────────────────

/// Abre el enlace de la canción (campo URL de las etiquetas o el link que
/// estaba al principio de la letra) en el navegador o en la app de YouTube.
Future<void> openLink(BuildContext context, String url) async {
  var ok = false;
  // Seguridad: sólo enlaces web (http/https). Un archivo con una "URL" rara
  // (file:, intent:, javascript:, programas locales) nunca se abre.
  final uri = Uri.tryParse(url.trim());
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty) {
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }
  if (!ok && context.mounted) toast(context, tr('No se pudo abrir el enlace'), icon: Icons.link_off_rounded);
}

bool _isYoutube(String url) => RegExp(r'(youtube\.com|youtu\.be)', caseSensitive: false).hasMatch(url);

/// Botón del enlace: "Ver en YouTube" o "Abrir enlace (sitio)".
class LinkButton extends StatelessWidget {
  const LinkButton({super.key, required this.url, this.compact = false});
  final String url;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final yt = _isYoutube(url);
    final host = Uri.tryParse(url)?.host.replaceFirst('www.', '') ?? '';
    final label = yt ? tr('Ver en YouTube') : trf('Abrir enlace{0}', [host.isEmpty ? '' : ' ($host)']);
    return Tooltip(
      message: url,
      waitDuration: const Duration(milliseconds: 500),
      child: Material(
        color: p.accentSoft,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0)),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
          onTap: () => openLink(context, url),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: compact ? 6 : 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(yt ? Icons.smart_display_rounded : Icons.open_in_new_rounded, size: compact ? 16 : 18, color: p.accentInk),
              const SizedBox(width: 7),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: compact ? 12.5 : 13.5, fontWeight: FontWeight.w700, color: p.accentInk)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ── LETRAS ───────────────────────────────────────────────────────────────────

class LyricsView extends StatefulWidget {
  const LyricsView({super.key, required this.track, this.big = false});
  final Track track;
  final bool big;
  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  late Future<Lyrics?> _f = loadLyrics(widget.track.path, stamp: widget.track.modified);
  final _scroll = ScrollController();
  List<GlobalKey> _keys = [];
  int _last = -2;
  Lyrics? _lineFor;
  Stream<int>? _lineStream;

  @override
  void didUpdateWidget(covariant LyricsView old) {
    super.didUpdateWidget(old);
    if (old.track.path != widget.track.path) {
      _f = loadLyrics(widget.track.path, stamp: widget.track.modified);
      _last = -2;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// [alignment]: dónde queda el renglón seguido (0 = arriba). Por partes va
  /// más arriba, así la parte entera entra a la vista.
  void _follow(int i, {double alignment = 0.4}) {
    if (i == _last || i < 0 || i >= _keys.length) return;
    _last = i;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[i].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx,
            alignment: alignment, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final fs = widget.big ? 24.0 : 19.0;
    return FutureBuilder<Lyrics?>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Center(child: CircularProgressIndicator(color: Palette.accent, strokeWidth: 2.5));
        }
        final ly = snap.data;
        final link = widget.track.url ?? ly?.url;
        if (ly == null || ly.instrumental) {
          // Sin letra. Si la canción no tiene voces (la letra dice
          // "Instrumental", o el título / álbum / género lo indican), NO se
          // avisa que falta la letra: sólo una marca tranquila. Si tiene
          // voces, un aviso corto (sin instrucciones largas).
          final tr0 = widget.track;
          final inst = ly?.instrumental == true || looksInstrumental(title: tr0.title, album: tr0.album, genre: tr0.genre);
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(inst ? Icons.graphic_eq_rounded : Icons.lyrics_outlined, size: 34, color: p.faint),
                const SizedBox(height: 10),
                Text(inst ? tr('Instrumental') : tr('Sin letra todavía'),
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: p.muted)),
                if (!inst) ...[
                  const SizedBox(height: 4),
                  Text(tr('Pegala en las etiquetas del archivo (por ejemplo con Tag Scanner) o en un .lrc al lado. Si no tiene voces, escribí «Instrumental» como letra.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.faint, fontWeight: FontWeight.w500, fontSize: 12.5, height: 1.4)),
                ],
                if (link != null) ...[const SizedBox(height: 16), LinkButton(url: link)],
              ]),
            ),
          );
        }
        // Barra de arriba: enlace (si hay) y "Copiar letra".
        final full = ly.lines.map((l) => l.text).join('\n');
        final tools = Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Row(children: [
            if (link != null) Flexible(child: LinkButton(url: link, compact: true)),
            const Spacer(),
            CopyButton(text: full, tooltip: tr('Copiar toda la letra')),
          ]),
        );
        if (!ly.synced) {
          // Se puede seleccionar con el mouse (o manteniendo apretado en el
          // celular) y copiar una parte.
          return Column(children: [
            tools,
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                child: SelectableText(full,
                    style: TextStyle(fontSize: fs * 0.8, height: 1.6, fontWeight: FontWeight.w600, color: p.text)),
              ),
            ),
          ]);
        }
        if (_keys.length != ly.lines.length) _keys = List.generate(ly.lines.length, (_) => GlobalKey());
        if (ly.sections) return Column(children: [tools, Expanded(child: _sectionsView(ly, fs, p))]);
        // Sólo se redibuja cuando cambia el RENGLÓN que suena (antes, con cada
        // aviso de posición: decenas de veces por segundo).
        if (!identical(_lineFor, ly)) {
          _lineFor = ly;
          _lineStream = audio.uiPosition.map(ly.indexAt).distinct();
        }
        return StreamBuilder<int>(
          stream: _lineStream,
          initialData: ly.indexAt(audio.player.state.position),
          builder: (context, cs) {
            final cur = cs.data ?? -1;
            _follow(cur);
            return Column(children: [
              tools,
              Expanded(
                // SelectionArea: con el mouse se puede marcar y copiar la letra
                // (un clic simple en una línea sigue saltando a ese momento).
                child: SelectionArea(
                  child: ShaderMask(
              shaderCallback: (r) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
                stops: [0, 0.12, 0.85, 1],
              ).createShader(r),
              blendMode: BlendMode.dstIn,
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(vertical: 120, horizontal: 20),
                itemCount: ly.lines.length,
                itemBuilder: (context, i) {
                  final l = ly.lines[i];
                  final active = i == cur;
                  final past = i < cur;
                  return GestureDetector(
                    key: _keys[i],
                    onTap: () => audio.seek(l.time!),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 250),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: active ? fs * 1.08 : fs,
                          height: 1.35,
                          fontWeight: FontWeight.w800,
                          color: active ? p.accentInk : (past ? p.muted : p.faint),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(l.text.isEmpty ? '♪' : l.text),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
                ),
              ),
            ]);
          },
        );
      },
    );
  }

  /// Letra POR PARTES (marcas "(1.2.52)" de Tag Scanner): la parte que suena
  /// se resalta entera, con su tiempo y una barrita de avance; cada parte
  /// muestra su tiempo, y tocar el tiempo o cualquier renglón salta a esa
  /// parte. La vista sigue sola a la parte que suena.
  Widget _sectionsView(Lyrics ly, double fs, Palette p) {
    if (!identical(_lineFor, ly)) {
      _lineFor = ly;
      _lineStream = audio.uiPosition.map(ly.indexAt).distinct();
    }
    return StreamBuilder<int>(
      stream: _lineStream,
      initialData: ly.indexAt(audio.player.state.position),
      builder: (context, cs) {
        final cur = cs.data ?? -1;
        final active = cur < 0 ? null : ly.lines[cur].time;
        // se sigue al PRIMER renglón de la parte que suena
        var head = cur;
        while (head > 0 && !ly.lines[head].head) {
          head--;
        }
        _follow(head, alignment: 0.12);
        return SelectionArea(
          child: ShaderMask(
            shaderCallback: (r) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
              stops: [0, 0.06, 0.9, 1],
            ).createShader(r),
            blendMode: BlendMode.dstIn,
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 140),
              itemCount: ly.lines.length,
              itemBuilder: (context, i) {
                final l = ly.lines[i];
                final on = active != null && l.time == active;
                final past = active != null && l.time! < active;
                final line = l.text.isEmpty
                    ? const SizedBox(height: 12)
                    : GestureDetector(
                        onTap: () => audio.seek(l.time!),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 260),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: fs * 0.86,
                              height: 1.45,
                              fontWeight: on ? FontWeight.w800 : FontWeight.w700,
                              color: on ? p.accentInk : (past ? p.faint : p.muted),
                            ),
                            child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(l.text)),
                          ),
                        ),
                      );
                return KeyedSubtree(
                  key: _keys[i],
                  child: l.head
                      ? Padding(
                          padding: EdgeInsets.only(top: i == 0 ? 0 : 18),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _SectionTime(lyrics: ly, start: l.time!, active: on),
                            const SizedBox(height: 6),
                            line,
                          ]),
                        )
                      : line,
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Tiempo de una parte de la letra ("1:02"): tocarlo salta ahí. En la parte
/// que suena se rellena de a poco hasta la parte siguiente.
class _SectionTime extends StatelessWidget {
  const _SectionTime({required this.lyrics, required this.start, required this.active});
  final Lyrics lyrics;
  final Duration start;
  final bool active;

  static String _fmt(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final end = lyrics.nextSection(start) ?? audio.player.state.duration;
    Widget chip(double k) => Material(
          color: active ? p.accentSoft : p.chip,
          shape: (kRedondeo ? const StadiumBorder() : const RoundedRectangleBorder()),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => audio.seek(start),
            child: Stack(children: [
              // avance dentro de la parte que suena
              if (active)
                Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: k,
                    child: ColoredBox(color: Palette.accent.withValues(alpha: 0.22)),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 4, 11, 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(active ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded,
                      size: 14, color: active ? p.accentInk : p.muted),
                  const SizedBox(width: 4),
                  Text(_fmt(start),
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: active ? p.accentInk : p.muted,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
              ),
            ]),
          ),
        );
    final tip = tr('Ir a esta parte');
    if (!active || end <= start) return Tooltip(message: tip, child: chip(0));
    return Tooltip(
      message: tip,
      child: StreamBuilder<Duration>(
        stream: audio.uiPosition,
        builder: (_, s) {
          final pos = s.data ?? audio.player.state.position;
          final k = ((pos - start).inMilliseconds / (end - start).inMilliseconds).clamp(0.0, 1.0);
          return chip(k);
        },
      ),
    );
  }
}

// ── PC: MOSTRAR EN LA CARPETA ────────────────────────────────────────────────

Future<void> revealInFolder(String path) async {
  try {
    if (Platform.isWindows) {
      await Process.start('explorer.exe', ['/select,', path]);
    } else if (Platform.isMacOS) {
      // Finder con el archivo seleccionado (macos/Runner/MainFlutterWindow.swift).
      await const MethodChannel('musica/media').invokeMethod('reveal', {'path': path});
    }
  } catch (_) {}
}

// ── AGREGAR CANCIONES A UNA LISTA (desde la lista) ──────────────────────────
//
// Antes la única forma de llenar una lista era ir canción por canción al menú
// ⋮ → "Agregar a una lista…", y no se entendía cómo. Ahora, dentro de cada
// lista (y apenas se crea) hay un botón "Agregar canciones" que abre este
// buscador: se escribe, se tildan las que se quieran y listo.

Future<void> pickSongsFor(BuildContext context, String playlistId) async {
  final pl = userData.playlist(playlistId);
  if (pl == null) return;
  final have = pl.paths.toSet();
  final chosen = <String>[];
  final added = await showPanel<int>(
    context,
    maxWidth: 620,
    builder: (ctx) {
      var query = '';
      return StatefulBuilder(builder: (ctx, setS) {
        final p = pal(ctx);
        final list = query.trim().isEmpty ? library.tracks : library.search(query);
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.72,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            panelTitle(p, tr('AGREGAR CANCIONES'), pl.name),
            TextField(
              autofocus: isDesktopLayout(ctx),
              onChanged: (v) => setS(() => query = v),
              decoration: InputDecoration(
                hintText: tr('Buscar por canción, artista o álbum'),
                prefixIcon: Icon(Icons.search_rounded, color: p.muted),
                filled: true,
                fillColor: p.input,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), borderSide: BorderSide.none),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemExtent: 58,
                itemBuilder: (_, i) {
                  final t = list[i];
                  final already = have.contains(t.path);
                  final on = already || chosen.contains(t.path);
                  return InkWell(
                    borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0),
                    onTap: already
                        ? null
                        : () => setS(() {
                            if (on) {
                              chosen.remove(t.path);
                            } else {
                              chosen.add(t.path);
                            }
                          }),
                    child: Row(children: [
                      CoverArt(path: t.coverPath, seed: t.coverSeed, size: 42, radius: 9),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w700, color: already ? p.faint : p.strong)),
                          Text(already ? tr('Ya está en la lista') : '${t.artist}  •  ${t.album}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: p.muted)),
                        ]),
                      ),
                      Icon(on ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                          color: on ? (already ? p.faint : p.accentInk) : p.muted),
                      const SizedBox(width: 6),
                    ]),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: Text(chosen.isEmpty ? tr('Tocá las canciones para elegirlas') : trf('{0} elegidas', [chosen.length]),
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancelar'))),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: chosen.isEmpty ? null : () => Navigator.pop(ctx, userData.addToPlaylist(playlistId, chosen)),
                icon: const Icon(Icons.playlist_add_rounded),
                label: Text(chosen.isEmpty ? tr('Agregar') : trf('Agregar {0}', [chosen.length])),
              ),
            ]),
          ]),
        );
      });
    },
  );
  if (added != null && added > 0 && context.mounted) {
    toast(context, added == 1 ? tr('1 canción agregada') : trf('{0} canciones agregadas', [added]));
  }
}

/// Crea una lista nueva y enseguida ofrece llenarla.
Future<void> createListAndFill(BuildContext context, {void Function(String id)? onCreated}) async {
  final name = await askName(context, title: tr('Nueva lista'), action: tr('Crear'));
  if (name == null || !context.mounted) return;
  final pl = userData.createPlaylist(name);
  onCreated?.call(pl.id);
  await pickSongsFor(context, pl.id);
}
