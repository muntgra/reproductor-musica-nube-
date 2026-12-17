// PRUEBAS DE LA CONEXIÓN CON LA PC (services/pc_link.dart): el servidor de la PC
// de verdad (sockets reales, en esta misma máquina) y un «celular» que le habla.
// Canciones y carátulas INVENTADAS (archivos temporales).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/core.dart';
import 'package:reproductor/models/track.dart';
import 'package:reproductor/services/library.dart';
import 'package:reproductor/services/pc_link.dart';
import 'package:reproductor/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

late Directory _dir;
late File _cancion, _tapa, _secreto;

Future<(int, Map<String, String>, List<int>)> _pedir(String metodo, String ruta,
    {Map<String, String> cab = const {}, Object? cuerpo}) async {
  final c = HttpClient();
  try {
    final q = await c.openUrl(metodo, Uri.parse('http://127.0.0.1:$puertoMusica$ruta'));
    cab.forEach(q.headers.set);
    if (cuerpo != null) {
      q.headers.contentType = ContentType.json;
      q.add(utf8.encode(jsonEncode(cuerpo)));
    }
    final r = await q.close();
    final bytes = <int>[];
    await for (final b in r) {
      bytes.addAll(b);
    }
    final h = <String, String>{};
    r.headers.forEach((k, v) => h[k] = v.join(','));
    return (r.statusCode, h, bytes);
  } finally {
    c.close();
  }
}

Map _json(List<int> b) => jsonDecode(utf8.decode(b)) as Map;

void main() {
  late ConexionPc pc;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    settings = await Settings.load();
    library = Library(settings);
    _dir = Directory.systemTemp.createTempSync('nube_');
    _cancion = File('${_dir.path}/Banda Inventada - Tema de Prueba.mp3')..writeAsBytesSync(List.generate(10000, (i) => i % 256));
    _tapa = File('${_dir.path}/cover.jpg')..writeAsBytesSync(List.filled(500, 7));
    _secreto = File('${_dir.path}/secreto.txt')..writeAsStringSync('no se tiene que poder leer');
    library.ponerParaPrueba([
      Track(
        path: _cancion.path,
        title: 'Tema de Prueba',
        artist: 'Banda Inventada',
        album: 'Disco Inventado',
        albumArtist: 'Banda Inventada',
        coverPath: _tapa.path,
        size: 10000,
        modified: 1,
      ),
    ]);
    pc = ConexionPc()..miId = 'pc-de-prueba-0001';
    await pc.iniciarPc();
    await pc.cambiarCompartir(true);
    expect(pc.compartiendo, isTrue, reason: pc.error);
  });

  tearDownAll(() async {
    await pc.cambiarCompartir(false);
    _dir.deleteSync(recursive: true);
  });

  test('direcciones de la casa sí; de internet no', () {
    expect(ConexionPc.esPrivada('192.168.0.10'), isTrue);
    expect(ConexionPc.esPrivada('10.0.0.5'), isTrue);
    expect(ConexionPc.esPrivada('172.20.1.1'), isTrue);
    expect(ConexionPc.esPrivada('127.0.0.1'), isTrue);
    expect(ConexionPc.esPrivada('8.8.8.8'), isFalse);
    expect(ConexionPc.esPrivada('172.40.1.1'), isFalse);
    expect(ConexionPc.huella('C:\\Música\\a.jpg'), ConexionPc.huella('C:\\Música\\a.jpg'));
    expect(ConexionPc.huella('a'), isNot(ConexionPc.huella('b')));
  });

  test('conectar un celular: sin código no, con código errado no, con el bueno una sola vez', () async {
    final (s0, _, b0) = await _pedir('GET', '/hola');
    expect(s0, 200);
    expect(_json(b0)['app'], 'musicajbnube');
    expect(_json(b0)['canciones'], 1);

    // sin código vigente
    var (_, _, b) = await _pedir('POST', '/emparejar', cuerpo: {'codigo': '123456', 'id': 'celular-de-prueba', 'nombre': 'Celu'});
    expect(_json(b)['error'], isNotNull);

    final codigo = pc.nuevoCodigo();
    final errado = codigo == '111111' ? '222222' : '111111';
    (_, _, b) = await _pedir('POST', '/emparejar', cuerpo: {'codigo': errado, 'id': 'celular-de-prueba', 'nombre': 'Celu'});
    expect(_json(b)['error'], 'Código incorrecto.');

    (_, _, b) = await _pedir('POST', '/emparejar', cuerpo: {'codigo': codigo, 'id': 'celular-de-prueba', 'nombre': 'Celu'});
    final clave = _json(b)['clave'] as String;
    expect(clave.length, 64);
    expect(pc.aparatos.single.nombre, 'Celu');

    // el mismo código ya no sirve
    (_, _, b) = await _pedir('POST', '/emparejar', cuerpo: {'codigo': codigo, 'id': 'otro-celular-1', 'nombre': 'Otro'});
    expect(_json(b)['error'], isNotNull);
    expect(pc.aparatos, hasLength(1));
  });

  test('5 códigos errados anulan el código', () async {
    final codigo = pc.nuevoCodigo();
    final errado = codigo == '111111' ? '222222' : '111111';
    for (var i = 0; i < 5; i++) {
      await _pedir('POST', '/emparejar', cuerpo: {'codigo': errado, 'id': 'intruso-0000', 'nombre': 'x'});
    }
    final (_, _, b) = await _pedir('POST', '/emparejar', cuerpo: {'codigo': codigo, 'id': 'intruso-0000', 'nombre': 'x'});
    expect(_json(b)['error'], isNotNull, reason: 'después de 5 errores ni el bueno sirve');
  });

  test('biblioteca, audio por partes, carátula y letra: solo con la clave y solo lo de la biblioteca', () async {
    final a = pc.aparatos.firstWhere((x) => x.id == 'celular-de-prueba');
    final cab = {'x-aparato': a.id, 'x-clave': a.clave};

    // sin clave / con clave mala
    var (s, _, _) = await _pedir('GET', '/biblioteca');
    expect(s, 401);
    (s, _, _) = await _pedir('GET', '/biblioteca', cab: {'x-aparato': a.id, 'x-clave': 'f' * 64});
    expect(s, 401);

    // la lista (y «sin cambios» si no cambió)
    var (s1, _, b1) = await _pedir('GET', '/biblioteca', cab: cab);
    expect(s1, 200);
    final lista = _json(b1);
    expect((lista['tracks'] as List).single['t'], 'Tema de Prueba');
    (s1, _, b1) = await _pedir('GET', '/biblioteca?rev=${Uri.encodeQueryComponent(lista['rev'] as String)}', cab: cab);
    expect(_json(b1)['sinCambios'], isTrue);

    // audio entero
    final p = Uri.encodeQueryComponent(_cancion.path);
    var (s2, h2, b2) = await _pedir('GET', '/audio?p=$p', cab: cab);
    expect(s2, 200);
    expect(b2.length, 10000);
    expect(h2['accept-ranges'], 'bytes');
    // por partes (adelantar)
    (s2, h2, b2) = await _pedir('GET', '/audio?p=$p', cab: {...cab, 'range': 'bytes=1000-1999'});
    expect(s2, 206);
    expect(b2.length, 1000);
    expect(b2.first, 1000 % 256);
    expect(h2['content-range'], 'bytes 1000-1999/10000');
    (s2, _, b2) = await _pedir('GET', '/audio?p=$p', cab: {...cab, 'range': 'bytes=9990-'});
    expect(s2, 206);
    expect(b2.length, 10);
    (s2, _, _) = await _pedir('GET', '/audio?p=$p', cab: {...cab, 'range': 'bytes=20000-'});
    expect(s2, 416);

    // un archivo que NO está en la biblioteca: nunca
    (s2, _, b2) = await _pedir('GET', '/audio?p=${Uri.encodeQueryComponent(_secreto.path)}', cab: cab);
    expect(s2, 404);
    (s2, _, b2) = await _pedir('GET', '/tapa?p=${Uri.encodeQueryComponent(_secreto.path)}', cab: cab);
    expect(s2, 404);
    expect(utf8.decode(b2), isNot(contains('no se tiene que poder leer')));

    // la carátula sí
    (s2, _, b2) = await _pedir('GET', '/tapa?p=${Uri.encodeQueryComponent(_tapa.path)}', cab: cab);
    expect(s2, 200);
    expect(b2.length, 500);

    // letra (este archivo inventado no trae): responde vacío, sin error
    (s2, _, b2) = await _pedir('GET', '/letra?p=$p', cab: cab);
    expect(s2, 200);
    expect(_json(b2), isEmpty);
  });

  test('desconectar un celular le quita el acceso', () async {
    final a = pc.aparatos.firstWhere((x) => x.id == 'celular-de-prueba');
    final cab = {'x-aparato': a.id, 'x-clave': a.clave};
    pc.desconectarAparato(a.id);
    final (s, _, _) = await _pedir('GET', '/biblioteca', cab: cab);
    expect(s, 401);
  });

  test('el celular encuentra la PC en el Wi-Fi (timbre)', () async {
    final cel = ConexionPc();
    final encontradas = await cel.buscar(espera: const Duration(milliseconds: 900));
    // (en algunas máquinas de prueba la difusión está bloqueada: si aparece, tiene que ser esta)
    for (final e in encontradas) {
      expect(e.id, 'pc-de-prueba-0001');
      expect(e.canciones, 1);
    }
    final directa = await cel.probar('127.0.0.1');
    expect(directa?.id, 'pc-de-prueba-0001');
  });

  test('el celular: se conecta con el código, trae la lista de la PC y arma la dirección de cada canción', () async {
    final codigo = pc.nuevoCodigo();
    final encontrada = await conexionPc.probar('127.0.0.1');
    expect(encontrada, isNotNull);
    conexionPc.miId = 'celular-global-01';
    expect(await conexionPc.emparejar(encontrada!, codigo), isNull);
    expect(conexionPc.usando, isTrue);
    expect(library.dePc, isTrue);
    // (en esta prueba la «PC» y el «celular» comparten la misma biblioteca en
    // memoria: al pasar el celular a la música de la PC, se vació también lo que
    // la PC comparte; se la vuelve a llenar y se pide la lista otra vez)
    for (var i = 0; i < 100 && conexionPc.trayendo; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    library.ponerParaPrueba([
      Track(path: _cancion.path, title: 'Tema de Prueba', artist: 'Banda Inventada', album: 'Disco Inventado', albumArtist: 'Banda Inventada', size: 10000, modified: 1),
    ]);
    await conexionPc.sincronizar(forzar: true);
    expect(conexionPc.estado, EstadoPc.conectada, reason: conexionPc.error);
    expect(library.tracks.single.title, 'Tema de Prueba');
    expect(conexionPc.urlAudio(_cancion.path), startsWith('http://127.0.0.1:$puertoMusica/audio?p='));
    expect(conexionPc.cabeceras['x-aparato'], 'celular-global-01');
    // (sin desconectar: eso vuelve a escanear este aparato)
    conexionPc.usarPc = false;
    conexionPc.revisarCadaTanto();
  });

  test('QR: lo que muestra la PC se lee bien, y uno ajeno o roto no', () async {
    final codigo = pc.nuevoCodigo();
    final link = await pc.linkQr();
    expect(link, startsWith('musicajbnube://conectar?'));
    expect(Uri.parse(link).queryParameters['c'], codigo);
    final hecho = ConexionPc.leerQr('musicajbnube://conectar?id=pc-1&n=PC-Inventada&c=123456&ip=192.168.0.10,10.0.0.7,8.8.8.8&p=47830&v=1');
    expect(hecho?.codigo, '123456');
    expect(hecho?.nombre, 'PC-Inventada');
    expect(hecho?.ips, ['192.168.0.10', '10.0.0.7'], reason: 'una dirección de internet no se usa');
    expect(ConexionPc.leerQr('https://ejemplo.com'), isNull);
    expect(ConexionPc.leerQr('musicajbnube://conectar?c=12&ip=192.168.0.10'), isNull);
    expect(ConexionPc.leerQr('musicajbnube://conectar?c=123456&ip=8.8.8.8'), isNull);
    expect(ConexionPc.leerQr('seriejb://conectar?c=123456&ip=192.168.0.10'), isNull);
  });

  test('QR: el celular se conecta solo con lo que lee', () async {
    pc.nuevoCodigo();
    final link = (await pc.linkQr()).replaceFirst(RegExp(r'ip=[^&]*'), 'ip=127.0.0.1');
    conexionPc.miId = 'celular-qr-000001';
    expect(await conexionPc.conectarConQr(link), isNull);
    expect(conexionPc.pcId, 'pc-de-prueba-0001');
    expect(conexionPc.ipsConocidas, contains('127.0.0.1'));
    expect(pc.aparatos.any((a) => a.id == 'celular-qr-000001'), isTrue);
    // un código ya usado no vuelve a servir
    conexionPc.miId = 'celular-qr-000002';
    expect(await conexionPc.conectarConQr(link), isNotNull);
    conexionPc.usarPc = false;
    conexionPc.revisarCadaTanto();
  });
}
