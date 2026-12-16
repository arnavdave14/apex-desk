; =====================================================================
; ApexDesk Enterprise - Professional Inno Setup Installer Script
; Output Setup Executable: finalapexdesk.exe
; =====================================================================

#define MyAppName "ApexDesk Enterprise"
#define MyAppVersion "1.0.2"
#define MyAppPublisher "ApexDesk Technologies"
#define MyAppURL "https://apexdesk.internal"
#define MyAppExeName "apex_desk.exe"
#define MyAppFallbackExeName "project_office.exe"

[Setup]
; Unique AppId generated specifically for ApexDesk Enterprise
AppId={{C9F952E4-F39C-4A23-93E1-72D984F1E193}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} v{#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={autopf}\ApexDesk
DefaultGroupName=ApexDesk
DisableProgramGroupPage=no
OutputDir=..\installer_output
OutputBaseFilename=finalapexdesk
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=commandline dialog
CloseApplications=yes
RestartApplications=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Dirs]
Name: "{userdocs}\ApexDesk"
Name: "{userdocs}\ApexDesk\Reports"
Name: "{userdocs}\ApexDesk\Printouts"
Name: "{userdocs}\ApexDesk\Downloads"
Name: "{userdocs}\ApexDesk\uploads"
Name: "{userdocs}\ApexDesk\uploads\documents"
Name: "{userdocs}\ApexDesk\uploads\avatars"

[Files]
; Main Flutter Windows Release build files & dependencies
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

; Offline backend engine bundle (if present)
Source: "..\backend_dist\engine\*"; DestDir: "{app}\engine"; Flags: ignoreversion recursesubdirs createallsubdirs skipifsourcedoesntexist

; Offline .env configuration (if present)
Source: "..\backend_python\.env.offline"; DestDir: "{app}\engine"; DestName: ".env"; Flags: ignoreversion skipifsourcedoesntexist

; Firewall configuration helper
Source: "..\allow_firewall.bat"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\{#MyAppExeName}"
Name: "{group}\ApexDesk Storage Folder"; Filename: "{userdocs}\ApexDesk"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

; [Registry]
; Auto-start ApexDesk when Windows user logs in (disabled until backend is hosted on server)
; Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "ApexDesk"; ValueData: """{app}\{#MyAppExeName}"""; Flags: uninsdeletevalue

[Code]
// Close running processes before installation starts to prevent file locking
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  Exec('taskkill.exe', '/F /IM {#MyAppExeName} /T', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec('taskkill.exe', '/F /IM {#MyAppFallbackExeName} /T', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec('taskkill.exe', '/F /IM engine.exe /T', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Result := '';
end;

// Close running processes upon uninstallation
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  ResultCode: Integer;
begin
  if CurUninstallStep = usUninstall then
  begin
    Exec('taskkill.exe', '/F /IM {#MyAppExeName} /T', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
    Exec('taskkill.exe', '/F /IM {#MyAppFallbackExeName} /T', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
    Exec('taskkill.exe', '/F /IM engine.exe /T', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  end;
end;
