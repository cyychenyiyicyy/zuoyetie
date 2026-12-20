; Compiled from the project root by installer/build.ps1
[Setup]
AppId={{482D90DD-2815-4CA4-AA6C-A42DCB69B298}
AppName=作业帖
AppVersion={#ProductVersion}
AppVerName=作业帖 {#ProductVersion}
AppPublisher=作业帖
VersionInfoVersion={#ProductVersion}.0
VersionInfoDescription=作业帖安装程序
DefaultDirName={localappdata}\Programs\Zuoyetie
DefaultGroupName=作业帖
UsePreviousAppDir=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
AppMutex=Local\ZuoyetieSingleInstanceMutex
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\zuoyetie.exe
UninstallDisplayName=作业帖
OutputDir=..\build\distribution
OutputBaseFilename=Zuoyetie-{#BuildName}-Setup-x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
WizardResizable=no
WizardSizePercent=110
WizardSmallImageFile=..\build\installer-art\mark.bmp
WizardImageFile=..\build\installer-art\side.bmp
DisableWelcomePage=yes
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=no
DisableFinishedPage=no
CloseApplications=no
RestartApplications=no
ShowLanguageDialog=no

[LangOptions]
LanguageName=简体中文
LanguageID=$0804
DialogFontName=Microsoft YaHei UI
DialogFontSize=10
WelcomeFontName=Microsoft YaHei UI
TitleFontName=Microsoft YaHei UI

[Messages]
SetupAppTitle=作业帖安装程序
SetupWindowTitle=安装 %1
WizardReady=作业帖    {#ProductVersion}
ReadyLabel1=为这台电脑准备课堂作业看板
ReadyLabel2a=安装仅对当前用户生效
ReadyLabel2b=安装仅对当前用户生效
ButtonInstall=一键安装
ButtonCancel=取消
ButtonBack=上一步
ButtonNext=下一步
ButtonFinish=完成
WizardInstalling=正在安装作业帖
InstallingLabel=稍等片刻，正在准备作业看板。
FinishedHeadingLabel=作业帖已安装
FinishedLabel=首次打开时，可以选择常用科目、作业本和常用词。
FinishedLabelNoIcons=准备就绪，可以打开作业帖了。
SetupAppRunningError=%1 还在运行，请从系统托盘退出后继续安装。
UninstallAppRunningError=请先从系统托盘退出 %1，再继续卸载。
ConfirmUninstall=确定卸载 %1 吗？%n%n本机的作业、设置和日志将保留。
UninstallAppTitle=卸载作业帖
UninstallAppFullTitle=卸载 %1
UninstalledAll=已卸载 %1。本机作业和设置已保留。
StatusCreateDirs=正在创建文件夹…
StatusExtractFiles=正在安装应用和内置素材…
StatusCreateIcons=正在添加快捷方式…
StatusSavingUninstall=正在准备卸载程序…
StatusRunProgram=安装即将完成…
ExitSetupTitle=退出安装
ExitSetupMessage=尚未完成安装。现在退出吗？

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\build\installer-art\hero.bmp"; Flags: dontcopy

[Icons]
Name: "{userprograms}\作业帖"; Filename: "{app}\zuoyetie.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\作业帖"; Filename: "{app}\zuoyetie.exe"; WorkingDir: "{app}"; Check: CreateDesktopLink

[Run]
Filename: "{app}\zuoyetie.exe"; WorkingDir: "{app}"; Description: "打开作业帖"; Flags: nowait postinstall skipifsilent

[Code]
var
  DesktopLink: TNewCheckBox;

function CreateDesktopLink: Boolean;
begin
  Result := DesktopLink.Checked;
end;

procedure PutText(const Body: String; Y, Pt, Ink: Integer; Strong: Boolean);
var
  TextLine: TNewStaticText;
begin
  TextLine := TNewStaticText.Create(WizardForm);
  TextLine.Parent := WizardForm.ReadyPage;
  TextLine.AutoSize := False;
  TextLine.SetBounds(ScaleX(6), ScaleY(Y), WizardForm.ReadyPage.ClientWidth - ScaleX(12), ScaleY(26));
  TextLine.Font.Size := Pt;
  TextLine.Font.Color := Ink;
  if Strong then TextLine.Font.Style := [fsBold];
  TextLine.Caption := Body;
end;

procedure InitializeWizard;
var
  Hero: TBitmapImage;
begin
  WizardForm.ReadyMemo.Visible := False;
  WizardForm.ReadyLabel.Visible := False;
  WizardForm.PageNameLabel.Font.Color := $00426800;
  ExtractTemporaryFile('hero.bmp');
  Hero := TBitmapImage.Create(WizardForm);
  Hero.Parent := WizardForm.ReadyPage;
  Hero.AutoSize := False;
  Hero.Stretch := True;
  Hero.SetBounds(0, 0, WizardForm.ReadyPage.ClientWidth, ScaleY(96));
  Hero.Bitmap.LoadFromFile(ExpandConstant('{tmp}\hero.bmp'));
  PutText('给教室一张清晰的作业看板', 108, 14, $00426800, True);
  PutText('按科目整理作业，点选页码与课时。无需登录，离线可用。', 138, 10, $00433928, False);
  PutText('安装位置', 174, 9, $00675F54, True);
  PutText(WizardDirValue, 195, 9, $0050473C, False);
  DesktopLink := TNewCheckBox.Create(WizardForm);
  DesktopLink.Parent := WizardForm.ReadyPage;
  DesktopLink.SetBounds(ScaleX(6), ScaleY(227), WizardForm.ReadyPage.ClientWidth - ScaleX(12), ScaleY(24));
  DesktopLink.Caption := '在桌面创建快捷方式';
  DesktopLink.Checked := True;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if CurPageID = wpReady then begin
    WizardForm.ReadyMemo.Visible := False;
    WizardForm.ReadyLabel.Visible := False;
    WizardForm.PageDescriptionLabel.Caption := 'Windows 64 位   ·   仅当前用户安装';
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  RunValue: String;
begin
  if CurUninstallStep = usUninstall then
    if RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'Zuoyetie', RunValue) then
      if (CompareText(RunValue, '"' + ExpandConstant('{app}\zuoyetie.exe') + '" --background') = 0) or
         (CompareText(RunValue, '"' + ExpandConstant('{app}\zuoyetie.exe') + '"') = 0) then
        RegDeleteValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'Zuoyetie');
end;
