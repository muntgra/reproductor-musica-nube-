// TEMPORIZADOR PARA DORMIR (interfaz)
//
// La lógica vive en el reproductor (AppAudio.sleepIn / sleepAfterTrack /
// cancelSleep, player.dart). Acá están el panel para elegir y los botones.
//
// DÓNDE ESTÁ EL BOTÓN (pensado para que no estorbe):
//  · Celular, reproductor grande: en la fila de abajo, junto a ecualizador,
//    agregar a lista y velocidad. Apagado es una lunita gris como sus
//    vecinos; prendido, la lunita en el color de la app con la cuenta
//    regresiva al lado ("23:41").
//  · PC, reproductor grande: una pastilla más en la fila de acciones
//    ("Temporizador" → "Para en 23:41").
//  · PC, barra de abajo: NO hay botón fijo (no se suma otro ícono a esa fila).
//    Sólo cuando el temporizador está andando aparece una pastillita con la
//    lunita y el tiempo, que se puede tocar para cambiarlo o cancelarlo.

import 'package:flutter/material.dart';

import '../core.dart';
import '../i18n.dart';
import '../services/player.dart' show SleepState;
import 'actions.dart';
import 'theme.dart';
import 'widgets.dart';
import 'esquinas.dart';

/// Estado del temporizador. (En las pruebas de pantalla se usa uno de mentira,
/// sin reproductor: [debugSleepState].)
@visibleForTesting
ValueNotifier<SleepState?>? debugSleepState;
ValueNotifier<SleepState?> get _sleep => debugSleepState ?? audio.sleep;

/// "23:41" o "1:05:00".
String sleepLeftText(SleepState s) {
  if (s.endOfTrack) return tr('Fin de canción');
  final d = s.left;
  final h = d.inHours, m = d.inMinutes.remainder(60), sec = d.inSeconds.remainder(60);
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

Future<void> showSleepTimer(BuildContext context) =>
    showPanel<void>(context, maxWidth: 460, builder: (_) => const _SleepPanel());

class _SleepPanel extends StatelessWidget {
  const _SleepPanel();

  static const _options = [15, 30, 45, 60, 90, 120];

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ValueListenableBuilder<SleepState?>(
      valueListenable: _sleep,
      builder: (context, st, _) {
        String label(int m) => m < 60 ? trf('{0} min', [m]) : (m % 60 == 0 ? trf('{0} h', [m ~/ 60]) : trf('{0} h {1} min', [m ~/ 60, m % 60]));
        Widget option(String text, VoidCallback onTap) => Material(
              color: p.chip,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0), side: BorderSide(color: p.line)),
              child: InkWell(
                borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0),
                onTap: () {
                  onTap();
                  Navigator.of(context).maybePop();
                },
                child: Center(
                  child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
                ),
              ),
            );
        return SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            panelTitle(p, tr('TEMPORIZADOR'), tr('Parar la música')),
            // Andando: cuenta regresiva grande, "+10 min" y "Cancelar".
            AnimatedSize(
              duration: kAnim,
              curve: kAnimCurve,
              child: st == null
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(tr('La música baja de a poco y se pausa sola. Ideal para dormirse escuchando.'),
                          style: TextStyle(fontSize: 13, height: 1.4, color: p.muted, fontWeight: FontWeight.w500)),
                    )
                  : Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                      decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (16) : 0)),
                      child: Row(children: [
                        Icon(Icons.bedtime_rounded, color: p.accentInk, size: 26),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(st.endOfTrack ? tr('Para al terminar esta canción') : tr('La música para en'),
                                style: TextStyle(fontSize: 12.5, color: p.text, fontWeight: FontWeight.w600)),
                            if (!st.endOfTrack)
                              Text(sleepLeftText(st),
                                  style: TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      color: p.strong,
                                      fontFeatures: const [FontFeature.tabularFigures()])),
                          ]),
                        ),
                        if (!st.endOfTrack)
                          TextButton(
                            onPressed: () => audio.sleepIn(st.left + const Duration(minutes: 10)),
                            child: Text(tr('+10 min'), style: TextStyle(color: p.accentInk, fontWeight: FontWeight.w800)),
                          ),
                        TextButton(
                          onPressed: () => audio.cancelSleep(),
                          child: Text(tr('Cancelar'), style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
            ),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.4,
              children: [
                for (final m in _options) option(label(m), () => audio.sleepIn(Duration(minutes: m))),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: option(tr('Al terminar esta canción'), () => audio.sleepAfterTrack()),
            ),
          ]),
        );
      },
    );
  }
}

/// Botón del reproductor grande en el CELULAR (fila de abajo). Mismo tamaño y
/// color que sus vecinos cuando está apagado; prendido muestra el tiempo.
class SleepIconButton extends StatelessWidget {
  const SleepIconButton({super.key});
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ValueListenableBuilder<SleepState?>(
      valueListenable: _sleep,
      builder: (context, st, _) {
        final on = st != null;
        final (fill, ink) = toggleColors(p);
        return Tooltip(
          message: tr('Temporizador para dormir'),
          child: InkWell(
            borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
            onTap: () => showSleepTimer(context),
            // Prendido: píldora RELLENA con el color de la carátula (con
            // contraste) y un saltito al activarse, como los demás botones.
            child: TweenAnimationBuilder<double>(
              key: ValueKey(on),
              tween: Tween(begin: on ? 0.8 : 0.92, end: 1),
              duration: Duration(milliseconds: on ? 420 : 220),
              curve: on ? Curves.elasticOut : Curves.easeOutCubic,
              builder: (_, k, child) => Transform.scale(scale: k, child: child),
              child: AnimatedContainer(
              duration: kAnimFast,
              curve: kAnimCurve,
              height: 40,
              padding: EdgeInsets.symmetric(horizontal: on ? 12 : 8),
              decoration: BoxDecoration(
                color: on ? fill : Colors.transparent,
                borderRadius: BorderRadius.circular(kRedondeo ? (999) : 0),
                boxShadow: [BoxShadow(color: fill.withValues(alpha: on ? 0.4 : 0), blurRadius: 12, spreadRadius: -2)],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(on ? Icons.bedtime_rounded : Icons.bedtime_outlined, size: 22, color: on ? ink : p.muted),
                AnimatedSize(
                  duration: kAnimFast,
                  curve: kAnimCurve,
                  child: on
                      ? Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(st.endOfTrack ? tr('Fin') : sleepLeftText(st),
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                  fontFeatures: const [FontFeature.tabularFigures()])),
                        )
                      : const SizedBox.shrink(),
                ),
              ]),
            ),
            ),
          ),
        );
      },
    );
  }
}

/// PC, barra de abajo: aparece SÓLO con el temporizador andando (no suma un
/// ícono fijo a la barra).
class SleepIndicator extends StatelessWidget {
  const SleepIndicator({super.key});
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ValueListenableBuilder<SleepState?>(
      valueListenable: _sleep,
      builder: (context, st, _) => AnimatedSwitcher(
        duration: kAnimFast,
        transitionBuilder: fadeScaleTransition,
        child: st == null
            ? const SizedBox.shrink(key: ValueKey('off'))
            : Padding(
                key: const ValueKey('on'),
                padding: const EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: tr('Temporizador para dormir: tocá para cambiarlo o cancelarlo'),
                  child: Material(
                    color: toggleColors(p).$1,
                    shape: (kRedondeo ? const StadiumBorder() : const RoundedRectangleBorder()),
                    child: InkWell(
                      customBorder: (kRedondeo ? const StadiumBorder() : const RoundedRectangleBorder()),
                      onTap: () => showSleepTimer(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.bedtime_rounded, size: 16, color: toggleColors(p).$2),
                          const SizedBox(width: 5),
                          Text(st.endOfTrack ? tr('Fin') : sleepLeftText(st),
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: toggleColors(p).$2,
                                  fontFeatures: const [FontFeature.tabularFigures()])),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
