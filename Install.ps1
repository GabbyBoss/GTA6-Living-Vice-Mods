# ==============================================================================
# GTA VI — ViceFM Live AI Radio — Полностью автоматический установщик
# Сам находит все сборки GTA VI (VODKA / Vodka Continued / Tequila / Americas / VISE),
# сам ставит Python при необходимости, настраивает голоса (Готовые / Свои / Gemini),
# разворачивает окружение и создаёт ярлык запуска на рабочем столе.
# ==============================================================================
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$root     = Split-Path -Parent $MyInvocation.MyCommand.Path
$radioDir = Join-Path $root 'radio'
$envFile  = Join-Path $radioDir '.env'

Clear-Host
Write-Host '====================================================================' -ForegroundColor Cyan
Write-Host '   GTA VI — ViceFM Live AI Radio (Автоматический установщик)        ' -ForegroundColor Cyan
Write-Host '====================================================================' -ForegroundColor Cyan
Write-Host ''

# ------------------------------------------------------------------------------
# ФУНКЦИЯ: Автопоиск Python (и автоустановка через winget, если его нет)
# ------------------------------------------------------------------------------
function Ensure-Python {
    foreach ($cmd in @('python', 'python3')) {
        $c = Get-Command $cmd -ErrorAction SilentlyContinue
        if ($c -and $c.Source -notmatch 'WindowsApps\\python') {
            return $c.Source
        }
    }
    $pyDirs = @(
        "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe",
        "$env:LOCALAPPDATA\Programs\Python\Python311\python.exe",
        "$env:LOCALAPPDATA\Programs\Python\Python310\python.exe",
        "C:\Python312\python.exe",
        "C:\Python311\python.exe",
        "C:\Python310\python.exe"
    )
    foreach ($p in $pyDirs) {
        if (Test-Path $p) { return $p }
    }
    Write-Host '  [*] Python не найден — устанавливаю Python 3.11 автоматически...' -ForegroundColor Yellow
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if ($winget) {
        Write-Host '      Пробую установку через winget...' -ForegroundColor Gray
        & winget install -e --id Python.Python.3.11 --silent --accept-package-agreements --accept-source-agreements 2>$null
        foreach ($p in $pyDirs) {
            if (Test-Path $p) {
                Write-Host "  [OK] Python установлен: $p" -ForegroundColor Green
                return $p
            }
        }
        $env:Path = [System.Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [System.Environment]::GetEnvironmentVariable('Path', 'User')
        $c = Get-Command python -ErrorAction SilentlyContinue
        if ($c -and $c.Source -notmatch 'WindowsApps\\python') { return $c.Source }
    }
    # Резервная полностью автоматическая загрузка официального установщика с python.org (если нет winget)
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $pyUrl = 'https://www.python.org/ftp/python/3.11.9/python-3.11.9-amd64.exe'
        $pySetup = Join-Path $env:TEMP 'python-3.11.9-amd64.exe'
        Write-Host '      Скачиваю официальный Python 3.11.9 с python.org (~25 МБ)...' -ForegroundColor Gray
        Invoke-WebRequest -Uri $pyUrl -OutFile $pySetup -UseBasicParsing
        Write-Host '      Тихая установка Python 3.11.9 (подождите 20-40 сек)...' -ForegroundColor Gray
        Start-Process -FilePath $pySetup -ArgumentList '/quiet InstallAllUsers=0 PrependPath=1 Include_test=0 Include_doc=0' -Wait
        Remove-Item $pySetup -Force -ErrorAction SilentlyContinue
        foreach ($p in $pyDirs) {
            if (Test-Path $p) {
                Write-Host "  [OK] Python 3.11.9 установлен автоматически: $p" -ForegroundColor Green
                return $p
            }
        }
    } catch {
        Write-Host "  [!] Ошибка автозагрузки Python: $($_.Exception.Message)" -ForegroundColor Red
    }
    Write-Host '  [!] Не удалось установить Python автоматически (проверьте интернет).' -ForegroundColor Red
    Write-Host '      Вы можете поставить Python 3.11 вручную с https://www.python.org/downloads/ (галочка Add Python to PATH).' -ForegroundColor Yellow
    exit 1
}

# ------------------------------------------------------------------------------
# ФУНКЦИЯ: Автопоиск всех папок scripts (VODKA, Vodka Continued, Tequila, Americas, VISE)
# ------------------------------------------------------------------------------
function Find-GameScriptsDirs {
    $found = New-Object System.Collections.Generic.List[string]
    $seen  = @{}

    function Add-IfScripts([string]$dir) {
        if (-not $dir -or -not (Test-Path $dir)) { return }
        $full = (Resolve-Path $dir).Path
        $key  = $full.ToLower()
        if (-not $seen.ContainsKey($key)) {
            $seen[$key] = $true
            $found.Add($full)
        }
    }

    # 1. Проверяем ярлыки на рабочем столе (VODKA / Vodka Continued / Tequila / GTA)
    try {
        $ws = New-Object -ComObject WScript.Shell
        $desk = [Environment]::GetFolderPath('Desktop')
        foreach ($lnk in (Get-ChildItem -Path $desk -Filter '*.lnk' -ErrorAction SilentlyContinue)) {
            if ($lnk.Name -match 'GTA|VODKA|Tequila|Americas|VISE') {
                $tgt = $ws.CreateShortcut($lnk.FullName).TargetPath
                if ($tgt -and (Test-Path $tgt)) {
                    $base = Split-Path -Parent $tgt
                    foreach ($sub in @('scripts', 'app\scripts', 'Radio\scripts', 'VISE\scripts', 'plugins\scripts')) {
                        Add-IfScripts (Join-Path $base $sub)
                    }
                }
            }
        }
    } catch {}

    # 2. Быстрое сканирование популярных папок игр на всех локальных дисках
    $drives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Free -ne $null } | Select-Object -ExpandProperty Root
    foreach ($drv in $drives) {
        $roots = @($drv, (Join-Path $drv 'Games'), (Join-Path $drv 'Игры'))
        foreach ($r in $roots) {
            if (-not (Test-Path $r)) { continue }
            $gameDirs = Get-ChildItem -Path $r -Directory -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match 'GTA|VODKA|Tequila|Americas|VISE|Vice' }
            foreach ($gd in $gameDirs) {
                $sDirs = Get-ChildItem -Path $gd.FullName -Directory -Recurse -Depth 4 -Filter 'scripts' -ErrorAction SilentlyContinue |
                    Where-Object { $_.FullName -notmatch '\\\.venv\\|\\Lib\\|\\site-packages\\|\\backup' }
                foreach ($sd in $sDirs) {
                    $parent = Split-Path -Parent $sd.FullName
                    if ((Test-Path (Join-Path $parent 'vise.log')) -or
                        (Test-Path (Join-Path $parent 'plugins')) -or
                        (Test-Path (Join-Path $sd.FullName 'vicefm.luau')) -or
                        (Get-ChildItem -Path $parent -Filter '*.exe' -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'vodka|tequila|americas|gta' }) -or
                        (Get-ChildItem -Path $sd.FullName -Filter '*.luau' -ErrorAction SilentlyContinue)) {
                        Add-IfScripts $sd.FullName
                    }
                }
            }
        }
    }
    return ,$found.ToArray()
}

# ------------------------------------------------------------------------------
# ШАГ 1: Автопоиск сборок GTA VI и установка Luau-скриптов радио
# ------------------------------------------------------------------------------
Write-Host '[ШАГ 1/3] Автопоиск сборок GTA VI (VODKA / Vodka Continued / Tequila / Americas / VISE)...' -ForegroundColor Yellow
$detected = Find-GameScriptsDirs
$targetDirs = @()

if ($detected.Count -gt 0) {
    Write-Host "  Найдено сборок: $($detected.Count)" -ForegroundColor Green
    for ($i = 0; $i -lt $detected.Count; $i++) {
        Write-Host "    [$($i + 1)] $($detected[$i])" -ForegroundColor White
    }
    Write-Host '  Нажмите Enter — установить во ВСЕ найденные сборки автоматически,' -ForegroundColor Gray
    Write-Host '  введите номер (например 1) или вставьте свой путь к папке игры/scripts (0 — пропустить):' -ForegroundColor DarkGray
    $sel = (Read-Host 'Выбор [Enter = Все]').Trim('"').Trim()
    if ([string]::IsNullOrWhiteSpace($sel) -or $sel -eq 'A' -or $sel -eq 'a') {
        $targetDirs = $detected
    } elseif ($sel -eq '0') {
        $targetDirs = @()
    } elseif ($sel -match '^\d+$' -and [int]$sel -ge 1 -and [int]$sel -le $detected.Count) {
        $targetDirs = @($detected[[int]$sel - 1])
    } elseif (Test-Path $sel) {
        if ((Split-Path -Leaf $sel).ToLower() -eq 'scripts') {
            $targetDirs = @($sel)
        } else {
            $sub = Get-ChildItem -Path $sel -Directory -Recurse -Depth 3 -Filter 'scripts' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($sub) { $targetDirs = @($sub.FullName) }
            else {
                $newS = Join-Path $sel 'scripts'
                New-Item -ItemType Directory -Path $newS -Force | Out-Null
                $targetDirs = @($newS)
            }
        }
    }
} else {
    Write-Host '  Сборки GTA VI в стандартных папках не найдены автоматически.' -ForegroundColor DarkYellow
    Write-Host '  Перетащите сюда папку вашего лаунчера (VODKA / Tequila / Americas) или папку scripts (Enter — пропустить):' -ForegroundColor Gray
    $manual = (Read-Host 'Путь').Trim('"').Trim()
    if ($manual -and (Test-Path $manual)) {
        if ((Split-Path -Leaf $manual).ToLower() -eq 'scripts') {
            $targetDirs = @($manual)
        } else {
            $sub = Get-ChildItem -Path $manual -Directory -Recurse -Depth 3 -Filter 'scripts' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($sub) { $targetDirs = @($sub.FullName) }
            else {
                $newS = Join-Path $manual 'scripts'
                New-Item -ItemType Directory -Path $newS -Force | Out-Null
                $targetDirs = @($newS)
            }
        }
    }
}

$viseLogPath = ''
foreach ($scriptsDir in $targetDirs) {
    Write-Host "  Устанавливаем в: $scriptsDir" -ForegroundColor Cyan
    $modFiles = @(
        @("$root\scripts\vicefm.luau",          "$scriptsDir\vicefm.luau"),
        @("$root\scripts\vi_radio_icon.luau",   "$scriptsDir\vi_radio_icon.luau"),
        @("$root\config\gta6_mods_config.json", "$scriptsDir\gta6_mods_config.json")
    )
    foreach ($pair in $modFiles) {
        $src, $dst = $pair[0], $pair[1]
        if (Test-Path $dst) { Copy-Item $dst "$dst.bak" -Force }
        Copy-Item $src $dst -Force
        Write-Host "    [OK] $(Split-Path -Leaf $dst)" -ForegroundColor Green
    }
    if (-not $viseLogPath) {
        $p1 = Split-Path -Parent $scriptsDir
        $p2 = Split-Path -Parent $p1
        foreach ($cand in @((Join-Path $p1 'vise.log'), (Join-Path $p2 'vise.log'))) {
            if (Test-Path $cand) { $viseLogPath = $cand; break }
        }
    }
}
if ($viseLogPath) {
    Write-Host "  [AUTO] Найден vise.log: $viseLogPath" -ForegroundColor DarkCyan
}
Write-Host ''

# ------------------------------------------------------------------------------
# ШАГ 2: Выбор голосов ведущих и ввод API-ключей
# ------------------------------------------------------------------------------
Write-Host '[ШАГ 2/3] Выбор голосов ведущих и API-ключей' -ForegroundColor Yellow
Write-Host ''
Write-Host '  [1] Готовые голоса ведущих (Рекомендуется — эталоны уже встроены, нужен Fish Audio + Gemini)' -ForegroundColor Green
Write-Host '  [2] Свои голоса (ваши аудиозаписи .flac/.wav или Fish Audio Voice ID)' -ForegroundColor Cyan
Write-Host '  [3] Стандартные русские голоса Gemini 3.8 (нужен только 1 бесплатный ключ Gemini)' -ForegroundColor Gray
Write-Host ''

$choice = (Read-Host 'Ваш выбор [Enter = 1]').Trim()
if ([string]::IsNullOrWhiteSpace($choice)) { $choice = '1' }

$voiceMode = 'preset_anton_nastya'
$hostAName = 'Настя'
$hostBName = 'Антон'
$fishKey   = ''
$fishVidA  = ''
$fishVidB  = ''

switch ($choice) {
    '2' {
        $voiceMode = 'custom'
        Write-Host ''
        $inA = (Read-Host 'Имя 1-го ведущего [Enter = Ведущая]').Trim()
        if ($inA) { $hostAName = $inA } else { $hostAName = 'Ведущая' }
        $inB = (Read-Host 'Имя 2-го ведущего [Enter = Ведущий]').Trim()
        if ($inB) { $hostBName = $inB } else { $hostBName = 'Ведущий' }

        Write-Host '  [A] Загрузить локальные аудиозаписи (.flac/.wav 10-30 сек) — скопируются автоматически'
        Write-Host '  [B] Указать готовые Voice ID с сайта fish.audio'
        $customType = (Read-Host 'Выберите A или B [Enter = A]').Trim().ToUpper()

        if ($customType -eq 'B') {
            $fishVidA = (Read-Host "Fish Audio Voice ID для $hostAName").Trim()
            $fishVidB = (Read-Host "Fish Audio Voice ID для $hostBName").Trim()
        } else {
            $customDir = Join-Path $radioDir 'voices\custom'
            New-Item -ItemType Directory -Path $customDir -Force | Out-Null
            Write-Host 'Перетащите сюда файл (.flac или .wav) или вставьте путь (Enter — пропустить):' -ForegroundColor Gray
            $fileA = (Read-Host "Аудиозапись голоса ($hostAName)").Trim('"').Trim()
            if ($fileA -and (Test-Path $fileA)) {
                $extA = [System.IO.Path]::GetExtension($fileA).ToLower()
                Copy-Item $fileA (Join-Path $customDir "host_a_1$extA") -Force
                $txtA = (Read-Host "Текст, произнесённый на записи (опционально, Enter пропустить)").Trim()
                if ($txtA) { Set-Content -Path (Join-Path $customDir 'host_a_1.txt') -Value $txtA -Encoding UTF8 }
                Write-Host "  [OK] Голос $hostAName добавлен!" -ForegroundColor Green
            }
            $fileB = (Read-Host "Аудиозапись голоса ($hostBName)").Trim('"').Trim()
            if ($fileB -and (Test-Path $fileB)) {
                $extB = [System.IO.Path]::GetExtension($fileB).ToLower()
                Copy-Item $fileB (Join-Path $customDir "host_b_1$extB") -Force
                $txtB = (Read-Host "Текст, произнесённый на записи (опционально, Enter пропустить)").Trim()
                if ($txtB) { Set-Content -Path (Join-Path $customDir 'host_b_1.txt') -Value $txtB -Encoding UTF8 }
                Write-Host "  [OK] Голос $hostBName добавлен!" -ForegroundColor Green
            }
        }
    }
    '3' {
        $voiceMode = 'gemini_default'
        Write-Host '  [OK] Режим: стандартные русские голоса Gemini 3.8.' -ForegroundColor Gray
    }
    default {
        $voiceMode = 'preset_anton_nastya'
        Write-Host '  [OK] Режим: готовые голоса ведущих (эталоны уже встроены!).' -ForegroundColor Green
    }
}

Write-Host ''
Write-Host 'Ключи сохраняются ТОЛЬКО локально на вашем ПК в radio\.env.' -ForegroundColor Gray
$geminiKey = (Read-Host 'Google Gemini API Key (бесплатно: https://aistudio.google.com/apikey)').Trim()

if ($voiceMode -ne 'gemini_default') {
    $fishKey = (Read-Host 'Fish Audio API Key (https://fish.audio/app/api-keys/)').Trim()
    if ([string]::IsNullOrWhiteSpace($fishKey)) {
        Write-Host '  [!] Fish Audio ключ не указан — радио автоматически переключится на голоса Gemini 3.8.' -ForegroundColor Yellow
    }
}

$station = (Read-Host 'Название вашей радиостанции [Enter = Русский Вайс-Сити]').Trim()
if ([string]::IsNullOrWhiteSpace($station)) { $station = 'Русский Вайс-Сити' }

$envContent = @"
VOICE_MODE=$voiceMode
GEMINI_API_KEY=$geminiKey
FISH_API_KEY=$fishKey
FISH_VOICE_HOST_A=$fishVidA
FISH_VOICE_HOST_B=$fishVidB
VISE_LOG_PATH=$viseLogPath
RADIO_LOG_PATH=
STATION_NAME=$station
HOST_A_NAME=$hostAName
HOST_B_NAME=$hostBName
"@
Set-Content -Path $envFile -Value $envContent -Encoding UTF8
Write-Host "  [OK] Настройки сохранены в radio\.env" -ForegroundColor Green
Write-Host ''

# ------------------------------------------------------------------------------
# ШАГ 3: Проверка встроенного комплекта Python (или автоустановка, если скачан исходник) + ярлык
# ------------------------------------------------------------------------------
Write-Host '[ШАГ 3/3] Финальная настройка и создание ярлыка...' -ForegroundColor Yellow
$bundledPy = Join-Path $radioDir 'runtime\python.exe'
if (Test-Path $bundledPy) {
    Write-Host '  [OK] Всё уже в комплекте (встроенный портативный Python + все библиотеки готовы)!' -ForegroundColor Green
} else {
    $pyExe = Ensure-Python
    Write-Host "  [OK] Python: $pyExe" -ForegroundColor Green

    $venvDir = Join-Path $radioDir '.venv'
    if (-not (Test-Path $venvDir)) {
        Write-Host '  Создаём изолированное окружение radio\.venv...' -ForegroundColor Gray
        & $pyExe -m venv $venvDir
    }
    $pip = Join-Path $venvDir 'Scripts\pip.exe'
    Write-Host '  Устанавливаем библиотеки (numpy, aiohttp, soundfile, pycaw, dotenv)...' -ForegroundColor Gray
    & $pip install --upgrade pip -q
    & $pip install -r (Join-Path $radioDir 'requirements.txt') -q
    Write-Host '  [OK] Все библиотеки установлены!' -ForegroundColor Green
}

# Создаём ярлык запуска на Рабочем столе
try {
    $ws   = New-Object -ComObject WScript.Shell
    $desk = [Environment]::GetFolderPath('Desktop')
    $lnk  = $ws.CreateShortcut((Join-Path $desk 'ViceFM AI Radio (GTA VI).lnk'))
    $lnk.TargetPath       = Join-Path $root 'Start-Radio.cmd'
    $lnk.WorkingDirectory = $root
    $lnk.Description      = 'Запуск ViceFM Live AI Radio для GTA VI'
    $lnk.Save()
    Write-Host '  [OK] Ярлык создан на рабочем столе: ViceFM AI Radio (GTA VI)' -ForegroundColor Green
} catch {}

Write-Host ''
Write-Host '====================================================================' -ForegroundColor Cyan
Write-Host '  ВСЁ ГОТОВО! УСТАНОВКА ПОЛНОСТЬЮ ЗАВЕРШЕНА!                        ' -ForegroundColor Green
Write-Host '====================================================================' -ForegroundColor Cyan
Write-Host "  Станция       : $station" -ForegroundColor White
Write-Host "  Режим голосов : $voiceMode" -ForegroundColor White
Write-Host ''
Write-Host 'Как запускать:' -ForegroundColor Yellow
Write-Host '  1. Откройте десктопную Яндекс Музыку, включите плейлист и поставьте на паузу.' -ForegroundColor White
Write-Host '  2. Запустите ярлык «ViceFM AI Radio (GTA VI)» на рабочем столе (или Start-Radio.cmd).' -ForegroundColor White
Write-Host '  3. Запустите GTA VI — в машине переключитесь на вашу радиостанцию!' -ForegroundColor White
Write-Host ''
