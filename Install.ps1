# ==============================================================================
# GTA VI Living Vice Mods — Единый интерактивный установщик
# Устанавливает Luau-моды (DynamicWardrobe 3.0, FreeOrbitCam, ViceFM),
# настраивает голоса ведущих (Готовые голоса / Свои голоса / Gemini 3.8),
# сохраняет API-ключи локально в radio\.env и разворачивает Python-окружение.
# ==============================================================================
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$root     = Split-Path -Parent $MyInvocation.MyCommand.Path
$radioDir = Join-Path $root 'radio'
$envFile  = Join-Path $radioDir '.env'

Clear-Host
Write-Host '====================================================================' -ForegroundColor Cyan
Write-Host '   GTA VI Living Vice Mods — Единый установщик модов и ИИ-радио     ' -ForegroundColor Cyan
Write-Host '====================================================================' -ForegroundColor Cyan
Write-Host ''

# ------------------------------------------------------------------------------
# ШАГ 1: Установка Luau-модов в игру (VODKA / Vodka Continued / Tequila / VISE)
# ------------------------------------------------------------------------------
Write-Host '[ШАГ 1/3] Установка Luau-скриптов в игру (все сборки с VISE)' -ForegroundColor Yellow
Write-Host 'Поддерживаются: VODKA (все версии), Vodka Continued, Tequila, Americas и любые сборки с VISE.' -ForegroundColor Gray
Write-Host 'Укажите папку игры/лаунчера ИЛИ сразу папку scripts (Enter — пропустить и настроить только радио):' -ForegroundColor DarkGray
$inputDir = (Read-Host 'Путь к папке лаунчера или scripts').Trim('"').Trim()

$scriptsDir = ''
$viseLogPath = ''
if (-not [string]::IsNullOrWhiteSpace($inputDir)) {
    if (-not (Test-Path $inputDir)) {
        Write-Host "[!] Папка не найдена: $inputDir" -ForegroundColor Red
        exit 1
    }
    # Автоматический поиск папки scripts для любых версий декомпиляторов/лаунчеров
    if ((Split-Path -Leaf $inputDir).ToLower() -eq 'scripts') {
        $scriptsDir = $inputDir
    } else {
        $candidates = @(
            (Join-Path $inputDir 'scripts'),
            (Join-Path $inputDir 'app\scripts'),
            (Join-Path $inputDir 'VISE\scripts'),
            (Join-Path $inputDir 'plugins\scripts'),
            (Join-Path $inputDir 'Radio\scripts')
        )
        foreach ($c in $candidates) {
            if (Test-Path $c) { $scriptsDir = $c; break }
        }
        if (-not $scriptsDir) {
            $found = Get-ChildItem -Path $inputDir -Directory -Recurse -Depth 3 -Filter 'scripts' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) { $scriptsDir = $found.FullName }
        }
        if (-not $scriptsDir) {
            $scriptsDir = Join-Path $inputDir 'scripts'
            New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
            Write-Host "  [NEW] Создана папка: $scriptsDir" -ForegroundColor DarkCyan
        } else {
            Write-Host "  [AUTO] Найдена папка scripts: $scriptsDir" -ForegroundColor DarkCyan
        }
    }
    $modFiles = @(
        @("$root\scripts\DynamicWardrobe.luau", "$scriptsDir\DynamicWardrobe.luau"),
        @("$root\scripts\FreeOrbitCam.luau",    "$scriptsDir\FreeOrbitCam.luau"),
        @("$root\scripts\vicefm.luau",          "$scriptsDir\vicefm.luau"),
        @("$root\scripts\vi_radio_icon.luau",   "$scriptsDir\vi_radio_icon.luau"),
        @("$root\config\gta6_mods_config.json", "$scriptsDir\gta6_mods_config.json")
    )
    foreach ($pair in $modFiles) {
        $src, $dst = $pair[0], $pair[1]
        if (Test-Path $dst) {
            Copy-Item $dst "$dst.bak" -Force
            Write-Host "  [BACKUP] $dst.bak" -ForegroundColor DarkGray
        }
        Copy-Item $src $dst -Force
        Write-Host "  [OK] Установлен: $(Split-Path -Leaf $dst)" -ForegroundColor Green
    }
    # Попробуем автоматически найти vise.log рядом с папкой scripts
    $parentDir = Split-Path -Parent $scriptsDir
    foreach ($cand in @((Join-Path $parentDir 'vise.log'), (Join-Path (Split-Path -Parent $parentDir) 'vise.log'), (Join-Path $inputDir 'vise.log'))) {
        if (Test-Path $cand) {
            $viseLogPath = $cand
            Write-Host "  [AUTO] Найден vise.log: $viseLogPath" -ForegroundColor DarkCyan
            break
        }
    }
} else {
    Write-Host '  [ПРОПУЩЕНО] Установка Luau-модов пропущена.' -ForegroundColor DarkGray
}

Write-Host ''

# ------------------------------------------------------------------------------
# ШАГ 2: Выбор голосов ведущих ИИ-радио и настройка API-ключей
# ------------------------------------------------------------------------------
Write-Host '[ШАГ 2/3] Настройка ViceFM Live AI Radio и выбор голосов' -ForegroundColor Yellow
Write-Host ''
Write-Host 'Выберите голоса ведущих для вашей радиостанции:' -ForegroundColor White
Write-Host '  [1] Готовые голоса ведущих (Рекомендуется — встроенные эталоны + Fish Audio)' -ForegroundColor Green
Write-Host '  [2] Подключить СВОИ голоса (ваши аудиозаписи .flac/.wav или Fish Audio Voice ID)' -ForegroundColor Cyan
Write-Host '  [3] Стандартные русские голоса Gemini 3.8 (нужен только 1 бесплатный ключ Gemini)' -ForegroundColor Gray
Write-Host ''

$choice = (Read-Host 'Ваш выбор [1 / 2 / 3, по умолчанию 1]').Trim()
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
        Write-Host '--- Настройка собственных голосов (Fish Audio) ---' -ForegroundColor Cyan
        $inA = (Read-Host 'Имя 1-го ведущего [Enter = Настя]').Trim()
        if ($inA) { $hostAName = $inA }
        $inB = (Read-Host 'Имя 2-го ведущего [Enter = Антон]').Trim()
        if ($inB) { $hostBName = $inB }

        Write-Host ''
        Write-Host 'Как вы хотите подключить свои голоса?' -ForegroundColor White
        Write-Host '  [A] Загрузить локальные аудиозаписи (10-30 сек .flac или .wav) — установщик скопирует их сам'
        Write-Host '  [B] Указать готовые Voice ID из личного кабинета fish.audio'
        $customType = (Read-Host 'Выберите A или B [Enter = A]').Trim().ToUpper()

        if ($customType -eq 'B') {
            $fishVidA = (Read-Host "Fish Audio Voice ID для $hostAName").Trim()
            $fishVidB = (Read-Host "Fish Audio Voice ID для $hostBName").Trim()
        } else {
            $customDir = Join-Path $radioDir 'voices\custom'
            New-Item -ItemType Directory -Path $customDir -Force | Out-Null

            Write-Host 'Перетащите сюда файл (.flac или .wav) или вставьте путь. Enter — пропустить.' -ForegroundColor Gray
            $fileA = (Read-Host "Аудиозапись голоса $hostAName").Trim('"').Trim()
            if ($fileA -and (Test-Path $fileA)) {
                $extA = [System.IO.Path]::GetExtension($fileA).ToLower()
                Copy-Item $fileA (Join-Path $customDir "host_a_1$extA") -Force
                $txtA = (Read-Host "Текст, который произнесён на записи $hostAName (опционально, Enter чтобы пропустить)").Trim()
                if ($txtA) { Set-Content -Path (Join-Path $customDir 'host_a_1.txt') -Value $txtA -Encoding UTF8 }
                Write-Host "  [OK] Голос $hostAName скопирован в radio\voices\custom\" -ForegroundColor Green
            }
            $fileB = (Read-Host "Аудиозапись голоса $hostBName").Trim('"').Trim()
            if ($fileB -and (Test-Path $fileB)) {
                $extB = [System.IO.Path]::GetExtension($fileB).ToLower()
                Copy-Item $fileB (Join-Path $customDir "host_b_1$extB") -Force
                $txtB = (Read-Host "Текст, который произнесён на записи $hostBName (опционально, Enter чтобы пропустить)").Trim()
                if ($txtB) { Set-Content -Path (Join-Path $customDir 'host_b_1.txt') -Value $txtB -Encoding UTF8 }
                Write-Host "  [OK] Голос $hostBName скопирован в radio\voices\custom\" -ForegroundColor Green
            }
        }
    }
    '3' {
        $voiceMode = 'gemini_default'
        Write-Host ''
        Write-Host 'Выбран режим: стандартные русские голоса Gemini 3.8 (Fish Audio не требуется).' -ForegroundColor Gray
    }
    default {
        $voiceMode = 'preset_anton_nastya'
        Write-Host ''
        Write-Host 'Выбран режим: готовые голоса ведущих (эталоны уже встроены в архив!).' -ForegroundColor Green
    }
}

Write-Host ''
Write-Host 'Ваши API-ключи сохраняются ТОЛЬКО локально в radio\.env и никуда не отправляются.' -ForegroundColor Gray
$geminiKey = (Read-Host 'Введите Google Gemini API Key (бесплатно: https://aistudio.google.com/apikey)').Trim()

if ($voiceMode -ne 'gemini_default') {
    $fishKey = (Read-Host 'Введите Fish Audio API Key (https://fish.audio/app/api-keys/)').Trim()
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
Write-Host "  [OK] Конфигурация сохранена в: $envFile" -ForegroundColor Green
Write-Host ''

# ------------------------------------------------------------------------------
# ШАГ 3: Установка Python-окружения и зависимостей
# ------------------------------------------------------------------------------
Write-Host '[ШАГ 3/3] Установка Python-зависимостей для ИИ-радио' -ForegroundColor Yellow
$installPy = (Read-Host 'Создать radio\.venv и установить зависимости сейчас? [Y/n]').Trim()
if ($installPy -ne 'n' -and $installPy -ne 'N') {
    $pyCmd = Get-Command python -ErrorAction SilentlyContinue
    if (-not $pyCmd) {
        Write-Host '[!] Python не найден в PATH. Установите Python 3.10+ с https://www.python.org/downloads/ (галочка Add to PATH) и запустите Install.cmd снова.' -ForegroundColor Red
        exit 1
    }
    $venvDir = Join-Path $radioDir '.venv'
    if (-not (Test-Path $venvDir)) {
        Write-Host '  Создаём виртуальное окружение radio\.venv...' -ForegroundColor Gray
        & python -m venv $venvDir
    }
    $pip = Join-Path $venvDir 'Scripts\pip.exe'
    Write-Host '  Устанавливаем библиотеки из radio\requirements.txt...' -ForegroundColor Gray
    & $pip install --upgrade pip -q
    & $pip install -r (Join-Path $radioDir 'requirements.txt')
    Write-Host '  [OK] Все зависимости установлены!' -ForegroundColor Green
}

Write-Host ''
Write-Host '====================================================================' -ForegroundColor Cyan
Write-Host '  УСТАНОВКА ЗАВЕРШЕНА!                                              ' -ForegroundColor Green
Write-Host '====================================================================' -ForegroundColor Cyan
Write-Host "  Режим голосов : $voiceMode ($hostAName и $hostBName)" -ForegroundColor White
Write-Host "  Станция       : $station" -ForegroundColor White
Write-Host ''
Write-Host 'Как запускать:' -ForegroundColor Yellow
Write-Host '  1. Откройте Яндекс Музыку (или Spotify / браузер) и поставьте трек на паузу.' -ForegroundColor White
Write-Host '  2. Дважды кликните Start-Radio.cmd — запустится ИИ-радио.' -ForegroundColor White
Write-Host '  3. Запустите GTA VI — в машине переключитесь на вашу станцию!' -ForegroundColor White
Write-Host ''
