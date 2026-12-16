; Inno Setup script for the VitrTone Windows installer.
; CI passes /DAppVersion=x.y.z; the files come from the Flutter release build.
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{6C1E7F2A-3B8D-4E5A-9C21-7A0F4D9B2E61}
AppName=VitrTone
AppVersion={#AppVersion}
AppPublisher=3rr0r303YT
AppPublisherURL=https://buymeacoffee.com/3rr0r303YT
DefaultDirName={autopf}\VitrTone
DefaultGroupName=VitrTone
UninstallDisplayIcon={app}\vitrtone.exe
OutputDir=..\dist
OutputBaseFilename=VitrTone-{#AppVersion}-windows-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequiredOverridesAllowed=dialog

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\VitrTone"; Filename: "{app}\vitrtone.exe"
Name: "{autodesktop}\VitrTone"; Filename: "{app}\vitrtone.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\vitrtone.exe"; Description: "{cm:LaunchProgram,VitrTone}"; Flags: nowait postinstall skipifsilent
