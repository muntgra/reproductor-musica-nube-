// PRUEBAS: álbumes, artistas y géneros se agrupan cada uno por lo suyo.

import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/models/track.dart';

void main() {
  test('Un compilado con temas de varios artistas es UN solo álbum', () {
    expect(normAlbum('Dubstep Hits 2024'), normAlbum('dubstep hits 2024 '));
    expect(normAlbum('Mi Disco (Disc 1)'), normAlbum('Mi Disco [CD 2]'));
  });

  test('Colaboraciones: se separan los artistas', () {
    expect(splitArtists('Skrillex feat. Diplo'), ['Skrillex', 'Diplo']);
    expect(splitArtists('Excision x Subtronics'), ['Excision', 'Subtronics']);
    expect(splitArtists('Skrillex & Diplo', known: {'skrillex'}), ['Skrillex', 'Diplo']);
  });

  test('Bandas con & o con / no se rompen', () {
    expect(splitArtists('Mumford & Sons', known: {'mumfordsons'}), ['Mumford & Sons']);
    expect(splitArtists('AC/DC'), ['AC/DC']);
    expect(splitArtists('Earth, Wind & Fire'), ['Earth, Wind & Fire']);
  });

  test('Géneros: códigos ID3, varios géneros y escrituras distintas', () {
    expect(genresOf('(17)'), ['Rock']);
    expect(genresOf('7'), ['Hip-Hop']);
    expect(genresOf('Dubstep; EDM'), ['Dubstep', 'EDM']);
    expect(genresOf('dubstep'), ['Dubstep']);
    expect(looseKey('Hip-Hop'), looseKey('hip hop'));
    expect(genresOf(''), isEmpty);
  });
}
