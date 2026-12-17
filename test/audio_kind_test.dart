import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor/services/audio_kind.dart';

void main() {
  test('audios de WhatsApp, notas de voz y grabaciones', () {
    for (final p in [
      '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Voice Notes/202649/PTT-20261203-WA0001.opus',
      '/storage/emulated/0/WhatsApp/Media/WhatsApp Audio/AUD-20261203-WA0002.mp3',
      '/storage/emulated/0/Download/PTT-20250101-WA0013.opus',
      '/storage/emulated/0/Download/out-1a2b3c4d.ogg',
      '/storage/emulated/0/Recordings/Voice 001.m4a',
      '/storage/emulated/0/Music/Telegram/audio_12.ogg',
      r'C:\Users\Usuario\Documents\Grabaciones\Grabación (3).m4a',
    ]) {
      expect(isPersonalAudio(p), isTrue, reason: p);
    }
  });

  test('la música NO cuenta como audio', () {
    for (final p in [
      '/storage/emulated/0/Music/Queen/A Night at the Opera/01 - Death on Two Legs.mp3',
      '/storage/emulated/0/Music/Rolling Stones/Out-Of-Time.mp3',
      '/storage/emulated/0/Download/Bangarang.mp3',
      r'C:\Users\Usuario\Music\Signal\Signal - Intro.flac',
    ]) {
      expect(isPersonalAudio(p), isFalse, reason: p);
    }
  });
}
