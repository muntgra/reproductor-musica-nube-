// =============================================================================
//  AJUSTES → LA CONEXIÓN CON LA PC (ver services/pc_link.dart)
// =============================================================================
//  · En la PC: «Compartir mi música con el celular» y «Conectar un celular»
//    (muestra el código), más la lista de celulares conectados.
//  · En el celular: «Buscar mi PC» (o escribir su dirección), el código, y
//    después «Escuchar la música de la PC», «Actualizar ahora» y «Olvidar esta PC».
// =============================================================================

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core.dart';
import '../i18n.dart';
import '../services/pc_link.dart';
import 'actions.dart';
import 'theme.dart';
import 'widgets.dart';
import 'esquinas.dart';

/// Lo de adentro de la tarjeta de Ajustes (la tarjeta la pone settings_sheet.dart).
class PanelPc extends StatelessWidget {
  const PanelPc({super.key, required this.palette});
  final Palette palette;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: conexionPc,
        builder: (context, _) => conexionPc.esPc ? _EnLaPc(palette: palette) : _EnElCelular(palette: palette),
      );
}

/// Celular con la música de la PC: si la PC no responde (se suspendió, se apagó
/// o se fue del Wi-Fi), una franja arriba lo dice y deja reintentar. Si todo
/// anda bien no ocupa lugar.
class AvisoPc extends StatelessWidget {
  const AvisoPc({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: conexionPc,
        builder: (context, _) {
          final c = conexionPc;
          final mostrar = c.usando && (c.estado == EstadoPc.sinRespuesta || c.estado == EstadoPc.buscando);
          final p = pal(context);
          return AnimatedSize(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            child: !mostrar
                ? const SizedBox(width: double.infinity)
                : Container(
                    margin: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                    padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626).withValues(alpha: p.dark ? 0.16 : 0.08),
                      borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0),
                      border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.35)),
                    ),
                    child: Row(children: [
                      Icon(c.estado == EstadoPc.buscando ? Icons.wifi_find_rounded : Icons.cloud_off_rounded, size: 18, color: const Color(0xFFDC2626)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          c.estado == EstadoPc.buscando ? tr('Buscando la PC en el Wi-Fi…') : tr('La PC no responde (¿se suspendió o se apagó?). Cuando vuelva, la música sigue donde quedó.'),
                          style: TextStyle(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w600, color: p.text),
                        ),
                      ),
                      if (c.estado == EstadoPc.sinRespuesta)
                        TextButton(
                          onPressed: c.reintentar,
                          child: Text(tr('Reintentar'), style: TextStyle(color: p.accentInk, fontWeight: FontWeight.w800)),
                        ),
                    ]),
                  ),
          );
        },
      );
}

// ── PC ─────────────────────────────────────────────────────────────────────

class _EnLaPc extends StatelessWidget {
  const _EnLaPc({required this.palette});
  final Palette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette, c = conexionPc;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Interruptor(
        palette: p,
        title: tr('Compartir mi música con el celular'),
        subtitle: tr('El celular escucha la música de esta PC por el Wi-Fi de la casa, sin copiar canciones al teléfono. La PC tiene que quedar prendida y con la app abierta (puede estar en la bandeja, junto al reloj).'),
        value: c.compartir,
        onChanged: (v) async {
          await c.cambiarCompartir(v);
          if (v && context.mounted && c.error == null) {
            toast(context, tr('Compartiendo. Si Windows pregunta, tocá «Permitir acceso».'), icon: Icons.wifi_tethering_rounded);
          }
        },
      ),
      if (c.error != null) ...[
        const SizedBox(height: 6),
        _Aviso(palette: p, texto: c.error!, malo: true),
      ],
      if (c.compartir) ...[
        _Interruptor(
          palette: p,
          title: tr('Que la PC no se suspenda'),
          subtitle: tr('Mientras comparte, Windows no se duerme (la pantalla sí se apaga). Si se suspende, el celular deja de escuchar hasta que la PC vuelva.'),
          value: c.despierta,
          onChanged: c.cambiarDespierta,
        ),
        _Interruptor(
          palette: p,
          title: tr('Abrir con Windows'),
          subtitle: tr('Al prender o reiniciar la PC, la app se abre sola en la bandeja (junto al reloj) y vuelve a compartir. No hace falta abrirla a mano.'),
          value: c.conWindows,
          onChanged: c.cambiarConWindows,
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          SoftButton(icon: Icons.qr_code_2_rounded, label: tr('Conectar un celular'), onTap: () => _mostrarCodigo(context)),
          // (si el celular no encuentra la PC, casi siempre es el Firewall de Windows: se abre su
          // lista de apps permitidas para tildar Música JB Nube; la app no toca el Firewall sola)
          if (Platform.isWindows)
            Tooltip(
              message: tr('Si el celular no encuentra la PC: en la lista, tildá «MusicaNube» en Privada (y en Pública si tu Wi-Fi figura como red pública).'),
              child: SoftButton(
                icon: Icons.shield_outlined,
                label: tr('Firewall de Windows'),
                onTap: () => Process.run('control.exe', ['/name', 'Microsoft.WindowsFirewall', '/page', 'pageConfigureApps']),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        if (c.aparatos.isEmpty)
          _Aviso(palette: p, texto: tr('Todavía no hay ningún celular conectado.'))
        else
          Container(
            decoration: BoxDecoration(color: p.input, borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0), border: Border.all(color: p.line)),
            child: Column(children: [
              for (final (i, a) in c.aparatos.indexed) ...[
                if (i > 0) Divider(height: 1, indent: 56, color: p.line),
                _FilaAparato(palette: p, aparato: a),
              ],
            ]),
          ),
      ],
    ]);
  }

  Future<void> _mostrarCodigo(BuildContext context) async {
    final c = conexionPc;
    c.nuevoCodigo();
    final ips = await c.misDirecciones();
    if (!context.mounted) return;
    await showPanel<void>(context, maxWidth: 520, builder: (ctx) => _PanelCodigo(ips: ips));
    // (cerrado el panel, el código deja de valer)
    c.codigo = null;
  }
}

class _PanelCodigo extends StatefulWidget {
  const _PanelCodigo({required this.ips});
  final List<String> ips;
  @override
  State<_PanelCodigo> createState() => _PanelCodigoState();
}

class _PanelCodigoState extends State<_PanelCodigo> {
  Timer? _t;
  int _antes = 0;
  String? _qr;

  Future<void> _armarQr() async {
    final l = await conexionPc.linkQr();
    if (mounted) setState(() => _qr = l);
  }

  @override
  void initState() {
    super.initState();
    _antes = conexionPc.aparatos.length;
    _armarQr();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final c = conexionPc;
      // conectado: se cierra solo
      if (c.codigo == null && c.aparatos.length > _antes) {
        Navigator.pop(context);
        toast(context, tr('Celular conectado'), icon: Icons.check_circle_outline_rounded);
        return;
      }
      // vencido (o anulado por intentos errados): uno nuevo solo, con su QR
      if (c.codigo == null || (c.vence != null && DateTime.now().isAfter(c.vence!))) {
        c.nuevoCodigo();
        _armarQr();
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context), c = conexionPc;
    final quedan = c.vence == null ? 0 : c.vence!.difference(DateTime.now()).inSeconds;
    final vigente = c.codigo != null && quedan > 0;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      panelTitle(p, tr('CONECTAR UN CELULAR'), tr('Escaneá este QR con el celular')),
      Text(
        tr('En el celular: Música JB Nube → «Escanear el QR de la PC» (o Ajustes → Música de la PC). Se conecta solo.'),
        style: TextStyle(color: p.muted, fontWeight: FontWeight.w500, height: 1.4),
      ),
      const SizedBox(height: 16),
      Center(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(kRedondeo ? (20) : 0),
            boxShadow: [BoxShadow(color: Palette.accent.withValues(alpha: 0.25), blurRadius: 30, spreadRadius: -6)],
          ),
          child: SizedBox(
            width: 230,
            height: 230,
            child: _qr == null || !vigente
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
                : QrImageView(
                    data: _qr!,
                    size: 230,
                    padding: EdgeInsets.zero,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: Color(0xFF0F172A)),
                    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: Color(0xFF1E3A8A)),
                  ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Text(tr('¿Sin cámara? Escribí este código en el celular («Buscar mi PC»):'),
          textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 12.5)),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (16) : 0)),
        child: Center(
          child: Text(
            vigente ? '${c.codigo!.substring(0, 3)} ${c.codigo!.substring(3)}' : '— — —',
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 6, color: p.accentInk, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Text(
        vigente ? trf('Se renueva solo en {0}:{1} · sirve una sola vez', [quedan ~/ 60, (quedan % 60).toString().padLeft(2, '0')]) : tr('Armando un código nuevo…'),
        textAlign: TextAlign.center,
        style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 12.5),
      ),
      if (widget.ips.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(
          trf('Si el celular no encuentra la PC, escribí esta dirección: {0}', [widget.ips.join('  ·  ')]),
          textAlign: TextAlign.center,
          style: TextStyle(color: p.faint, fontWeight: FontWeight.w600, fontSize: 12),
        ),
      ],
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cerrar'), style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
        ),
      ]),
    ]);
  }
}

class _FilaAparato extends StatelessWidget {
  const _FilaAparato({required this.palette, required this.aparato});
  final Palette palette;
  final Aparato aparato;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    final ult = aparato.ultimo == 0 ? null : DateTime.fromMillisecondsSinceEpoch(aparato.ultimo);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 2, 8),
      child: Row(children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (9) : 0)),
          child: Icon(Icons.smartphone_rounded, size: 18, color: p.accentInk),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(aparato.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: p.text, fontWeight: FontWeight.w700)),
            Text(ult == null ? tr('Conectado') : trf('Última vez: {0}', [_cuando(ult)]),
                style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w500)),
          ]),
        ),
        IconButton(
          icon: Icon(Icons.link_off_rounded, size: 18, color: p.faint),
          tooltip: tr('Desconectar este celular (ya no podrá escuchar la música de esta PC)'),
          onPressed: () async {
            final ok = await confirm(context,
                title: trf('¿Desconectar «{0}»?', [aparato.nombre]),
                message: tr('Ese celular deja de escuchar la música de esta PC. Para volver, hay que conectarlo otra vez con un código.'),
                action: tr('Desconectar'));
            if (ok) conexionPc.desconectarAparato(aparato.id);
          },
        ),
      ]),
    );
  }
}

// ── CELULAR ────────────────────────────────────────────────────────────────

class _EnElCelular extends StatelessWidget {
  const _EnElCelular({required this.palette});
  final Palette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette, c = conexionPc;
    if (!c.conectado) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Aviso(
          palette: p,
          texto: tr('Escuchá en el celular la música que tenés en la PC, sin copiar canciones al teléfono (no ocupa lugar). Tienen que estar en el mismo Wi-Fi, y en la PC tiene que estar abierta Música JB Nube con «Compartir mi música con el celular» encendido.'),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          PrimaryButton(icon: Icons.qr_code_scanner_rounded, label: tr('Escanear el QR de la PC'), onTap: () => escanearYConectar(context)),
          SoftButton(icon: Icons.wifi_find_rounded, label: tr('Buscar mi PC'), onTap: () => buscarYConectar(context)),
        ]),
      ]);
    }
    final libros = library.tracks.length;
    final ult = c.ultimaSincro == 0 ? null : DateTime.fromMillisecondsSinceEpoch(c.ultimaSincro);
    final (icono, texto, malo) = switch (c.estado) {
      _ when c.trayendo => (Icons.sync_rounded, c.tapasFaltan > 0 ? trf('Trayendo carátulas… faltan {0}', [c.tapasFaltan]) : tr('Trayendo la lista de canciones…'), false),
      EstadoPc.buscando => (Icons.wifi_find_rounded, tr('Buscando la PC en el Wi-Fi…'), false),
      EstadoPc.sinRespuesta => (Icons.wifi_off_rounded, c.error ?? tr('La PC no responde.'), true),
      _ => (Icons.check_circle_outline_rounded, c.usarPc ? trf('Conectada · {0} canciones', [libros]) : tr('Conectada'), false),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(kRedondeo ? (10) : 0)),
          child: Icon(Icons.desktop_windows_rounded, size: 19, color: p.accentInk),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.pcNombre ?? 'PC', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, color: p.text, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Row(children: [
              Icon(icono, size: 14, color: malo ? const Color(0xFFDC2626) : p.accentInk),
              const SizedBox(width: 5),
              Flexible(
                child: Text(texto,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: malo ? const Color(0xFFDC2626) : p.muted)),
              ),
            ]),
          ]),
        ),
      ]),
      const SizedBox(height: 8),
      _Interruptor(
        palette: p,
        title: tr('Escuchar la música de la PC'),
        subtitle: tr('Encendido: tu biblioteca es la de la PC. Apagado: vuelve la música de este celular, tal como estaba.'),
        value: c.usarPc,
        onChanged: (v) => c.cambiarUsar(v),
      ),
      if (ult != null && c.usarPc)
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 4),
          child: Text(trf('Lista actualizada: {0}. Se actualiza sola al abrir la app y cada 10 minutos.', [_cuando(ult)]),
              style: TextStyle(fontSize: 11.5, color: p.faint, fontWeight: FontWeight.w500)),
        ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (c.usarPc)
          SoftButton(icon: Icons.sync_rounded, label: tr('Actualizar ahora'), onTap: () => c.sincronizar(forzar: true)),
        SoftButton(
          icon: Icons.link_off_rounded,
          label: tr('Olvidar esta PC'),
          onTap: () async {
            final ok = await confirm(context,
                title: tr('¿Olvidar esta PC?'),
                message: tr('El celular deja de escuchar su música y vuelve a la música propia. Para volver, buscala y poné un código nuevo.'),
                action: tr('Olvidar'));
            if (ok) await c.desconectar();
          },
        ),
      ]),
    ]);
  }
}

/// Escanear el QR que muestra la PC y conectarse solo (lo principal).
Future<void> escanearYConectar(BuildContext context) async {
  final texto = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const _Escaner()));
  if (texto == null || !context.mounted) return;
  final cerrar = _esperando(context, tr('Conectando con la PC…'));
  final error = await conexionPc.conectarConQr(texto);
  cerrar();
  if (!context.mounted) return;
  if (error == null) {
    toast(context, trf('Conectado con {0}', [conexionPc.pcNombre ?? 'la PC']), icon: Icons.check_circle_outline_rounded);
  } else {
    await confirm(context, title: tr('No se pudo conectar'), message: error, action: tr('Entendido'));
  }
}

/// Un cartel de «esperá» (sin botones); devuelve cómo cerrarlo.
VoidCallback _esperando(BuildContext context, String texto) {
  final nav = Navigator.of(context, rootNavigator: true);
  var abierto = true;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      final p = pal(ctx);
      return PopScope(
        canPop: false,
        child: Center(
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
            decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(kRedondeo ? (18) : 0)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.accentInk)),
              const SizedBox(width: 14),
              Text(texto, style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 14, decoration: TextDecoration.none)),
            ]),
          ),
        ),
      );
    },
  ).whenComplete(() => abierto = false);
  return () {
    if (abierto) nav.pop();
  };
}

/// La cámara para leer el QR de la PC.
class _Escaner extends StatefulWidget {
  const _Escaner();
  @override
  State<_Escaner> createState() => _EscanerState();
}

class _EscanerState extends State<_Escaner> {
  final _camara = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _listo = false;
  String? _aviso;

  void _leer(BarcodeCapture cap) {
    if (_listo) return;
    for (final b in cap.barcodes) {
      final v = (b.rawValue ?? '').trim();
      if (ConexionPc.leerQr(v) != null) {
        _listo = true;
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop(v);
        return;
      }
      if (_aviso == null && v.isNotEmpty) {
        setState(() => _aviso = tr('Ese QR no es el de Música JB Nube. Apuntá al que muestra la PC en «Conectar un celular».'));
      }
    }
  }

  @override
  void dispose() {
    _camara.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lado = (MediaQuery.sizeOf(context).width * 0.7).clamp(200.0, 320.0);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(
          child: MobileScanner(
            controller: _camara,
            onDetect: _leer,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  tr('No se pudo abrir la cámara. Dale permiso a Música JB Nube en los ajustes del celular, o cerrá esto y usá «Buscar mi PC» con el código.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.4),
                ),
              ),
            ),
          ),
        ),
        Center(
          child: Container(
            width: lado,
            height: lado,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(kRedondeo ? (28) : 0),
              border: Border.all(color: Colors.white, width: 4),
              boxShadow: const [BoxShadow(color: Color(0x6638BDF8), blurRadius: 40, spreadRadius: 2)],
            ),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topLeft,
            child: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28)),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _aviso ?? tr('Apuntá al QR que muestra la PC (Ajustes → Compartir con el celular → «Conectar un celular»).'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: Colors.white, height: 1.4, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Buscar la PC en el Wi-Fi (o escribir su dirección) y conectarla con el código.
Future<void> buscarYConectar(BuildContext context) async {
  final pc = await showPanel<PcEncontrada>(context, maxWidth: 460, builder: (ctx) => const _PanelBuscar());
  if (pc == null || !context.mounted) return;
  final cod = await _pedirCodigo(context, pc);
  if (cod == null || !context.mounted) return;
  final error = await conexionPc.emparejar(pc, cod);
  if (!context.mounted) return;
  if (error == null) {
    toast(context, trf('Conectado con {0}', [pc.nombre]), icon: Icons.check_circle_outline_rounded);
  } else {
    await confirm(context, title: tr('No se pudo conectar'), message: error, action: tr('Entendido'));
  }
}

class _PanelBuscar extends StatefulWidget {
  const _PanelBuscar();
  @override
  State<_PanelBuscar> createState() => _PanelBuscarState();
}

class _PanelBuscarState extends State<_PanelBuscar> {
  List<PcEncontrada>? _pcs;
  bool _buscando = false;
  final _ip = TextEditingController();
  String? _errorIp;

  @override
  void initState() {
    super.initState();
    _buscar();
  }

  @override
  void dispose() {
    _ip.dispose();
    super.dispose();
  }

  Future<void> _buscar() async {
    setState(() => _buscando = true);
    final r = await conexionPc.buscar();
    if (!mounted) return;
    setState(() {
      _pcs = r;
      _buscando = false;
    });
  }

  Future<void> _probarIp() async {
    final ip = _ip.text.trim();
    if (!RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(ip)) {
      setState(() => _errorIp = tr('Escribila como aparece en la PC (por ejemplo 192.168.0.10).'));
      return;
    }
    setState(() => _errorIp = null);
    final pc = await conexionPc.probar(ip);
    if (!mounted) return;
    if (pc == null) {
      setState(() => _errorIp = tr('No hay una PC compartiendo música en esa dirección.'));
    } else {
      Navigator.pop(context, pc);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      panelTitle(p, tr('MÚSICA DE LA PC'), tr('Elegí tu PC')),
      if (_buscando)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.accentInk)),
            const SizedBox(width: 12),
            Text(tr('Buscando en el Wi-Fi…'), style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
          ]),
        )
      else if ((_pcs ?? const []).isEmpty)
        _Aviso(
          palette: p,
          malo: true,
          texto: tr('No apareció ninguna PC. Revisá que la PC esté prendida, con Música JB Nube abierta y «Compartir mi música con el celular» encendido, y que los dos estén en el mismo Wi-Fi.'),
        )
      else
        Container(
          decoration: BoxDecoration(color: p.input, borderRadius: BorderRadius.circular(kRedondeo ? (14) : 0), border: Border.all(color: p.line)),
          child: Column(children: [
            for (final (i, pc) in _pcs!.indexed) ...[
              if (i > 0) Divider(height: 1, indent: 56, color: p.line),
              ListTile(
                leading: Icon(Icons.desktop_windows_rounded, color: p.accentInk),
                title: Text(pc.nombre, style: TextStyle(color: p.text, fontWeight: FontWeight.w800)),
                subtitle: Text(trf('{0} canciones · {1}', [pc.canciones, pc.ip]), style: TextStyle(color: p.muted, fontWeight: FontWeight.w500)),
                trailing: Icon(Icons.chevron_right_rounded, color: p.faint),
                onTap: () => Navigator.pop(context, pc),
              ),
            ],
          ]),
        ),
      const SizedBox(height: 14),
      Text(tr('¿No aparece? Escribí la dirección que muestra la PC al tocar «Conectar un celular»:'),
          style: TextStyle(color: p.muted, fontWeight: FontWeight.w500, fontSize: 12.5, height: 1.35)),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _ip,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')), LengthLimitingTextInputFormatter(15)],
            style: TextStyle(fontSize: 15, color: p.text, fontWeight: FontWeight.w600),
            decoration: _deco(p, '192.168.0.10', _errorIp),
            onSubmitted: (_) => _probarIp(),
          ),
        ),
        const SizedBox(width: 8),
        SoftButton(icon: Icons.arrow_forward_rounded, label: tr('Probar'), onTap: _probarIp),
      ]),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        TextButton(
          onPressed: _buscando ? null : _buscar,
          child: Text(tr('Buscar otra vez'), style: TextStyle(color: p.accentInk, fontWeight: FontWeight.w800)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancelar'), style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
        ),
      ]),
    ]);
  }
}

Future<String?> _pedirCodigo(BuildContext context, PcEncontrada pc) {
  final ctl = TextEditingController();
  return showPanel<String>(context, maxWidth: 420, builder: (ctx) {
    final p = pal(ctx);
    void listo() {
      final v = ctl.text.replaceAll(' ', '');
      if (v.length == 6) Navigator.pop(ctx, v);
    }

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      panelTitle(p, tr('CONECTAR'), pc.nombre),
      Text(tr('En la PC: Ajustes → «Conectar un celular». Escribí acá el código de 6 números que aparece.'),
          style: TextStyle(color: p.muted, fontWeight: FontWeight.w500, height: 1.4)),
      const SizedBox(height: 14),
      TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        style: TextStyle(fontSize: 28, letterSpacing: 8, color: p.strong, fontWeight: FontWeight.w900),
        decoration: _deco(p, '000000', null),
        onChanged: (v) {
          if (v.length == 6) listo();
        },
        onSubmitted: (_) => listo(),
      ),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(tr('Cancelar'), style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 8),
        PrimaryButton(icon: Icons.link_rounded, label: tr('Conectar'), onTap: listo),
      ]),
    ]);
  });
}

// ── piezas ─────────────────────────────────────────────────────────────────

InputDecoration _deco(Palette p, String hint, String? error) => InputDecoration(
      hintText: hint,
      errorText: error,
      errorMaxLines: 3,
      filled: true,
      fillColor: p.input,
      hintStyle: TextStyle(color: p.faint),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), borderSide: BorderSide(color: p.lineStrong)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), borderSide: BorderSide(color: Palette.accent, width: 1.5)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), borderSide: const BorderSide(color: Color(0xFFDC2626))),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kRedondeo ? (12) : 0), borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.5)),
    );

class _Interruptor extends StatelessWidget {
  const _Interruptor({required this.palette, required this.title, required this.subtitle, required this.value, required this.onChanged});
  final Palette palette;
  final String title, subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w500)),
          ]),
        ),
        const SizedBox(width: 12),
        Switch(value: value, onChanged: onChanged, activeThumbColor: p.onAccent, activeTrackColor: Palette.accent),
      ]),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.palette, required this.texto, this.malo = false});
  final Palette palette;
  final String texto;
  final bool malo;
  @override
  Widget build(BuildContext context) => Text(texto,
      style: TextStyle(
          fontSize: 12.5, height: 1.4, color: malo ? const Color(0xFFDC2626) : palette.muted, fontWeight: FontWeight.w500));
}

String _cuando(DateTime d) {
  final dif = DateTime.now().difference(d);
  if (dif.inMinutes < 1) return tr('recién');
  if (dif.inHours < 1) return trf('hace {0} min', [dif.inMinutes]);
  if (dif.inDays < 1) return trf('hace {0} h', [dif.inHours]);
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}
