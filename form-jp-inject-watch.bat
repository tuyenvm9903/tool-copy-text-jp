@echo off
chcp 65001 >nul
title FORM JP Injector
cls
echo.
echo  === FORM Japanese Injector ===
echo.
echo  [1] Launcher: click dong chu Nhat (copy TRUOC)
echo  [2] FORM: 項目 -^> 固定リテラル -^> click vi tri Row/Col
echo  [3] Nhan F6 hoac F8 hoac Ctrl+Alt+J
echo.
echo  Log: %TEMP%\form-jp-inject.log
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0form-romaji-typer.ps1" -Hotkey -IntervalMs 40
pause
