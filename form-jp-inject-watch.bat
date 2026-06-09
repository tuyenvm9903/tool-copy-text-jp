@echo off
chcp 65001 >nul
title FORM Helper - Shift+N/A/S + F2/F8
cls
echo.
echo  === FORM Helper (FORM V11 項目 menu) ===
echo.
echo  TEXT:     Text Report -^> Shift+F -^> click -^> F8
echo  GACH CHAN: Underline Report -^> Shift+F -^> click -^> F8
echo  INPUT:    Input Report -^> Shift+N/A/S -^> click -^> F2
echo.
echo  Shift+N = 数字(N) PIC 9    Shift+S = 数字 PIC S
echo  Shift+A = 英数字(A) PIC X   Shift+J = 日本語  Shift+M = 混在
echo  Shift+F = 固定リテラル(F)   F2=桁数  F8=text  F7=mau
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0form-romaji-typer.ps1" -Hotkey -IntervalMs 40
pause
