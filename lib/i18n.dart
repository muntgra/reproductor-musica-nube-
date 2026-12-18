// IDIOMA DE LA APP (español / inglés)
//
// Todos los textos de la interfaz están escritos en español directamente en
// el código y pasan por tr('…') (o trf('… {0} …', [valor]) cuando llevan
// datos adentro). Con el idioma en inglés, tr() busca la traducción en [_en];
// si alguna falta, se ve en español (nunca queda un hueco).
//
// AGREGAR UN TEXTO NUEVO: escribirlo en español con tr('…') y sumar su
// traducción a [_en] con EXACTAMENTE la misma clave (mismos espacios,
// signos y {0}, {1}… en el lugar de los datos).
//
// AGREGAR OTRO IDIOMA: otro mapa como [_en] y un caso más en [tr].
//
// Ajuste: settings.language = 'auto' (el del teléfono / PC: español si el
// sistema está en español, si no inglés) | 'es' | 'en'. Al cambiarlo, toda
// la app se vuelve a dibujar (main.dart escucha [appLang]).

import 'package:flutter/foundation.dart';

/// Idioma en uso: 'es' o 'en'.
final appLang = ValueNotifier<String>('es');

/// Elige el idioma a partir del ajuste ('auto' | 'es' | 'en').
void applyLanguage(String setting) {
  final sys = PlatformDispatcher.instance.locale.languageCode.toLowerCase();
  appLang.value = switch (setting) {
    'es' => 'es',
    'en' => 'en',
    _ => sys == 'es' ? 'es' : 'en',
  };
}

bool get isEnglish => appLang.value == 'en';

/// Texto de la interfaz en el idioma elegido.
String tr(String es) => appLang.value == 'en' ? (_en[es] ?? es) : es;

/// Texto con datos: trf('Leyendo {0} de {1}', [hechos, total]).
String trf(String es, List<Object?> args) {
  var s = tr(es);
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i] ?? ''}');
  }
  return s;
}

const _en = <String, String>{
  'Copiar':
      'Copy',
  'Copiada':
      'Copied',
  'Guardar':
      'Save',
  'LISTAS':
      'PLAYLISTS',
  'Nombre de la lista':
      'Playlist name',
  'Cancelar':
      'Cancel',
  'Borrar':
      'Delete',
  'CONFIRMAR':
      'CONFIRM',
  '¿Borrar “{0}”?':
      'Delete “{0}”?',
  'El archivo se manda a la Papelera de reciclaje de Windows (desde ahí se puede recuperar).\n\n{0}':
      'The file goes to the Windows Recycle Bin (you can restore it from there).\n\n{0}',
  'Se borra el archivo del teléfono. No se puede deshacer.\n\n{0}':
      'The file is deleted from the phone. This can\'t be undone.\n\n{0}',
  'Borrar archivo':
      'Delete file',
  'Canción borrada':
      'Song deleted',
  'No se pudo borrar el archivo':
      'The file couldn\'t be deleted',
  'AGREGAR A UNA LISTA':
      'ADD TO A PLAYLIST',
  '{0} canciones':
      '{0} songs',
  'Nueva lista…':
      'New playlist…',
  'Crear una lista con {0}':
      'Create a playlist with {0}',
  'esta canción':
      'this song',
  'estas canciones':
      'these songs',
  'canción':
      'song',
  'canciones':
      'songs',
  'Nueva lista':
      'New playlist',
  'Crear':
      'Create',
  'Lista “{0}” creada':
      'Playlist “{0}” created',
  'Ya estaba en “{0}”':
      'Already in “{0}”',
  'Agregada{0} a “{1}”':
      'Added to “{1}”',
  'Quitar de favoritas':
      'Remove from favorites',
  'Agregar a favoritas':
      'Add to favorites',
  'SONIDO':
      'SOUND',
  'Ecualizador':
      'Equalizer',
  'El motor de audio de este equipo no aceptó el ecualizador. El resto del sonido funciona igual.':
      'This device\'s audio engine didn\'t accept the equalizer. Everything else works as usual.',
  'Personalizado':
      'Custom',
  'Preamplificador':
      'Preamp',
  'NORMALIZAR VOLUMEN':
      'NORMALIZE VOLUME',
  'Iguala el volumen entre canciones que vienen más fuertes o más bajas (usa las etiquetas ReplayGain).':
      'Evens out the volume between louder and quieter songs (uses ReplayGain tags).',
  'Desactivado':
      'Off',
  'Por canción':
      'Per song',
  'Por disco':
      'Per album',
  'Velocidad':
      'Speed',
  'Volver a la original (1×)':
      'Back to normal (1×)',
  'No se pudo abrir el enlace':
      'The link couldn\'t be opened',
  'Ver en YouTube':
      'Watch on YouTube',
  'Abrir enlace{0}':
      'Open link{0}',
  'Esta canción no tiene letra':
      'This song has no lyrics',
  'Poné un archivo .lrc con el mismo nombre que la canción, en la misma carpeta, o guardá la letra en las etiquetas del archivo.':
      'Put a .lrc file with the same name as the song in the same folder, or save the lyrics in the file\'s tags.',
  'Copiar toda la letra':
      'Copy all lyrics',
  'AGREGAR CANCIONES':
      'ADD SONGS',
  'Buscar por canción, artista o álbum':
      'Search by song, artist or album',
  'Ya está en la lista':
      'Already in the playlist',
  'Tocá las canciones para elegirlas':
      'Tap songs to select them',
  '{0} elegidas':
      '{0} selected',
  'Agregar':
      'Add',
  'Agregar {0}':
      'Add {0}',
  '1 canción agregada':
      '1 song added',
  '{0} canciones agregadas':
      '{0} songs added',
  'Lista propia':
      'Your playlist',
  'Volver':
      'Back',
  'ÁLBUM':
      'ALBUM',
  'Reproducir':
      'Play',
  'Aleatorio':
      'Shuffle',
  'Agregar canciones':
      'Add songs',
  'Renombrar':
      'Rename',
  'Renombrar lista':
      'Rename playlist',
  'Borrar lista':
      'Delete playlist',
  'Borrar “{0}”':
      'Delete “{0}”',
  'Se borra la lista, no las canciones (siguen en tu biblioteca).':
      'Only the playlist is deleted, not the songs (they stay in your library).',
  'La lista está vacía.':
      'The playlist is empty.',
  'Rojo':
      'Red',
  'Rojo anaranjado':
      'Red-orange',
  'Naranja':
      'Orange',
  'Ámbar':
      'Amber',
  'Amarillo':
      'Yellow',
  'Lima':
      'Lime',
  'Verde':
      'Green',
  'Verde azulado':
      'Teal',
  'Azul':
      'Blue',
  'Índigo':
      'Indigo',
  'Violeta':
      'Violet',
  'Magenta':
      'Magenta',
  'ORDENAR POR COLOR':
      'SORT BY COLOR',
  'Elegí un color':
      'Pick a color',
  'Primero aparece el color que elijas, después los parecidos y al final el opuesto.':
      'The color you pick comes first, then similar ones, and the opposite one last.',
  'Arriba: {0}':
      'Top: {0}',
  'Abajo: {0}':
      'Bottom: {0}',
  'Listo':
      'Done',
  'Color: {0} (tocá para cambiarlo)':
      'Color: {0} (tap to change it)',
  'ARTISTA':
      'ARTIST',
  'álbum':
      'album',
  'álbumes':
      'albums',
  'GÉNERO':
      'GENRE',
  '{0} artistas':
      '{0} artists',
  'CARPETA':
      'FOLDER',
  '{0} h {1} min':
      '{0} h {1} min',
  '{0} min':
      '{0} min',
  'Música':
      'Music',
  'TU BIBLIOTECA':
      'YOUR LIBRARY',
  'Ajustes  (Ctrl+,)':
      'Settings  (Ctrl+,)',
  'Inicio':
      'Home',
  'LIBRERÍA':
      'LIBRARY',
  'Canciones':
      'Songs',
  'Álbumes':
      'Albums',
  'Artistas':
      'Artists',
  'Géneros':
      'Genres',
  'Carpetas':
      'Folders',
  'PLAYLISTS':
      'PLAYLISTS',
  'Favoritas':
      'Favorites',
  'Recientes':
      'Recent',
  'Más escuchadas':
      'Most played',
  'Recién agregadas':
      'Recently added',
  'MIS PLAYLISTS':
      'MY PLAYLISTS',
  'Nueva playlist':
      'New playlist',
  'Creá listas con el + o desde el menú de cualquier canción.':
      'Create playlists with + or from any song\'s menu.',
  'Buscando música…':
      'Looking for music…',
  'Leyendo {0} de {1}':
      'Reading {0} of {1}',
  'Buscar en todo…':
      'Search everything…',
  'Limpiar':
      'Clear',
  'Permitir acceso':
      'Allow access',
  'Buscando tu música…':
      'Looking for your music…',
  'No se encontraron canciones':
      'No songs found',
  'Elegí las carpetas donde guardás tu música.':
      'Choose the folders where you keep your music.',
  'Elegir carpetas':
      'Choose folders',
  'BÚSQUEDA EN TODO':
      'SEARCH EVERYTHING',
  'Sin canciones':
      'No songs',
  'Tocá el corazón de una canción para guardarla acá.':
      'Tap a song\'s heart to save it here.',
  'Acá aparece lo último que escuchaste.':
      'What you listened to last shows up here.',
  'Se completa sola a medida que escuchás música.':
      'It fills up on its own as you listen.',
  'Las canciones descargadas o copiadas más nuevas.':
      'The newest downloaded or copied songs.',
  'Lista vacía. Usá el botón “Agregar canciones” de arriba (al lado de renombrar), o clic derecho en cualquier canción → “Agregar a una lista…”.':
      'Empty playlist. Use the “Add songs” button above (next to rename), or right-click any song → “Add to a playlist…”.',
  'LISTA':
      'PLAYLIST',
  'ARTISTAS':
      'ARTISTS',
  'ÁLBUMES':
      'ALBUMS',
  'GÉNEROS':
      'GENRES',
  'CANCIONES':
      'SONGS',
  'Original':
      'Original',
  'Título':
      'Title',
  'Artista':
      'Artist',
  'Álbum':
      'Album',
  'Agregadas':
      'Added',
  'Duración':
      'Length',
  'Año':
      'Year',
  'Formato':
      'Format',
  'Color':
      'Color',
  'Ordenar por':
      'Sort by',
  'Elegir el orden':
      'Choose the order',
  'Empezar por el color opuesto':
      'Start with the opposite color',
  'Empezar por el color elegido':
      'Start with the chosen color',
  'De mayor a menor (Z→A)':
      'Descending (Z→A)',
  'De menor a mayor (A→Z)':
      'Ascending (A→Z)',
  'Nada por acá':
      'Nothing here',
  'Buscar por título en esta lista':
      'Search this list by title',
  'Orden del álbum':
      'Album order',
  'Orden original':
      'Original order',
  'TÍTULO':
      'TITLE',
  'VECES':
      'PLAYS',
  'FORMATO':
      'FORMAT',
  'DURACIÓN':
      'LENGTH',
  'Arrastrá para reordenar':
      'Drag to reorder',
  'Más opciones':
      'More options',
  'Reproducir a continuación':
      'Play next',
  'Agregar a la cola':
      'Add to queue',
  'Agregar a una lista…':
      'Add to a playlist…',
  'Quitar de esta lista':
      'Remove from this playlist',
  'Ir al artista':
      'Go to artist',
  'Ir al álbum':
      'Go to album',
  'Ir al género: {0}':
      'Go to genre: {0}',
  'Ir a la carpeta':
      'Go to folder',
  'Información del archivo':
      'File info',
  'Mostrar en la carpeta':
      'Show in folder',
  'Borrar archivo (a la Papelera)…':
      'Delete file (to the Recycle Bin)…',
  'Artista del álbum':
      'Album artist',
  'Pista':
      'Track',
  '  (disco {0})':
      '  (disc {0})',
  'Género':
      'Genre',
  'Tamaño':
      'Size',
  'Ubicación':
      'Location',
  'INFORMACIÓN DEL ARCHIVO':
      'FILE INFO',
  'Cerrar':
      'Close',
  'Buscar álbum por nombre':
      'Search albums by name',
  'artista':
      'artist',
  'artistas':
      'artists',
  'Buscar artista por nombre':
      'Search artists by name',
  'Tus canciones no tienen el género cargado en sus etiquetas.':
      'Your songs don\'t have a genre in their tags.',
  'género':
      'genre',
  'géneros':
      'genres',
  'Buscar género':
      'Search genres',
  'carpeta':
      'folder',
  'carpetas':
      'folders',
  'Buscar carpeta':
      'Search folders',
  'Elegí una canción para empezar  •  Espacio reproduce todo':
      'Pick a song to start  •  Space plays everything',
  'Aleatorio: activado':
      'Shuffle: on',
  'Aleatorio: desactivado':
      'Shuffle: off',
  'Anterior  (Ctrl+←)':
      'Previous  (Ctrl+←)',
  'Pausa  (Espacio)':
      'Pause  (Space)',
  'Reproducir  (Espacio)':
      'Play  (Space)',
  'Siguiente  (Ctrl+→)':
      'Next  (Ctrl+→)',
  'Repetir: no':
      'Repeat: off',
  'Repetir: toda la cola':
      'Repeat: whole queue',
  'Repetir: esta canción':
      'Repeat: this song',
  'Ecualizador y sonido  (Ctrl+E)':
      'Equalizer and sound  (Ctrl+E)',
  'Letra  (Ctrl+L)':
      'Lyrics  (Ctrl+L)',
  'Cola de reproducción  (Ctrl+Q)':
      'Play queue  (Ctrl+Q)',
  'Silenciado: tocá para volver al {0} %':
      'Muted: click to go back to {0} %',
  'Volumen {0} %  (tocá para silenciar · Ctrl+↑ / Ctrl+↓)':
      'Volume {0} %  (click to mute · Ctrl+↑ / Ctrl+↓)',
  'Cerrar  (Ctrl+Q)':
      'Close  (Ctrl+Q)',
  'Letra':
      'Lyrics',
  'Cerrar  (Ctrl+L)':
      'Close  (Ctrl+L)',
  'Nada sonando':
      'Nothing playing',
  'Librería':
      'Library',
  'Playlists':
      'Playlists',
  'Buscar':
      'Search',
  'Buscar en tu música':
      'Search your music',
  'Ajustes':
      'Settings',
  'PRIMER PASO':
      'FIRST STEP',
  'Permitir el acceso a tu música':
      'Allow access to your music',
  'Para encontrar tus canciones en cualquier formato (MP3, FLAC, WAV, M4A, OGG, WMA, APE…) y en cualquier carpeta, Android pide activar “Acceso a todos los archivos”.\n\nAl tocar el botón se abre la pantalla del sistema: activá el interruptor de Música y volvé atrás. La app no usa Internet: nada sale de tu teléfono.':
      'To find your songs in any format (MP3, FLAC, WAV, M4A, OGG, WMA, APE…) and in any folder, Android asks you to turn on “All files access”.\n\nTapping the button opens the system screen: turn on the switch for Music and go back. The app doesn\'t use the Internet: nothing leaves your phone.',
  'Revisá las carpetas en Ajustes.':
      'Check the folders in Settings.',
  'HOY':
      'TODAY',
  'AYER':
      'YESTERDAY',
  'ESTA SEMANA':
      'THIS WEEK',
  'ESTE MES':
      'THIS MONTH',
  'ESTE AÑO':
      'THIS YEAR',
  'Filtrar por título':
      'Filter by title',
  '{0} playlists':
      '{0} playlists',
  'Crear nueva playlist':
      'Create a new playlist',
  'FAVORITAS':
      'FAVORITES',
  'Las que marcaste con el corazón':
      'The ones you marked with the heart',
  'Agregadas recientemente':
      'Recently added',
  'BIBLIOTECA':
      'LIBRARY',
  'Lo último que entró a tu biblioteca':
      'The latest additions to your library',
  'HISTORIAL':
      'HISTORY',
  'Lo último que escuchaste':
      'What you listened to last',
  'Las que más veces sonaron':
      'The ones played the most',
  'Mis playlists ({0})':
      'My playlists ({0})',
  'Ponele un nombre y elegí las canciones':
      'Give it a name and pick the songs',
  'PLAYLIST':
      'PLAYLIST',
  'Opciones':
      'Options',
  'Renombrar playlist':
      'Rename playlist',
  '¿Eliminar “{0}”?':
      'Delete “{0}”?',
  'Se borra la playlist; las canciones siguen en tu biblioteca.':
      'The playlist is deleted; the songs stay in your library.',
  'Eliminar':
      'Delete',
  'Agregar canciones…':
      'Add songs…',
  'Filtrar esta lista':
      'Filter this list',
  'Elegido primero':
      'Chosen first',
  'Ascendente':
      'Ascending',
  'Opuesto primero':
      'Opposite first',
  'Descendente':
      'Descending',
  'Cambiar color ({0})':
      'Change color ({0})',
  'Pausa':
      'Pause',
  'Siguiente':
      'Next',
  'Mezcla del día y accesos rápidos':
      'Daily mix and shortcuts',
  'Escuchadas hace poco':
      'Recently played',
  'Tus más escuchadas':
      'Your most played',
  'Tus artistas':
      'Your artists',
  'Para redescubrir':
      'To rediscover',
  'MEZCLA DEL DÍA':
      'DAILY MIX',
  'Mezcla del día':
      'Daily mix',
  'Una lista nueva cada día':
      'A new playlist every day',
  '{0} reproducciones':
      '{0} plays',
  'Álbumes que hace mucho no suenan · cambian cada día':
      'Albums you haven\'t played in a while · they change daily',
  'Todo oculto: tocá “Personalizar” (arriba, junto al saludo) para elegir qué ver.':
      'Everything is hidden: tap “Customize” (at the top, next to the greeting) to choose what to see.',
  'Buenas noches':
      'Good evening',
  'Buen día':
      'Good morning',
  'Buenas tardes':
      'Good afternoon',
  '{0} {1}  ·  {2} álbumes  ·  {3} artistas':
      '{0} {1}  ·  {2} albums  ·  {3} artists',
  'Elegir y ordenar qué se ve en el inicio':
      'Choose and order what appears on the home screen',
  'Personalizar':
      'Customize',
  'Personalizar inicio':
      'Customize home',
  'Toda tu música':
      'All your music',
  '{0} canciones para hoy':
      '{0} songs for today',
  'Ver todo':
      'See all',
  'INICIO':
      'HOME',
  'Elegí qué ver en la pantalla de inicio.':
      'Choose what to see on the home screen.',
  'Canciones en la Mezcla del día':
      'Songs in the Daily mix',
  'SIN ANUNCIOS  •  SIN INTERNET':
      'NO ADS  •  NO INTERNET',
  'TU MÚSICA  •  SIN ANUNCIOS  •  SIN INTERNET':
      'YOUR MUSIC  •  NO ADS  •  NO INTERNET',
  'Cerrar la cola  (Esc)':
      'Close the queue  (Esc)',
  'Cerrar (o arrastrá hacia abajo)':
      'Close (or drag down)',
  'LETRA':
      'LYRICS',
  'REPRODUCIENDO':
      'NOW PLAYING',
  'Ver carátula':
      'Show cover',
  'Ver letra':
      'Show lyrics',
  'Cola de reproducción':
      'Play queue',
  'Ir al género':
      'Go to genre',
  'Anterior':
      'Previous',
  'Ocultar letra':
      'Hide lyrics',
  'Ocultar cola':
      'Hide queue',
  'Cola':
      'Queue',
  'Agregar a lista':
      'Add to playlist',
  'Velocidad {0}×':
      'Speed {0}×',
  'Ecualizador y sonido':
      'Equalizer and sound',
  'Agregar a una lista':
      'Add to a playlist',
  'COLA  •  {0} CANCIONES':
      'QUEUE  •  {0} SONGS',
  'ALEATORIO  ':
      'SHUFFLE  ',
  'Guardar como lista':
      'Save as playlist',
  'Guardar la cola como lista':
      'Save the queue as a playlist',
  'Limpiar la cola':
      'Clear the queue',
  'Vacía':
      'Empty',
  'Limpiar la cola (deja solo lo que suena)':
      'Clear the queue (keeps only what\'s playing)',
  'No hay nada en la cola':
      'The queue is empty',
  'SONANDO AHORA':
      'NOW PLAYING',
  'A CONTINUACIÓN':
      'UP NEXT',
  'No hay más canciones después de esta.\nUsá “Agregar a la cola” o “Reproducir a continuación” desde cualquier canción.':
      'There are no more songs after this one.\nUse “Add to queue” or “Play next” from any song.',
  'Arrastrá para cambiar el orden':
      'Drag to change the order',
  'Quitar de la cola':
      'Remove from queue',
  'Ir al principio':
      'Go to the top',
  'Ir al final':
      'Go to the bottom',
  'Canción, artista o álbum…':
      'Song, artist or album…',
  'Escribí para buscar en {0} canciones':
      'Type to search {0} songs',
  'NINGUNA CANCIÓN':
      'NO SONGS',
  'CANCIÓN':
      'SONG',
  'Nueva':
      'New',
  'Automático':
      'Automatic',
  'Claro':
      'Light',
  'Oscuro':
      'Dark',
  'TEMA':
      'THEME',
  'Automático: claro de 7:00 a 18:59, oscuro de noche. Tocá para cambiar.':
      'Automatic: light from 7:00 to 18:59, dark at night. Tap to change.',
  'Tocá para cambiar el tema':
      'Tap to change the theme',
  'Revisar':
      'Rescan',
  'Revisando la biblioteca…':
      'Checking the library…',
  'Elegí una carpeta con música':
      'Choose a folder with music',
  'REPRODUCCIÓN':
      'PLAYBACK',
  'Reproducir al abrir la app':
      'Play when the app opens',
  'Sigue sonando lo último que escuchabas, en el mismo punto.':
      'Resumes what you were listening to, right where you left off.',
  'Sin pausas entre canciones':
      'Gapless playback',
  'Une las canciones sin silencio en el medio (discos en vivo, mezclas, óperas).':
      'Joins songs with no silence in between (live albums, mixes, operas).',
  'Sonar junto a otras apps':
      'Play alongside other apps',
  'Si otra app reproduce audio (un video, un juego), ninguna de las dos se pausa.':
      'If another app plays audio (a video, a game), neither one pauses.',
  'Seguir después de una llamada':
      'Resume after a call',
  'Al cortar una llamada o una alarma, la música vuelve a sonar sola.':
      'When a call or an alarm ends, the music starts again by itself.',
  'Ecualizador, velocidad y volumen parejo':
      'Equalizer, speed and even volume',
  'AURICULARES Y BLUETOOTH':
      'HEADPHONES AND BLUETOOTH',
  'Pausar al desconectar':
      'Pause when disconnected',
  'Si se desenchufan los auriculares o se corta el Bluetooth, la música se pausa (no sale por el parlante).':
      'If the headphones are unplugged or Bluetooth disconnects, the music pauses (it won\'t come out of the speaker).',
  'Seguir al conectar auriculares con cable':
      'Resume when wired headphones connect',
  'Al enchufarlos, vuelve a sonar lo que estaba en pausa.':
      'When you plug them in, whatever was paused starts playing again.',
  'Seguir al conectar Bluetooth':
      'Resume when Bluetooth connects',
  'Auriculares, parlante o auto: al conectarse, vuelve a sonar lo que estaba en pausa.':
      'Headphones, speaker or car: when they connect, whatever was paused starts playing again.',
  'Los botones de los auriculares (play/pausa, siguiente, anterior) funcionan siempre. “Seguir al conectar” funciona con la app abierta o en segundo plano.':
      'Headphone buttons (play/pause, next, previous) always work. “Resume when … connects” works while the app is open or in the background.',
  'NOTIFICACIÓN':
      'NOTIFICATION',
  'Botones de favorita y aleatorio':
      'Favorite and shuffle buttons',
  'En el panel de música de la cortina y de la pantalla bloqueada.':
      'In the music panel of the notification shade and the lock screen.',
  'APARIENCIA':
      'APPEARANCE',
  'Color según la carátula':
      'Color from the cover',
  'El logo, los botones y los detalles toman el color de la carátula que suena.':
      'The logo, buttons and details take the color of the playing cover.',
  'El tema (claro, oscuro o automático) se cambia con el botón “Tema” de arriba.':
      'The theme (light, dark or automatic) is changed with the “Theme” button above.',
  'Elegí qué secciones se ven en la pantalla de inicio y en qué orden.':
      'Choose which sections appear on the home screen and in what order.',
  'PC':
      'PC',
  'Seguir sonando al cerrar la ventana':
      'Keep playing when the window is closed',
  'La app queda en la bandeja, junto al reloj. Para salir del todo: clic derecho en su ícono → Salir.':
      'The app stays in the tray, next to the clock. To quit completely: right-click its icon → Quit.',
  'CARPETAS DE MÚSICA':
      'MUSIC FOLDERS',
  'No hay ninguna carpeta: agregá una para ver tu música.':
      'There are no folders: add one to see your music.',
  'La música se busca sólo en estas carpetas. Quitá cualquiera con la ✕ o sumá otras abajo.':
      'Music is only searched for in these folders. Remove any with ✕ or add more below.',
  'Otra carpeta…':
      'Another folder…',
  'Restablecer (todo el teléfono)':
      'Reset (whole phone)',
  'Restablecer (Música y Descargas)':
      'Reset (Music and Downloads)',
  'Acceso limitado: algunos formatos poco comunes (APE, WMA, WavPack…) pueden no aparecer.':
      'Limited access: some uncommon formats (APE, WMA, WavPack…) may not show up.',
  'Dar acceso total':
      'Grant full access',
  'Leyendo {0} de {1}…':
      'Reading {0} of {1}…',
  'Se actualiza sola: al volver a la app y cada 10 minutos busca canciones nuevas, borradas o con etiquetas cambiadas.':
      'It updates by itself: when you come back to the app and every 10 minutes it looks for new, deleted or retagged songs.',
  'Se actualiza sola: al instante cuando agregás, borrás o editás canciones (también con programas de etiquetas).':
      'It updates by itself: instantly when you add, delete or edit songs (also with tag editors).',
  'Revisar ahora':
      'Rescan now',
  'Vuelve a leer las etiquetas y carátulas de todas las canciones (tarda más).':
      'Rereads the tags and covers of every song (takes longer).',
  'Releer todo':
      'Reread everything',
  'QUE NO SE CORTE LA MÚSICA':
      'KEEP THE MUSIC PLAYING',
  'Algunos celulares cierran las apps en segundo plano para ahorrar batería. Si la música se detiene sola con la pantalla apagada:\n1. Mantené presionado el ícono de Música → Información de la app.\n2. Batería → “Sin restricciones” (según la marca: “No optimizar” o “Permitir actividad en segundo plano”).\n3. Si tu celular tiene “Inicio automático”, activalo también.':
      'Some phones close background apps to save battery. If the music stops by itself with the screen off:\n1. Long-press the Music icon → App info.\n2. Battery → “Unrestricted” (depending on the brand: “Don\'t optimize” or “Allow background activity”).\n3. If your phone has “Auto start”, turn it on too.',
  'Sin anuncios  •  sin Internet  •  sin cuentas':
      'No ads  •  no Internet  •  no accounts',
  'Quitar esta carpeta':
      'Remove this folder',
  'Fundido entre canciones':
      'Fade between songs',
  'Apagado':
      'Off',
  'El final de cada canción baja de a poco y la siguiente entra subiendo.':
      'The end of each song fades out and the next one fades in.',
  'Activadas: los controles de música se ven en la cortina y en la pantalla bloqueada.':
      'On: the music controls show in the notification shade and on the lock screen.',
  'Desactivadas: no vas a ver los controles de música en la cortina ni en la pantalla bloqueada.':
      'Off: you won\'t see the music controls in the notification shade or on the lock screen.',
  'Activar':
      'Turn on',
  'Automático (según la hora)':
      'Automatic (by time of day)',
  'Nombre':
      'Name',
  'Agregados recientemente':
      'Recently added',
  'Cantidad de canciones':
      'Number of songs',
  'Cantidad de álbumes':
      'Number of albums',
  'Ajustes  (o deslizá desde el borde derecho)':
      'Settings  (or swipe from the right edge)',
  'Suena después de la actual':
      'Plays after the current one',
  'Agregada a la cola':
      'Added to the queue',
  'Ir al artista: {0}':
      'Go to artist: {0}',
  'Ir al álbum: {0}':
      'Go to album: {0}',
  'Borrar del dispositivo…':
      'Delete from device…',
  'INFORMACIÓN':
      'INFO',
  'Mostrar {0}':
      'Show {0}',
  'Salir':
      'Quit',
  'La música sigue sonando':
      'The music keeps playing',
  'Al cerrar la ventana, {0} queda funcionando en la bandeja del sistema (los íconos chiquitos junto al reloj, a veces dentro de la flechita ^).\n\n• Clic en el ícono: vuelve a abrir la ventana.\n• Clic derecho: pausa, siguiente, anterior o Salir.\n\nEsto se puede cambiar cuando quieras en Ajustes.':
      'When you close the window, {0} keeps running in the system tray (the small icons next to the clock, sometimes inside the ^ arrow).\n\n• Click the icon: opens the window again.\n• Right-click: pause, next, previous or Quit.\n\nYou can change this anytime in Settings.',
  'Cerrar del todo':
      'Quit completely',
  'Entendido, que siga sonando':
      'Got it, keep playing',
  'Todo el teléfono':
      'Whole phone',
  'Tarjeta SD ({0})':
      'SD card ({0})',
  'Disco {0}:':
      'Drive {0}:',
  'Tocá para elegir música':
      'Tap to pick music',
  'Idioma':
      'Language',
  'Automático: el mismo idioma del sistema.':
      'Automatic: the same language as the system.',
  'Reproducción':
      'Playback',
  'Controles de la música que está sonando':
      'Controls for the music that\'s playing',
  'Aleatorio: sí':
      'Shuffle: on',
  'Aleatorio: no':
      'Shuffle: off',
  'Abrir la página del proyecto en GitHub':
      'Open the project page on GitHub',
  'Página del proyecto':
      'Project page',
  'Descargas':
      'Downloads',
  'Escritorio':
      'Desktop',
  'Documentos':
      'Documents',
  'Varios artistas':
      'Various artists',
  'Plano':
      'Flat',
  'Más graves':
      'More bass',
  'Más agudos':
      'More treble',
  'Electrónica':
      'Electronic',
  'Clásica':
      'Classical',
  'Voces':
      'Vocals',
  'Acústica':
      'Acoustic',
  'Parlante del celular':
      'Phone speaker',
  'Fin de canción':
      'End of song',
  '{0} h':
      '{0} h',
  'TEMPORIZADOR':
      'SLEEP TIMER',
  'Parar la música':
      'Stop the music',
  'La música baja de a poco y se pausa sola. Ideal para dormirse escuchando.':
      'The music fades out and pauses by itself. Perfect for falling asleep while listening.',
  'Para al terminar esta canción':
      'Stops when this song ends',
  'La música para en':
      'The music stops in',
  '+10 min':
      '+10 min',
  'Al terminar esta canción':
      'When this song ends',
  'Temporizador para dormir':
      'Sleep timer',
  'Fin':
      'End',
  'Temporizador para dormir: tocá para cambiarlo o cancelarlo':
      'Sleep timer: click to change or cancel it',
  'Tu {0} en música':
      'Your {0} in music',
  'Tu resumen del año ya está listo: lo que más escuchaste, tus artistas, tus horarios y más.':
      'Your year in review is ready: what you played the most, your artists, your listening hours and more.',
  'Ver resumen':
      'See summary',
  'Ahora no':
      'Not now',
  'Lo podés volver a ver desde el Inicio o en Ajustes.':
      'You can see it again from Home or in Settings.',
  '1 reproducción':
      '1 play',
  'TU RESUMEN':
      'YOUR YEAR',
  'en música':
      'in music',
  'Un repaso de lo que más sonó este año. Tocá o deslizá para seguir.':
      'A look back at what played the most this year. Tap or swipe to continue.',
  'ESTE AÑO ESCUCHASTE':
      'THIS YEAR YOU LISTENED TO',
  'horas de música':
      'hours of music',
  'minutos de música':
      'minutes of music',
  'Es como tener música sonando {0} días seguidos, día y noche.':
      'That\'s like {0} days of music playing nonstop, day and night.',
  'reproducciones':
      'plays',
  'canciones distintas':
      'different songs',
  'días con música':
      'days with music',
  'TU CANCIÓN DEL AÑO':
      'YOUR SONG OF THE YEAR',
  'TU ARTISTA DEL AÑO':
      'YOUR ARTIST OF THE YEAR',
  'TU ÁLBUM DEL AÑO':
      'YOUR ALBUM OF THE YEAR',
  'TUS GÉNEROS':
      'YOUR GENRES',
  'enero':
      'January',
  'febrero':
      'February',
  'marzo':
      'March',
  'abril':
      'April',
  'mayo':
      'May',
  'junio':
      'June',
  'julio':
      'July',
  'agosto':
      'August',
  'septiembre':
      'September',
  'octubre':
      'October',
  'noviembre':
      'November',
  'diciembre':
      'December',
  'de madrugada':
      'late at night',
  'a la mañana':
      'in the morning',
  'a la tarde':
      'in the afternoon',
  'a la noche':
      'in the evening',
  'TU MOMENTO':
      'YOUR TIME',
  'Escuchás más música {0}':
      'You listen most {0}',
  'Tu hora favorita: las {0} h.':
      'Your favorite hour: {0}:00.',
  'El mes con más música fue {0}.':
      'Your month with the most music was {0}.',
  'canciones nuevas entraron a tu música este año':
      'new songs joined your music this year',
  'Hoy tenés {0} canciones de {1} artistas, todas en tu dispositivo, sin anuncios y sin Internet.':
      'Today you have {0} songs by {1} artists, all on your device, with no ads and no Internet.',
  'TU {0}':
      'YOUR {0}',
  '¡Gracias por escuchar!':
      'Thanks for listening!',
  'TIEMPO':
      'TIME',
  'TU HORA':
      'YOUR HOUR',
  'las {0} h':
      '{0}:00',
  'Tu resumen del año: lo que más escuchaste':
      'Your year in review: what you played the most',
  'Canciones repetidas':
      'Duplicate songs',
  'No hay canciones repetidas en tu biblioteca.':
      'There are no duplicate songs in your library.',
  '{0} canciones están guardadas más de una vez ({1} archivos de más). Elegí cuál borrar; las demás quedan.':
      '{0} songs are saved more than once ({1} extra files). Choose which to delete; the others stay.',
  'Borrar este archivo…':
      'Delete this file…',
  'Tu resumen del año':
      'Your year in review',
  'Temporizador':
      'Sleep timer',
  'Para al terminar':
      'Stops at song end',
  'Para en {0}':
      'Stops in {0}',
  'Lo que más escuchaste este año':
      'What you played the most this year',
  'Audios':
      'Voice & audio',
  'audio':
      'audio',
  'audios':
      'audios',
  '1 audio':
      '1 audio',
  '{0} audios':
      '{0} audios',
  'notas de voz, WhatsApp y grabaciones':
      'voice notes, WhatsApp and recordings',
  'Notas de voz, WhatsApp y grabaciones':
      'Voice notes, WhatsApp and recordings',
  '{0} · notas de voz, WhatsApp y grabaciones':
      '{0} · voice notes, WhatsApp and recordings',
  'Borrar todos los audios (a la Papelera)':
      'Delete all audios (to the Recycle Bin)',
  'No hay audios: acá aparecen las notas de voz, los audios de WhatsApp y las grabaciones.':
      'No audios: voice notes, WhatsApp audios and recordings show up here.',
  'los {0} audios':
      'the {0} audios',
  '¿Borrar {0}?':
      'Delete {0}?',
  'Los archivos se mandan a la Papelera de reciclaje de Windows (desde ahí se pueden recuperar).':
      'The files go to the Windows Recycle Bin (you can restore them from there).',
  'Se borran los archivos del teléfono. No se puede deshacer.':
      'The files are deleted from the phone. This can\'t be undone.',
  'Borrar todos':
      'Delete all',
  '{0} archivos borrados':
      '{0} files deleted',
  'Se borraron {0} de {1} archivos':
      '{0} of {1} files were deleted',
  'Borrar todos del dispositivo':
      'Delete all from the device',
  'lunes':
      'Monday',
  'martes':
      'Tuesday',
  'miércoles':
      'Wednesday',
  'jueves':
      'Thursday',
  'viernes':
      'Friday',
  'sábado':
      'Saturday',
  'domingo':
      'Sunday',
  '{0} {1} DE {2}':
      '{0}, {2} {1}',
  '{0} s':
      '{0} s',
  'Escuchá 1 canción más para desbloquearlo': 'Listen to 1 more song to unlock it',
  'Escuchá {0} canciones más para desbloquearlo': 'Listen to {0} more songs to unlock it',
  'Todavía falta música escuchada este año. Cuenta cada canción que escuchás al menos 30 segundos.':
      'Not enough music played this year yet. Every song you listen to for at least 30 seconds counts.',
  '{0} de {1}': '{0} of {1}',
  'Disco': 'Disc',
  'Año original': 'Original year',
  'Compositor': 'Composer',
  'Letrista': 'Lyricist',
  'Director': 'Conductor',
  'Remix': 'Remixer',
  'Artista original': 'Original artist',
  'Discográfica': 'Label',
  'Copyright': 'Copyright',
  'Agrupación': 'Grouping',
  'Compilado': 'Compilation',
  'Sí': 'Yes',
  'BPM': 'BPM',
  'Tonalidad': 'Key',
  'Valoración': 'Rating',
  'Comentario': 'Comment',
  'Enlace': 'Link',
  'Codificado por': 'Encoded by',
  'Subtítulo': 'Subtitle',
  'El archivo se manda a la Papelera del Mac (desde ahí se puede recuperar).\n\n{0}': 'The file goes to the Mac Trash (you can recover it from there).\n\n{0}',
  'Los archivos se mandan a la Papelera del Mac (desde ahí se pueden recuperar).': 'The files go to the Mac Trash (you can recover them from there).',
  'Disco {0}': 'Drive {0}',
  'La app queda en el Dock: tocá su ícono para volver a abrirla. Para salir del todo: Cmd+Q.': 'The app stays in the Dock: click its icon to open it again. To quit completely: Cmd+Q.',
  'TU MÚSICA EN EL IPHONE': 'YOUR MUSIC ON THE IPHONE',
  'Copiá tus canciones (o carpetas enteras) a la app Archivos → En mi iPhone → Música JB, o desde la compu con el Finder (Mac) o iTunes (Windows). Aparecen solas al volver a la app.': 'Copy your songs (or whole folders) to the Files app → On My iPhone → Música JB, or from a computer with Finder (Mac) or iTunes (Windows). They show up on their own when you come back to the app.',
  'Importar canciones…': 'Import songs…',
  'Elegí una o varias canciones': 'Choose one or more songs',
  'Agregar música: elegí canciones o una carpeta entera': 'Add music: choose songs or a whole folder',
  'Todos los archivos': 'All files',
  'Instrumental': 'Instrumental',
  'Sin letra todavía': 'No lyrics yet',
  'Pegala en las etiquetas del archivo (por ejemplo con Tag Scanner) o en un .lrc al lado. Si no tiene voces, escribí «Instrumental» como letra.': "Paste them into the file's tags (for example with Tag Scanner) or into an .lrc next to it. If it has no vocals, write “Instrumental” as the lyrics.",
  'Ir a esta parte': 'Go to this part',
  'Carpeta agregada: se está leyendo': 'Folder added: reading it now',
  '{0} carpetas agregadas: se están leyendo': '{0} folders added: reading them now',
  'Agregar música': 'Add music',
  'Agregar música…': 'Add music…',
  'Elegí carpetas enteras o canciones sueltas': 'Choose whole folders or single songs',
  '1 carpeta': '1 folder',
  '{0} carpetas': '{0} folders',
  'Desmarcar': 'Unselect',
  'Agregar y escuchar': 'Add and play',
  'Desmarcar todas': 'Unselect all',
  'Marcar todas': 'Select all',
  'Esta carpeta ya está en tu música': 'This folder is already in your music',
  'Esta carpeta entera': 'This whole folder',
  'Con todas sus canciones y subcarpetas': 'With all its songs and subfolders',
  'Agregar esta carpeta entera': 'Add this whole folder',
  'En tu música': 'In your music',
  'TU MÚSICA': 'YOUR MUSIC',
  'Todavía no elegiste nada: agregá una carpeta o algunas canciones.': "You haven't chosen anything yet: add a folder or some songs.",
  'Restablecer': 'Reset',
  'Canción suelta': 'Single song',
  'Quitar esta carpeta (no se borra nada)': 'Remove this folder (nothing is deleted)',
  'Agregá una carpeta entera o algunas canciones sueltas.': 'Add a whole folder or a few single songs.',
  'No se pudo abrir: no es un archivo de audio': "Couldn't open it: it isn't an audio file",
  'Sonando: {0}': 'Playing: {0}',
  '{0} canciones en la cola': '{0} songs in the queue',
  'Elegir canciones': 'Choose songs',
  'Atrás': 'Back',
  '1 canción': '1 song',
  'Elegir canciones…': 'Choose songs…',
  'Abrir archivos…': 'Open files…',
  'Abrir archivos…  (Ctrl+O)': 'Open files…  (Ctrl+O)',
  '1 canción elegida': '1 song chosen',
  '{0} canciones elegidas': '{0} songs chosen',
  'Entrá a una carpeta y tocá las canciones que quieras escuchar. Podés elegir de varias carpetas.':
      'Open a folder and tap the songs you want to hear. You can pick from several folders.',
  'No hay canciones en esta carpeta': 'There are no songs in this folder',
  'Quitar todas': 'Unselect all',
  'Elegir todas': 'Select all',
  'CANCIONES SUELTAS': 'SINGLE SONGS',
  'Quitar esta canción (no se borra el archivo)': 'Remove this song (the file is not deleted)',
  'Elegí las carpetas donde guardás tu música, o abrí canciones sueltas.': 'Choose the folders where you keep your music, or open single songs.',
  '1 canción importada': '1 song imported',
  '{0} canciones importadas': '{0} songs imported',
  'Copiá canciones a Archivos → En mi iPhone → Música JB, o importalas desde Ajustes.':
      'Copy songs to Files → On My iPhone → Música JB, or import them from Settings.',
  'Incluir audios de WhatsApp y grabaciones': 'Include WhatsApp audios and recordings',
  'Notas de voz, audios de WhatsApp y Telegram y grabaciones. Aparecen aparte, en la lista Audios, nunca mezclados con la música.':
      'Voice notes, WhatsApp and Telegram audios and recordings. They show up separately, in the Audios list, never mixed with your music.',
  'Anterior (otra vez: la canción anterior)': 'Previous (again: the previous song)',
  'MÚSICA': 'MUSIC',
  'DE {0}': 'BY {0}',
  'DE {0}  •  SIN ANUNCIOS  •  SIN INTERNET': 'BY {0}  •  NO ADS  •  NO INTERNET',
  'de {0}': 'by {0}',
};
