@echo off
chcp 65001 >nul
title Русская Вайс-Сити — ИИ-радио (GTA VI)
set "BUNDLED_PY=%~dp0radio\runtime\python.exe"
set "VENV_PY=%~dp0radio\.venv\Scripts\python.exe"

if exist "%BUNDLED_PY%" (
    set "PY_EXE=%BUNDLED_PY%"
) else if exist "%VENV_PY%" (
    set "PY_EXE=%VENV_PY%"
) else (
    echo [!] Окружение радио не найдено. Сначала запустите Install.cmd.
    pause
    exit /b 1
)

echo Запуск радио «Русская Вайс-Сити»... (не закрывайте это окно во время игры)
"%PY_EXE%" "%~dp0radio\radio_companion.py"
pause
