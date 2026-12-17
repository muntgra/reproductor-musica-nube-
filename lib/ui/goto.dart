// IR AL ARTISTA / ÁLBUM / GÉNERO / CARPETA de una canción.
//
// Un solo lugar para "tocar el nombre y llegar a su página", usado por el
// reproductor grande, el menú de cada canción y la tabla de la PC:
//  · PC (ventana ancha): si el reproductor grande está abierto lo cierra y
//    abre la página en la zona principal (con "Volver" / Esc para regresar).
//  · Celular (o ventana angosta): achica el reproductor arrastrable si estaba
//    abierto ([closePlayer]) y abre la página como pantalla nueva.

import 'package:flutter/material.dart';

import '../core.dart';
import '../models/track.dart';
import 'actions.dart';
import 'desktop.dart';
import 'home.dart';

Album? albumOf(Track t) => library.albums.where((a) => a.tracks.any((y) => y.path == t.path)).firstOrNull;
Artist? artistOf(Track t) => library.artistOf(t);
Genre? genreOf(Track t) {
  final gs = genresOf(t.genre);
  if (gs.isEmpty) return null;
  final k = looseKey(gs.first);
  return library.genres.where((x) => looseKey(x.name) == k).firstOrNull;
}

Folder? folderOf(Track t) => library.folders.where((f) => f.path == t.folder).firstOrNull;

void _go(BuildContext context, VoidCallback? closePlayer, DetailData Function() desk, void Function() mobile) {
  if (isDesktopLayout(context)) {
    if (routeWatch.fullPlayerOpen) Navigator.of(context).maybePop();
    desktopNav.clearSearch(notify: false);
    desktopNav.open(desk());
  } else {
    closePlayer?.call();
    mobile();
  }
}

void goToArtist(BuildContext context, Track t, {VoidCallback? closePlayer}) {
  final a = artistOf(t);
  if (a == null) return;
  _go(context, closePlayer, () => DetailData.artist(a), () => openArtist(context, a));
}

void goToAlbum(BuildContext context, Track t, {VoidCallback? closePlayer}) {
  final a = albumOf(t);
  if (a == null) return;
  _go(context, closePlayer, () => DetailData.album(a), () => openAlbum(context, a));
}

void goToGenre(BuildContext context, Track t, {VoidCallback? closePlayer}) {
  final g = genreOf(t);
  if (g == null) return;
  _go(context, closePlayer, () => DetailData.genre(g), () => openGenre(context, g));
}

void goToFolder(BuildContext context, Track t, {VoidCallback? closePlayer}) {
  final f = folderOf(t);
  if (f == null) return;
  _go(context, closePlayer, () => DetailData.folder(f), () => openFolder(context, f));
}
