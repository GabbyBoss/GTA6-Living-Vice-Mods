@echo off
chcp 65001 >nul
title GTA VI Living Vice Mods — Установщик
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install.ps1"
echo.
pause
