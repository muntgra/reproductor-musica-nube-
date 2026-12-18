// «AGREGAR MÚSICA» — UNA sola forma de sumar música, carpetas o canciones
//
// Antes había dos botones («Otra carpeta…» y «Abrir archivos…») más una fila
// de accesos rápidos sueltos en Ajustes: confuso. Ahora hay un solo explorador
// propio (igual en PC y en celular):
//  · Arriba, los LUGARES de siempre (Música, Descargas, Escritorio,
//    Documentos, los discos D:, E:… en la PC; todo el teléfono, Descargas,
//    Música y la tarjeta SD en el celular).
//  · Se entra a cualquier carpeta y se marca lo que se quiera: una carpeta
//    entera (con el círculo de su fila, o «Esta carpeta entera» arriba) o una
//    o varias canciones sueltas. Se puede marcar en varias carpetas.
//  · «Agregar»: la app ve sola qué es cada cosa. Las carpetas se suman a la
//    biblioteca (y se leen en segundo plano); las canciones sueltas se leen al
//    instante, SIN escanear su carpeta (p. ej. dos temas de una carpeta de
//    100.000 archivos) y, si sólo se eligieron canciones, empiezan a sonar.
//  · Lo que ya está en la biblioteca aparece marcado «En tu música».
//
// WINDOWS: se usa la ventana de archivos del PROPIO Windows (rápida con
// cualquier carpeta, con Acceso rápido, Música, Descargas y los discos), con
// un botón agregado «Agregar esta carpeta entera» (windows/runner/
// music_picker.cpp): se marcan canciones y «Abrir», o se entra a una carpeta
// y se toca el botón. La app ve sola qué se eligió. (El explorador propio de
// abajo tardaba con carpetas enormes.)
//
// CELULAR (Android): el explorador propio de abajo, a pantalla completa (el
// botón Atrás sube de carpeta). El selector de Android no sirve: no devuelve
// la ruta real de una canción sino una COPIA en la caché de la app (quedaría
// duplicada y se borraría sola). Lista sólo nombres (sin abrir cada archivo),
// así una carpeta grande aparece enseguida.

import 'dart:io';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../i18n.dart';
import '../core.dart';
import '../services/library.dart';
import '../services/scanner.dart';
import 'actions.dart';
import 'theme.dart';
import 'widgets.dart';
import 'esquinas.dart';

/// Abre «Agregar música». Lo elegido se suma a la biblioteca; si sólo hay
/// canciones sueltas, suenan enseguida.
Future<void> openAddMusic(BuildContext context) async {
  Picked? r;
  if (Platform.isWindows) {
    r = await _windowsPicker();
    // (si el selector de Windows no está, por ejemplo en una versión vieja
    // del programa, se usa el explorador propio)
    if (r == null && !_noWindowsPicker) return;
  }
  if (!context.mounted) return;
  if (r != null) {
    // listo: se eligió en la ventana de Windows
  } else if (isDesktopLayout(context)) {
    r = await showSmoothDialog<Picked>(
      context: context,
      builder: (ctx) {
        final p = themeCtl.palette;
        final size = MediaQuery.sizeOf(ctx);
        return Dialog(
          backgroundColor: p.card,
          surfaceTintColor: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (20) : 0), side: BorderSide(color: p.lineStrong)),
          child: SizedBox(
            width: 720,
            height: (size.height * 0.84).clamp(420.0, 680.0),
            child: const MusicBrowser(dialog: true),
          ),
        );
      },
    );
  } else {
    r = await Navigator.of(context).push<Picked>(MaterialPageRoute(builder: (_) => const MusicBrowser()));
  }
  if (r == null || r.isEmpty) return;
  final loose = await library.addSources(folders: r.folders, files: r.files);
  if (!context.mounted) return;
  if (r.folders.isEmpty && loose.isNotEmpty) {
    await audio.playTracks(loose, 0, shuffle: false);
    if (!context.mounted) return;
    toast(context, loose.length == 1 ? trf('Sonando: {0}', [loose.first.title]) : trf('{0} canciones en la cola', [loose.length]),
        icon: Icons.play_arrow_rounded);
  } else if (r.folders.isNotEmpty) {
    toast(
        context,
        r.folders.length == 1 ? tr('Carpeta agregada: se está leyendo') : trf('{0} carpetas agregadas: se están leyendo', [r.folders.length]),
        icon: Icons.library_add_check_rounded);
  } else {
    toast(context, tr('No se pudo abrir: no es un archivo de audio'), icon: Icons.error_outline_rounded);
  }
}

const _media = MethodChannel('musica/media');
bool _noWindowsPicker = false;

/// Ventana de archivos de Windows con el botón «Agregar esta carpeta entera».
Future<Picked?> _windowsPicker() async {
  try {
    final res = await _media.invokeMethod<Map<Object?, Object?>>('pickMusic', {
      'title': tr('Agregar música: elegí canciones o una carpeta entera'),
      'button': tr('Agregar esta carpeta entera'),
      'filter': tr('Música'),
      'pattern': [for (final e in audioExtensions) '*.$e'].join(';'),
      'all': tr('Todos los archivos'),
    });
    if (res == null) return null;
    final folder = res['folder'];
    if (folder is String && folder.isNotEmpty) return Picked([folder], const []);
    final files = res['files'];
    if (files is List) return Picked(const [], [for (final f in files) if (f is String) f]);
    return null;
  } on MissingPluginException {
    _noWindowsPicker = true;
    return null;
  } catch (_) {
    return null;
  }
}

/// Lo elegido en el explorador.
class Picked {
  const Picked(this.folders, this.files);
  final List<String> folders, files;
  bool get isEmpty => folders.isEmpty && files.isEmpty;
}

/// Contenido de UNA carpeta (sin entrar a las de adentro): subcarpetas y
/// canciones, ordenadas por nombre. Corre en otro hilo: una carpeta con
/// decenas de miles de archivos no traba la pantalla.
(List<String>, List<(String, int)>) _listOne(String path) {
  final dirs = <String>[];
  final files = <(String, int)>[];
  try {
    // Sólo nombres: NO se abre cada archivo para saber su tamaño (con miles de
    // canciones eso hacía tardar mucho en aparecer la carpeta).
    for (final e in Directory(path).listSync(followLinks: false)) {
      final name = _name(e.path);
      if (name.isEmpty || name.startsWith('.') || name.startsWith(r'$') || name == 'System Volume Information') continue;
      if (e is Directory) {
        dirs.add(e.path);
      } else if (e is File) {
        final dot = name.lastIndexOf('.');
        if (dot < 0 || !audioExtensions.contains(name.substring(dot + 1).toLowerCase())) continue;
        files.add((e.path, 0));
      }
    }
  } catch (_) {}
  int cmp(String a, String b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase());
  dirs.sort(cmp);
  files.sort((a, b) => cmp(a.$1, b.$1));
  return (dirs, files);
}

String _name(String path) {
  final parts = path.split(RegExp(r'[\\/]')).where((x) => x.isNotEmpty).toList();
  return parts.isEmpty ? path : parts.last;
}

/// Formato (FLAC, MP3…) para el renglón de abajo de cada canción.
String _ext(String path) {
  final dot = path.lastIndexOf('.');
  return dot < 0 ? '' : path.substring(dot + 1).toUpperCase();
}

class MusicBrowser extends StatefulWidget {
  const MusicBrowser({super.key, this.dialog = false, this.startDir});

  /// true = ventana de la PC (sin barra del sistema; botón ✕ propio).
  final bool dialog;

  /// Carpeta donde arranca (para las capturas de prueba). null = los lugares.
  final String? startDir;

  /// Pruebas: listar en el mismo hilo (en las pruebas otro hilo no termina).
  @visibleForTesting
  static bool listHere = false;
  @override
  State<MusicBrowser> createState() => _MusicBrowserState();
}

class _MusicBrowserState extends State<MusicBrowser> {
  /// Carpeta abierta (null = los lugares).
  String? _dir;
  final _history = <String>[];
  Future<(List<String>, List<(String, int)>)>? _content;
  final _places = Library.quickFoldersAsync();

  /// Lo marcado, en el orden en que se tocó (puede venir de varias carpetas).
  final _folders = <String>[];
  final _files = <String>[];

  int get _count => _folders.length + _files.length;

  @override
  void initState() {
    super.initState();
    if (widget.startDir != null) _open(widget.startDir);
  }

  void _open(String? dir) => setState(() {
        _dir = dir;
        _content = dir == null ? null : (MusicBrowser.listHere ? Future.value(_listOne(dir)) : Isolate.run(() => _listOne(dir)));
      });

  void _enter(String dir) {
    if (_dir != null) _history.add(_dir!);
    _open(dir);
  }

  /// Atrás: sube una carpeta; desde los lugares, cierra.
  bool _back() {
    if (_dir == null) return false;
    _open(_history.isEmpty ? null : _history.removeLast());
    return true;
  }

  void _toggle(List<String> list, String path) =>
      setState(() => list.contains(path) ? list.remove(path) : list.add(path));

  void _close([Picked? r]) => Navigator.of(context).pop(r);

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _header(p),
      Divider(height: 1, color: p.line),
      Expanded(child: _dir == null ? _placesView(p) : _folderView(p)),
      _footer(p),
    ]);
    return PopScope(
      canPop: _dir == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: widget.dialog
          ? Material(color: p.card, child: body)
          : Scaffold(backgroundColor: p.bg, body: SafeArea(child: body)),
    );
  }

  Widget _header(Palette p) {
    final inFolder = _dir != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(inFolder || !widget.dialog ? 6 : 20, 10, 8, 10),
      child: Row(children: [
        if (inFolder || !widget.dialog)
          IconButton(
            icon: Icon(inFolder ? Icons.arrow_back_rounded : Icons.close_rounded, color: p.text),
            tooltip: inFolder ? tr('Atrás') : tr('Cerrar'),
            onPressed: () {
              if (!_back()) _close();
            },
          ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(inFolder ? _name(_dir!) : tr('Agregar música'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: -0.2, color: p.strong)),
            const SizedBox(height: 2),
            inFolder
                ? MarqueeText(_dir!, style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w500))
                : Text(tr('Elegí carpetas enteras o canciones sueltas'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
          ]),
        ),
        if (widget.dialog)
          IconButton(icon: Icon(Icons.close_rounded, color: p.muted), tooltip: tr('Cerrar'), onPressed: () => _close()),
      ]),
    );
  }

  Widget _footer(Palette p) {
    final n = _count;
    String summary() {
      final parts = <String>[
        if (_folders.isNotEmpty) _folders.length == 1 ? tr('1 carpeta') : trf('{0} carpetas', [_folders.length]),
        if (_files.isNotEmpty) _files.length == 1 ? tr('1 canción') : trf('{0} canciones', [_files.length]),
      ];
      return parts.join('  ·  ');
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: n == 0
          ? const SizedBox(width: double.infinity)
          : Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 12, 12),
              decoration: BoxDecoration(color: p.card, border: Border(top: BorderSide(color: p.line))),
              child: Row(children: [
                Expanded(
                  child: Text(summary(),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: p.text)),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _folders.clear();
                    _files.clear();
                  }),
                  child: Text(tr('Desmarcar'), style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 4),
                PrimaryButton(
                  icon: _folders.isEmpty ? Icons.play_arrow_rounded : Icons.add_rounded,
                  label: _folders.isEmpty ? tr('Agregar y escuchar') : tr('Agregar'),
                  onTap: () => _close(Picked(List.of(_folders), List.of(_files))),
                ),
              ]),
            ),
    );
  }

  Widget _placesView(Palette p) {
    return FutureBuilder<List<(String, String)>>(
      future: _places,
      builder: (context, snap) {
        final places = snap.data;
        if (places == null) return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
        return ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 16), children: [
          for (final (label, path) in places)
            _Row(
              palette: p,
              icon: label.contains(':') && Platform.isWindows ? Icons.storage_rounded : Icons.folder_rounded,
              title: label,
              subtitle: path,
              folder: true,
              included: library.isIncluded(path),
              picked: _folders.contains(path),
              onTap: () => _enter(path),
              onCheck: () => _toggle(_folders, path),
            ),
        ]);
      },
    );
  }

  Widget _folderView(Palette p) {
    final dir = _dir!;
    return FutureBuilder<(List<String>, List<(String, int)>)>(
      future: _content,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
        final (dirs, files) = snap.data!;
        final dirIncluded = library.isIncluded(dir);
        final allFiles = files.isNotEmpty && files.every((f) => _files.contains(f.$1));
        // Fila 0: «Esta carpeta entera» · subcarpetas · encabezado de canciones · canciones
        final extra = files.isEmpty ? 0 : 1;
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          itemCount: 1 + dirs.length + extra + files.length,
          itemBuilder: (_, i) {
            if (i == 0) {
              return _WholeFolder(
                palette: p,
                included: dirIncluded,
                picked: _folders.contains(dir),
                empty: dirs.isEmpty && files.isEmpty,
                onTap: () => _toggle(_folders, dir),
              );
            }
            i--;
            if (i < dirs.length) {
              final d = dirs[i];
              return _Row(
                palette: p,
                icon: Icons.folder_rounded,
                title: _name(d),
                folder: true,
                included: dirIncluded || library.isIncluded(d),
                picked: _folders.contains(d),
                onTap: () => _enter(d),
                onCheck: () => _toggle(_folders, d),
              );
            }
            i -= dirs.length;
            if (i == 0 && extra == 1) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 0, 4),
                child: Row(children: [
                  Expanded(
                    child: Text(files.length == 1 ? tr('1 canción') : trf('{0} canciones', [files.length]),
                        style: labelStyle(p)),
                  ),
                  if (!dirIncluded)
                    TextButton(
                      onPressed: () => setState(() {
                        for (final f in files) {
                          if (allFiles) {
                            _files.remove(f.$1);
                          } else if (!_files.contains(f.$1)) {
                            _files.add(f.$1);
                          }
                        }
                      }),
                      child: Text(allFiles ? tr('Desmarcar todas') : tr('Marcar todas'),
                          style: TextStyle(color: p.accentInk, fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ),
                ]),
              );
            }
            final (path, _) = files[i - extra];
            return _Row(
              palette: p,
              icon: Icons.music_note_rounded,
              title: _name(path),
              subtitle: _ext(path),
              included: dirIncluded || library.isIncluded(path),
              picked: _files.contains(path),
              onTap: () => _toggle(_files, path),
              onCheck: () => _toggle(_files, path),
            );
          },
        );
      },
    );
  }
}

/// «Esta carpeta entera»: agrega la carpeta abierta (con todo lo de adentro).
class _WholeFolder extends StatelessWidget {
  const _WholeFolder(
      {required this.palette, required this.included, required this.picked, required this.empty, required this.onTap});
  final Palette palette;
  final bool included, picked, empty;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    if (included) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
        child: Row(children: [
          Icon(Icons.check_circle_rounded, size: 18, color: p.accentInk),
          const SizedBox(width: 8),
          Expanded(
            child: Text(tr('Esta carpeta ya está en tu música'),
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: p.accentInk)),
          ),
        ]),
      );
    }
    if (empty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 30, 8, 10),
        child: Text(tr('No hay canciones en esta carpeta'),
            textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: picked ? p.accentSoft : p.chip,
        borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(children: [
              _Check(palette: p, on: picked),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Esta carpeta entera'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: p.text)),
                  Text(tr('Con todas sus canciones y subcarpetas'),
                      style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w500)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Fila de un lugar, carpeta o canción. La fila entera entra a la carpeta (o
/// marca la canción); el círculo de la izquierda marca la carpeta entera.
class _Row extends StatelessWidget {
  const _Row({
    required this.palette,
    required this.icon,
    required this.title,
    this.subtitle,
    this.folder = false,
    required this.included,
    required this.picked,
    required this.onTap,
    required this.onCheck,
  });
  final Palette palette;
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool folder, included, picked;
  final VoidCallback onTap, onCheck;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: picked ? p.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0),
          onTap: included && !folder ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 4, 10, 4),
            child: Row(children: [
              // Marcar (carpeta entera o canción). Lo que ya está, no se marca.
              SizedBox(
                width: 44,
                height: 44,
                child: included
                    ? Icon(Icons.check_rounded, size: 20, color: p.faint)
                    : IconButton(
                        onPressed: onCheck,
                        tooltip: folder ? tr('Agregar esta carpeta entera') : null,
                        icon: _Check(palette: p, on: picked),
                      ),
              ),
              Icon(icon, size: 22, color: folder ? p.accentInk : p.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: included ? p.muted : p.text, fontWeight: FontWeight.w700)),
                  if (subtitle != null || included)
                    Text(included ? tr('En tu música') : subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w500)),
                ]),
              ),
              if (folder) Icon(Icons.chevron_right_rounded, color: p.faint),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.palette, required this.on});
  final Palette palette;
  final bool on;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: (kRedondeo ? BoxShape.circle : BoxShape.rectangle),
        color: on ? Palette.accent : Colors.transparent,
        border: Border.all(color: on ? Palette.accent : p.faint, width: 2),
      ),
      child: on ? Icon(Icons.check_rounded, size: 15, color: p.onAccent) : null,
    );
  }
}
