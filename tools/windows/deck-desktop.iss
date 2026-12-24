; SPDX-FileCopyrightText: 2026 Ian Zhi
; SPDX-License-Identifier: AGPL-3.0-or-later
;
; Windows 安装包（Inno Setup）。winget 只认「能静默安装的安装包」，
; 裸 zip 进不了仓库，所以这里给 flutter build windows 的产物套一层。
;
;   ISCC.exe /DAppVersion=0.4.8 /DBundleDir=..\..\build\windows\x64\runner\Release deck-desktop.iss
;
; 约定：
;   - 按用户安装（PrivilegesRequired=lowest），不弹 UAC，装到
;     %LOCALAPPDATA%\Programs\Deck Desktop；winget 里对应 Scope: user
;   - AppId 固定，升级时覆盖同一个条目，不出现「两个 Deck Desktop」
;   - 卸载信息写在 HKCU，winget 靠 AppsAndFeaturesEntries 找到它
;   - /VERYSILENT /SUPPRESSMSGBOXES /NORESTART 静默安装（winget 的 Silent 开关）

#ifndef AppVersion
  #error 必须传 /DAppVersion=x.y.z
#endif
#ifndef BundleDir
  #error 必须传 /DBundleDir=<flutter build windows 的 Release 目录>
#endif

#define AppName "Deck Desktop"
#define AppPublisher "ianzhi"
#define AppUrl "https://github.com/ianzhi/nextcloud-deck-desktop"
#define AppExeName "flutter_nc_deck.exe"

[Setup]
AppId={{35AF4458-609A-48CF-8DC1-C1F488F037D1}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppUrl}
AppSupportURL={#AppUrl}/issues
AppUpdatesURL={#AppUrl}/releases
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\build
OutputBaseFilename=Deck-Desktop-{#AppVersion}-windows-x64-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayName={#AppName}
UninstallDisplayIcon={app}\{#AppExeName}
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
LicenseFile=..\..\LICENSE
; 安装/升级时先关掉正在运行的旧版本，避免文件占用
CloseApplications=yes
RestartApplications=no

[Languages]
; Inno Setup 官方安装包只带 Default.isl，ChineseSimplified.isl 在非官方翻译包里，
; CI 上不存在这份文件（会导致 include 失败），所以先只保留英文界面。
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; Release 目录整份搬过去：flutter_windows.dll、data\、sqlite3.dll 都在里面，
; 少一个就跑不起来。
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; 升级/卸载后残留的空目录
Type: dirifempty; Name: "{app}"
