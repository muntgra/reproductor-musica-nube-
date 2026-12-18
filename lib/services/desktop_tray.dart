// SEGUNDO PLANO EN PC (Windows y Mac)
//
// Mac: no hay bandeja. Con la opción activada, la X oculta la ventana y la
// app queda en el Dock (como Apple Music): clic en el Dock la vuelve a mostrar
// (macos/Runner/AppDelegate.swift) y Cmd+Q sale del todo. Los controles van
// por el Centro de control y las teclas multimedia (audio_service).
//
// Problema que resuelve: al cerrar la ventana con la X se cerraba el programa
// y se cortaba la música.
//
// Ahora, con "Seguir sonando al cerrar la ventana" activado (por defecto):
//  - la X OCULTA la ventana y la música sigue;
//  - Música queda como ícono en la bandeja del sistema (junto al reloj):
//      clic izquierdo  → vuelve a mostrar la ventana
//      clic derecho    → menú: Mostrar, Reproducir/Pausa, Siguiente, Anterior, Salir
//  - el ícono muestra de nombre la canción que está sonando;
//  - la primera vez se explica en un cartel dónde quedó la app;
//  - abrir el acceso directo de nuevo trae la ventana existente (no abre una
//    segunda copia: lo resuelve windows/runner/main.cpp).
// "Salir" (o la X con la opción desactivada) cierra todo de verdad.

import 'dart:io';

import 'package:flutter/material.dart';
// API "legacy" (la clásica, estable) de ambos paquetes: es la que usa este archivo.
// ignore_for_file: deprecated_member_use
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart';

import '../i18n.dart';
import '../core.dart';
import 'pc_link.dart';
import '../ui/theme.dart';
import '../ui/esquinas.dart';

class DesktopTray with WindowListener, TrayListener {
  DesktopTray._();
  static final instance = DesktopTray._();

  /// Navegador de la app, para poder mostrar el cartel explicativo.
  final navigatorKey = GlobalKey<NavigatorState>();
  bool _ready = false;

  bool get _mac => Platform.isMacOS;

  Future<void> init() async {
    if (_mac) {
      try {
        await windowManager.ensureInitialized();
        await windowManager.setPreventClose(true);
        // Título con tilde (el nombre interno del programa es "Musica").
        await windowManager.setTitle(kAppName);
        windowManager.addListener(this);
        _ready = true;
      } catch (_) {
        _ready = false;
      }
      return;
    }
    if (!Platform.isWindows) return;
    try {
      await windowManager.ensureInitialized();
      await windowManager.setPreventClose(true);
      windowManager.addListener(this);
      await trayManager.setIcon('assets/logo/app_icon.ico');
      trayManager.addListener(this);
      await _refreshMenu();
      audio.changes.addListener(_refreshMenu);
      audio.player.stream.playing.listen((_) => _refreshMenu());
      _ready = true;
    } catch (_) {
      // Si la bandeja no se pudiera crear, la app funciona igual (la X cierra).
      _ready = false;
      try {
        await windowManager.setPreventClose(false);
      } catch (_) {}
    }
  }

  String _lastMenuKey = '';

  Future<void> _refreshMenu() async {
    final t = audio.current;
    final playing = audio.isPlaying;
    final key = '${t?.path}|$playing';
    if (key == _lastMenuKey) return;
    _lastMenuKey = key;
    var tip = t == null ? kAppName : '$kAppName — ${t.title} · ${t.artist}';
    if (tip.length > 120) tip = '${tip.substring(0, 117)}…';
    await trayManager.setToolTip(tip);
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(key: 'show', label: trf('Mostrar {0}', [kAppName])),
      MenuItem.separator(),
      if (t != null) MenuItem(key: 'now', label: '♪  ${t.title}', disabled: true),
      MenuItem(key: 'play', label: playing ? tr('Pausa') : tr('Reproducir')),
      MenuItem(key: 'next', label: tr('Siguiente')),
      MenuItem(key: 'prev', label: tr('Anterior')),
      MenuItem.separator(),
      MenuItem(key: 'exit', label: tr('Salir')),
    ]));
  }

  /// Si la ventana estaba maximizada al ocultarla, vuelve maximizada (antes
  /// volvía en tamaño chico al abrirla desde la bandeja o el acceso directo).
  bool _restoreMaximized = false;

  Future<void> show() async {
    await windowManager.show();
    if (await windowManager.isMinimized()) await windowManager.restore();
    await _fixMaximized();
    await windowManager.focus();
  }

  Future<void> _fixMaximized() async {
    if (_restoreMaximized && !await windowManager.isMaximized()) await windowManager.maximize();
    _restoreMaximized = false;
  }

  /// El acceso directo abierto de nuevo (otra copia) muestra esta ventana desde
  /// C++; acá se recupera el maximizado al recibir el foco.
  @override
  void onWindowFocus() => _fixMaximized();

  Future<void> quit() async {
    try {
      settings.savePosition(audio.player.state.position.inMilliseconds);
      await audio.player.dispose();
      if (!_mac) await trayManager.destroy();
    } catch (_) {}
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
    exit(0);
  }

  // ── Ventana ───────────────────────────────────────────────────────────────

  @override
  void onWindowClose() async {
    // (compartiendo la música con el celular, la X NUNCA cierra: el celular se
    // quedaría sin música; para salir: clic derecho en el ícono → Salir)
    if (!_ready || (!settings.closeToTray && !conexionPc.compartiendo)) {
      await quit();
      return;
    }
    if (_mac) {
      // En el Mac es lo de siempre (Apple Music hace lo mismo): no hace falta cartel.
      await windowManager.hide();
      return;
    }
    // La primera vez se explica dónde quedó (un solo botón: ya no se ofrece
    // «Cerrar del todo» acá, que dejaba la X cerrando la app para siempre).
    if (!settings.trayExplained) {
      settings.trayExplained = true;
      await _explain();
    }
    _restoreMaximized = await windowManager.isMaximized();
    await windowManager.hide();
  }

  Future<bool?> _explain() async {
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return true;
    final p = themeCtl.palette;
    return showSmoothDialog<bool>(
      context: ctx,
      builder: (c) => AlertDialog(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (20) : 0)),
        title: Text(tr('La música sigue sonando'),
            style: TextStyle(fontWeight: FontWeight.w800, color: p.strong, fontSize: 20)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Text(
            trf('Al cerrar la ventana, {0} queda funcionando en la bandeja del sistema (los íconos chiquitos junto al reloj, a veces dentro de la flechita ^): sigue sonando y sigue compartiendo la música con el celular.\n\n• Clic en el ícono: vuelve a abrir la ventana.\n• Clic derecho: pausa, siguiente, anterior o Salir (para cerrarla del todo).', [kAppName]),
            style: TextStyle(color: p.text, height: 1.5, fontWeight: FontWeight.w500),
          ),
        ),
        actions: [
          FilledButton(
            autofocus: true,
            style: FilledButton.styleFrom(backgroundColor: Palette.accent, foregroundColor: p.onAccent),
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Entendido'), style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  // ── Bandeja ───────────────────────────────────────────────────────────────

  @override
  void onTrayIconMouseDown() => show();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        show();
      case 'play':
        if (audio.current == null && library.tracks.isNotEmpty) {
          audio.playTracks(library.tracks, 0);
        } else {
          audio.playPause();
        }
      case 'next':
        audio.skipToNext();
      case 'prev':
        audio.skipToPrevious();
      case 'exit':
        quit();
    }
  }
}
