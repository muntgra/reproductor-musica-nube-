// FUNCIONES DEL SISTEMA (borrar audios, notificaciones)
//
// Android: por el canal "musica/media" de MainActivity.kt.
//  · deleteAudio: borra el archivo. Si Android no deja borrarlo directo (sin
//    "acceso a todos los archivos"), muestra SU ventana de confirmación
//    ("¿Permitir que Música borre este audio?") y devuelve lo que el usuario
//    eligió.
//  · notificationsEnabled / openNotificationSettings: estado real de las
//    notificaciones de la app (el sistema puede tenerlas apagadas aunque el
//    permiso se haya dado alguna vez) y acceso a su pantalla de ajustes.
// PC (Windows): el archivo va a la PAPELERA de reciclaje (se puede recuperar),
// por el mismo canal, atendido en windows/runner/media_controls.cpp.

import 'dart:io';

import 'package:flutter/services.dart';

class SystemExtras {
  static const _ch = MethodChannel('musica/media');

  /// true = el archivo ya no está.
  static Future<bool> deleteAudio(String path) async {
    if (Platform.isAndroid) {
      try {
        return await _ch.invokeMethod<bool>('delete', {'path': path}) ?? false;
      } catch (_) {
        return false;
      }
    }
    if (Platform.isWindows || Platform.isMacOS) {
      // A la Papelera (de reciclaje en Windows: windows/runner/
      // media_controls.cpp; del Mac: macos/Runner/MainFlutterWindow.swift).
      // Si no se pudo, NO se borra de forma definitiva: el aviso de
      // confirmación prometía la Papelera. En el iPhone se borra (la carpeta
      // de la app no tiene papelera).
      try {
        await _ch.invokeMethod<bool>('delete', {'path': path});
      } catch (_) {}
      return !File(path).existsSync();
    }
    try {
      await File(path).delete();
    } catch (_) {}
    return !File(path).existsSync();
  }

  /// Borra VARIOS audios de una vez (en Android, una sola confirmación del
  /// sistema para todos). Devuelve las rutas que ya no existen.
  static Future<Set<String>> deleteAudios(List<String> paths) async {
    if (Platform.isAndroid) {
      try {
        await _ch.invokeMethod<bool>('deleteMany', {'paths': paths});
      } catch (_) {}
    } else {
      for (final p in paths) {
        await deleteAudio(p);
      }
    }
    return {for (final p in paths) if (!File(p).existsSync()) p};
  }

  static Future<bool> notificationsEnabled() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _ch.invokeMethod<bool>('notificationsEnabled') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> openNotificationSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod('openNotificationSettings');
    } catch (_) {}
  }
}
