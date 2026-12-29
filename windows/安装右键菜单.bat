@echo off
chcp 65001 >nul
set "EXE=%~dp0LiteUnzip.exe"
if not exist "%EXE%" (
    echo 未找到 LiteUnzip.exe，请先解压整个文件夹后再运行本脚本。
    pause
    exit /b 1
)

echo 正在为当前用户添加「用轻压打开/解压」右键菜单（无需管理员权限）...
reg add "HKCU\Software\Classes\*\shell\LiteUnzip" /ve /d "用轻压打开 / 解压" /f >nul
reg add "HKCU\Software\Classes\*\shell\LiteUnzip" /v "Icon" /d "\"%EXE%\",0" /f >nul
reg add "HKCU\Software\Classes\*\shell\LiteUnzip\command" /ve /d "\"%EXE%\" \"%%1\"" /f >nul

reg add "HKCU\Software\Classes\Directory\shell\LiteUnzip" /ve /d "用轻压压缩此文件夹" /f >nul
reg add "HKCU\Software\Classes\Directory\shell\LiteUnzip" /v "Icon" /d "\"%EXE%\",0" /f >nul
reg add "HKCU\Software\Classes\Directory\shell\LiteUnzip\command" /ve /d "\"%EXE%\" \"%%1\"" /f >nul

echo 完成！现在右键任意压缩包或文件夹即可看到「轻压」菜单。
pause
