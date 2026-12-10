# common.ps1 - funciones compartidas del Papus Launcher
$script:LauncherRoot = Split-Path -Parent $PSScriptRoot

function Get-LauncherConfig {
    param([string]$Path = (Join-Path $script:LauncherRoot 'config.json'))
    if (-not (Test-Path -LiteralPath $Path)) { throw "No existe $Path" }
    Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Get-PackPaths {
    param($Config)
    [pscustomobject]@{
        Root     = $script:LauncherRoot
        PackRoot = Join-Path $script:LauncherRoot ('packs\' + $Config.PackId)
        Content  = Join-Path $script:LauncherRoot ('packs\' + $Config.PackId + '\pack')
        Seed     = Join-Path $script:LauncherRoot ('packs\' + $Config.PackId + '\seed')
        Build    = Join-Path $script:LauncherRoot ('build\' + $Config.PackId)
        History  = Join-Path $script:LauncherRoot ('build\history\' + $Config.PackId)
        Dist     = Join-Path $script:LauncherRoot 'dist'
        Vendor   = Join-Path $script:LauncherRoot 'vendor'
    }
}

function Write-Step($Message) { Write-Host ""; Write-Host "==> $Message" -ForegroundColor Cyan }
function Write-Ok($Message)   { Write-Host "  OK  $Message" -ForegroundColor Green }
function Write-Warn2($Message){ Write-Host "  !!  $Message" -ForegroundColor Yellow }

function Get-Rclone {
    $cmd = Get-Command rclone -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    # winget no actualiza el PATH de procesos ya abiertos: buscar la instalacion
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\rclone.exe')
    ) + @(Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages') -Recurse -Filter 'rclone.exe' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
    $found = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
    if ($found) { return $found }

    throw "No se encontro rclone. Instalalo con 'winget install Rclone.Rclone' y configura el remoto R2 (ver README.md)."
}
