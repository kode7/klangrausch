; The installer. .github/workflows/windows.yml builds it: iscc /DVersion=0.2.0 /DFrom=<folder> setup.iss
[Setup]
AppId={{6E0C4F5B-3A0D-4C39-9B53-0B7B0B6C5D21}
AppName=Klangrausch
AppVersion={#Version}
AppPublisher=kode7
AppPublisherURL=https://github.com/kode7/klangrausch
DefaultDirName={autopf}\Klangrausch
; Only for this user, so Windows asks for no administrator.
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
InfoBeforeFile=warnung.txt
UninstallDisplayIcon={app}\klangrausch.exe
OutputBaseFilename=Klangrausch-Setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "de"; MessagesFile: "compiler:Languages\German.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Files]
Source: "{#From}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
; On the desktop it is a player in a window. OpenXR would start SteamVR, so it is off there.
Name: "{autoprograms}\Klangrausch"; Filename: "{app}\klangrausch.exe"; Parameters: "--xr-mode off --fenster"
Name: "{autoprograms}\Klangrausch in der Brille"; Filename: "{app}\klangrausch.exe"; Parameters: "--xr-mode on"
Name: "{autodesktop}\Klangrausch"; Filename: "{app}\klangrausch.exe"; Parameters: "--xr-mode off --fenster"

[Run]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\register.ps1"""; Flags: runhidden
Filename: "{app}\klangrausch.exe"; Parameters: "--xr-mode off --fenster"; Description: "{cm:LaunchProgram,Klangrausch}"; Flags: postinstall nowait skipifsilent

[UninstallRun]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\register.ps1"" -Remove"; Flags: runhidden; RunOnceId: "steamvr"

[UninstallDelete]
Type: files; Name: "{app}\klangrausch.vrmanifest"
