[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$SkipBuild
)

. (Join-Path $PSScriptRoot 'common.ps1')
$cfg = Get-LauncherConfig
$paths = Get-PackPaths $cfg

if (-not $cfg.PublicBaseUrl -or $cfg.PublicBaseUrl -like '*REEMPLAZAR*') {
    Write-Warn2 "PublicBaseUrl no esta configurada en config.json (el pack igual se genera)."
}

if (-not $SkipBuild) {
    & (Join-Path $PSScriptRoot 'build-pack.ps1') | Out-Host
}

$manifest = Get-Content -LiteralPath (Join-Path $paths.Build 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$remotePath = ($cfg.R2Remote.TrimEnd('/') + '/' + $cfg.PackPrefix)
if (-not $DryRun) { $rclone = Get-Rclone }

Write-Step "Subiendo archivos a $remotePath (solo cambios)"
$fileArgs = @(
    'copy', $paths.Content, $remotePath,
    '--checksum',
    '--exclude', 'desktop.ini',
    '--exclude', 'Thumbs.db',
    '--header-upload', 'Cache-Control: public, max-age=31536000, immutable',
    '--stats-one-line', '-v'
)
if ($DryRun) {
    Write-Host ("rclone " + ($fileArgs -join ' '))
} else {
    & $rclone @fileArgs
    if ($LASTEXITCODE -ne 0) { throw "rclone fallo subiendo archivos ($LASTEXITCODE)" }
    Write-Ok "archivos subidos"
}

Write-Step "Publicando metadatos (al final, sin cache)"
foreach ($name in @('index.toml', 'pack.toml')) {
    $argsMeta = @(
        'copyto', (Join-Path $paths.Build $name), ($remotePath + '/' + $name),
        '--header-upload', 'Cache-Control: no-cache',
        '-v'
    )
    if ($DryRun) {
        Write-Host ("rclone " + ($argsMeta -join ' '))
    } else {
        & $rclone @argsMeta
        if ($LASTEXITCODE -ne 0) { throw "rclone fallo subiendo $name ($LASTEXITCODE)" }
        Write-Ok "$name publicado"
    }
}

$hist = Join-Path $paths.History $manifest.version
New-Item -ItemType Directory -Force -Path $hist | Out-Null
foreach ($name in @('index.toml', 'pack.toml', 'manifest.json')) {
    Copy-Item -LiteralPath (Join-Path $paths.Build $name) -Destination (Join-Path $hist $name) -Force
}
Write-Ok "historial guardado en $hist"

if (-not $DryRun -and $cfg.PublicBaseUrl -and $cfg.PublicBaseUrl -notlike '*REEMPLAZAR*') {
    & (Join-Path $PSScriptRoot 'verify-pack.ps1') -BaseUrl $cfg.PublicBaseUrl -Sample 5 | Out-Host
}

Write-Step "Listo. Pack: $($manifest.packUrl)"
Write-Host "  version: $($manifest.version)  archivos: $($manifest.fileCount)  tamano: $($manifest.totalMb) MB"
Write-Host "  rollback: volver a subir build\history\<version>\{index,pack}.toml"
