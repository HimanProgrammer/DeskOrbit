; DeskOrbit Windows installer (Inno Setup 6). Build:
;   ISCC /DAppVersion=1.0.0 /DSourceDir=<build\windows\x64\runner\Release> /O<out> deskorbit.iss
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
[Setup]
AppId={{7C1B6E2A-4D3F-4B8E-9A61-DE5C0B1A7F21}
AppName=DeskOrbit
AppVersion={#AppVersion}
AppPublisher=Creative Mind IT Solutions
DefaultDirName={autopf}\DeskOrbit
DefaultGroupName=DeskOrbit
OutputBaseFilename=DeskOrbit-{#AppVersion}-Setup
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
ArchitecturesAllowed=x64compatible
PrivilegesRequired=lowest
CloseApplications=force
WizardStyle=modern
UninstallDisplayIcon={app}\DeskOrbit.exe

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\DeskOrbit"; Filename: "{app}\DeskOrbit.exe"
Name: "{autodesktop}\DeskOrbit"; Filename: "{app}\DeskOrbit.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\DeskOrbit.exe"; Description: "Open DeskOrbit"; Flags: nowait postinstall skipifsilent

[Code]
function InitializeSetup(): Boolean;
var R: Integer;
begin
  Exec('taskkill.exe', '/F /IM DeskOrbit.exe', '', SW_HIDE, ewWaitUntilTerminated, R);
  Result := True;
end;
