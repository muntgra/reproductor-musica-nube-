// IDENTIDAD VISUAL
//
// Trasladada de los dashboards (Registro de Trabajo / Registro de Reseñas):
//  - Paleta zinc de Tailwind: fondo #f5f5f7 / #09090b, tarjetas #ffffff / #18181b,
//    texto #171717 / #ededed, grises #71717a / #a1a1aa.
//  - Acento azul #3B82F6 (el del logo); como texto se usa #2563eb en claro y
//    #60a5fa en oscuro para que se lea bien (misma regla de contraste).
//  - Tipografía Inter; etiquetas en MAYÚSCULAS con espaciado amplio.
//  - Bordes de 1 px muy sutiles, esquinas de 12–16 px.
//  - Tema automático: claro de 07:00 a 18:59, oscuro de 19:00 a 06:59; o fijo.

import 'dart:async';

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../core.dart';
import '../services/settings.dart';
import 'accent.dart';

class Palette {
  final bool dark;
  const Palette(this.dark);

  Color get bg => dark ? const Color(0xFF09090B) : const Color(0xFFF5F5F7);
  Color get card => dark ? const Color(0xFF18181B) : const Color(0xFFFFFFFF);
  Color get cardHover => dark ? const Color(0xFF1F1F22) : const Color(0xFFFAFAFA);
  Color get input => dark ? const Color(0x0DFFFFFF) : const Color(0xFFF4F4F5);
  Color get text => dark ? const Color(0xFFEDEDED) : const Color(0xFF171717);
  Color get strong => dark ? Colors.white : const Color(0xFF09090B);
  Color get muted => dark ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
  Color get faint => dark ? const Color(0xFF71717A) : const Color(0xFFA1A1AA);
  Color get line => dark ? const Color(0x14FFFFFF) : const Color(0x0D000000);
  Color get lineStrong => dark ? const Color(0x1AFFFFFF) : const Color(0x1A000000);
  Color get chip => dark ? const Color(0x0DFFFFFF) : const Color(0xFFF4F4F5);

  /// Botón principal invertido (negro en claro, blanco en oscuro), como "Nueva Jornada".
  Color get primary => dark ? Colors.white : const Color(0xFF18181B);
  Color get onPrimary => dark ? Colors.black : Colors.white;

  /// Acento: azul del logo, o el color de la carátula que suena (ui/accent.dart).
  static Color get accent => accentCtl.color;
  /// Acento para TEXTO, con contraste garantizado (regla inkColor de los dashboards).
  Color get accentInk => inkFor(accentCtl.color, dark);
  Color get accentSoft => accent.withValues(alpha: dark ? 0.16 : 0.10);
  /// Ícono/texto encima de un relleno de acento (blanco o negro según convenga).
  Color get onAccent => onAccentColor(accentCtl.color);
}

/// Decide claro/oscuro. En modo 'auto' revisa la hora cada minuto.
class ThemeController extends ChangeNotifier {
  ThemeController(this._settings) {
    _mode = _settings.theme;
    _isDark = _computeDark();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _setDark(_computeDark()));
  }

  final Settings _settings;
  late String _mode;
  late bool _isDark;
  Timer? _timer;

  String get mode => _mode;
  bool get isDark => _isDark;
  Palette get palette => Palette(_isDark);

  /// SOLO TEMA CLARO (dic 2026, Javier: «Música JB Nube igual que Música JB,
  /// pero únicamente con el tema claro»). Con false la app es SIEMPRE clara: no
  /// hay Automático ni Oscuro, y el botón «Tema» de Ajustes y Ctrl+T no se
  /// muestran / no hacen nada. Los colores oscuros de [Palette] quedan como en
  /// Música JB, por si algún día se vuelve a habilitar: alcanza con poner true.
  static const temaCambiable = false;

  bool _computeDark() {
    if (!temaCambiable) return false;
    if (_mode == 'auto') {
      final h = DateTime.now().hour;
      return h >= 19 || h < 7;
    }
    return _mode == 'dark';
  }

  /// Transición del cambio claro ↔ oscuro. La pone ThemeFade (theme_fade.dart):
  /// saca una "foto" de la pantalla, aplica el tema nuevo y desvanece la foto
  /// en un segundo, así el cambio es suave y no un golpe de luz.
  static void Function(VoidCallback change)? transition;

  void _setDark(bool d) {
    if (d == _isDark) {
      notifyListeners();
      return;
    }
    void apply() {
      _isDark = d;
      notifyListeners();
    }

    final tr = transition;
    tr == null ? apply() : tr(apply);
  }

  /// Ciclo igual al de los dashboards: automático → claro → oscuro → automático.
  void cycle() {
    if (!temaCambiable) return;
    setMode(switch (_mode) { 'auto' => 'light', 'light' => 'dark', _ => 'auto' });
  }

  void setMode(String m) {
    _mode = m;
    _settings.theme = _mode;
    _setDark(_computeDark());
  }

  String get label => switch (_mode) {
        'auto' => tr('Automático (según la hora)'),
        'light' => tr('Claro'),
        _ => tr('Oscuro'),
      };

  IconData get icon => switch (_mode) {
        'auto' => Icons.brightness_auto_rounded,
        'light' => Icons.light_mode_rounded,
        _ => Icons.dark_mode_rounded,
      };

  // RENDIMIENTO: armar un tema completo es caro (sobre todo la paleta
  // "fromSeed", que hace cálculos de color). Antes se armaba de nuevo en cada
  // redibujo de la app y en cada paso del cambio de color. Ahora: la paleta
  // base se calcula una vez por modo (claro/oscuro) y el tema terminado se
  // recuerda por combinación de modo + color.
  static final _schemes = <bool, ColorScheme>{};
  final _themes = <String, ThemeData>{};

  ThemeData get material {
    final p = palette;
    final key = '$_isDark|${Palette.accent.toARGB32()}|${p.accentInk.toARGB32()}';
    final hit = _themes[key];
    if (hit != null) return hit;
    if (_themes.length > 24) _themes.clear();
    return _themes[key] = _buildMaterial(p);
  }

  ThemeData _buildMaterial(Palette p) {
    final scheme = (_schemes[_isDark] ??= ColorScheme.fromSeed(
      seedColor: defaultAccent,
      brightness: _isDark ? Brightness.dark : Brightness.light,
    ))
        .copyWith(surface: p.card, primary: p.accentInk);
    final base = ThemeData(
      useMaterial3: true,
      brightness: _isDark ? Brightness.dark : Brightness.light,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: p.bg,
      colorScheme: scheme,
      splashFactory: InkSparkle.splashFactory,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: p.text, displayColor: p.text, fontFamily: 'Inter'),
      dividerColor: p.line,
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: Palette.accent,
        inactiveTrackColor: p.lineStrong,
        thumbColor: p.strong,
        overlayColor: Palette.accent.withValues(alpha: 0.15),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.primary,
        contentTextStyle: TextStyle(color: p.onPrimary, fontFamily: 'Inter', fontWeight: FontWeight.w600),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.lineStrong)),
        textStyle: TextStyle(color: p.text, fontFamily: 'Inter', fontWeight: FontWeight.w500),
      ),
      textSelectionTheme: TextSelectionThemeData(cursorColor: Palette.accent),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Estilo de etiqueta de sección (".form-label" de los dashboards).
TextStyle labelStyle(Palette p) => TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.9,
      color: p.muted,
    );

String fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}


// ═══════════════════════════════════════════════════════════════════════════
//  ANIMACIONES COMUNES
// ═══════════════════════════════════════════════════════════════════════════

/// Duraciones y curvas de toda la app, para que todo se mueva "igual".
const kAnimFast = Duration(milliseconds: 180);
const kAnim = Duration(milliseconds: 280);
const kAnimCurve = Curves.easeOutCubic;

/// Ventana centrada (PC) con entrada suave: el fondo se oscurece y la ventana
/// aparece creciendo apenas y subiendo unos píxeles. Reemplaza a showDialog,
/// cuya ventana aparecía "de la nada" (fundido de 150 ms sin movimiento).
Future<T?> showSmoothDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: tr('Cerrar'),
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, _, __) => SafeArea(child: Builder(builder: builder)),
    transitionBuilder: (ctx, a, _, child) {
      final c = CurvedAnimation(parent: a, curve: kAnimCurve, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: c,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.025), end: Offset.zero).animate(c),
          child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(c), child: child),
        ),
      );
    },
  );
}

/// Transición de "cambio de contenido en el mismo lugar" (letra ↔ carátula,
/// letra ↔ cola): lo nuevo aparece con un fundido y creciendo apenas.
Widget fadeScaleTransition(Widget child, Animation<double> a) {
  final c = CurvedAnimation(parent: a, curve: kAnimCurve);
  return FadeTransition(
    opacity: c,
    child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(c), child: child),
  );
}

/// Detecta el gesto de "deslizar a los costados para cambiar de canción".
///
/// ERROR QUE CORRIGE: antes se miraba sólo la VELOCIDAD del gesto. Con el
/// mouse, Flutter considera arrastre cualquier movimiento de 1 píxel, así que
/// un clic con un temblorcito hacia la derecha contaba como "deslizar a la
/// derecha" = canción anterior; y "anterior" con más de 3 s de canción la
/// vuelve a empezar. Por eso, a veces, tocar el título de la barra de abajo
/// reiniciaba la canción.
/// Ahora hace falta un recorrido real (≥ 90 px, o ≥ 48 px rápido), y un
/// "arrastre" casi sin movimiento se trata como el clic que era ([end]
/// devuelve true).
class TrackSwipe {
  double _dx = 0;
  void start(DragStartDetails _) => _dx = 0;
  void update(DragUpdateDetails d) => _dx += d.primaryDelta ?? d.delta.dx;

  /// Termina el gesto: cambia de canción si corresponde. Devuelve true si en
  /// realidad fue un clic (casi sin movimiento).
  bool end(DragEndDetails d, {required VoidCallback next, required VoidCallback previous}) {
    final dx = _dx;
    _dx = 0;
    if (dx.abs() < 8) return true;
    final v = d.primaryVelocity ?? 0;
    final swipe = dx.abs() >= 90 || (dx.abs() >= 48 && v.abs() > 350 && v.sign == dx.sign);
    if (!swipe) return false;
    dx < 0 ? next() : previous();
    return false;
  }
}
