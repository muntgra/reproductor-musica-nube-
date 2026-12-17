// AUDIOS QUE NO SON MÚSICA (notas de voz, audios de WhatsApp, grabaciones)
//
// Se reconocen sólo por la RUTA (sin abrir el archivo), así sirve tanto en el
// escaneo (que corre aparte, en otro núcleo) como en la biblioteca:
//  · Carpetas de mensajería: WhatsApp (y WhatsApp Business), Telegram,
//    … — p. ej. "WhatsApp/Media/WhatsApp Voice Notes/202649/PTT-….opus"
//    o "WhatsApp Audio/AUD-….mp3".
//  · Carpetas de grabadoras: "Recordings", "Voice Recorder", "Call
//    recordings", "Grabaciones", "Notas de voz"…
//  · Nombres típicos: PTT-20261203-WA0001, AUD-20261203-WA0002, out-…,
//    "Voice 001", "Recording_…", "Grabación…", "Nota de voz…".
// Estos audios NO se mezclan con la música (Canciones, Álbumes, mezclas…):
// van todos juntos a la lista automática "Audios", donde es fácil
// escucharlos o borrarlos del dispositivo.
//
// Para sumar otro caso: agregar el nombre de la carpeta a [_folders] o el
// patrón del nombre a [_names].

final _folders = RegExp(
  r'(^|/)(whatsapp( business)?|whatsapp (voice notes|audio)|telegram( audio)?|'
  r'recordings?|voice ?recorder|sound ?recorder|call ?recordings?|callrecord(er|ings)?|'
  r'grabaciones|grabadora|notas de voz|voice notes|voice memos?)(/|$)',
);

final _names = RegExp(
  // "out-…" sólo si el nombre no tiene espacios y lleva números (así una
  // canción como "Out-Of-Time.mp3" no cuenta como audio).
  r'^(ptt-\d{8}-wa\d+|aud-\d{8}-wa\d+|out-[^ ]*\d[^ ]*\.\w+$|voice[ _-]?\d|recording[ _-]?\d|rec[_-]\d{6}|'
  r'grabaci[oó]n|nota de voz|call[ _-]?rec)',
);

/// ¿Es una nota de voz / audio de mensajería / grabación (no música)?
bool isPersonalAudio(String path) {
  final p = path.replaceAll('\\', '/').toLowerCase();
  final slash = p.lastIndexOf('/');
  final folder = slash > 0 ? p.substring(0, slash) : '';
  final name = p.substring(slash + 1);
  return _folders.hasMatch(folder) || _names.hasMatch(name);
}
