# IMÁGENES DE LA PÁGINA DE GITHUB (README) — Música JB Nube
#
# Dibuja las cuatro imágenes de docs/ con la estética ACTUAL de la app (la misma que Música JB:
# fondo #F5F5F7, tarjetas blancas redondeadas, Inter, azul #2563EB, botones en píldora, solo tema
# claro) y la idea de la NUBE: la PC de tu casa es tu nube de música y el celular la escucha.
# Datos INVENTADOS (canciones, artistas, carátulas de colores): nada real.
#
#   python docs/imagenes.py        (necesita Playwright y Google Chrome)
#
# Genera docs/banner.png, docs/como-funciona.png, docs/conectar.png y docs/si-se-apaga.png.
import pathlib

from playwright.sync_api import sync_playwright

AQUI = pathlib.Path(__file__).resolve().parent
RAIZ = AQUI.parent
LOGO = (RAIZ / 'assets/logo/logo.svg').read_text(encoding='utf-8')
FUENTES = ''.join(
    f"@font-face{{font-family:Inter;font-weight:{p};src:url('file://{RAIZ}/assets/fonts/Inter-{p}.ttf')}}" for p in (400, 500, 600, 700, 800))

BASE = FUENTES + """
*{box-sizing:border-box;margin:0;padding:0}
body{font-family:Inter;color:#171717;background:#F5F5F7;-webkit-font-smoothing:antialiased}
.tarjeta{background:#fff;border-radius:22px;box-shadow:0 1px 2px rgba(0,0,0,.04),0 8px 28px rgba(15,23,42,.06);border:1px solid rgba(0,0,0,.05)}
.pill{display:inline-flex;align-items:center;gap:8px;border-radius:999px;font-weight:600}
.muted{color:#71717A}
.tit{font-weight:700;letter-spacing:-.02em}
.seccion{font-size:12px;font-weight:700;letter-spacing:.12em;color:#71717A;text-transform:uppercase}
"""

# Carátulas inventadas: degradados con una forma simple (nada de discos reales).
TAPAS = [('#2563EB', '#60A5FA'), ('#F97316', '#FDBA74'), ('#10B981', '#6EE7B7'), ('#EC4899', '#F9A8D4'),
         ('#8B5CF6', '#C4B5FD'), ('#0EA5E9', '#7DD3FC'), ('#EAB308', '#FDE68A'), ('#EF4444', '#FCA5A5')]


def tapa(i, tam, radio=12):
    a, b = TAPAS[i % len(TAPAS)]
    forma = ['<circle cx="50" cy="50" r="22" fill="rgba(255,255,255,.35)"/>',
             '<rect x="26" y="26" width="48" height="48" rx="8" fill="rgba(255,255,255,.3)" transform="rotate(18 50 50)"/>',
             '<path d="M20 70 L50 25 L80 70 Z" fill="rgba(255,255,255,.32)"/>',
             '<circle cx="35" cy="40" r="14" fill="rgba(255,255,255,.3)"/><circle cx="64" cy="62" r="18" fill="rgba(255,255,255,.22)"/>'][i % 4]
    return (f'<svg width="{tam}" height="{tam}" viewBox="0 0 100 100" style="border-radius:{radio}px;display:block;flex:none">'
            f'<defs><linearGradient id="t{i}{tam}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient></defs>'
            f'<rect width="100" height="100" fill="url(#t{i}{tam})"/>{forma}</svg>')


def logo(tam):
    return f'<div style="width:{tam}px;height:{tam}px;flex:none">{LOGO.replace("<svg ", f"<svg width=\"{tam}\" height=\"{tam}\" ", 1)}</div>'


NUBE = ('<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="{c}"><path d="M7 18a5 5 0 0 1-.6-9.96A6.5 6.5 0 0 1 19 9.5a4.25 4.25 0 0 1-.25 8.5H7z"/></svg>')
ICONOS = {
    'pc': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="1.8" stroke-linecap="round"><rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/></svg>',
    'wifi': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="1.8" stroke-linecap="round"><path d="M2.5 9a14 14 0 0 1 19 0M5.5 12.5a9.5 9.5 0 0 1 13 0M8.6 15.8a5 5 0 0 1 6.8 0"/><circle cx="12" cy="19" r="1.2" fill="{c}"/></svg>',
    'cel': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="1.8" stroke-linecap="round"><rect x="6" y="2.5" width="12" height="19" rx="2.5"/><path d="M10.5 18.5h3"/></svg>',
    'nota': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="{c}"><path d="M9 17.5a3 3 0 1 1-2-2.83V5l11-2v11.5a3 3 0 1 1-2-2.83V7.2L9 8.5z"/></svg>',
    'pausa': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="{c}"><rect x="6" y="4.5" width="4" height="15" rx="1.2"/><rect x="14" y="4.5" width="4" height="15" rx="1.2"/></svg>',
    'espera': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="2.2" stroke-linecap="round"><path d="M20 12a8 8 0 1 1-2.34-5.66"/><path d="M20 4v5h-5"/></svg>',
    'play': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="{c}"><path d="M7 4.5v15l12-7.5z"/></svg>',
    'casa': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="1.8" stroke-linejoin="round"><path d="M3 11 12 4l9 7v9H3z"/></svg>',
    'buscar': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="2" stroke-linecap="round"><circle cx="11" cy="11" r="6.5"/><path d="m16 16 4 4"/></svg>',
    'lib': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="1.8" stroke-linecap="round"><path d="M5 4v16M10 4v16M15 5l4 15"/></svg>',
    'lista': '<svg width="{t}" height="{t}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="1.8" stroke-linecap="round"><path d="M4 6h16M4 12h10M4 18h7M17 15v6M14 18h6"/></svg>',
    'ok': '<svg width="{t}" height="{t}" viewBox="0 0 24 24"><circle cx="12" cy="12" r="10" fill="#10B981"/><path d="m7.5 12.5 3 3 6-6.5" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>',
}


def ico(n, t=24, c='#2563EB'):
    return (NUBE if n == 'nube' else ICONOS[n]).replace('{t}', str(t)).replace('{c}', c)


def minireproductor(ancho, titulo='Tema Inventado', artista='Banda de Ejemplo', tam=40, origen=' · Álbum Demo'):
    return f'''<div style="display:flex;align-items:center;gap:12px;background:#fff;border-radius:16px;padding:8px 12px 8px 8px;box-shadow:0 6px 20px rgba(15,23,42,.10);width:{ancho}px">
      {tapa(0, tam, 10)}
      <div style="flex:1;min-width:0"><div style="font-weight:600;font-size:{tam * .33:.0f}px;white-space:nowrap">{titulo}</div>
      <div class="muted" style="font-size:{tam * .28:.0f}px">{artista}{origen}</div></div>
      <div style="width:{tam * .85:.0f}px;height:{tam * .85:.0f}px;border-radius:50%;background:#18181B;display:flex;align-items:center;justify-content:center">{ico('pausa', tam * .38, '#fff')}</div>
    </div>'''


def pantalla_pc():
    filas = ''.join(f'<div style="display:flex;flex-direction:column;gap:6px;width:92px">{tapa(i + 2, 92, 14)}<div style="font-size:11px;font-weight:600">{n}</div><div class="muted" style="font-size:10px">{a}</div></div>'
                    for i, (n, a) in enumerate([('Disco Inventado', 'Los Ejemplo'), ('Noche Demo', 'Dúo Ficticio'), ('Ruta Demo', 'Banda Inventada')]))
    menu = ''.join(f'<div style="display:flex;align-items:center;gap:10px;padding:8px 10px;border-radius:10px;font-size:12px;font-weight:{600 if i == 0 else 500};{"background:#EEF2FF;color:#2563EB" if i == 0 else "color:#3F3F46"}">{ico(ic, 15, "#2563EB" if i == 0 else "#71717A")} {n}</div>'
                   for i, (ic, n) in enumerate([('casa', 'Inicio'), ('nota', 'Canciones'), ('lib', 'Álbumes'), ('lista', 'Listas'), ('buscar', 'Buscar')]))
    return f'''<div class="tarjeta" style="width:580px;height:440px;border-radius:18px;overflow:hidden;display:flex;background:#F5F5F7">
      <div style="width:150px;background:#fff;border-right:1px solid rgba(0,0,0,.06);padding:16px 10px;display:flex;flex-direction:column;gap:4px">
        <div style="display:flex;align-items:center;gap:8px;padding:0 6px 12px">{logo(26)}<div style="font-size:12.5px;font-weight:700">Música JB Nube</div></div>
        {menu}
      </div>
      <div style="flex:1;padding:22px 22px 0;display:flex;flex-direction:column;gap:16px;position:relative">
        <div><div class="muted" style="font-size:11px;font-weight:600">Jueves 24 de diciembre</div><div class="tit" style="font-size:22px">Buen día</div></div>
        <div style="display:flex;gap:10px">
          <div style="flex:1.6;height:104px;border-radius:18px;background:linear-gradient(135deg,#2563EB,#60A5FA);color:#fff;padding:14px;display:flex;flex-direction:column;justify-content:flex-end">
            <div style="font-size:10px;font-weight:700;letter-spacing:.1em;opacity:.85">MEZCLA DEL DÍA</div><div style="font-size:15px;font-weight:700">25 canciones para hoy</div></div>
          <div style="flex:1;display:flex;flex-direction:column;gap:10px">
            <div class="tarjeta" style="flex:1;border-radius:14px;padding:10px 12px;font-size:12px;font-weight:600;display:flex;align-items:center">Aleatorio</div>
            <div class="tarjeta" style="flex:1;border-radius:14px;padding:10px 12px;font-size:12px;font-weight:600;display:flex;align-items:center">Favoritas</div></div>
        </div>
        <div style="font-size:13px;font-weight:700">Agregadas recientemente</div>
        <div style="display:flex;gap:12px">{filas}</div>
        <div style="position:absolute;left:22px;right:22px;bottom:14px">{minireproductor(386, tam=40)}</div>
      </div>
    </div>'''


def pantalla_cel(ancho=230, contenido=None, alto=None):
    alto = alto or ancho * 2.08
    if contenido is None:
        canciones = ''.join(f'<div style="display:flex;align-items:center;gap:10px;padding:6px 0">{tapa(i + 3, 36, 8)}<div style="flex:1;min-width:0"><div style="font-size:11.5px;font-weight:600">{t}</div><div class="muted" style="font-size:10px">{a}</div></div></div>'
                            for i, (t, a) in enumerate([('Canción Inventada', 'Los Ejemplo'), ('Otra de Prueba', 'Dúo Ficticio'), ('Tema Demo', 'Banda Inventada')]))
        contenido = f'''<div style="padding:14px 14px 0">
          <div class="muted" style="font-size:9.5px;font-weight:600">Jueves 24 de diciembre</div><div class="tit" style="font-size:19px;margin-bottom:10px">Buen día</div>
          <div style="height:84px;border-radius:16px;background:linear-gradient(135deg,#2563EB,#60A5FA);color:#fff;padding:12px;display:flex;flex-direction:column;justify-content:flex-end;margin-bottom:12px">
            <div style="font-size:8.5px;font-weight:700;letter-spacing:.1em;opacity:.85">MEZCLA DEL DÍA</div><div style="font-size:12.5px;font-weight:700">25 canciones para hoy</div></div>
          <div style="font-size:11.5px;font-weight:700;margin-bottom:2px">Escuchadas hace poco</div>{canciones}
        </div>
        <div style="position:absolute;left:10px;right:10px;bottom:52px">{minireproductor(ancho - 20, tam=34, origen='')}</div>
        <div style="position:absolute;left:0;right:0;bottom:0;height:46px;background:#fff;border-top:1px solid rgba(0,0,0,.06);display:flex;justify-content:space-around;align-items:center">
          {''.join(ico(n, 18, '#2563EB' if i == 0 else '#A1A1AA') for i, n in enumerate(['casa', 'lib', 'buscar', 'lista']))}</div>'''
    return f'''<div style="width:{ancho}px;height:{alto}px;border-radius:34px;background:#0B0B0F;padding:8px;box-shadow:0 18px 40px rgba(15,23,42,.18)">
      <div style="width:100%;height:100%;border-radius:27px;background:#F5F5F7;overflow:hidden;position:relative">
        <div style="height:22px;display:flex;justify-content:center;align-items:center"><div style="width:9px;height:9px;border-radius:50%;background:#0B0B0F"></div></div>
        {contenido}
      </div></div>'''


def banner():
    chips = ''.join(f'<div class="pill" style="padding:9px 14px;background:#fff;border:1px solid rgba(0,0,0,.07);font-size:14px">{ico(i, 18)} {t}</div>'
                    for i, t in [('wifi', 'Por el Wi-Fi de tu casa'), ('cel', 'Se conecta con un QR'), ('casa', 'Sin cuentas ni internet')])
    return f'''<div style="width:1600px;height:680px;position:relative;overflow:hidden;background:radial-gradient(900px 500px at 78% 30%,#DBEAFE 0%,rgba(219,234,254,0) 70%),#F5F5F7">
      <div style="position:absolute;left:80px;top:110px;width:640px">
        {logo(96)}
        <div class="tit" style="font-size:68px;margin-top:22px;line-height:1.02">Música JB Nube</div>
        <div style="font-size:24px;color:#3F3F46;margin-top:16px;line-height:1.4">Tu PC es tu nube de música.<br>El celular la escucha desde ahí: sin copiar nada,<br>sin ocupar lugar.</div>
        <div style="display:flex;gap:10px;flex-wrap:wrap;margin-top:30px">{chips}</div>
      </div>
      <div style="position:absolute;left:745px;top:110px">{pantalla_pc()}</div>
      <div style="position:absolute;left:1325px;top:150px">{pantalla_cel(230)}</div>
      <div style="position:absolute;left:1160px;top:60px;display:flex;align-items:center;gap:8px;background:#fff;border-radius:999px;padding:8px 14px;box-shadow:0 8px 24px rgba(37,99,235,.18);font-weight:600;font-size:14px;color:#2563EB">{ico('nube', 22)} Tu música, desde la PC</div>
    </div>'''


def tarjeta_paso(icono, titulo, texto, ancho=330):
    return f'''<div class="tarjeta" style="width:{ancho}px;padding:30px 26px;text-align:center;display:flex;flex-direction:column;align-items:center;gap:12px">
      <div style="width:76px;height:76px;border-radius:22px;background:#EEF2FF;display:flex;align-items:center;justify-content:center">{icono}</div>
      <div class="tit" style="font-size:22px">{titulo}</div><div class="muted" style="font-size:16px;line-height:1.5">{texto}</div></div>'''


def flecha(texto):
    return f'''<div style="display:flex;flex-direction:column;align-items:center;gap:8px;width:120px">
      <div style="font-size:13px;font-weight:700;color:#2563EB;text-align:center">{texto}</div>
      <svg width="110" height="14"><line x1="2" y1="7" x2="98" y2="7" stroke="#93C5FD" stroke-width="3" stroke-dasharray="2 8" stroke-linecap="round"/><path d="M98 1 L108 7 L98 13 Z" fill="#2563EB"/></svg></div>'''


def como_funciona():
    pc = f'<div style="position:relative">{ico("pc", 40)}<div style="position:absolute;right:-14px;top:-12px">{ico("nube", 26)}</div></div>'
    return f'''<div style="width:1600px;padding:56px 70px 64px">
      <div class="seccion" style="text-align:center">Cómo funciona</div>
      <div class="tit" style="font-size:40px;text-align:center;margin:8px 0 40px">Tu nube de música, en tu casa</div>
      <div style="display:flex;align-items:center;justify-content:center">
        {tarjeta_paso(pc, 'La PC es la nube', 'Guarda tu carpeta de música y la comparte. Queda en la bandeja, junto al reloj.')}
        {flecha('Wi-Fi de casa')}
        {tarjeta_paso(ico('wifi', 40), 'Nada sale de tu casa', 'La música viaja por tu Wi-Fi. No pasa por internet ni por servidores de nadie.')}
        {flecha('canción a canción')}
        {tarjeta_paso(ico('cel', 40), 'El celular escucha', 'Ve toda tu biblioteca y la escucha al instante, sin descargar ni ocupar lugar.')}
      </div></div>'''


def conectar():
    # Un QR de mentira (no lleva a ningún lado): módulos al azar, con semilla fija, fuera de las esquinas.
    import random
    rnd = random.Random(482913)
    libre = lambda x, y: not ((x < 8 and y < 8) or (x > 12 and y < 8) or (x < 8 and y > 12))
    qr = ''.join(f'<rect x="{x}" y="{y}" width="1" height="1"/>' for y in range(21) for x in range(21) if libre(x, y) and rnd.random() < .48)
    marcos = ''.join(f'<rect x="{x}" y="{y}" width="7" height="7" fill="none" stroke="#18181B" stroke-width="1.2"/><rect x="{x + 2}" y="{y + 2}" width="3" height="3"/>' for x, y in [(.6, .6), (13.4, .6), (.6, 13.4)])
    codigo_qr = f'<svg width="150" height="150" viewBox="0 0 21 21" fill="#18181B" shape-rendering="crispEdges">{marcos}{qr}</svg>'
    ajustes = f'''<div class="tarjeta" style="width:270px;padding:16px;text-align:left;border-radius:18px">
      <div class="seccion" style="font-size:10px;display:flex;align-items:center;gap:6px">{ico('nube', 14)} Compartir con el celular</div>
      <div style="display:flex;align-items:center;justify-content:space-between;margin:12px 0 14px"><div style="font-size:13px;font-weight:600">Compartir mi música</div>
        <div style="width:44px;height:26px;border-radius:13px;background:#2563EB;position:relative"><div style="position:absolute;right:3px;top:3px;width:20px;height:20px;border-radius:50%;background:#fff"></div></div></div>
      <div class="pill" style="justify-content:center;width:100%;padding:10px;background:#18181B;color:#fff;font-size:13px">Conectar un celular</div></div>'''
    cel = pantalla_cel(170, contenido=f'''<div style="display:flex;flex-direction:column;align-items:center;gap:12px;padding-top:26px">
      <div style="width:110px;height:110px;border-radius:16px;border:3px solid #2563EB;display:flex;align-items:center;justify-content:center;background:#fff">{codigo_qr.replace('width="150" height="150"', 'width="84" height="84"')}</div>
      {ico('ok', 30)}<div style="font-size:13px;font-weight:700">¡Conectado!</div><div class="muted" style="font-size:10.5px;text-align:center;padding:0 12px">Ya escuchás la música de tu PC</div></div>''', alto=300)

    def paso(n, dibujo, titulo, texto):
        return f'''<div class="tarjeta" style="width:440px;height:520px;padding:26px;display:flex;flex-direction:column;align-items:center;position:relative">
          <div style="position:absolute;left:22px;top:22px;width:38px;height:38px;border-radius:50%;background:#2563EB;color:#fff;font-weight:700;font-size:18px;display:flex;align-items:center;justify-content:center">{n}</div>
          <div style="flex:1;display:flex;align-items:center;justify-content:center">{dibujo}</div>
          <div class="tit" style="font-size:22px;margin-top:10px">{titulo}</div><div class="muted" style="font-size:15.5px;text-align:center;line-height:1.5;margin-top:6px">{texto}</div></div>'''
    qr_bloque = f'<div style="display:flex;flex-direction:column;align-items:center;gap:12px"><div class="tarjeta" style="padding:16px;border-radius:18px">{codigo_qr}</div><div style="font-size:20px;font-weight:700;letter-spacing:.3em;color:#3F3F46">482 913</div></div>'
    return f'''<div style="width:1600px;padding:56px 70px 64px">
      <div class="seccion" style="text-align:center">Conectarlos</div>
      <div class="tit" style="font-size:40px;text-align:center;margin:8px 0 40px">Una sola vez, en 30 segundos</div>
      <div style="display:flex;gap:30px;justify-content:center">
        {paso(1, ajustes, 'En la PC', 'Ajustes → Compartir con el celular → «Conectar un celular».')}
        {paso(2, qr_bloque, 'Aparece un QR', 'Y debajo, un código de 6 números. Vale 5 minutos y sirve una vez.')}
        {paso(3, cel, 'Lo escaneás con el celular', '«Escanear el QR de la PC». Listo: quedan conectados para siempre.')}
      </div></div>'''


def si_se_apaga():
    pasos = [('nota', '#10B981', '#ECFDF5', 'Sonando', 'La canción viene de tu PC.'),
             ('pausa', '#F59E0B', '#FFFBEB', 'La PC se apaga', 'El celular pausa en el segundo exacto. No salta de tema.'),
             ('espera', '#2563EB', '#EEF2FF', 'Espera', 'Aviso «La PC no responde». Prueba sola cada 15 segundos.'),
             ('play', '#2563EB', '#DBEAFE', 'La PC vuelve', 'Se reconecta sola y sigue desde donde se cortó.')]
    cols = ''.join(f'''<div style="width:300px;display:flex;flex-direction:column;align-items:center;text-align:center;gap:10px;position:relative;z-index:1">
      <div style="width:84px;height:84px;border-radius:50%;background:{f};border:6px solid #F5F5F7;display:flex;align-items:center;justify-content:center">{ico(i, 34, c)}</div>
      <div class="tit" style="font-size:21px">{t}</div><div class="muted" style="font-size:15.5px;line-height:1.5;padding:0 14px">{x}</div></div>''' for i, c, f, t, x in pasos)
    return f'''<div style="width:1600px;padding:56px 70px 64px">
      <div class="seccion" style="text-align:center">¿Y si la PC se apaga?</div>
      <div class="tit" style="font-size:40px;text-align:center;margin:8px 0 44px">No pasa nada malo</div>
      <div class="tarjeta" style="padding:40px 30px;position:relative">
        <div style="position:absolute;left:180px;right:180px;top:82px;height:4px;border-radius:2px;background:linear-gradient(90deg,#10B981,#F59E0B,#2563EB,#2563EB)"></div>
        <div style="display:flex;justify-content:space-between">{cols}</div></div></div>'''


def main():
    with sync_playwright() as p:
        b = p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--allow-file-access-from-files'])
        pg = b.new_page(device_scale_factor=1.5)
        for nombre, f in [('banner', banner), ('como-funciona', como_funciona), ('conectar', conectar), ('si-se-apaga', si_se_apaga)]:
            pg.set_viewport_size({'width': 1600, 'height': 400})
            pg.set_content(f'<html><head><style>{BASE}</style></head><body>{f()}</body></html>')
            pg.wait_for_timeout(300)
            el = pg.query_selector('body > div')
            el.screenshot(path=str(AQUI / f'{nombre}.png'))
            print('ok', nombre)
        b.close()


if __name__ == '__main__':
    main()
