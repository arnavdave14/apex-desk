; =====================================================================
; ApexDesk Documents - Inno Setup Installer Script
; Produces a single standalone offline setup executable (.exe)
; =====================================================================

#define MyAppName "ApexDesk Documents"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "ApexDesk Technologies"
#define MyAppExeName "project_office.exe"
#define MyAppEngineExe "engine\engine.exe"

[Setup]
AppId={{B8E852D4-F39C-4A23-93E1-72D984F1E192}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\ApexDesk Documents
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
OutputDir=..\installer_output
OutputBaseFilename=ApexDesk_Documents_Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
CloseApplications=no
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Dirs]
; Auto-create the local storage and uploads folders under User Documents
Name: "{userdocs}\ApexDesk Documents"
Name: "{userdocs}\ApexDesk Documents\Reports"
Name: "{userdocs}\ApexDesk Documents\Printouts"
Name: "{userdocs}\ApexDesk Documents\Downloads"
Name: "{userdocs}\ApexDesk Documents\uploads"
Name: "{userdocs}\ApexDesk Documents\uploads\documents"
Name: "{userdocs}\ApexDesk Documents\uploads\avatars"

[Files]
; Flutter Release Build files
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

; Backend engine files (placed directly in {app}\engine so engine.exe is at {app}\engine\engine.exe)
Source: "..\backend_dist\engine\*"; DestDir: "{app}\engine"; Flags: ignoreversion recursesubdirs createallsubdirs skipifsourcedoesntexist

; ✅ Offline .env config (SQLite-only) — bundled separately so .env credentials are safe
; This will be placed as .env inside the engine folder
Source: "..\backend_python\.env.offline"; DestDir: "{app}\engine"; DestName: ".env"; Flags: ignoreversion skipifsourcedoesntexist

; Pre-seeded SQLite database for User Documents folder (never overwritten if user already has data)
Source: "..\backend_dist\engine\_internal\apexdesk.db"; DestDir: "{userdocs}\ApexDesk Documents"; Flags: onlyifdoesntexist uninsneveruninstall skipifsourcedoesntexist

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\ApexDesk Storage Folder"; Filename: "{userdocs}\ApexDesk Documents"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
; Launch app after install
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
// Automatically terminate any running engine or app before file operations
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  Exec('taskkill.exe', '/F /IM engine.exe /T', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec('taskkill.exe', '/F /IM {#MyAppExeName} /T', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Result := '';
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  ResultCode: Integer;
begin
  if CurUninstallStep = usUninstall then
  begin
    Exec('taskkill.exe', '/F /IM engine.exe /T', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
    Exec('taskkill.exe', '/F /IM {#MyAppExeName} /T', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  end;
end;
