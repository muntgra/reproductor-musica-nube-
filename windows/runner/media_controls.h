// CONTROLES MULTIMEDIA DE WINDOWS (botones de auriculares, teclado y mouse)
//
// Por qué existe: Windows NO manda los botones de unos auriculares Bluetooth
// (play/pausa, siguiente…) a "la ventana que tenga el foco", sino a las apps
// que se registran en sus "Controles de transporte multimedia" (SMTC: el
// mismo sistema que muestra el cartelito de música al subir/bajar el volumen).
// Sin registrarse, la app sólo recibía esas teclas con la ventana activa, y
// con la app en la bandeja o minimizada no respondía nunca.
//
// Esta clase:
//  1. registra la app en SMTC → botones de auriculares Bluetooth, teclas
//     multimedia del teclado y el cartelito de Windows (con título, artista y
//     carátula) funcionan SIEMPRE, aunque la ventana esté oculta;
//  2. atiende WM_APPCOMMAND, que es como llegan a la ventana algunas teclas
//     multimedia y los botones laterales del mouse (atrás / adelante);
//  3. se comunica con la parte Flutter por el canal "musica/media":
//       Dart → nativo  "update" {title, artist, album, playing, art}
//       nativo → Dart  "button" "play"|"pause"|"toggle"|"next"|"previous"|"stop"
//                       "nav"    "back"|"forward"
#ifndef RUNNER_MEDIA_CONTROLS_H_
#define RUNNER_MEDIA_CONTROLS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>

class MediaControls {
 public:
  MediaControls(HWND hwnd, flutter::BinaryMessenger* messenger);
  ~MediaControls();

  // Devuelve true si el mensaje fue atendido (y deja el resultado en |result|).
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam, LRESULT* result);

 private:
  void Send(const char* method, const std::string& value);
  void Update(const flutter::EncodableMap& args);

  struct Impl;
  std::unique_ptr<Impl> impl_;
  HWND hwnd_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_MEDIA_CONTROLS_H_
