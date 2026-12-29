[Setup]
AppId={{8F5E3B9A-7D6C-4C21-9E12-4A8D5E1C2F30}
AppName=清压 CrispZip
AppVersion=1.0.0
AppPublisher=diegoyleowu
AppPublisherURL=https://github.com/diegoyleowu/CrispZip
AppSupportURL=https://github.com/diegoyleowu/CrispZip/issues
DefaultDirName={localappdata}\CrispZip
DefaultGroupName=清压 CrispZip
OutputDir=..\dist
OutputBaseFilename=CrispZip-Setup-x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
UninstallDisplayIcon={app}\CrispZip.exe
LicenseFile=..\LICENSE

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加选项:"
Name: "contextmenu"; Description: "添加资源管理器右键菜单（用清压打开/解压/压缩）"; GroupDescription: "附加选项:"

[Files]
Source: "..\dist\CrispZip-Windows\CrispZip.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\dist\CrispZip-Windows\7z.exe"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\dist\CrispZip-Windows\7z.dll"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\dist\CrispZip-Windows\7-Zip-License.txt"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\dist\CrispZip-Windows\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\清压 CrispZip"; Filename: "{app}\CrispZip.exe"
Name: "{group}\卸载 清压 CrispZip"; Filename: "{uninstallexe}"
Name: "{autodesktop}\清压 CrispZip"; Filename: "{app}\CrispZip.exe"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Classes\*\shell\CrispZip"; ValueType: string; ValueName: ""; ValueData: "用清压打开 / 解压"; Tasks: contextmenu; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\*\shell\CrispZip"; ValueType: string; ValueName: "Icon"; ValueData: """{app}\CrispZip.exe"",0"; Tasks: contextmenu
Root: HKCU; Subkey: "Software\Classes\*\shell\CrispZip\command"; ValueType: string; ValueName: ""; ValueData: """{app}\CrispZip.exe"" ""%1"""; Tasks: contextmenu
Root: HKCU; Subkey: "Software\Classes\Directory\shell\CrispZip"; ValueType: string; ValueName: ""; ValueData: "用清压压缩此文件夹"; Tasks: contextmenu; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\Directory\shell\CrispZip"; ValueType: string; ValueName: "Icon"; ValueData: """{app}\CrispZip.exe"",0"; Tasks: contextmenu
Root: HKCU; Subkey: "Software\Classes\Directory\shell\CrispZip\command"; ValueType: string; ValueName: ""; ValueData: """{app}\CrispZip.exe"" ""%1"""; Tasks: contextmenu

[Run]
Filename: "{app}\CrispZip.exe"; Description: "立即启动 清压 CrispZip"; Flags: nowait postinstall skipifsilent
