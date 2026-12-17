; ═══════════════════════════════════════════════════════════════════════════
;  INSTALADOR DE WINDOWS — Música JB Nube
;  Convierte la carpeta de la app (exe + dlls + data) en UN solo archivo
;  "MusicaNube-PC-Instalador.exe". Al ejecutarlo:
;   - instala para el usuario actual (no pide permisos de administrador),
;   - en %LOCALAPPDATA%\Programs\MusicaNube (el usuario nunca toca esa carpeta),
;   - crea accesos en el escritorio y en el menú Inicio,
;   - queda en "Aplicaciones instaladas" para desinstalar normalmente.
;  Actualizar = ejecutar el instalador nuevo: reemplaza la versión anterior
;  (cierra la app si estaba abierta) y conserva ajustes y biblioteca.
;  Lo compila GitHub Actions (build.yml) con Inno Setup; la versión llega por APP_VERSION.
; ═══════════════════════════════════════════════════════════════════════════

#define AppVersion GetEnv("APP_VERSION")
#if AppVersion == ""
  #define AppVersion "1.0.0"
#endif

[Setup]
; (AppId PROPIO: es otra app, se instala al lado de Música JB sin pisarla)
AppId={{94A2D00D-2562-4DDF-99CD-2BFD9378A41B}
AppName=Música JB Nube
AppVersion={#AppVersion}
AppVerName=Música JB Nube {#AppVersion}
AppPublisher=Javier Boccanera
DefaultDirName={localappdata}\Programs\MusicaNube
DefaultGroupName=Música JB Nube
PrivilegesRequired=lowest
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
DisableWelcomePage=yes
OutputDir=..\..\dist
OutputBaseFilename=MusicaNube-PC-Instalador
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\MusicaNube.exe
UninstallDisplayName=Música JB Nube
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=force
RestartApplications=no

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[InstallDelete]
; Limpia restos de la versión anterior del programa (no toca ajustes ni biblioteca,
; que viven en otra carpeta: %APPDATA%).
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Música JB Nube"; Filename: "{app}\MusicaNube.exe"
Name: "{autodesktop}\Música JB Nube"; Filename: "{app}\MusicaNube.exe"

[UninstallRun]
; Al desinstalar: cerrar la app si quedó sonando en la bandeja (si no, sus
; archivos quedarían en uso y no se podrían borrar).
Filename: "{sys}\taskkill.exe"; Parameters: "/IM MusicaNube.exe /F"; Flags: runhidden; RunOnceId: "CerrarMusicaNube"

[Registry]
; «Abrir con Windows» (lo pone la app al compartir la música): al desinstalar se borra.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "MusicaNube"; Flags: uninsdeletevalue dontcreatekey

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Run]
Filename: "{app}\MusicaNube.exe"; Description: "Abrir Música JB Nube ahora"; Flags: nowait postinstall skipifsilent
