// GUARDADO SEGURO DE ARCHIVOS
//
// Las favoritas, las listas y la biblioteca se guardan como JSON. Si la app se
// cerrara (o se cortara la luz) justo mientras escribe, el archivo podía
// quedar a medias y perderse todo. Por eso primero se escribe una copia
// temporal completa y recién después se reemplaza el archivo de verdad: el
// archivo siempre queda entero, con la versión vieja o con la nueva.

import 'dart:io';

// Cada guardado usa SU propia copia temporal: si dos guardados del mismo
// archivo se cruzan (p. ej. la biblioteca mientras se escanea), no se pisan
// la copia a medio escribir.
int _seq = 0;

Future<void> writeAtomic(File f, String content) async {
  final tmp = File('${f.path}.${pid}_${_seq++}.tmp');
  await tmp.writeAsString(content, flush: true);
  try {
    await tmp.rename(f.path);
  } catch (_) {
    // Algún sistema no deja reemplazar con "rename": se escribe directo.
    await f.writeAsString(content, flush: true);
    try {
      await tmp.delete();
    } catch (_) {}
  }
}
