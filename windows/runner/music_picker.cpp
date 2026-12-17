#include "music_picker.h"

#include <shobjidl.h>

namespace {

constexpr DWORD kFolderButton = 601;

// Recibe los avisos de la ventana. Sólo interesa el botón propio: anota la
// carpeta elegida y cierra la ventana.
class PickerEvents : public IFileDialogEvents, public IFileDialogControlEvents {
 public:
  std::wstring folder;

  // IUnknown
  IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
    if (!ppv) return E_POINTER;
    if (riid == IID_IUnknown || riid == IID_IFileDialogEvents) {
      *ppv = static_cast<IFileDialogEvents*>(this);
    } else if (riid == IID_IFileDialogControlEvents) {
      *ppv = static_cast<IFileDialogControlEvents*>(this);
    } else {
      *ppv = nullptr;
      return E_NOINTERFACE;
    }
    AddRef();
    return S_OK;
  }
  IFACEMETHODIMP_(ULONG) AddRef() override { return static_cast<ULONG>(InterlockedIncrement(&ref_)); }
  IFACEMETHODIMP_(ULONG) Release() override {
    const long r = InterlockedDecrement(&ref_);
    if (r == 0) delete this;
    return static_cast<ULONG>(r);
  }

  // IFileDialogEvents (no se usan)
  IFACEMETHODIMP OnFileOk(IFileDialog*) override { return S_OK; }
  IFACEMETHODIMP OnFolderChanging(IFileDialog*, IShellItem*) override { return S_OK; }
  IFACEMETHODIMP OnFolderChange(IFileDialog*) override { return S_OK; }
  IFACEMETHODIMP OnSelectionChange(IFileDialog*) override { return S_OK; }
  IFACEMETHODIMP OnShareViolation(IFileDialog*, IShellItem*, FDE_SHAREVIOLATION_RESPONSE*) override { return S_OK; }
  IFACEMETHODIMP OnTypeChange(IFileDialog*) override { return S_OK; }
  IFACEMETHODIMP OnOverwrite(IFileDialog*, IShellItem*, FDE_OVERWRITE_RESPONSE*) override { return S_OK; }

  // IFileDialogControlEvents
  IFACEMETHODIMP OnItemSelected(IFileDialogCustomize*, DWORD, DWORD) override { return S_OK; }
  IFACEMETHODIMP OnCheckButtonToggled(IFileDialogCustomize*, DWORD, BOOL) override { return S_OK; }
  IFACEMETHODIMP OnControlActivating(IFileDialogCustomize*, DWORD) override { return S_OK; }
  IFACEMETHODIMP OnButtonClicked(IFileDialogCustomize* customize, DWORD id) override {
    if (id != kFolderButton) return S_OK;
    IFileDialog* dialog = nullptr;
    if (FAILED(customize->QueryInterface(IID_PPV_ARGS(&dialog)))) return S_OK;
    // Si hay UNA carpeta marcada en la lista, ésa; si no, la carpeta abierta.
    IShellItem* item = nullptr;
    IFileOpenDialog* open = nullptr;
    if (SUCCEEDED(dialog->QueryInterface(IID_PPV_ARGS(&open)))) {
      IShellItemArray* selected = nullptr;
      if (SUCCEEDED(open->GetSelectedItems(&selected)) && selected) {
        DWORD count = 0;
        selected->GetCount(&count);
        IShellItem* one = nullptr;
        if (count == 1 && SUCCEEDED(selected->GetItemAt(0, &one))) {
          SFGAOF attrs = 0;
          if (SUCCEEDED(one->GetAttributes(SFGAO_FOLDER | SFGAO_FILESYSTEM, &attrs)) && (attrs & SFGAO_FOLDER) &&
              (attrs & SFGAO_FILESYSTEM)) {
            item = one;
          } else {
            one->Release();
          }
        }
        selected->Release();
      }
      open->Release();
    }
    if (!item) dialog->GetFolder(&item);
    if (item) {
      PWSTR path = nullptr;
      if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)) && path) {
        folder = path;
        CoTaskMemFree(path);
      }
      item->Release();
    }
    if (!folder.empty()) dialog->Close(S_FALSE);
    dialog->Release();
    return S_OK;
  }

 private:
  long ref_ = 1;
};

}  // namespace

MusicPick PickMusic(HWND owner, const std::wstring& title, const std::wstring& folder_button,
                    const std::wstring& filter_name, const std::wstring& pattern,
                    const std::wstring& all_files_name) {
  MusicPick result;
  IFileOpenDialog* dialog = nullptr;
  if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog)))) {
    return result;
  }
  DWORD options = 0;
  dialog->GetOptions(&options);
  dialog->SetOptions(options | FOS_ALLOWMULTISELECT | FOS_FORCEFILESYSTEM | FOS_FILEMUSTEXIST | FOS_PATHMUSTEXIST);
  dialog->SetTitle(title.c_str());
  const COMDLG_FILTERSPEC types[] = {{filter_name.c_str(), pattern.c_str()}, {all_files_name.c_str(), L"*.*"}};
  dialog->SetFileTypes(2, types);
  dialog->SetFileTypeIndex(1);

  IFileDialogCustomize* customize = nullptr;
  if (SUCCEEDED(dialog->QueryInterface(IID_PPV_ARGS(&customize)))) {
    customize->AddPushButton(kFolderButton, folder_button.c_str());
    customize->Release();
  }

  PickerEvents* events = new PickerEvents();
  DWORD cookie = 0;
  const bool advised = SUCCEEDED(dialog->Advise(static_cast<IFileDialogEvents*>(events), &cookie));
  const HRESULT shown = dialog->Show(owner);
  if (advised) dialog->Unadvise(cookie);

  if (!events->folder.empty()) {
    result.folder = events->folder;
  } else if (shown == S_OK) {
    IShellItemArray* items = nullptr;
    if (SUCCEEDED(dialog->GetResults(&items)) && items) {
      DWORD count = 0;
      items->GetCount(&count);
      for (DWORD i = 0; i < count; i++) {
        IShellItem* item = nullptr;
        if (FAILED(items->GetItemAt(i, &item))) continue;
        PWSTR path = nullptr;
        if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)) && path) {
          result.files.emplace_back(path);
          CoTaskMemFree(path);
        }
        item->Release();
      }
      items->Release();
    }
  }
  events->Release();
  dialog->Release();
  return result;
}
