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
import 'esquinas.dart';

class Palette {
  final bool dark;
  const Palette(this.dark);

  // ESTÉTICA DE MÚSICA JB NUBE (rediseño dic 2026, con las capturas de Apple
  // Music que pasó Javier como guía): blanco puro, grises de iOS para lo
  // secundario, líneas finitas («hairline») y el ROJO como acento. Los valores
  // oscuros quedan por si se vuelve a habilitar el tema oscuro
  // (ThemeController.temaCambiable).
  Color get bg => dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
  Color get card => dark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
  Color get cardHover => dark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7);
  Color get input => dark ? const Color(0xFF1C1C1E) : const Color(0xFFEFEFF0);
  Color get text => dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);
  Color get strong => dark ? Colors.white : const Color(0xFF000000);
  Color get muted => dark ? const Color(0xFF98989F) : const Color(0xFF8A8A8E);
  Color get faint => dark ? const Color(0xFF636366) : const Color(0xFFB4B4B9);
  Color get line => dark ? const Color(0x33545458) : const Color(0x1F3C3C43);
  Color get lineStrong => dark ? const Color(0x4D545458) : const Color(0x2E3C3C43);
  Color get chip => dark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7);

  /// Botón principal invertido (negro en claro, blanco en oscuro), como "Nueva Jornada".
  Color get primary => dark ? Colors.white : const Color(0xFF000000);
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

  /// CAMBIAR ENTRE CLARO Y OSCURO (dic 2026, Javier: «desactivalo»).
  /// Con true, la app tiene tema Automático (claro de día, oscuro de noche),
  /// Claro u Oscuro, y el botón «Tema» de Ajustes los recorre (ver [cycle]).
  /// Con false (lo actual): la app es SIEMPRE CLARA —la estética de Música JB
  /// Nube está pensada en claro, como Apple Music— y el botón «Tema» no se
  /// muestra. Para volver a habilitarlo alcanza con poner true acá.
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
  void cycle() => setMode(switch (_mode) { 'auto' => 'light', 'light' => 'dark', _ => 'auto' });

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
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(kRedondeo ? (24) : 0))),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.primary,
        contentTextStyle: TextStyle(color: p.onPrimary, fontFamily: 'Inter', fontWeight: FontWeight.w600),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0), side: BorderSide(color: p.lineStrong)),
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

// ═══════════════════════════════════════════════════════════════════════════
//  REDISEÑO «METRO» (Música JB Nube)
// ═══════════════════════════════════════════════════════════════════════════
// Inspirado en Windows Phone (mosaicos macizos pegados, títulos grandes y
// finitos en minúscula) y en la limpieza de Apple Music (fondo blanco).
// El color de los bloques sale del ACENTO, que sigue a la carátula que suena:
// cuando cambia la canción, cambia el color de toda la interfaz.

/// Color de acento llevado a un tono profundo para usarlo de FONDO de bloques
/// y mosaicos con letras blancas encima (siempre se lee). [desplazar] aclara
/// (+) u oscurece (−) para tener variantes del mismo color entre mosaicos.
Color metroBloque(Color c, {double desplazar = 0}) {
  final h = HSLColor.fromColor(c);
  final l = (h.lightness.clamp(0.36, 0.50) + desplazar).clamp(0.16, 0.62);
  final sat = h.saturation < 0.08 ? h.saturation : h.saturation.clamp(0.45, 1.0);
  return h.withLightness(l).withSaturation(sat).toColor();
}

/// Título grande y finito, estilo Windows Phone («escuchar ahora»).
TextStyle metroTitulo(Palette p, {double size = 46}) => TextStyle(
    fontSize: size, fontWeight: FontWeight.w200, letterSpacing: -size * 0.025, height: 1.05, color: p.strong);

/// Subtítulo de sección en minúscula y liviano («librería», «agregadas recientemente»).
TextStyle metroEtiqueta(Palette p, {double size = 19}) =>
    TextStyle(fontSize: size, fontWeight: FontWeight.w300, letterSpacing: -0.2, color: p.muted);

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
