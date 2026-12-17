// =============================================================================
//  CONEXIÓN CON LA PC — lo que hace distinta a «Música JB Nube» de Música JB
// =============================================================================
//
//  LA IDEA: la música vive en la PC. La app de la PC la COMPARTE dentro del Wi-Fi
//  de la casa y el celular la ESCUCHA desde ahí, sin copiar canciones al
//  teléfono (no ocupa lugar). El resto de la app es Música JB tal cual.
//
//  ── EN LA PC (Windows): «Compartir mi música con el celular» (Ajustes) ──────
//   · Un servidor chiquito dentro de la app, en el puerto [puertoMusica] (TCP), y
//     un «timbre» en [puertoBuscar] (UDP) para que el celular la encuentre en el
//     Wi-Fi sin escribir direcciones.
//   · CONECTAR un celular: la PC muestra un código de 6 números (vale 5 minutos,
//     sirve UNA vez, se anula con 5 intentos errados) que se escribe en el
//     celular. A cambio, el celular recibe una CLAVE propia y larga (32 bytes al
//     azar) que manda en cada pedido. «Desconectar» la borra y ese celular ya no
//     entra.
//   · Qué contesta (solo a un celular conectado):
//       /biblioteca  la lista de canciones (lo mismo que la PC ya tiene leído:
//                    títulos, artistas, álbumes, años, carátulas…), comprimida;
//                    si no cambió desde la última vez, solo «sin cambios»;
//       /audio       el ARCHIVO de una canción, por partes (para adelantar sin
//                    bajarlo entero);
//       /tapa        una carátula;
//       /letra       la letra (de la etiqueta o del .lrc al lado del archivo).
//     SOLO entrega archivos que están en la biblioteca: nunca cualquier archivo
//     de la PC aunque se lo pidan (/audio sólo canciones de la biblioteca,
//     /tapa sólo sus carátulas). Nada sale de la red de la casa.
//
//  ── EN EL CELULAR: «Música de la PC» (Ajustes) ──────────────────────────────
//   · BUSCAR la PC en el Wi-Fi (o escribir su dirección), poner el código y
//     listo: queda conectado para siempre.
//   · Con «Escuchar la música de la PC» encendido, la biblioteca del celular ES la
//     de la PC: se baja la lista (y las carátulas, que son livianas) y cada
//     canción se escucha directo desde la PC mientras suena. Se actualiza sola
//     al abrir la app, al volver a ella y cada 10 minutos.
//   · La biblioteca de la PC se guarda aparte (library_pc.json): abre al
//     instante aunque la PC esté apagada, y al apagar el interruptor vuelve la
//     música propia del celular, intacta.
//   · Si la PC cambió de dirección en el Wi-Fi (el router se la cambia a veces),
//     el celular la vuelve a encontrar solo por su identificador.
//
//  ── MÁS ADELANTE: ESCUCHAR CON DATOS (fuera de casa) ────────────────────────
//   Todo pasa por [ConexionPc.base] (la dirección de la PC). Para usarla desde
//   afuera alcanza con sumar una SEGUNDA dirección que se pruebe cuando la del
//   Wi-Fi no responde (por ejemplo, la de una red privada entre los dos
//   aparatos); el resto de la app no cambia.
// =============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../core.dart' show library;
import '../models/track.dart';
import 'files.dart';
import 'lyrics.dart';

const puertoMusica = 47830;
const puertoBuscar = 47831;

/// Versión del idioma entre PC y celular: si cambia, se avisa que hay que
/// actualizar la otra app.
const protocoloPc = 1;
const _saludo = 'MUSICAJBNUBE?';

/// Un celular conectado (lo guarda la PC).
class Aparato {
  Aparato(this.id, this.nombre, this.clave, {this.ultimo = 0});
  final String id;
  String nombre;
  final String clave;
  int ultimo;
  Map<String, dynamic> toJson() => {'id': id, 'nombre': nombre, 'clave': clave, 'ultimo': ultimo};
  static Aparato? leer(Object? j) {
    if (j is! Map) return null;
    final id = '${j['id'] ?? ''}', clave = '${j['clave'] ?? ''}';
    if (id.isEmpty || clave.length < 32) return null;
    return Aparato(id, '${j['nombre'] ?? 'Celular'}', clave, ultimo: (j['ultimo'] as num?)?.toInt() ?? 0);
  }
}

/// Una PC encontrada en el Wi-Fi.
class PcEncontrada {
  PcEncontrada(this.id, this.nombre, this.ip, this.canciones);
  final String id, nombre, ip;
  final int canciones;
}

enum EstadoPc { sinConectar, buscando, conectada, sinRespuesta }

class ConexionPc extends ChangeNotifier {
  // ── lo guardado ────────────────────────────────────────────────────────────
  /// Identificador de ESTE aparato (al azar, una sola vez).
  String miId = '';

  /// PC: compartir la música (servidor encendido).
  bool compartir = false;

  /// PC: mientras comparte, Windows no se suspende (la pantalla sí se apaga).
  bool despierta = true;

  /// PC: mientras comparte, la app se abre sola con Windows (en la bandeja).
  bool conWindows = true;

  /// PC: celulares conectados.
  final aparatos = <Aparato>[];

  /// Celular: la PC conectada.
  String? pcId, pcNombre, pcIp, clave;

  /// Celular: todas las direcciones de la PC (una PC puede tener varias: cable,
  /// Wi-Fi, adaptadores virtuales). Si la de siempre no responde, se prueban.
  final ipsConocidas = <String>[];

  /// Celular: la biblioteca es la de la PC.
  bool usarPc = false;

  /// Celular: cuándo se trajo la biblioteca por última vez.
  int ultimaSincro = 0;

  // ── el momento ─────────────────────────────────────────────────────────────
  EstadoPc estado = EstadoPc.sinConectar;
  String? error;
  /// Celular: trayendo la biblioteca / carátulas.
  bool trayendo = false;
  int tapasFaltan = 0;

  /// PC: el código para conectar un celular (null = no hay uno vigente).
  String? codigo;
  DateTime? vence;
  int _malos = 0;

  HttpServer? _http;
  RawDatagramSocket? _udp;
  Timer? _cada10;
  File? _archivo;
  Directory? _tapas;
  String _revision = '';
  int _rev = 0;
  final _arranque = _azar(6);

  /// Celular conectado y usando la música de la PC.
  bool get usando => usarPc && clave != null && pcIp != null;
  bool get conectado => clave != null && pcId != null;
  bool get esPc => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  String get base => 'http://$pcIp:$puertoMusica';
  Map<String, String> get cabeceras => {'x-aparato': miId, 'x-clave': clave ?? ''};

  // ── guardar / leer ─────────────────────────────────────────────────────────
  Future<void> cargar() async {
    try {
      final dir = await getApplicationSupportDirectory();
      _archivo = File('${dir.path}${Platform.pathSeparator}conexion_pc.json');
      _tapas = Directory('${dir.path}${Platform.pathSeparator}covers${Platform.pathSeparator}pc');
      if (_archivo!.existsSync()) {
        final j = jsonDecode(_archivo!.readAsStringSync());
        if (j is Map) {
          miId = '${j['miId'] ?? ''}';
          compartir = j['compartir'] == true;
          despierta = j['despierta'] != false;
          conWindows = j['conWindows'] != false;
          aparatos
            ..clear()
            ..addAll((j['aparatos'] as List? ?? const []).map(Aparato.leer).whereType<Aparato>());
          pcId = j['pcId'] as String?;
          pcNombre = j['pcNombre'] as String?;
          pcIp = j['pcIp'] as String?;
          ipsConocidas
            ..clear()
            ..addAll([for (final x in (j['ips'] as List? ?? const [])) if (x is String) x]);
          clave = j['clave'] as String?;
          usarPc = j['usarPc'] == true;
          ultimaSincro = (j['ultimaSincro'] as num?)?.toInt() ?? 0;
        }
      }
    } catch (_) {}
    if (miId.length < 16) {
      miId = _azar(16);
      _guardar();
    }
    if (!esPc) {
      compartir = false;
    } else {
      usarPc = false;
    }
    if (usando) estado = EstadoPc.conectada;
  }

  void _guardar() {
    final f = _archivo;
    if (f == null) return;
    writeAtomic(
        f,
        jsonEncode({
          'miId': miId,
          'compartir': compartir,
          'despierta': despierta,
          'conWindows': conWindows,
          'aparatos': [for (final a in aparatos) a.toJson()],
          'pcId': pcId,
          'pcNombre': pcNombre,
          'pcIp': pcIp,
          'ips': ipsConocidas,
          'clave': clave,
          'usarPc': usarPc,
          'ultimaSincro': ultimaSincro,
        }));
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  PC: COMPARTIR
  // ═══════════════════════════════════════════════════════════════════════════

  /// Al abrir la app (PC): si estaba compartiendo, se vuelve a encender.
  Future<void> iniciarPc() async {
    if (!esPc) return;
    library.addListener(_bibliotecaCambio);
    if (compartir) await _encender();
    await _aplicarEnWindows();
  }

  /// Que la PC NO SE SUSPENDA mientras comparte, y que la app SE ABRA SOLA con
  /// Windows (oculta, en la bandeja) para que el celular la encuentre aunque la
  /// PC se haya reiniciado. Las dos cosas se pueden apagar en Ajustes; sin
  /// compartir, ninguna de las dos queda puesta.
  Future<void> _aplicarEnWindows() async {
    if (!Platform.isWindows) return;
    try {
      await const MethodChannel('musica/media').invokeMethod('despierta', {'on': compartir && despierta});
    } catch (_) {}
    const clave = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
    try {
      if (compartir && conWindows) {
        await Process.run('reg', ['add', clave, '/v', 'MusicaNube', '/t', 'REG_SZ', '/d', '"${Platform.resolvedExecutable}" --bandeja', '/f']);
      } else {
        await Process.run('reg', ['delete', clave, '/v', 'MusicaNube', '/f']);
      }
    } catch (_) {}
  }

  Future<void> cambiarDespierta(bool v) async {
    despierta = v;
    _guardar();
    notifyListeners();
    await _aplicarEnWindows();
  }

  Future<void> cambiarConWindows(bool v) async {
    conWindows = v;
    _guardar();
    notifyListeners();
    await _aplicarEnWindows();
  }

  void _bibliotecaCambio() {
    if (!identical(_ultimaLista, library.allTracks)) {
      _ultimaLista = library.allTracks;
      _rev++;
      _revision = '';
    }
  }

  List<Track>? _ultimaLista;

  Future<void> cambiarCompartir(bool v) async {
    compartir = v;
    _guardar();
    if (v) {
      await _encender();
    } else {
      await _apagar();
    }
    await _aplicarEnWindows();
    notifyListeners();
  }

  Future<void> _encender() async {
    if (_http != null) return;
    error = null;
    try {
      _http = await HttpServer.bind(InternetAddress.anyIPv4, puertoMusica, shared: false);
      _http!.idleTimeout = const Duration(seconds: 30);
      _http!.listen(_atender, onError: (_) {});
    } catch (e) {
      error = 'No se pudo abrir la conexión (¿la app ya está abierta dos veces?).';
      _http = null;
    }
    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, puertoBuscar, reuseAddress: true);
      _udp!.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final d = _udp?.receive();
        if (d == null || d.data.length > 64) return;
        if (utf8.decode(d.data, allowMalformed: true).trim() != _saludo) return;
        _udp?.send(utf8.encode(jsonEncode(_hola())), d.address, d.port);
      });
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _apagar() async {
    await _http?.close(force: true);
    _http = null;
    _udp?.close();
    _udp = null;
    codigo = null;
  }

  bool get compartiendo => _http != null;

  /// Direcciones de esta PC en la red de la casa (para escribirla a mano).
  Future<List<String>> misDirecciones() async {
    try {
      final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4);
      // (sin la de la misma PC ni las automáticas de Windows; primero las de
      // router común —192.168…—, que son casi siempre las del Wi-Fi de la casa)
      final out = <String>[
        for (final i in ifs)
          for (final a in i.addresses)
            if (_privada(a.address) && !a.address.startsWith('127.') && !a.address.startsWith('169.254.')) a.address
      ];
      int peso(String ip) => ip.startsWith('192.168.') ? 0 : (ip.startsWith('10.') ? 1 : 2);
      out.sort((a, b) => peso(a).compareTo(peso(b)));
      return out.toSet().toList();
    } catch (_) {
      return const [];
    }
  }

  /// Un código nuevo para conectar un celular (vale 5 minutos, una sola vez).
  String nuevoCodigo() {
    codigo = (Random.secure().nextInt(900000) + 100000).toString();
    vence = DateTime.now().add(const Duration(minutes: 5));
    _malos = 0;
    notifyListeners();
    return codigo!;
  }

  /// Lo que lleva el QR: todo lo que el celular necesita para conectarse solo
  /// (las direcciones de esta PC, su identificador, su nombre y el código).
  Future<String> linkQr() async {
    final ips = await misDirecciones();
    return Uri(scheme: 'musicajbnube', host: 'conectar', queryParameters: {
      'id': miId,
      'n': Platform.localHostname,
      'c': codigo ?? '',
      'ip': ips.join(','),
      'p': '$puertoMusica',
      'v': '$protocoloPc',
    }).toString();
  }

  /// Lee un QR de la PC. null si no es de Música JB Nube.
  static ({String id, String nombre, String codigo, List<String> ips})? leerQr(String texto) {
    final u = Uri.tryParse(texto.trim());
    if (u == null || u.scheme != 'musicajbnube' || u.host != 'conectar') return null;
    final q = u.queryParameters;
    final c = q['c'] ?? '';
    if (!RegExp(r'^\d{6}$').hasMatch(c)) return null;
    final ips = [for (final x in (q['ip'] ?? '').split(',')) if (_privada(x.trim())) x.trim()];
    if (ips.isEmpty) return null;
    return (id: q['id'] ?? '', nombre: q['n'] ?? 'PC', codigo: c, ips: ips);
  }

  /// Conecta con lo leído del QR: prueba cada dirección de la PC y, con la
  /// primera que responde, se conecta con el código. null = salió bien.
  Future<String?> conectarConQr(String texto) async {
    final d = leerQr(texto);
    if (d == null) return 'Ese QR no es el de Música JB Nube. Apuntá al que muestra la PC en «Conectar un celular».';
    PcEncontrada? pc;
    for (final ip in d.ips) {
      pc = await probar(ip);
      if (pc != null && (d.id.isEmpty || pc.id == d.id)) break;
      pc = null;
    }
    // (ninguna respondió directo: se la busca en el Wi-Fi por su identificador)
    pc ??= (await buscar()).where((p) => p.id == d.id).firstOrNull;
    if (pc == null) {
      return 'El celular no llega a la PC. Revisá que los dos estén en el mismo Wi-Fi y que en la PC el Firewall de Windows deje pasar a Música JB Nube (Ajustes → Compartir con el celular → Firewall).';
    }
    final r = await emparejar(pc, d.codigo);
    if (r == null) {
      ipsConocidas
        ..clear()
        ..addAll(d.ips);
      _guardar();
    }
    return r;
  }

  void desconectarAparato(String id) {
    aparatos.removeWhere((a) => a.id == id);
    _guardar();
    notifyListeners();
  }

  Map<String, dynamic> _hola() => {
        'app': 'musicajbnube',
        'id': miId,
        'nombre': Platform.localHostname,
        'protocolo': protocoloPc,
        'canciones': library.tracks.length,
      };

  Future<void> _atender(HttpRequest q) async {
    final res = q.response;
    Future<void> json(int estado, Object cuerpo, {bool gzip = false}) async {
      res.statusCode = estado;
      res.headers.contentType = ContentType.json;
      var bytes = utf8.encode(jsonEncode(cuerpo));
      if (gzip && (q.headers.value(HttpHeaders.acceptEncodingHeader) ?? '').contains('gzip')) {
        bytes = Uint8List.fromList(GZipCodec(level: 6).encode(bytes));
        res.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
      }
      res.contentLength = bytes.length;
      res.add(bytes);
      await res.close();
    }

    try {
      // (solo desde la red de la casa)
      final quien = q.connectionInfo?.remoteAddress.address ?? '';
      if (!_privada(quien)) return await json(403, {'error': 'Solo desde la red de la casa.'});
      final ruta = q.uri.path;
      if (ruta == '/hola') return await json(200, _hola());
      if (ruta == '/emparejar' && q.method == 'POST') {
        final cuerpo = await _leer(q, 16 * 1024);
        return await json(200, _emparejar(cuerpo));
      }
      final a = _autenticar(q);
      if (a == null) return await json(401, {'error': 'Este celular no está conectado con la PC. Volvé a conectarlos.'});
      if (DateTime.now().millisecondsSinceEpoch - a.ultimo > 60000) {
        a.ultimo = DateTime.now().millisecondsSinceEpoch;
        _guardar();
        notifyListeners();
      }
      switch (ruta) {
        case '/biblioteca':
          if (_revision.isEmpty) _revision = '$_arranque-$_rev';
          if (q.uri.queryParameters['rev'] == _revision) return await json(200, {'rev': _revision, 'sinCambios': true});
          // RENDIMIENTO: la lista (miles de canciones) se arma y se comprime UNA
          // vez por versión de la biblioteca, en otro hilo (sin trabar la PC), y
          // después se reparte tal cual.
          if (_listaRev != _revision || _lista == null) {
            final datos = {
              'rev': _revision,
              'protocolo': protocoloPc,
              'nombre': Platform.localHostname,
              'tracks': [for (final t in library.allTracks) t.toJson()],
            };
            final rev = _revision;
            _lista = await _comprimirEnOtroHilo(datos);
            _listaRev = rev;
          }
          res.statusCode = 200;
          res.headers.contentType = ContentType.json;
          res.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
          res.contentLength = _lista!.length;
          res.add(_lista!);
          await res.close();
          return;
        case '/audio':
          final p = q.uri.queryParameters['p'] ?? '';
          if (!library.byPath.containsKey(p)) return await json(404, {'error': 'No está en la biblioteca.'});
          return await _mandarArchivo(q, File(p));
        case '/tapa':
          final p = q.uri.queryParameters['p'] ?? '';
          if (p.isEmpty || !_esTapa(p)) return await json(404, {'error': 'No es una carátula de la biblioteca.'});
          return await _mandarArchivo(q, File(p));
        case '/letra':
          final p = q.uri.queryParameters['p'] ?? '';
          if (!library.byPath.containsKey(p)) return await json(404, {'error': 'No está en la biblioteca.'});
          final l = await rawLyrics(p);
          return await json(200, l == null ? {} : {'texto': l.$1, 'origen': l.$2});
      }
      return await json(404, {'error': 'No existe.'});
    } catch (_) {
      try {
        res.statusCode = 500;
        await res.close();
      } catch (_) {}
    }
  }

  List<int>? _lista;
  String _listaRev = '';

  Set<String>? _tapasConocidas;
  List<Track>? _tapasDe;
  bool _esTapa(String p) {
    if (!identical(_tapasDe, library.allTracks)) {
      _tapasDe = library.allTracks;
      _tapasConocidas = {for (final t in library.allTracks) if (t.coverPath != null) t.coverPath!};
    }
    return _tapasConocidas!.contains(p);
  }

  Aparato? _autenticar(HttpRequest q) {
    final id = q.headers.value('x-aparato') ?? '';
    final c = q.headers.value('x-clave') ?? '';
    for (final a in aparatos) {
      if (a.id == id && _igual(a.clave, c)) return a;
    }
    return null;
  }

  Map<String, dynamic> _emparejar(List<int> cuerpo) {
    Map p;
    try {
      p = jsonDecode(utf8.decode(cuerpo)) as Map;
    } catch (_) {
      return {'error': 'Pedido inválido.'};
    }
    if (codigo == null || vence == null || DateTime.now().isAfter(vence!)) {
      codigo = null;
      return {'error': 'No hay un código vigente: en la PC tocá «Conectar un celular».'};
    }
    if ('${p['codigo'] ?? ''}'.trim() != codigo) {
      if (++_malos >= 5) codigo = null;
      notifyListeners();
      return {'error': 'Código incorrecto.'};
    }
    final id = '${p['id'] ?? ''}';
    if (id.length < 8) return {'error': 'Pedido inválido.'};
    codigo = null; // sirve una sola vez
    aparatos.removeWhere((a) => a.id == id);
    final a = Aparato(id, '${p['nombre'] ?? 'Celular'}'.substring(0, min(40, '${p['nombre'] ?? 'Celular'}'.length)), _azar(32),
        ultimo: DateTime.now().millisecondsSinceEpoch);
    aparatos.add(a);
    _guardar();
    notifyListeners();
    return {'clave': a.clave, 'id': miId, 'nombre': Platform.localHostname, 'protocolo': protocoloPc};
  }

  /// Manda un archivo entero o por partes («Range»: para adelantar sin
  /// esperar a bajar todo).
  Future<void> _mandarArchivo(HttpRequest q, File f) async {
    final res = q.response;
    if (!f.existsSync()) {
      res.statusCode = 404;
      await res.close();
      return;
    }
    final largo = await f.length();
    var desde = 0, hasta = largo - 1;
    final rango = q.headers.value(HttpHeaders.rangeHeader);
    final m = rango == null ? null : RegExp(r'bytes=(\d*)-(\d*)').firstMatch(rango);
    if (m != null) {
      if (m[1]!.isEmpty && m[2]!.isNotEmpty) {
        desde = max(0, largo - int.parse(m[2]!));
      } else {
        desde = int.tryParse(m[1]!) ?? 0;
        if (m[2]!.isNotEmpty) hasta = min(largo - 1, int.parse(m[2]!));
      }
      if (desde >= largo || desde > hasta) {
        res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        res.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$largo');
        await res.close();
        return;
      }
      res.statusCode = HttpStatus.partialContent;
      res.headers.set(HttpHeaders.contentRangeHeader, 'bytes $desde-$hasta/$largo');
    }
    res.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    res.headers.contentType = ContentType.parse(_tipo(f.path));
    res.contentLength = hasta - desde + 1;
    if (q.method == 'HEAD') {
      await res.close();
      return;
    }
    await res.addStream(f.openRead(desde, hasta + 1));
    await res.close();
  }

  static String _tipo(String p) {
    final e = p.substring(p.lastIndexOf('.') + 1).toLowerCase();
    return const {
          'mp3': 'audio/mpeg',
          'flac': 'audio/flac',
          'm4a': 'audio/mp4',
          'mp4': 'audio/mp4',
          'aac': 'audio/aac',
          'ogg': 'audio/ogg',
          'oga': 'audio/ogg',
          'opus': 'audio/ogg',
          'wav': 'audio/wav',
          'jpg': 'image/jpeg',
          'jpeg': 'image/jpeg',
          'png': 'image/png',
          'webp': 'image/webp',
        }[e] ??
        'application/octet-stream';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  CELULAR: ESCUCHAR LA MÚSICA DE LA PC
  // ═══════════════════════════════════════════════════════════════════════════

  /// Busca PCs con Música JB Nube compartiendo en el Wi-Fi (≈2 segundos).
  Future<List<PcEncontrada>> buscar({Duration espera = const Duration(milliseconds: 2200)}) async {
    final out = <String, PcEncontrada>{};
    RawDatagramSocket? s;
    try {
      s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      s.broadcastEnabled = true;
      s.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final d = s?.receive();
        if (d == null) return;
        try {
          final j = jsonDecode(utf8.decode(d.data));
          if (j is Map && j['app'] == 'musicajbnube' && j['id'] is String) {
            out[j['id'] as String] = PcEncontrada(j['id'] as String, '${j['nombre'] ?? 'PC'}', d.address.address, (j['canciones'] as num?)?.toInt() ?? 0);
          }
        } catch (_) {}
      });
      final destinos = <String>{'255.255.255.255', ...(await _difusiones())};
      for (var vuelta = 0; vuelta < 3; vuelta++) {
        for (final ip in destinos) {
          try {
            s.send(utf8.encode(_saludo), InternetAddress(ip), puertoBuscar);
          } catch (_) {}
        }
        await Future<void>.delayed(Duration(milliseconds: espera.inMilliseconds ~/ 3));
      }
    } catch (_) {
    } finally {
      s?.close();
    }
    return out.values.toList();
  }

  /// Las direcciones «de difusión» de cada red del celular (192.168.0.255…).
  static Future<Set<String>> _difusiones() async {
    final out = <String>{};
    try {
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (final a in i.addresses) {
          final p = a.address.split('.');
          if (p.length == 4 && _privada(a.address)) out.add('${p[0]}.${p[1]}.${p[2]}.255');
        }
      }
    } catch (_) {}
    return out;
  }

  /// ¿Hay una PC compartiendo en esa dirección? (para escribirla a mano)
  Future<PcEncontrada?> probar(String ip) async {
    try {
      final j = await _pedir('GET', 'http://${ip.trim()}:$puertoMusica/hola', autenticar: false, espera: const Duration(seconds: 3));
      if (j is Map && j['app'] == 'musicajbnube') return PcEncontrada('${j['id']}', '${j['nombre'] ?? 'PC'}', ip.trim(), (j['canciones'] as num?)?.toInt() ?? 0);
    } catch (_) {}
    return null;
  }

  /// Conecta este celular con [pc] usando el código que muestra la PC.
  /// Devuelve null si salió bien, o el problema.
  Future<String?> emparejar(PcEncontrada pc, String codigoEscrito) async {
    try {
      final j = await _pedir('POST', 'http://${pc.ip}:$puertoMusica/emparejar',
          cuerpo: {'codigo': codigoEscrito.trim(), 'id': miId, 'nombre': _nombreCelular()}, autenticar: false);
      if (j is! Map) return 'La PC contestó algo raro.';
      if (j['error'] != null) return '${j['error']}';
      if ((j['protocolo'] as num?)?.toInt() != protocoloPc) return 'Las versiones de la app en la PC y en el celular no coinciden: actualizá las dos.';
      pcId = '${j['id']}';
      pcNombre = '${j['nombre'] ?? pc.nombre}';
      pcIp = pc.ip;
      if (!ipsConocidas.contains(pc.ip)) ipsConocidas.insert(0, pc.ip);
      clave = '${j['clave']}';
      usarPc = true;
      ultimaSincro = 0;
      _revisionPc = '';
      _guardar();
      estado = EstadoPc.conectada;
      notifyListeners();
      await library.cambiarFuente();
      unawaited(sincronizar());
      return null;
    } catch (_) {
      return 'No se pudo hablar con la PC. ¿Está prendida, con la app abierta y en el mismo Wi-Fi?';
    }
  }

  /// Olvida la PC (la música vuelve a ser la del celular).
  Future<void> desconectar() async {
    pcId = pcNombre = pcIp = clave = null;
    ipsConocidas.clear();
    usarPc = false;
    estado = EstadoPc.sinConectar;
    _guardar();
    notifyListeners();
    await library.cambiarFuente();
  }

  /// Usar (o no) la música de la PC, sin desconectarla.
  Future<void> cambiarUsar(bool v) async {
    usarPc = v;
    _guardar();
    notifyListeners();
    await library.cambiarFuente();
    if (usando) unawaited(sincronizar());
  }

  String _revisionPc = '';

  /// Trae la biblioteca de la PC (si cambió) y las carátulas que falten.
  Future<void> sincronizar({bool forzar = false}) async {
    if (!usando || trayendo) return;
    trayendo = true;
    error = null;
    notifyListeners();
    try {
      late _Lista j;
      try {
        j = await _traerLista('$base/biblioteca?rev=${forzar ? '' : Uri.encodeQueryComponent(_revisionPc)}');
      } on _SinRespuesta {
        // ¿cambió de dirección? se la busca por su identificador
        estado = EstadoPc.buscando;
        notifyListeners();
        final misma = await _encontrarDeNuevo();
        if (misma == null) rethrow;
        j = await _traerLista('$base/biblioteca');
      }
      estado = EstadoPc.conectada;
      if (!j.sinCambios) {
        _revisionPc = j.rev;
        if (j.nombre != null) pcNombre = j.nombre;
        final tracks = j.tracks;
        // carátulas: las ya bajadas se usan al toque; las que faltan, después
        // (cada carátula distinta se revisa UNA vez: un disco comparte la suya)
        final faltan = <String>{};
        final originales = <Track, String>{};
        final hay = <String, bool>{};
        for (final t in tracks) {
          final c = t.coverPath;
          if (c == null) continue;
          originales[t] = c;
          final local = _tapaLocal(c);
          if (hay.putIfAbsent(local, () => File(local).existsSync())) {
            t.coverPath = local;
          } else {
            t.coverPath = null;
            faltan.add(c);
          }
        }
        library.ponerDeLaPc(tracks);
        ultimaSincro = DateTime.now().millisecondsSinceEpoch;
        _guardar();
        if (faltan.isNotEmpty) await _bajarTapas(faltan, tracks, originales);
      } else {
        ultimaSincro = DateTime.now().millisecondsSinceEpoch;
        _guardar();
      }
    } on _Rechazo catch (e) {
      error = e.texto;
      estado = EstadoPc.sinRespuesta;
    } catch (_) {
      error = 'La PC no responde. ¿Está prendida, con la app abierta y en el mismo Wi-Fi?';
      estado = EstadoPc.sinRespuesta;
      _reintento ??= Timer.periodic(const Duration(seconds: 15), (_) => _probarVuelta());
    } finally {
      trayendo = false;
      notifyListeners();
    }
  }

  Future<void> _bajarTapas(Set<String> faltan, List<Track> tracks, Map<Track, String> originales) async {
    final lista = faltan.toList();
    tapasFaltan = lista.length;
    notifyListeners();
    _tapas?.createSync(recursive: true);
    var i = 0, hechas = 0;
    final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    Future<void> obrero() async {
      while (i < lista.length && usando) {
        final c = lista[i++];
        try {
          final q = await cliente.getUrl(Uri.parse('$base/tapa?p=${Uri.encodeQueryComponent(c)}'));
          cabeceras.forEach(q.headers.set);
          final r = await q.close().timeout(const Duration(seconds: 15));
          if (r.statusCode == 200) {
            final bytes = await _juntar(r, 8 * 1024 * 1024);
            final f = File(_tapaLocal(c));
            await f.writeAsBytes(bytes, flush: true);
          } else {
            await r.drain<void>();
          }
        } catch (_) {}
        hechas++;
        tapasFaltan = lista.length - hechas;
        if (hechas % 150 == 0) _ponerTapas(tracks, originales);
      }
    }

    await Future.wait([for (var k = 0; k < 4; k++) obrero()]);
    cliente.close(force: true);
    tapasFaltan = 0;
    _ponerTapas(tracks, originales);
  }

  void _ponerTapas(List<Track> tracks, Map<Track, String> originales) {
    if (!usando) return;
    for (final e in originales.entries) {
      final local = _tapaLocal(e.value);
      if (e.key.coverPath == null && File(local).existsSync()) e.key.coverPath = local;
    }
    library.ponerDeLaPc(tracks);
    notifyListeners();
  }

  String _tapaLocal(String pcPath) {
    final punto = pcPath.lastIndexOf('.');
    final ext = punto < 0 ? 'jpg' : pcPath.substring(punto + 1).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return '${_tapas?.path ?? ''}${Platform.pathSeparator}${_huella(pcPath)}.${ext.isEmpty || ext.length > 5 ? 'jpg' : ext}';
  }

  /// La dirección para escuchar una canción de la PC.
  String urlAudio(String path) => '$base/audio?p=${Uri.encodeQueryComponent(path)}';

  /// La letra de una canción de la PC.
  Future<(String, String)?> letra(String path) async {
    try {
      final j = await _pedir('GET', '$base/letra?p=${Uri.encodeQueryComponent(path)}');
      if (j is Map && j['texto'] is String) return (j['texto'] as String, '${j['origen'] ?? 'tag'}');
    } catch (_) {}
    return null;
  }

  // ── cuando la PC deja de responder ───────────────────────────────────────
  /// Lo avisa el reproductor (player.dart) para dejar lista la canción cortada.
  Future<void> Function()? alVolver;
  Timer? _reintento;

  /// No se pudo abrir una canción: la PC se suspendió, se apagó o se fue del
  /// Wi-Fi. Se avisa y se la vuelve a buscar cada 15 segundos (liviano: solo
  /// un «hola»); al volver, se retoma solo.
  void avisarCaida() {
    if (!usando) return;
    estado = EstadoPc.sinRespuesta;
    error = 'La PC no responde (¿se suspendió o se apagó?). Cuando vuelva, la música sigue donde quedó.';
    notifyListeners();
    _reintento ??= Timer.periodic(const Duration(seconds: 15), (_) => _probarVuelta());
  }

  /// Vuelve a encontrar LA MISMA PC (por su identificador): primero en la
  /// dirección de siempre, después en las otras que se conocen (las del QR) y
  /// por último preguntando en el Wi-Fi. Si cambió de dirección, la recuerda.
  Future<PcEncontrada?> _encontrarDeNuevo() async {
    final probadas = <String>{};
    for (final ip in [if (pcIp != null) pcIp!, ...ipsConocidas]) {
      if (!probadas.add(ip)) continue;
      final pc = await probar(ip);
      if (pc != null && pc.id == pcId) return _recordar(pc);
    }
    final pc = (await buscar()).where((p) => p.id == pcId).firstOrNull;
    return pc == null ? null : _recordar(pc);
  }

  PcEncontrada _recordar(PcEncontrada pc) {
    if (pcIp != pc.ip) {
      pcIp = pc.ip;
      if (!ipsConocidas.contains(pc.ip)) ipsConocidas.insert(0, pc.ip);
      _guardar();
    }
    return pc;
  }

  /// «Reintentar» del aviso: busca la PC ya mismo.
  Future<void> reintentar() async {
    await _probarVuelta();
    if (estado == EstadoPc.conectada) await sincronizar();
  }

  Future<void> _probarVuelta() async {
    if (!usando) {
      _reintento?.cancel();
      _reintento = null;
      return;
    }
    final pc = await _encontrarDeNuevo();
    if (pc == null) return;
    _reintento?.cancel();
    _reintento = null;
    estado = EstadoPc.conectada;
    error = null;
    notifyListeners();
    await alVolver?.call();
    unawaited(sincronizar());
  }

  /// Revisión automática (al volver a la app y cada 10 minutos).
  void revisarCadaTanto() {
    _cada10?.cancel();
    if (!usando) return;
    _cada10 = Timer.periodic(const Duration(minutes: 10), (_) => sincronizar());
  }

  // ── pedidos ────────────────────────────────────────────────────────────────
  /// La lista de la PC: se baja comprimida y se LEE EN OTRO HILO (miles de
  /// canciones: hecho en el de la pantalla, la trababa un momento).
  Future<_Lista> _traerLista(String url) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final HttpClientRequest q;
      try {
        q = await c.getUrl(Uri.parse(url));
      } on SocketException {
        throw _SinRespuesta();
      } on TimeoutException {
        throw _SinRespuesta();
      }
      cabeceras.forEach(q.headers.set);
      final r = await q.close().timeout(const Duration(seconds: 60));
      final bytes = await _juntar(r, 200 * 1024 * 1024);
      if (r.statusCode == 401) throw _Rechazo('La PC ya no reconoce este celular. Volvé a conectarlos.');
      if (r.statusCode == 403) throw _Rechazo('La PC solo acepta pedidos desde la red de la casa.');
      if (r.statusCode != 200) throw _Rechazo('La PC contestó con un error (${r.statusCode}).');
      return await _leerEnOtroHilo(bytes);
    } finally {
      c.close();
    }
  }

  Future<dynamic> _pedir(String metodo, String url, {Object? cuerpo, bool autenticar = true, Duration espera = const Duration(seconds: 60)}) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final HttpClientRequest q;
      try {
        q = await c.openUrl(metodo, Uri.parse(url));
      } on SocketException {
        throw _SinRespuesta();
      } on TimeoutException {
        throw _SinRespuesta();
      }
      if (autenticar) cabeceras.forEach(q.headers.set);
      if (cuerpo != null) {
        q.headers.contentType = ContentType.json;
        q.add(utf8.encode(jsonEncode(cuerpo)));
      }
      final r = await q.close().timeout(espera);
      final bytes = await _juntar(r, 200 * 1024 * 1024).timeout(espera);
      if (r.statusCode == 401) throw _Rechazo('La PC ya no reconoce este celular. Volvé a conectarlos.');
      if (r.statusCode == 403) throw _Rechazo('La PC solo acepta pedidos desde la red de la casa.');
      return jsonDecode(utf8.decode(bytes));
    } finally {
      c.close();
    }
  }

  static Future<List<int>> _juntar(HttpClientResponse r, int maximo) async {
    final b = BytesBuilder(copy: false);
    await for (final parte in r) {
      b.add(parte);
      if (b.length > maximo) throw const FormatException('Respuesta demasiado grande');
    }
    return b.takeBytes();
  }

  static Future<List<int>> _leer(HttpRequest q, int maximo) => _juntarReq(q, maximo);
  static Future<List<int>> _juntarReq(Stream<List<int>> s, int maximo) async {
    final b = BytesBuilder(copy: false);
    await for (final parte in s) {
      b.add(parte);
      if (b.length > maximo) throw const FormatException('Pedido demasiado grande');
    }
    return b.takeBytes();
  }

  static String _nombreCelular() {
    try {
      final n = Platform.localHostname;
      return n.isEmpty || n == 'localhost' ? 'Celular' : n;
    } catch (_) {
      return 'Celular';
    }
  }

  // ── utilidades ─────────────────────────────────────────────────────────────
  /// ¿Es una dirección de una red de casa (o de la misma PC)?
  static bool _privada(String ip) {
    final p = ip.split('.').map((x) => int.tryParse(x) ?? -1).toList();
    if (p.length != 4) return ip == '::1';
    return p[0] == 10 ||
        p[0] == 127 ||
        (p[0] == 192 && p[1] == 168) ||
        (p[0] == 172 && p[1] >= 16 && p[1] <= 31) ||
        (p[0] == 169 && p[1] == 254);
  }

  @visibleForTesting
  static bool esPrivada(String ip) => _privada(ip);

  static String _azar(int bytes) {
    final r = Random.secure();
    return [for (var i = 0; i < bytes; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  /// Compara sin cortar en la primera diferencia (que el tiempo no delate la clave).
  static bool _igual(String a, String b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return d == 0;
  }

  /// Huella corta y estable de un texto (FNV-1a de 64 bits), para nombrar archivos.
  static String _huella(String s) {
    var h = 0xcbf29ce484222325;
    for (final c in utf8.encode(s)) {
      h ^= c;
      h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return h.toUnsigned(64).toRadixString(16);
  }

  @visibleForTesting
  static String huella(String s) => _huella(s);

  @override
  void dispose() {
    _cada10?.cancel();
    _reintento?.cancel();
    _apagar();
    super.dispose();
  }
}

class _SinRespuesta implements Exception {}

class _Rechazo implements Exception {
  _Rechazo(this.texto);
  final String texto;
}

/// La conexión con la PC (una sola en toda la app). Arranca «sin conectar»
/// (así las pruebas no tocan nada): main.dart la carga del disco.
final conexionPc = ConexionPc();

/// La respuesta de /biblioteca ya leída (se arma en otro hilo).
class _Lista {
  _Lista(this.rev, this.nombre, this.tracks, this.sinCambios);
  final String rev;
  final String? nombre;
  final List<Track> tracks;
  final bool sinCambios;

  static _Lista leer(List<int> bytes) {
    final j = jsonDecode(utf8.decode(bytes));
    if (j is! Map) throw const FormatException('Lista inválida');
    if (j['sinCambios'] == true) return _Lista('${j['rev'] ?? ''}', null, const [], true);
    final tracks = <Track>[];
    for (final x in (j['tracks'] as List? ?? const [])) {
      try {
        tracks.add(Track.fromJson(Map<String, dynamic>.from(x as Map)));
      } catch (_) {}
    }
    return _Lista('${j['rev'] ?? ''}', j['nombre'] as String?, tracks, false);
  }
}

// (Estas dos van AFUERA de la clase a propósito: una tarea para otro hilo se
// lleva todo lo que «ve» la función donde se escribe, y adentro de los pedidos
// hay conexiones abiertas que no se pueden pasar a otro hilo.)
Future<List<int>> _comprimirEnOtroHilo(Map<String, Object?> datos) =>
    Isolate.run(() => GZipCodec(level: 6).encode(utf8.encode(jsonEncode(datos))));

Future<_Lista> _leerEnOtroHilo(List<int> bytes) => Isolate.run(() => _Lista.leer(bytes));
