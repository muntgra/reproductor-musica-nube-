// Texto "sin tildes ni mayúsculas" para buscar y ordenar (foldText).
import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/ui/view_prefs.dart';

void main() {
  test('quita tildes y mayúsculas, deja todo lo demás igual', () {
    expect(foldText('Canción'), 'cancion');
    expect(foldText('ÁRBOL Ñandú Pingüino'), 'arbol ñandu pinguino'.replaceAll('ñ', 'n'));
    expect(foldText('plain ascii 123'), 'plain ascii 123');
    expect(foldText('夜に駆ける 🎵'), '夜に駆ける 🎵');
    expect(foldText(''), '');
  });

  test('buscar varias palabras sin importar tildes', () {
    expect(matchesQuery('Canción de Amor', 'cancion amor'), isTrue);
    expect(matchesQuery('Canción de Amor', 'cancion odio'), isFalse);
  });
}
