// «AGREGAR MÚSICA» EN WINDOWS: la ventana de archivos del propio Windows
//
// La ventana común de Windows elige ARCHIVOS o CARPETAS, nunca las dos cosas a
// la vez. Para que haya UNA sola opción, a la ventana de abrir archivos se le
// agrega un botón propio, «Agregar esta carpeta entera» (IFileDialogCustomize):
//  · se marcan una o varias canciones (Ctrl / Shift + clic) y «Abrir» →
//    devuelve esas canciones;
//  · o se entra a una carpeta (o se la marca en la lista) y se toca el botón
//    → devuelve esa carpeta.
// Es la ventana de siempre de Windows: rápida aunque la carpeta tenga
// 100.000 archivos, con Acceso rápido, Música, Descargas, los discos, etc.
//
// Se usa desde Dart por el canal "musica/media", método "pickMusic"
// (media_controls.cpp).
#ifndef RUNNER_MUSIC_PICKER_H_
#define RUNNER_MUSIC_PICKER_H_

#include <windows.h>

#include <string>
#include <vector>

struct MusicPick {
  std::wstring folder;              // carpeta entera (si se usó el botón)
  std::vector<std::wstring> files;  // canciones sueltas (si se tocó «Abrir»)
};

// |filter_name| y |pattern|: el filtro de la ventana ("Música", "*.mp3;*.flac;…").
MusicPick PickMusic(HWND owner, const std::wstring& title, const std::wstring& folder_button,
                    const std::wstring& filter_name, const std::wstring& pattern,
                    const std::wstring& all_files_name);

#endif  // RUNNER_MUSIC_PICKER_H_
