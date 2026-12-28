# Interactive Installer for GTA VI Living Vice Mods (VISE Luau Scripts)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host '============================================================' -ForegroundColor Cyan
Write-Host '  GTA VI Living Vice Mods — Установка Luau-модов в VISE     ' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ''
$scriptsDir = Read-Host 'Укажите путь к папке scripts вашего VISE (например: D:\Games\GTA6\VODKA\...\scripts)'
$scriptsDir = $scriptsDir.Trim('"').Trim()

if (-not (Test-Path $scriptsDir)) {
    Write-Error "Папка не найдена: $scriptsDir"
    exit 1
}

$files = @(
    @("$root\scripts\DynamicWardrobe.luau", "$scriptsDir\DynamicWardrobe.luau"),
    @("$root\scripts\FreeOrbitCam.luau",    "$scriptsDir\FreeOrbitCam.luau"),
    @("$root\scripts\vicefm.luau",          "$scriptsDir\vicefm.luau"),
    @("$root\scripts\vi_radio_icon.luau",   "$scriptsDir\vi_radio_icon.luau"),
    @("$root\config\gta6_mods_config.json", "$scriptsDir\gta6_mods_config.json")
)

foreach ($pair in $files) {
    $src, $dst = $pair[0], $pair[1]
    if (Test-Path $dst) {
        Copy-Item $dst "$dst.bak" -Force
        Write-Host "[BACKUP] Создан бэкап: $dst.bak" -ForegroundColor DarkGray
    }
    Copy-Item $src $dst -Force
    Write-Host "[OK] Установлен: $(Split-Path -Leaf $dst)" -ForegroundColor Green
}

Write-Host ''
Write-Host 'Готово! Запускайте игру — DynamicWardrobe 3.0, FreeOrbitCam и ViceFM Telemetry подхватятся автоматически.' -ForegroundColor Cyan
