/// Una canción de la biblioteca.
///
/// Se construye una sola vez al escanear (ver services/scanner.dart) y se guarda
/// en caché como JSON. `size` y `modified` permiten saber, en el próximo escaneo,
/// si el archivo cambió; si no cambió, no se vuelven a leer sus etiquetas.
class Track {
  final String path;
  final String title;
  final String artist;
  final String album;
  final String albumArtist;
  final int? trackNo;
  final int? discNo;
  final int? year;
  final String? genre;

  /// Duración en milisegundos. Puede faltar en formatos cuyas etiquetas no la
  /// informan (WMA, APE...); en ese caso se completa al reproducir.
  int? durationMs;

  /// Ruta de la carátula: imagen extraída a la caché o imagen suelta de la
  /// carpeta. Si la canción no trae, Library le asigna la de su álbum.
  String? coverPath;

  final int size;
  final int modified;

  /// true = datos provisorios (solo nombre de archivo y carpeta): todavía no se
  /// leyeron las etiquetas, o falló la lectura. El próximo escaneo lo reintenta.
  final bool partial;

  /// true = el archivo no trae nombre de álbum y se usó el nombre de la
  /// carpeta (o "Álbum desconocido"). Esas canciones NO comparten carátula
  /// entre sí: en una carpeta como Descargas hay de todo y no son un álbum.
  final bool albumFromFolder;

  /// Enlace guardado en la etiqueta URL (p. ej. el video de YouTube del tema).
  final String? url;

  /// Resto de las etiquetas (compositor, comentario, BPM, valoración, año
  /// original, discográfica…), con los nombres de `Tag` (services/tag_url.dart).
  /// Sólo se muestran en "Información"; vacío si el archivo no trae ninguna.
  final Map<String, String> extra;

  Track({
    required this.path,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumArtist,
    this.trackNo,
    this.discNo,
    this.year,
    this.genre,
    this.durationMs,
    this.coverPath,
    required this.size,
    required this.modified,
    this.partial = false,
    this.albumFromFolder = false,
    this.url,
    this.extra = const {},
  });

  /// Semilla para la carátula generada cuando no hay imagen, con tres partes
  /// separadas por \u0001:  artista · álbum · pieza.
  ///  - el ARTISTA decide el color principal (sus canciones "se reconocen");
  ///  - el ÁLBUM, el segundo tono del degradado;
  ///  - la PIEZA (el álbum si es un disco real, el título si es suelta) decide
  ///    la esquina de las ondas y la letra de fondo.
  /// Así un disco entero comparte la misma carátula y una canción suelta tiene
  /// la suya, pero siempre con la "familia de color" de su artista.
  String get coverSeed => '$artist\u0001${albumFromFolder ? '' : album}\u0001${albumFromFolder ? title : album}';

  /// Carpeta que contiene el archivo (separador / o \ según el sistema).
  String get folder {
    final i = path.lastIndexOf(RegExp(r'[/\\]'));
    return i <= 0 ? path : path.substring(0, i);
  }

  /// Extensión en mayúsculas (FLAC, MP3...), para mostrar el formato.
  String get format {
    final i = path.lastIndexOf('.');
    return i < 0 ? '' : path.substring(i + 1).toUpperCase();
  }

  /// Clave que agrupa un álbum. Parte del NOMBRE del álbum normalizado
  /// (sin mayúsculas, espacios de más ni marcas de disco como "(Disc 2)" o
  /// "[CD 1]", así las partes de un álbum doble van juntas) y Library le suma
  /// un sufijo cuando hay DOS álbumes distintos con el mismo nombre (ver
  /// [assignAlbumGroups]): "Greatest Hits" de Queen y "Greatest Hits" de ABBA
  /// ya no se mezclan, pero un compilado de varios artistas sigue siendo uno.
  String get albumKey => groupKey ?? normAlbum(album);

  /// Clave de grupo asignada por [assignAlbumGroups] (null = sólo el nombre).
  String? groupKey;

  Map<String, dynamic> toJson() => {
        'p': path,
        't': title,
        'a': artist,
        'al': album,
        'aa': albumArtist,
        if (trackNo != null) 'n': trackNo,
        if (discNo != null) 'd': discNo,
        if (year != null) 'y': year,
        if (genre != null) 'g': genre,
        if (durationMs != null) 'ms': durationMs,
        if (coverPath != null) 'c': coverPath,
        's': size,
        'm': modified,
        if (partial) 'x': 1,
        if (albumFromFolder) 'af': 1,
        if (url != null) 'u': url,
        if (extra.isNotEmpty) 'e': extra,
      };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        path: j['p'] as String,
        title: j['t'] as String,
        artist: j['a'] as String,
        album: j['al'] as String,
        albumArtist: (j['aa'] as String?) ?? (j['a'] as String),
        trackNo: j['n'] as int?,
        discNo: j['d'] as int?,
        year: j['y'] as int?,
        genre: j['g'] as String?,
        durationMs: j['ms'] as int?,
        coverPath: j['c'] as String?,
        size: (j['s'] as int?) ?? 0,
        modified: (j['m'] as int?) ?? 0,
        partial: j['x'] == 1,
        albumFromFolder: j['af'] == 1,
        url: j['u'] as String?,
        extra: (j['e'] as Map?)?.map((k, v) => MapEntry(k as String, v.toString())) ?? const {},
      );
}

String normAlbum(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[\(\[]?\s*(disc|disco|cd)\s*\d+\s*[\)\]]?\s*$'), '')
    .replaceAll(RegExp(r'\s*[-–:]\s*$'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Carpeta "del disco": si la canción está en una subcarpeta de disco
/// ("CD1", "Disc 2", "Disco 1") se usa la carpeta de arriba, que es el álbum.
String albumFolderOf(Track t) {
  var f = t.folder;
  final name = f.substring(f.lastIndexOf(RegExp(r'[/\\]')) + 1);
  if (RegExp(r'^(cd|disc|disk|disco)\s*[-_]?\s*\d+$', caseSensitive: false).hasMatch(name.trim())) {
    final i = f.lastIndexOf(RegExp(r'[/\\]'));
    if (i > 0) f = f.substring(0, i);
  }
  return f.toLowerCase();
}

/// Separa los álbumes que sólo COMPARTEN EL NOMBRE.
///
/// Las canciones con el mismo nombre de álbum se dividen primero por su
/// ARTISTA DEL ÁLBUM (que, si la etiqueta no lo trae, es el artista del tema).
/// Después se vuelven a juntar los pedazos que están en la MISMA carpeta (o en
/// subcarpetas "CD1"/"CD2" de la misma carpeta): un compilado sin "artista del
/// álbum" tiene un artista distinto por tema, pero está todo en una carpeta.
/// (Una carpeta "de todo" como Descargas también junta: si un compilado está
/// suelto ahí sin "artista del álbum", es preferible verlo entero que partido
/// en un álbum por artista, que era la queja original.)
///
/// Resultado: cada canción recibe en [Track.groupKey] el nombre normalizado
/// del álbum y, si ese nombre lo usan dos discos distintos, un sufijo que los
/// diferencia. Si sólo hay un disco con ese nombre, la clave es la de siempre.
void assignAlbumGroups(List<Track> list) {
  final byName = <String, List<Track>>{};
  for (final t in list) {
    t.groupKey = null;
    byName.putIfAbsent(normAlbum(t.album), () => []).add(t);
  }
  for (final e in byName.entries) {
    final tracks = e.value;
    // Pedazos por artista del álbum.
    final parts = <String, List<Track>>{};
    for (final t in tracks) {
      final k = looseKey(t.albumArtist);
      parts.putIfAbsent(k.isEmpty ? t.albumArtist.toLowerCase() : k, () => []).add(t);
    }
    if (parts.length == 1) continue;
    // Unión de pedazos que comparten carpeta (unión-búsqueda sencilla).
    final keys = parts.keys.toList();
    final parent = {for (final k in keys) k: k};
    String find(String k) {
      while (parent[k] != k) {
        k = parent[k] = parent[parent[k]!]!;
      }
      return k;
    }

    final folderOwner = <String, String>{};
    for (final k in keys) {
      for (final t in parts[k]!) {
        final f = albumFolderOf(t);
        final o = folderOwner[f];
        if (o == null) {
          folderOwner[f] = k;
        } else {
          final a = find(o), b = find(k);
          if (a != b) parent[b] = a;
        }
      }
    }
    final roots = {for (final k in keys) find(k)};
    if (roots.length == 1) continue;
    for (final k in keys) {
      final r = find(k);
      for (final t in parts[k]!) {
        t.groupKey = '${e.key}\u0001$r';
      }
    }
  }
}

/// Clave para comparar nombres de artista o género sin importar mayúsculas,
/// tildes de más, guiones ni espacios ("Hip-Hop" = "hip hop" = "HipHop").
/// Conserva letras y números de CUALQUIER idioma (japonés, árabe, coreano,
/// ruso…): antes sólo quedaban a-z y 0-9, y un artista o género escrito en
/// otro alfabeto se quedaba sin clave y desaparecía de su sección.
final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);

String looseKey(String s) {
  const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const to = 'aaaaaeeeeiiiiooooouuuunc';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    final c = i >= 0 ? to[i] : ch;
    if (_letterOrDigit.hasMatch(c)) b.write(c);
  }
  return b.toString();
}

/// Separa los artistas de una canción con colaboraciones.
///  · "feat.", "ft.", "featuring", " x ", " vs ", ";" y " / " siempre separan.
///  · "&" y "," separan SÓLO si alguna de las partes existe como artista
///    propio en la biblioteca ([known]): así "Skrillex & Diplo" se separa,
///    pero "Mumford & Sons" o "Earth, Wind & Fire" quedan enteros.
///  · Nunca se parte si queda un pedazo de menos de 3 letras ("AC/DC").
List<String> splitArtists(String a, {Set<String> known = const {}}) {
  List<String> cut(String s, RegExp r) => s.split(r).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  final strong = RegExp(r'\s*(?:;|\s/\s|\bfeat\.?\s|\bft\.?\s|\bfeaturing\s|\(feat\.?\s|\s+x\s+|\s+vs\.?\s+)\s*', caseSensitive: false);
  var parts = cut(a.replaceAll(')', ''), strong);
  // (2 caracteres alcanzan: hay artistas japoneses o chinos de 2 letras.)
  if (parts.length > 1 && parts.any((p) => p.runes.length < 2)) parts = [a];
  final out = <String>[];
  for (final p in parts) {
    final weak = cut(p, RegExp(r'\s*(?:&|,)\s*'));
    final ok = weak.length > 1 &&
        weak.every((w) => w.runes.length >= 2) &&
        weak.any((w) => known.contains(looseKey(w)));
    out.addAll(ok ? weak : [p]);
  }
  return out.isEmpty ? [a] : out;
}

/// Agrupaciones derivadas de la lista de canciones (no se guardan: se recalculan).
class Album {
  final String name;

  /// Artista del álbum, o "Varios artistas" si es un compilado.
  final String artist;
  final List<Track> tracks;
  Album(this.name, this.artist, this.tracks);
  String? get coverPath {
    for (final t in tracks) {
      if (t.coverPath != null) return t.coverPath;
    }
    return null;
  }

  int? get year {
    for (final t in tracks) {
      if (t.year != null) return t.year;
    }
    return null;
  }
}

class Artist {
  final String name;
  final List<Track> tracks;
  final int albumCount;
  Artist(this.name, this.tracks, this.albumCount);
}

class Genre {
  final String name;
  final List<Track> tracks;
  Genre(this.name, this.tracks);
  String? get coverPath {
    for (final t in tracks) {
      if (t.coverPath != null) return t.coverPath;
    }
    return null;
  }
}

class Folder {
  final String path;
  final List<Track> tracks;
  Folder(this.path, this.tracks);
  String get name {
    final i = path.lastIndexOf(RegExp(r'[/\\]'));
    return i < 0 ? path : path.substring(i + 1);
  }
}

/// Géneros de una etiqueta. Se separan "Rock; Pop", "Rock, Pop" o "Rock | Pop"
/// y se traducen los códigos numéricos de ID3 ("(17)" o "17" → "Rock").
/// "RX" (remix) y "CR" (cover) son marcas de ID3, no géneros: se descartan.
List<String> genresOf(String? raw) {
  if (raw == null) return const [];
  var s = raw.trim();
  if (s.isEmpty) return const [];
  // "(17)Rock", "(17)" o "17" → nombre del género.
  s = s.replaceAllMapped(RegExp(r'\((\d{1,3})\)'), (m) => ';${_id3Genre(int.parse(m[1]!)) ?? ''};');
  final out = <String>[];
  for (var p in s.split(RegExp(r'\s*[;,|\u0000]\s*'))) {
    p = p.trim();
    if (p.isEmpty || p == 'RX' || p == 'CR') continue;
    final n = int.tryParse(p);
    if (n != null) {
      final g = _id3Genre(n);
      if (g != null) out.add(g);
      continue;
    }
    // Primera letra en mayúscula ("dubstep" → "Dubstep"), sin tocar el resto ("EDM").
    final name = p[0].toUpperCase() + p.substring(1);
    if (!out.any((o) => looseKey(o) == looseKey(name))) out.add(name);
  }
  return out;
}

String? _id3Genre(int n) => n >= 0 && n < _id3.length ? _id3[n] : null;

const _id3 = [
  'Blues', 'Classic Rock', 'Country', 'Dance', 'Disco', 'Funk', 'Grunge', 'Hip-Hop', 'Jazz', 'Metal', //
  'New Age', 'Oldies', 'Other', 'Pop', 'R&B', 'Rap', 'Reggae', 'Rock', 'Techno', 'Industrial', //
  'Alternative', 'Ska', 'Death Metal', 'Pranks', 'Soundtrack', 'Euro-Techno', 'Ambient', 'Trip-Hop', 'Vocal', 'Jazz+Funk', //
  'Fusion', 'Trance', 'Classical', 'Instrumental', 'Acid', 'House', 'Game', 'Sound Clip', 'Gospel', 'Noise', //
  'Alternative Rock', 'Bass', 'Soul', 'Punk', 'Space', 'Meditative', 'Instrumental Pop', 'Instrumental Rock', 'Ethnic', 'Gothic', //
  'Darkwave', 'Techno-Industrial', 'Electronic', 'Pop-Folk', 'Eurodance', 'Dream', 'Southern Rock', 'Comedy', 'Cult', 'Gangsta', //
  'Top 40', 'Christian Rap', 'Pop-Funk', 'Jungle', 'Native American', 'Cabaret', 'New Wave', 'Psychedelic', 'Rave', 'Showtunes', //
  'Trailer', 'Lo-Fi', 'Tribal', 'Acid Punk', 'Acid Jazz', 'Polka', 'Retro', 'Musical', 'Rock & Roll', 'Hard Rock', //
  'Folk', 'Folk-Rock', 'National Folk', 'Swing', 'Fast Fusion', 'Bebop', 'Latin', 'Revival', 'Celtic', 'Bluegrass', //
  'Avantgarde', 'Gothic Rock', 'Progressive Rock', 'Psychedelic Rock', 'Symphonic Rock', 'Slow Rock', 'Big Band', 'Chorus', 'Easy Listening', 'Acoustic', //
  'Humour', 'Speech', 'Chanson', 'Opera', 'Chamber Music', 'Sonata', 'Symphony', 'Booty Bass', 'Primus', 'Porn Groove', //
  'Satire', 'Slow Jam', 'Club', 'Tango', 'Samba', 'Folklore', 'Ballad', 'Power Ballad', 'Rhythmic Soul', 'Freestyle', //
  'Duet', 'Punk Rock', 'Drum Solo', 'A Cappella', 'Euro-House', 'Dance Hall', //
];
