; =====================================================================
; ApexDesk Office - Inno Setup Installer Script
; Produces a standalone setup executable (.exe) for ApexDesk Office
; =====================================================================

#define MyAppName "ApexDesk Office"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "ApexDesk Technologies"
#define MyAppExeName "project_office.exe"

[Setup]
AppId={{C9F952E4-F39C-4A23-93E1-72D984F1E193}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\ApexDesk Office
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
OutputDir=..\installer_output
OutputBaseFilename=ApexDesk_Office_Setup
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
Name: "{userdocs}\ApexDesk Office"
Name: "{userdocs}\ApexDesk Office\Reports"
Name: "{userdocs}\ApexDesk Office\Printouts"
Name: "{userdocs}\ApexDesk Office\Downloads"
Name: "{userdocs}\ApexDesk Office\uploads"
Name: "{userdocs}\ApexDesk Office\uploads\documents"
Name: "{userdocs}\ApexDesk Office\uploads\avatars"

[Files]
; Flutter Release Build files
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

; Backend engine files (placed directly in {app}\engine if exists)
Source: "..\backend_dist\engine\*"; DestDir: "{app}\engine"; Flags: ignoreversion recursesubdirs createallsubdirs skipifsourcedoesntexist

; Offline .env config (placed inside engine folder if exists)
Source: "..\backend_python\.env.offline"; DestDir: "{app}\engine"; DestName: ".env"; Flags: ignoreversion skipifsourcedoesntexist

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\ApexDesk Storage Folder"; Filename: "{userdocs}\ApexDesk Office"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
; Launch app after install
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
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
