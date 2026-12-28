@echo off
chcp 65001 >nul
title ViceFM Live AI Radio
set "VENV_PY=%~dp0radio\.venv\Scripts\python.exe"
if not exist "%VENV_PY%" (
    echo [!] Виртуальное окружение radio\.venv не найдено.
    echo     Сначала запустите Install.cmd для настройки ключей и зависимостей.
    pause
    exit /b 1
)
echo Запуск ViceFM Live AI Radio... (не закрывайте это окно во время игры)
"%VENV_PY%" "%~dp0radio\radio_companion.py"
pause
