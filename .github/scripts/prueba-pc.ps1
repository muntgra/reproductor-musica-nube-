# ═══════════════════════════════════════════════════════════════════════════
#  PRUEBA AUTOMÁTICA DE LA VERSIÓN DE PC (la ejecuta build.yml en Windows)
# ═══════════════════════════════════════════════════════════════════════════
#  1. Instala la app con el instalador, como lo haría cualquier usuario.
#  2. Crea una biblioteca de prueba: 3 álbumes con etiquetas y carátula, en
#     MP3, FLAC, M4A y OGG (con ffmpeg).
#  3. Abre la app y la maneja con el teclado (los mismos atajos que tiene),
#     sacando una captura de cada pantalla en la carpeta "capturas".
#  Si la app no se instala o se cierra sola, la prueba falla y no se publica.
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force capturas | Out-Null

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class W {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code, uint type);
  // Tecla real (con código de escaneo), como un teclado físico.
  public static void Key(byte vk, bool up) {
    // Flechas y teclas multimedia: teclas "extendidas" (si no, Windows las toma como el teclado numérico).
    uint ext = ((vk >= 0x21 && vk <= 0x28) || (vk >= 0xB0 && vk <= 0xB3)) ? 1u : 0u;
    keybd_event(vk, (byte)MapVirtualKey(vk, 0), (up ? 2u : 0u) | ext, UIntPtr.Zero);
  }
}
"@

# Recorte ampliado (x3) de una zona de la pantalla: para revisar el logo de cerca.
function Zoom($name, $x, $y, $w, $h) {
  Start-Sleep -Milliseconds 900
  $bmp = New-Object System.Drawing.Bitmap $w, $h
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size $w, $h))
  $big = New-Object System.Drawing.Bitmap ($w * 3), ($h * 3)
  $g2 = [System.Drawing.Graphics]::FromImage($big)
  $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
  $g2.DrawImage($bmp, 0, 0, $w * 3, $h * 3)
  $big.Save("capturas\$name.png"); $g.Dispose(); $g2.Dispose(); $bmp.Dispose(); $big.Dispose()
  "Captura: $name"
}

function Shot($name) {
  Start-Sleep -Milliseconds 1200
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $bmp.Save("capturas\$name.png"); $g.Dispose(); $bmp.Dispose()
  "Captura: $name"
}

# Pantalla más grande, si el sistema lo permite (por defecto es 1024x768).
try { Set-DisplayResolution -Width 1600 -Height 900 -Force -ErrorAction Stop; "Resolución 1600x900" } catch { "Resolución sin cambiar" }

# ── 1. INSTALACIÓN
Start-Process dist\MusicaNube-PC-Instalador.exe -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART' -Wait
$exe = "$env:LOCALAPPDATA\Programs\MusicaNube\MusicaNube.exe"
if (!(Test-Path $exe)) { throw "El instalador no dejó la app instalada" }
$lnk = Get-ChildItem "$env:USERPROFILE\Desktop","$env:PUBLIC\Desktop" -Filter "Música JB Nube.lnk" -ErrorAction SilentlyContinue
if (!$lnk) { throw "No se creó el acceso directo en el escritorio" }
"Instalada. Acceso directo: $($lnk.FullName)"

# ── 2. BIBLIOTECA DE PRUEBA
if (!(Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
  choco install ffmpeg -y --no-progress | Out-Null
  $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + $env:Path
}
$music = [Environment]::GetFolderPath('MyMusic')
$albums = @(
  @{ name='Noches de Ciudad'; artist='Los Eléctricos'; year='2021'; color='0x3B82F6'; ext='flac'; songs=@('Tablero Principal','Cable a Tierra','Corriente Alterna','Luz de Obra') },
  @{ name='Horizonte';        artist='Marea Alta';     year='2019'; color='0xF59E0B'; ext='mp3';  songs=@('Amanecer en el Puerto','Viento Sur','Faro') },
  @{ name='Sesiones en Vivo'; artist='Trío Central';  year='2023'; color='0x10B981'; ext='m4a';  songs=@('Intro','La Plaza','Bajo la Lluvia','Despedida') }
)
$freq = 300
foreach ($a in $albums) {
  $dir = Join-Path $music "$($a.artist)\$($a.name)"; New-Item -ItemType Directory -Force $dir | Out-Null
  $cover = Join-Path $env:RUNNER_TEMP "cover-$($a.year).png"
  ffmpeg -loglevel error -y -f lavfi -i "gradients=s=600x600:c0=$($a.color):c1=0x09090B:type=linear" -frames:v 1 $cover
  $n = 0
  foreach ($s in $a.songs) {
    $n++; $freq += 40
    $out = Join-Path $dir ("{0:D2} - {1}.{2}" -f $n, $s, $a.ext)
    $meta = @('-metadata', "title=$s", '-metadata', "artist=$($a.artist)", '-metadata', "album=$($a.name)",
              '-metadata', "album_artist=$($a.artist)", '-metadata', "track=$n", '-metadata', "date=$($a.year)", '-metadata', 'genre=Rock')
    $codec = switch ($a.ext) { 'flac' { @('-c:a','flac') } 'mp3' { @('-c:a','libmp3lame','-b:a','192k','-id3v2_version','3') } 'm4a' { @('-c:a','aac','-b:a','192k') } }
    ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=$($freq):duration=$(150 + $n * 17)" -i $cover -map 0:a -map 1:v @codec -c:v png -disposition:v attached_pic @meta $out
  }
}
# Formatos menos comunes, con carátula incrustada (si ffmpeg puede incrustarla).
$lab = Join-Path $music 'Laboratorio\Formatos Raros'; New-Item -ItemType Directory -Force $lab | Out-Null
$cov4 = Join-Path $env:RUNNER_TEMP 'cover-lab.png'
ffmpeg -loglevel error -y -f lavfi -i "gradients=s=600x600:c0=0xEC4899:c1=0x1E1B4B:type=radial" -frames:v 1 $cov4
$m4 = @('-metadata','artist=Laboratorio','-metadata','album=Formatos Raros','-metadata','album_artist=Laboratorio')
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=500:duration=60" -i $cov4 -map 0:a -map 1:v -c:a wmav2 -c:v mjpeg -disposition:v attached_pic -metadata title='Prueba WMA' @m4 (Join-Path $lab '01 Prueba WMA.wma')
# Opus: la carátula va como texto base64 (METADATA_BLOCK_PICTURE), como lo hacen los programas de etiquetas.
$covJpg = Join-Path $env:RUNNER_TEMP 'cover-lab.jpg'; ffmpeg -loglevel error -y -i $cov4 $covJpg
$jpgBytes = [IO.File]::ReadAllBytes($covJpg)
function BE32($v) { [byte[]]@((($v -shr 24) -band 255), (($v -shr 16) -band 255), (($v -shr 8) -band 255), ($v -band 255)) }
$mime = [Text.Encoding]::ASCII.GetBytes('image/jpeg')
$block = [byte[]]((BE32 3) + (BE32 $mime.Length) + $mime + (BE32 0) + (BE32 600) + (BE32 600) + (BE32 24) + (BE32 0) + (BE32 $jpgBytes.Length) + $jpgBytes)
$b64 = [Convert]::ToBase64String($block)
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=520:duration=60" -c:a libopus -metadata title='Prueba Opus' @m4 -metadata "METADATA_BLOCK_PICTURE=$b64" (Join-Path $lab '02 Prueba Opus.opus')
# WavPack: ffmpeg le escribe etiquetas APEv2 (las mismas de los .ape).
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=560:duration=60" -c:a wavpack -metadata title='Prueba WavPack' @m4 (Join-Path $lab '04 Prueba WavPack.wv')
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=540:duration=60" -c:a pcm_s16le (Join-Path $lab '03 Prueba WAV sin etiquetas.wav')
# Álbum "descargado": canciones SIN etiquetas ni imagen, y un folder.jpg en la carpeta.
$dl = Join-Path $music 'Album Descargado'; New-Item -ItemType Directory -Force $dl | Out-Null
ffmpeg -loglevel error -y -f lavfi -i "gradients=s=600x600:c0=0xEF4444:c1=0x111111:type=linear" -frames:v 1 (Join-Path $dl 'folder.jpg')
foreach ($n in 1..3) { ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=$(600 + $n * 30):duration=70" -map_metadata -1 -c:a libmp3lame -b:a 128k (Join-Path $dl "0$n Pista sin etiquetas.mp3") }
# Letra sincronizada (.lrc con el mismo nombre) para la primera canción que suena en la prueba.
$lrc = @('[ti:Pista sin etiquetas]') + (0..20 | ForEach-Object { '[{0:D2}:{1:D2}.00]Línea número {2} de la letra de prueba' -f [int][math]::Floor($_ * 3 / 60), [int](($_ * 3) % 60), ($_ + 1) })
[IO.File]::WriteAllLines((Join-Path $dl '01 Pista sin etiquetas.lrc'), $lrc, (New-Object Text.UTF8Encoding $false))

# COLECCIÓN GRANDE: 4000 canciones (20 temas distintos copiados en 200 álbumes),
# para comprobar que se muestran TODAS y medir cuánto tarda el escaneo.
$big = Join-Path $music 'Coleccion Grande'; New-Item -ItemType Directory -Force $big | Out-Null
$src = Join-Path $env:RUNNER_TEMP 'temas'; New-Item -ItemType Directory -Force $src | Out-Null
$covBig = Join-Path $env:RUNNER_TEMP 'cover-big.png'
ffmpeg -loglevel error -y -f lavfi -i "gradients=s=500x500:c0=0x8B5CF6:c1=0x0F172A:type=linear" -frames:v 1 $covBig
foreach ($i in 1..20) {
  ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=$(200 + $i * 25):duration=8" -i $covBig -map 0:a -map 1:v -c:a libmp3lame -b:a 128k -c:v png -disposition:v attached_pic -id3v2_version 3 -metadata "title=Tema $i" -metadata 'artist=Banda Grande' -metadata 'album=Coleccion' (Join-Path $src ("{0:D2}.mp3" -f $i))
}
$temas = Get-ChildItem $src -Filter *.mp3
foreach ($a in 1..200) {
  $d = Join-Path $big ("Disco {0:D3}" -f $a); New-Item -ItemType Directory -Force $d | Out-Null
  foreach ($t in $temas) { Copy-Item $t.FullName (Join-Path $d $t.Name) }
}
$bigCount = (Get-ChildItem $big -Recurse -Filter *.mp3).Count
"Colección grande: $bigCount canciones"

# Un OGG suelto, sin carátula, en Descargas (otra carpeta, otro formato).
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=660:duration=95" -c:a libvorbis -metadata title='Demo Suelto' -metadata artist='Artista Demo' (Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads\Demo Suelto.ogg')
"Biblioteca de prueba creada:"; Get-ChildItem $music -Recurse -File | Where-Object { $_.FullName -notlike '*Coleccion Grande*' } | ForEach-Object { "  " + $_.FullName.Substring($music.Length) }
$expected = (Get-ChildItem $music -Recurse -File | Where-Object { $_.Extension -match '\.(mp3|flac|m4a|wma|opus|wav|wv)$' }).Count + 1  # + el OGG de Descargas

# Descargas "de todo": una foto cualquiera, un tema con carátula de otro disco y
# uno sin etiquetas. El de sin etiquetas NO debe tomar ni la foto ni la otra carátula.
$dlDir = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads'
ffmpeg -loglevel error -y -f lavfi -i "gradients=s=400x300:c0=0xF59E0B:c1=0x000000" -frames:v 1 (Join-Path $dlDir 'foto vacaciones.jpg')
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=700:duration=65" -i $covJpg -map 0:a -map 1:v -c:a libmp3lame -b:a 128k -c:v mjpeg -disposition:v attached_pic -id3v2_version 3 -metadata 'title=Con Tapa' -metadata 'artist=Otra Banda' -metadata 'album=Otro Disco' (Join-Path $dlDir 'Con Tapa.mp3')
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=720:duration=66" -map_metadata -1 -c:a libmp3lame -b:a 128k (Join-Path $dlDir 'Sin Tapa.mp3')
$expected += 2
# CASOS EXTREMOS para la auditoría visual: títulos, artistas y álbumes
# larguísimos, emojis, japonés, árabe, colaboraciones y géneros raros.
# Empiezan con "00" para aparecer arriba de todo en las listas ordenadas.
$ext = Join-Path $music 'Casos Extremos'; New-Item -ItemType Directory -Force $ext | Out-Null
$largo = '00 Titulo extremadamente largo para probar que nada se rompa en ninguna pantalla de la aplicacion ni en el celular ni en la PC version extendida remix'
$casos = @(
  @{ f='01.mp3'; t=$largo; a='00 Artista con un nombre larguisimo que no entra en ningun lado y sigue y sigue'; al='00 Album con un nombre tambien muy pero muy largo edicion de lujo remasterizada'; g='Dubstep; Drum & Bass; Electronica' },
  @{ f='02.mp3'; t='00 🔥🎵 Canción con emojis 💯'; a='Skrillex & Diplo feat. Justin'; al='Colaboraciones'; g='(17)' },
  @{ f='03.mp3'; t='00 夜に駆ける'; a='YOASOBI'; al='THE BOOK'; g='J-Pop' },
  @{ f='04.mp3'; t='00 أغنية عربية'; a='فنان'; al='ألبوم'; g='hip hop' },
  @{ f='05.mp3'; t='00 Bangarang'; a='Skrillex'; al='Colaboraciones'; g='Hip-Hop' }
)
foreach ($c in $casos) {
  ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=430:duration=63" -c:a libmp3lame -b:a 96k -id3v2_version 3 -metadata "title=$($c.t)" -metadata "artist=$($c.a)" -metadata "album=$($c.al)" -metadata "genre=$($c.g)" (Join-Path $ext $c.f)
}
$expected += $casos.Count

# Enlace en las etiquetas (campo URL, como lo deja Tag Scanner): MP3 y FLAC.
$enl = Join-Path $music 'Enlaces'; New-Item -ItemType Directory -Force $enl | Out-Null
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=480:duration=61" -c:a libmp3lame -b:a 128k -id3v2_version 3 -metadata 'title=Con Enlace' -metadata 'artist=Banda Link' -metadata 'album=Enlaces' -metadata 'URL=https://www.youtube.com/watch?v=abc123' (Join-Path $enl '01 Con Enlace.mp3')
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=500:duration=62" -c:a flac -metadata 'title=Flac Enlace' -metadata 'artist=Banda Link' -metadata 'album=Enlaces' -metadata 'URL=https://example.com/tema' (Join-Path $enl '02 Flac Enlace.flac')
$expected += 2

# Una canción REPETIDA a propósito (la misma "Bangarang", en Descargas con otro
# nombre): para la pantalla de "Canciones repetidas".
Copy-Item (Join-Path $ext '05.mp3') (Join-Path $dlDir 'Bangarang (copia).mp3')
$expected += 1

# AUDIOS que no son música: una nota de voz de WhatsApp (chica, 20 KB) y una
# grabación. Tienen que ir a la lista "Audios", no a Canciones.
$wa = Join-Path $music 'WhatsApp\Media\WhatsApp Voice Notes\202649'; New-Item -ItemType Directory -Force $wa | Out-Null
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=300:duration=4" -c:a libopus -b:a 24k (Join-Path $wa 'PTT-20261203-WA0001.opus')
$rec = Join-Path $music 'Recordings'; New-Item -ItemType Directory -Force $rec | Out-Null
ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=330:duration=20" -c:a aac (Join-Path $rec 'Voice 001.m4a')
$expected += 2

# Historial de escucha de mentira para el RESUMEN DEL AÑO (la app lo lee al
# abrir): reproducciones, tiempo por hora y por mes de varias canciones. El
# aviso automático se marca como ya visto ("summaryShown") para que no tape
# el resto de la prueba; al final se muestra a propósito.
$yr = (Get-Date).Year
$plays = @{}; $msMap = @{}; $i = 0
foreach ($a in $albums) {
  $n = 0
  foreach ($s in $a.songs) {
    $n++; $i++
    $fp = Join-Path $music ("{0}\{1}\{2:D2} - {3}.{4}" -f $a.artist, $a.name, $n, $s, $a.ext)
    $plays[$fp] = 40 - $i * 3; $msMap[$fp] = (40 - $i * 3) * 160000
  }
}
$hours = @(0..23 | ForEach-Object { if ($_ -ge 20) { 9000000 } elseif ($_ -ge 14) { 5000000 } elseif ($_ -ge 8) { 3000000 } else { 600000 } })
$months = @(0..11 | ForEach-Object { 4000000 + $_ * 900000 })
$ud = @{ fav = @(); lists = @(); count = $plays; last = @{}; summaryShown = $yr
  years = @{ "$yr" = @{ plays = $plays; ms = $msMap; hours = $hours; months = $months; days = @(1..180); seeded = @{} } } }
$udDir = Join-Path $env:APPDATA 'musica-nube\MusicaNube'; New-Item -ItemType Directory -Force $udDir | Out-Null
[IO.File]::WriteAllText((Join-Path $udDir 'userdata.json'), ($ud | ConvertTo-Json -Depth 8 -Compress), (New-Object Text.UTF8Encoding $false))
# La prueba también cubre la lista "Audios": se activa "Incluir audios de
# WhatsApp y grabaciones" (de fábrica viene apagado: sólo música).
[IO.File]::WriteAllText((Join-Path $udDir 'shared_preferences.json'), '{"flutter.lib.audios":true}', (New-Object Text.UTF8Encoding $false))

# ── 3. ABRIR Y RECORRER LA APP
$sw = [Diagnostics.Stopwatch]::StartNew()
$p = Start-Process $exe -PassThru
# Intro animada: varias capturas mientras se reproduce.
foreach ($k in 'a','b','c','d','e','f') { Start-Sleep -Milliseconds 700; Shot "0$k-intro" }
Start-Sleep -Seconds 2; Shot '0-durante-escaneo'
# Espera a que el escaneo termine: la biblioteca guardada tiene todas y ninguna provisoria.
$libFile = $null; $n = 0; $prov = -1
while ($sw.Elapsed.TotalSeconds -lt 420) {
  Start-Sleep -Seconds 3
  if ($p.HasExited) { throw "La app se cerró sola durante el escaneo (código $($p.ExitCode))" }
  if (!$libFile) { $libFile = Get-ChildItem $env:APPDATA -Recurse -Filter library.json -ErrorAction SilentlyContinue | Select-Object -First 1 }
  if ($libFile) {
    try {
      $j = Get-Content $libFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
      $n = $j.tracks.Count; $prov = @($j.tracks | Where-Object { $_.x -eq 1 }).Count
      if ($n -ge $expected -and $prov -eq 0) { break }
    } catch {}
  }
}
"Carpeta de datos de la app: $($libFile.DirectoryName)"
"Escaneo: $n de $expected canciones ($prov provisorias) en $([math]::Round($sw.Elapsed.TotalSeconds)) s"
if ($n -lt $expected) { throw "Faltan canciones: la biblioteca tiene $n y hay $expected" }
if ($prov -gt 0) { throw "Quedaron $prov canciones sin leer" }
Start-Sleep -Seconds 3
$p.Refresh(); [W]::ShowWindow($p.MainWindowHandle, 3) | Out-Null; [W]::SetForegroundWindow($p.MainWindowHandle) | Out-Null
# Teclas: "^x" = Ctrl+x, "%{F4}" = Alt+F4, "{ESC}", "{ENTER}", " " y texto común.
function Keys($k) {
  [W]::SetForegroundWindow($p.MainWindowHandle) | Out-Null; Start-Sleep -Milliseconds 300
  $mod = $null
  if ($k.StartsWith('^')) { $mod = 0x11; $k = $k.Substring(1) } elseif ($k.StartsWith('%')) { $mod = 0x12; $k = $k.Substring(1) }
  $special = @{ '{ESC}' = 0x1B; '{ENTER}' = 0x0D; '{F4}' = 0x73; ' ' = 0x20; '{RIGHT}' = 0x27; '{TAB}' = 0x09 }
  $codes = if ($special.ContainsKey($k)) { @($special[$k]) } else { $k.ToUpper().ToCharArray() | ForEach-Object { [int][char]$_ } }
  if ($mod) { [W]::Key($mod, $false); Start-Sleep -Milliseconds 60 }
  foreach ($c in $codes) { [W]::Key([byte]$c, $false); Start-Sleep -Milliseconds 40; [W]::Key([byte]$c, $true); Start-Sleep -Milliseconds 40 }
  if ($mod) { Start-Sleep -Milliseconds 60; [W]::Key($mod, $true) }
  Start-Sleep -Milliseconds 400
}

Shot '1-inicio'
Keys '^1'; Start-Sleep -Milliseconds 600; Shot '1b-canciones'
Keys ' ';   Start-Sleep -Seconds 4; Shot '2-reproduciendo'
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class M { [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e); }
"@
function Click($x, $y) { [System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point($x, $y); Start-Sleep -Milliseconds 200; [M]::mouse_event(2,0,0,0,[UIntPtr]::Zero); [M]::mouse_event(4,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 900 }
# Aleatorio con 4000 canciones en la cola (botones de la barra de abajo,
# pantalla de 1600x900): prender, apagar y volver a prender; tiene que
# seguir sonando la misma canción, sin trabarse ni saltar temas solo.
Click 692 790; Start-Sleep -Seconds 2; Shot '2b-aleatorio-prendido'
Click 692 790; Start-Sleep -Seconds 2; Shot '2c-aleatorio-apagado'
Click 692 790; Start-Sleep -Seconds 2
Click 855 790; Start-Sleep -Seconds 2; Shot '2d-aleatorio-siguiente'
Start-Sleep -Seconds 5; Shot '2e-aleatorio-5s-despues'
Click 692 790; Start-Sleep -Seconds 1
# Funciones nuevas: letra sincronizada, favorita y ecualizador.
Start-Sleep -Seconds 4; Keys '^l'; Start-Sleep -Seconds 2; Shot '17-letra'
Keys '^l'; Keys '^d'; Start-Sleep -Milliseconds 600; Shot '18-favorita'
Keys '^e'; Start-Sleep -Seconds 1; Shot '19-ecualizador'
Keys '{ESC}'; Start-Sleep -Milliseconds 600
# Logo de cerca con distintas carátulas (el color debe seguir a la carátula).
Zoom 'logo-1-rojo' 0 22 280 100
Keys '^{RIGHT}'; Keys '^{RIGHT}'; Keys '^{RIGHT}'; Start-Sleep -Seconds 1; Zoom 'logo-2-rosa' 0 22 280 100
Keys '^{RIGHT}'; Start-Sleep -Seconds 1; Zoom 'logo-3-naranja' 0 22 280 100
Keys '^{RIGHT}'; Start-Sleep -Seconds 1; Zoom 'logo-4-verde' 0 22 280 100
Keys '^2';  Shot '3-albumes'
Keys '^3';  Shot '4-artistas'
Keys '^4';  Shot '5-generos'
Keys '^5';  Shot '5b-carpetas'
Keys '^1';  Keys '^q'; Shot '6-cola-abierta'
Keys '^q';  Keys '^f'; Keys 'central'; Shot '7-busqueda'
Keys '{ESC}'; Keys '{ESC}'; Keys '^t'; Start-Sleep -Seconds 1; Shot '8-tema-claro'
Zoom 'logo-5-tema-claro' 0 22 280 100
Keys '^2';  Shot '9-albumes-claro'

# ── Verificación directa de la biblioteca guardada por la app (carátulas)
$lib = Get-ChildItem $env:APPDATA -Recurse -Filter library.json -ErrorAction SilentlyContinue | Select-Object -First 1
if (!$lib) { throw "No se encontró la biblioteca guardada (library.json)" }
$tracks = (Get-Content $lib.FullName -Raw -Encoding UTF8 | ConvertFrom-Json).tracks
"Canciones en la biblioteca: $($tracks.Count)"
$sin = @()
foreach ($t in $tracks) {
  $ok = $t.c -and (Test-Path $t.c)
  if ($t.p -notlike '*Coleccion Grande*') {
    "  [{0}] {1}  ({2})" -f ($(if ($ok) { 'CON carátula' } else { 'sin carátula' })), (Split-Path $t.p -Leaf), $t.al
  }
  if (-not $ok) { $sin += (Split-Path $t.p -Leaf) }
}
# Deben tener carátula todas, salvo las sueltas de Descargas sin imagen propia
# (el OGG y "Sin Tapa"): ésas muestran la carátula generada, no la de otra canción.
# El WAV sin etiquetas la toma de su carpeta, que es un solo disco.
$esperadasSin = @('Demo Suelto.ogg', 'Sin Tapa.mp3', '01 Con Enlace.mp3', '02 Flac Enlace.flac', '01.mp3', '02.mp3', '03.mp3', '04.mp3', '05.mp3', 'Bangarang (copia).mp3', 'PTT-20261203-WA0001.opus', 'Voice 001.m4a')
$faltan = $sin | Where-Object { $esperadasSin -notcontains $_ }
if ($faltan) { throw "Canciones que deberían tener carátula y no la tienen: $($faltan -join ', ')" }
$prestadas = $esperadasSin | Where-Object { $sin -notcontains $_ }
if ($prestadas) { throw "Canciones sueltas que tomaron la carátula de OTRA canción o una foto: $($prestadas -join ', ')" }
"Sin carátulas prestadas en Descargas: OK"
"Carátulas: OK"
$conUrl = @($tracks | Where-Object { $_.p -like '*Enlaces*' } | ForEach-Object { "  {0}: {1}" -f (Split-Path $_.p -Leaf), $_.u })
"Enlaces leídos de las etiquetas:"; $conUrl
if (@($tracks | Where-Object { $_.p -like '*Enlaces*' -and $_.u -like 'http*' }).Count -lt 2) { throw "No se leyó el enlace (URL) de las etiquetas" }
$diag = Get-ChildItem $env:APPDATA -Recurse -Filter diagnostico.txt -ErrorAction SilentlyContinue | Select-Object -First 1
if ($diag) { "Diagnóstico del motor:"; Get-Content $diag.FullName } else { "Sin diagnóstico del motor" }
# Etiquetas de formatos menos comunes (WMA = ASF, WavPack = APEv2, Opus = Vorbis).
foreach ($t in $tracks | Where-Object { $_.p -like '*Formatos Raros*' -and $_.p -notlike '*.wav' }) {
  "  {0}: título='{1}' artista='{2}' álbum='{3}'" -f (Split-Path $t.p -Leaf), $t.t, $t.a, $t.al
  if ($t.a -ne 'Laboratorio' -or $t.al -ne 'Formatos Raros') { throw "No se leyeron bien las etiquetas de $(Split-Path $t.p -Leaf)" }
}
"Etiquetas WMA / WavPack / Opus: OK"

$p.Refresh()
if ($p.HasExited) { throw "La app se cerró durante la prueba (código $($p.ExitCode))" }
"La app siguió abierta durante toda la prueba: OK"

# ── 4. CERRAR LA VENTANA: la música debe seguir (bandeja del sistema)
Keys '^t'; Keys '^1'
Keys '%{F4}'; Start-Sleep -Seconds 2; Shot '10-cartel-bandeja'
Keys '{ENTER}'; Start-Sleep -Seconds 3; Shot '11-ventana-cerrada'
$p.Refresh()
if ($p.HasExited) { throw "Al cerrar la ventana se cerró el programa (la música se cortaría)" }
"Ventana cerrada y el programa sigue vivo en la bandeja: OK"

# ── 5. ABRIR DE NUEVO desde el acceso directo: debe volver la MISMA ventana, maximizada
Start-Process $exe; Start-Sleep -Seconds 4
$count = @(Get-Process MusicaNube -ErrorAction SilentlyContinue).Count
Shot '12-reabierta'
if ($count -ne 1) { throw "Se abrieron $count copias del programa (debería haber 1)" }
"Reabrir trae la misma ventana (1 sola copia): OK"

# ── 6. Álbum abierto y reproductor grande (Esc lo cierra)
Keys '^2'; Start-Sleep -Seconds 1
Add-Type -AssemblyName System.Windows.Forms
[System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point(390, 260)
function Click($x, $y) { [System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point($x, $y); Start-Sleep -Milliseconds 200; [M]::mouse_event(2,0,0,0,[UIntPtr]::Zero); [M]::mouse_event(4,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 900 }
Click 400 300; Shot '13-album-abierto'
Click 50 800; Start-Sleep -Seconds 1; Shot '14-reproductor-grande'
# Temporizador: la pastilla "Temporizador" del reproductor grande abre el
# panel; Tab + Enter elige la primera opción (15 min). Se ven: el panel, la
# pastilla con la cuenta regresiva y, al cerrar el reproductor, la pastillita
# de la barra de abajo. Después se cancela (Tab Tab Enter = "Cancelar").
Click 960 603; Start-Sleep -Seconds 1; Shot '14d-temporizador-panel'
Keys '{TAB}'; Keys '{ENTER}'; Start-Sleep -Seconds 1; Shot '14e-temporizador-andando'
Keys '{ESC}'; Start-Sleep -Seconds 1; Shot '14f-temporizador-barra'
Click 50 800; Start-Sleep -Seconds 1
Click 960 603; Start-Sleep -Seconds 1; Shot '14g-temporizador-panel-andando'
Keys '{TAB}'; Keys '{TAB}'; Keys '{ENTER}'; Start-Sleep -Seconds 1; Shot '14h-temporizador-cancelado'
Keys '{ESC}'; Start-Sleep -Milliseconds 600
Click 50 800; Start-Sleep -Seconds 1
# Tocar el artista en el reproductor grande lleva a la página del artista.
Click 945 378; Start-Sleep -Seconds 1; Shot '14b-ir-al-artista'
Keys '{ESC}'; Start-Sleep -Milliseconds 600
# Canción sin carátula: se ve la carátula generada (buscar "sin tapa").
Keys '^f'; Keys 'sin tapa'; Start-Sleep -Seconds 1; Shot '14c-caratula-generada'
Keys '{ESC}'; Keys '{ESC}'; Start-Sleep -Milliseconds 600
Click 50 800; Start-Sleep -Seconds 1
Keys '{ESC}'; Shot '15-esc-cierra'

# ── 7. Ventana angosta: debe pasar al diseño de celular
[W]::ShowWindow($p.MainWindowHandle, 9) | Out-Null; Start-Sleep -Milliseconds 500
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class R { [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hh, bool r); }
"@
[R]::MoveWindow($p.MainWindowHandle, 40, 10, 460, 860, $true) | Out-Null; Start-Sleep -Seconds 2; Shot '16-diseno-celular'
Add-Type -AssemblyName System.Windows.Forms
# Barra de pestañas de abajo (ventana 460x860 en 40,10): Inicio x=117, Librería x=270, Playlists x=423; y=830.
[System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point(270, 830); Start-Sleep -Milliseconds 200
[M]::mouse_event(2,0,0,0,[UIntPtr]::Zero); [M]::mouse_event(4,0,0,0,[UIntPtr]::Zero); Start-Sleep -Seconds 1; Shot '16b-libreria'

# ── 8. Gestos con el mouse (equivalen al dedo en el celular)
function Pos($x, $y) { [System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point([int]$x, [int]$y) }
# Arrastre: apretar, mover en pasos cortos (para que se vea como un deslizamiento real) y soltar.
function Drag($x1, $y1, $x2, $y2, [int]$steps = 18, [int]$ms = 12, $midShot = $null) {
  Pos $x1 $y1; Start-Sleep -Milliseconds 150
  [M]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
  for ($i = 1; $i -le $steps; $i++) {
    Pos ($x1 + ($x2 - $x1) * $i / $steps) ($y1 + ($y2 - $y1) * $i / $steps)
    Start-Sleep -Milliseconds $ms
    if ($midShot -and $i -eq [int]($steps / 2)) { Start-Sleep -Milliseconds 250; Shot $midShot }
  }
  [M]::mouse_event(4,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 900
}
# Diseño celular (ventana 460x860 en 40,10)
Drag 420 470 110 470;           Shot '20-deslizar-seccion'
Drag 110 470 420 470;           Start-Sleep -Milliseconds 400
Drag 260 765 260 260 24 25 '21-reproductor-a-medio-arrastre'; Shot '22-reproductor-abierto-arrastrando'
Drag 260 260 260 820;           Shot '23-reproductor-bajado'
Drag 484 470 180 470;           Shot '24-ajustes-borde-derecho'
Click 60 470;                   Shot '25-ajustes-cerrado'
Click 462 74;                   Shot '26-ajustes-desde-engranaje'
Click 60 470
# Recorrido de las sub-pestañas de Librería, deslizando con el mouse.
# El 5.º deslizamiento (desde Géneros) tiene que llevar a Playlists.
foreach ($n in 1..5) { Drag 420 470 110 470; Start-Sleep -Milliseconds 700; Shot ("30-cel-libreria-$n") }
Click 423 830; Start-Sleep -Milliseconds 900; Shot '31-cel-playlists'
Click 117 830; Start-Sleep -Milliseconds 900; Shot '32-cel-inicio'
# Diseño PC (ventana ancha)
[R]::MoveWindow($p.MainWindowHandle, 0, 0, 1280, 860, $true) | Out-Null; Start-Sleep -Seconds 2
Drag 1262 420 760 420;          Shot '27-pc-ajustes-borde-derecho'
Click 120 420
# Botón "Ajustes y carpetas" de la barra lateral: tiene que abrir el panel y la app seguir respondiendo.
Click 228 76; Start-Sleep -Seconds 1; Shot '27b-pc-ajustes-engranaje'
Keys '{ESC}'; Start-Sleep -Milliseconds 800; Shot '27c-pc-ajustes-esc'
$p.Refresh(); if (-not $p.Responding) { throw "La app quedó trabada al abrir Ajustes y carpetas" }
Drag 330 800 330 300 14 10;     Start-Sleep -Milliseconds 600; Shot '28-pc-reproductor-arrastrado'
Drag 640 220 640 760 14 10;     Start-Sleep -Milliseconds 600; Shot '29-pc-reproductor-bajado'

# ── 8. Botones laterales del mouse (Atrás = XBUTTON1, Adelante = XBUTTON2)
function XBtn([uint32]$n) { [M]::mouse_event(0x80,0,0,$n,[UIntPtr]::Zero); Start-Sleep -Milliseconds 60; [M]::mouse_event(0x100,0,0,$n,[UIntPtr]::Zero); Start-Sleep -Milliseconds 900 }
Keys '^2'; Start-Sleep -Milliseconds 600
Click 400 300; Shot '40-mouse-album-abierto'
Pos 700 400; XBtn 1; Shot '41-mouse-atras-albumes'
XBtn 1; Shot '42-mouse-atras-seccion-anterior'
XBtn 2; XBtn 2; Shot '43-mouse-adelante-album'
Click 50 800; Start-Sleep -Seconds 1
XBtn 1; Shot '44-mouse-atras-cierra-reproductor'

# ── 8b. Cola del reproductor grande (panel lateral de PC) y volumen
Click 50 800; Start-Sleep -Seconds 1
Keys '^q'; Start-Sleep -Seconds 1; Shot '47-reproductor-cola-lateral'
Keys '{ESC}'; Start-Sleep -Milliseconds 700; Shot '48-esc-cierra-solo-la-cola'
Keys '{ESC}'; Start-Sleep -Milliseconds 700
Keys '^q'; Start-Sleep -Milliseconds 800; Shot '49-cola-ventana-principal'
Keys '^q'

# ── 9. Tecla multimedia Play/Pausa con la ventana minimizada (camino de los
#       auriculares Bluetooth: Windows la entrega por los controles del sistema)
Shot '45-antes-tecla-multimedia'
[W]::ShowWindow($p.MainWindowHandle, 6) | Out-Null; Start-Sleep -Seconds 1
[W]::Key([byte]0xB3, $false); Start-Sleep -Milliseconds 60; [W]::Key([byte]0xB3, $true); Start-Sleep -Seconds 2
[W]::ShowWindow($p.MainWindowHandle, 9) | Out-Null; Start-Sleep -Seconds 1; Shot '46-despues-tecla-multimedia'

$p.Refresh()
if ($p.HasExited) { throw "La app se cerró durante la prueba (código $($p.ExitCode))" }
Stop-Process -Name MusicaNube -Force

# ── 10. RESUMEN DEL AÑO: se abre la app de nuevo con el aviso "sin ver"
#        (en diciembre y hasta el 15 de enero sale solo, a los 3 s).
$udFile = Join-Path $env:APPDATA 'musica-nube\MusicaNube\userdata.json'
Start-Sleep -Seconds 2
$raw = [IO.File]::ReadAllText($udFile) -replace '"summaryShown":\d+', '"summaryShown":0'
[IO.File]::WriteAllText($udFile, $raw, (New-Object Text.UTF8Encoding $false))
$p = Start-Process $exe -PassThru; Start-Sleep -Seconds 8
$p.Refresh(); [W]::ShowWindow($p.MainWindowHandle, 3) | Out-Null; [W]::SetForegroundWindow($p.MainWindowHandle) | Out-Null
Start-Sleep -Seconds 1; Shot '50-resumen-aviso'
Keys '{TAB}'; Keys '{ENTER}'; Start-Sleep -Seconds 3; Shot '51-resumen-1'
foreach ($k in 2..8) { Keys '{RIGHT}'; Start-Sleep -Seconds 3; Shot "51-resumen-$k" }
Keys '{ESC}'; Start-Sleep -Seconds 1; Shot '52-inicio-con-resumen'
# Lista automática "Audios" (barra lateral, debajo de "Recién agregadas").
Click 130 736; Start-Sleep -Seconds 1; Shot '53-audios'
Stop-Process -Name MusicaNube -Force
