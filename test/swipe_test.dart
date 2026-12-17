// Gesto de "deslizar para cambiar de canción" (TrackSwipe, theme.dart).
// Un clic con un temblorcito del mouse NO puede cambiar ni reiniciar la canción.
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/ui/theme.dart';

String _run(List<double> moves, double velocity) {
  final s = TrackSwipe();
  var r = 'nada';
  s.start(DragStartDetails());
  for (final m in moves) {
    s.update(DragUpdateDetails(globalPosition: Offset.zero, delta: Offset(m, 0), primaryDelta: m));
  }
  final click = s.end(DragEndDetails(velocity: Velocity(pixelsPerSecond: Offset(velocity, 0)), primaryVelocity: velocity),
      next: () => r = 'siguiente', previous: () => r = 'anterior');
  return click ? 'clic' : r;
}

void main() {
  test('clic con temblor rápido hacia la derecha = clic (no "anterior")', () {
    expect(_run([1, 2, 1], 900), 'clic');
  });
  test('movimiento corto rápido no cambia de canción', () {
    expect(_run([10, 10, 10], 1200), 'nada');
  });
  test('deslizar de verdad cambia de canción', () {
    expect(_run([30, 30, 30], 800), 'anterior');
    expect(_run([-40, -40, -40], -200), 'siguiente');
  });
}
