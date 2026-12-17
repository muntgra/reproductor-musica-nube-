// Historial de la interfaz de PC (botones Atrás / Adelante del mouse).
import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/ui/desktop.dart';

DetailData _d(String t) => DetailData('album', t, '', null, const []);

void main() {
  test('Atrás y Adelante recorren secciones y detalles como un navegador', () {
    final n = DesktopNav();
    expect(n.historyBack(), isFalse); // nada para volver
    n.go(Section.albums);
    n.open(_d('A'));
    n.open(_d('B'));
    expect(n.detail!.title, 'B');
    expect(n.historyBack(), isTrue);
    expect(n.detail!.title, 'A');
    n.historyBack();
    expect(n.detail, isNull);
    expect(n.section, Section.albums);
    n.historyBack();
    expect(n.section, Section.home);
    expect(n.historyBack(), isFalse);
    n.historyForward();
    n.historyForward();
    expect(n.detail!.title, 'A');
    // Ir a un lugar nuevo borra el "Adelante".
    n.go(Section.genres);
    expect(n.canGoForward, isFalse);
  });

  test('Esc cierra el detalle y Atrás no lo vuelve a abrir por error', () {
    final n = DesktopNav();
    n.go(Section.albums);
    n.open(_d('A'));
    n.back(); // Esc
    expect(n.detail, isNull);
    n.historyBack();
    expect(n.section, Section.home);
  });

  test('una búsqueda escrita se borra antes de volver', () {
    final n = DesktopNav();
    n.go(Section.artists);
    n.setQuery('hola');
    expect(n.historyBack(), isTrue);
    expect(n.query, '');
    expect(n.section, Section.artists);
  });

  test('tocar la sección en la que ya se está no agrega pasos', () {
    final n = DesktopNav();
    n.go(Section.albums);
    n.go(Section.albums);
    n.historyBack();
    expect(n.section, Section.home);
  });
}
