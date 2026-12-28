# Interactive API Key & Python Environment Setup Wizard for ViceFM Live AI Radio
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$radioDir = Join-Path $root 'radio'
$envFile = Join-Path $radioDir '.env'

Write-Host '============================================================' -ForegroundColor Cyan
Write-Host '  ViceFM Live AI Radio — Настройка API-ключей и окружения   ' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ''
Write-Host 'Ваши ключи сохраняются ТОЛЬКО локально в radio\.env и никуда не отправляются.' -ForegroundColor Gray
Write-Host ''

$geminiKey = Read-Host '1) Введите ваш Google Gemini API Key (https://aistudio.google.com/apikey)'
$fishKey   = Read-Host '2) Введите ваш Fish Audio API Key (опционально, Enter чтобы пропустить)'
$station   = Read-Host '3) Название радиостанции [Enter = Русский Вайс-Сити]'
if ([string]::IsNullOrWhiteSpace($station)) { $station = 'Русский Вайс-Сити' }

$content = @"
GEMINI_API_KEY=$($geminiKey.Trim())
FISH_API_KEY=$($fishKey.Trim())
FISH_VOICE_HOST_A=
FISH_VOICE_HOST_B=
VISE_LOG_PATH=
RADIO_LOG_PATH=
STATION_NAME=$station
HOST_A_NAME=Настя
HOST_B_NAME=Антон
"@

Set-Content -Path $envFile -Value $content -Encoding UTF8
Write-Host "[OK] Ключи сохранены в: $envFile" -ForegroundColor Green

$installPy = Read-Host 'Установить Python-зависимости в radio\.venv сейчас? (Y/n)'
if ($installPy -ne 'n' -and $installPy -ne 'N') {
    $venvDir = Join-Path $radioDir '.venv'
    if (-not (Test-Path $venvDir)) {
        Write-Host 'Создаём виртуальное окружение Python...' -ForegroundColor Yellow
        python -m venv $venvDir
    }
    $pip = Join-Path $venvDir 'Scripts\pip.exe'
    & $pip install -r (Join-Path $radioDir 'requirements.txt')
    Write-Host '[OK] Зависимости установлены! Запускайте радио командой:' -ForegroundColor Green
    Write-Host "     `"$venvDir\Scripts\python.exe`" `"$radioDir\radio_companion.py`"" -ForegroundColor White
}
