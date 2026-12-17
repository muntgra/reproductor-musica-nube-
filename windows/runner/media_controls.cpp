#include "media_controls.h"
#include "music_picker.h"

#include <flutter/standard_method_codec.h>
#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Storage.h>
#include <winrt/base.h>

#include <shellapi.h>

#include <string>
#include <thread>

using winrt::Windows::Media::MediaPlaybackStatus;
using winrt::Windows::Media::MediaPlaybackType;
using winrt::Windows::Media::SystemMediaTransportControls;
using winrt::Windows::Media::SystemMediaTransportControlsButton;
using winrt::Windows::Media::SystemMediaTransportControlsButtonPressedEventArgs;

namespace {
// Mensaje propio: el botón de SMTC llega en otro hilo y se reenvía a la
// ventana, porque el canal de Flutter sólo se puede usar desde el hilo de la ventana.
constexpr UINT kSmtcButton = WM_APP + 0x51;

std::string StringArg(const flutter::EncodableMap& m, const char* key) {
  auto it = m.find(flutter::EncodableValue(key));
  if (it == m.end()) return "";
  if (auto s = std::get_if<std::string>(&it->second)) return *s;
  return "";
}

// Manda un archivo a la Papelera de reciclaje (se puede recuperar desde ahí).
// La ruta llega en UTF-8 desde Dart y se pasa a la API de Windows tal cual:
// no se arma ningún comando de texto, así que un nombre raro no puede
// "inyectar" nada.
bool RecycleFile(const std::string& utf8) {
  if (utf8.empty()) return false;
  const int n = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
  if (n <= 1) return false;
  std::wstring path(static_cast<size_t>(n), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, path.data(), n);
  path.push_back(L'\0');  // la API pide la lista terminada con DOS nulos
  SHFILEOPSTRUCTW op{};
  op.wFunc = FO_DELETE;
  op.pFrom = path.c_str();
  op.fFlags = FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_SILENT | FOF_NOERRORUI;
  return SHFileOperationW(&op) == 0 && !op.fAnyOperationsAborted;
}

std::wstring Wide(const std::string& utf8) {
  if (utf8.empty()) return L"";
  const int n = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
  if (n <= 1) return L"";
  std::wstring w(static_cast<size_t>(n), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, w.data(), n);
  w.resize(static_cast<size_t>(n - 1));
  return w;
}

std::string Utf8(const std::wstring& w) {
  if (w.empty()) return "";
  const int n = WideCharToMultiByte(CP_UTF8, 0, w.c_str(), -1, nullptr, 0, nullptr, nullptr);
  if (n <= 1) return "";
  std::string s(static_cast<size_t>(n), '\0');
  WideCharToMultiByte(CP_UTF8, 0, w.c_str(), -1, s.data(), n, nullptr, nullptr);
  s.resize(static_cast<size_t>(n - 1));
  return s;
}

bool BoolArg(const flutter::EncodableMap& m, const char* key) {
  auto it = m.find(flutter::EncodableValue(key));
  if (it == m.end()) return false;
  if (auto b = std::get_if<bool>(&it->second)) return *b;
  return false;
}
}  // namespace

struct MediaControls::Impl {
  SystemMediaTransportControls smtc{nullptr};
  winrt::event_token token{};
  std::string lastArt;
};

MediaControls::MediaControls(HWND hwnd, flutter::BinaryMessenger* messenger)
    : impl_(std::make_unique<Impl>()), hwnd_(hwnd) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "musica/media", &flutter::StandardMethodCodec::GetInstance());

  try {
    auto interop = winrt::get_activation_factory<SystemMediaTransportControls,
                                                 ISystemMediaTransportControlsInterop>();
    SystemMediaTransportControls smtc{nullptr};
    winrt::check_hresult(interop->GetForWindow(
        hwnd, winrt::guid_of<SystemMediaTransportControls>(), winrt::put_abi(smtc)));
    smtc.IsEnabled(true);
    smtc.IsPlayEnabled(true);
    smtc.IsPauseEnabled(true);
    smtc.IsNextEnabled(true);
    smtc.IsPreviousEnabled(true);
    smtc.IsStopEnabled(true);
    smtc.PlaybackStatus(MediaPlaybackStatus::Closed);
    HWND target = hwnd;
    impl_->token = smtc.ButtonPressed(
        [target](SystemMediaTransportControls const&,
                 SystemMediaTransportControlsButtonPressedEventArgs const& args) {
          PostMessage(target, kSmtcButton, static_cast<WPARAM>(args.Button()), 0);
        });
    impl_->smtc = smtc;
  } catch (...) {
    // Windows sin SMTC (muy viejo o recortado): siguen andando las teclas con la ventana activa.
  }

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() == "update") {
          if (auto map = std::get_if<flutter::EncodableMap>(call.arguments())) Update(*map);
          result->Success();
        } else if (call.method_name() == "delete") {
          bool ok = false;
          if (auto map = std::get_if<flutter::EncodableMap>(call.arguments())) ok = RecycleFile(StringArg(*map, "path"));
          result->Success(flutter::EncodableValue(ok));
        } else if (call.method_name() == "despierta") {
          // Música JB Nube: mientras la PC comparte la música, Windows no la
          // SUSPENDE (la pantalla sí se puede apagar). ES_SYSTEM_REQUIRED con
          // ES_CONTINUOUS vale hasta que se lo saque (o se cierre la app); se
          // pide desde el hilo de la ventana, que vive mientras la app esté abierta.
          bool on = false;
          if (auto map = std::get_if<flutter::EncodableMap>(call.arguments())) on = BoolArg(*map, "on");
          SetThreadExecutionState(on ? (ES_CONTINUOUS | ES_SYSTEM_REQUIRED) : ES_CONTINUOUS);
          result->Success(flutter::EncodableValue(true));
        } else if (call.method_name() == "pickMusic") {
          // «Agregar música»: ventana de Windows (music_picker.cpp). Devuelve
          // {"folder": ruta} o {"files": [rutas]}, o nada si se canceló.
          auto map = std::get_if<flutter::EncodableMap>(call.arguments());
          flutter::EncodableMap empty;
          const auto& a = map ? *map : empty;
          MusicPick pick = PickMusic(hwnd_, Wide(StringArg(a, "title")), Wide(StringArg(a, "button")),
                                     Wide(StringArg(a, "filter")), Wide(StringArg(a, "pattern")),
                                     Wide(StringArg(a, "all")));
          if (!pick.folder.empty()) {
            result->Success(flutter::EncodableValue(flutter::EncodableMap{
                {flutter::EncodableValue("folder"), flutter::EncodableValue(Utf8(pick.folder))}}));
          } else if (!pick.files.empty()) {
            flutter::EncodableList files;
            for (const auto& f : pick.files) files.emplace_back(Utf8(f));
            result->Success(flutter::EncodableValue(
                flutter::EncodableMap{{flutter::EncodableValue("files"), flutter::EncodableValue(files)}}));
          } else {
            result->Success();
          }
        } else {
          result->NotImplemented();
        }
      });
}

MediaControls::~MediaControls() {
  try {
    if (impl_->smtc) {
      impl_->smtc.ButtonPressed(impl_->token);
      impl_->smtc.IsEnabled(false);
    }
  } catch (...) {
  }
}

void MediaControls::Send(const char* method, const std::string& value) {
  if (channel_) channel_->InvokeMethod(method, std::make_unique<flutter::EncodableValue>(value));
}

void MediaControls::Update(const flutter::EncodableMap& args) {
  auto smtc = impl_->smtc;
  if (!smtc) return;
  try {
    const std::string title = StringArg(args, "title");
    smtc.PlaybackStatus(title.empty()                ? MediaPlaybackStatus::Closed
                        : BoolArg(args, "playing") ? MediaPlaybackStatus::Playing
                                                   : MediaPlaybackStatus::Paused);
    auto updater = smtc.DisplayUpdater();
    updater.Type(MediaPlaybackType::Music);
    auto music = updater.MusicProperties();
    music.Title(winrt::to_hstring(title));
    music.Artist(winrt::to_hstring(StringArg(args, "artist")));
    music.AlbumTitle(winrt::to_hstring(StringArg(args, "album")));
    updater.Update();

    // Carátula: se carga en otro hilo (leer el archivo es asíncrono en WinRT
    // y no se puede esperar en el hilo de la ventana).
    const std::string art = StringArg(args, "art");
    if (art != impl_->lastArt) {
      impl_->lastArt = art;
      if (!art.empty()) {
        std::thread([smtc, art]() {
          try {
            winrt::init_apartment(winrt::apartment_type::multi_threaded);
            auto file = winrt::Windows::Storage::StorageFile::GetFileFromPathAsync(winrt::to_hstring(art)).get();
            auto u = smtc.DisplayUpdater();
            u.Thumbnail(winrt::Windows::Storage::Streams::RandomAccessStreamReference::CreateFromFile(file));
            u.Update();
          } catch (...) {
          }
        }).detach();
      }
    }
  } catch (...) {
  }
}

bool MediaControls::HandleMessage(UINT message, WPARAM wparam, LPARAM lparam, LRESULT* result) {
  if (message == kSmtcButton) {
    switch (static_cast<SystemMediaTransportControlsButton>(wparam)) {
      case SystemMediaTransportControlsButton::Play: Send("button", "play"); break;
      case SystemMediaTransportControlsButton::Pause: Send("button", "pause"); break;
      case SystemMediaTransportControlsButton::Next: Send("button", "next"); break;
      case SystemMediaTransportControlsButton::Previous: Send("button", "previous"); break;
      case SystemMediaTransportControlsButton::Stop: Send("button", "stop"); break;
      default: break;
    }
    *result = 0;
    return true;
  }
  if (message == WM_APPCOMMAND) {
    switch (GET_APPCOMMAND_LPARAM(lparam)) {
      case APPCOMMAND_MEDIA_PLAY_PAUSE: Send("button", "toggle"); break;
      case APPCOMMAND_MEDIA_PLAY: Send("button", "play"); break;
      case APPCOMMAND_MEDIA_PAUSE: Send("button", "pause"); break;
      case APPCOMMAND_MEDIA_NEXTTRACK: Send("button", "next"); break;
      case APPCOMMAND_MEDIA_PREVIOUSTRACK: Send("button", "previous"); break;
      case APPCOMMAND_MEDIA_STOP: Send("button", "stop"); break;
      case APPCOMMAND_BROWSER_BACKWARD: Send("nav", "back"); break;
      case APPCOMMAND_BROWSER_FORWARD: Send("nav", "forward"); break;
      default: return false;
    }
    *result = TRUE;
    return true;
  }
  (void)wparam;
  return false;
}
