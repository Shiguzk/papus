[CmdletBinding()]
param(
    [switch]$SkipBuild,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')
$cfg = Get-LauncherConfig
$paths = Get-PackPaths $cfg

if (-not $SkipBuild) {
    & (Join-Path $PSScriptRoot 'build-launcher.ps1') | Out-Host
}

$zip = Get-ChildItem -LiteralPath $paths.Dist -Filter 'PapusLauncher-*.zip' -File |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $zip) { throw "No hay ningun PapusLauncher-*.zip en $($paths.Dist)" }

$remoteBase = ($cfg.R2Remote.TrimEnd('/') + '/launcher')
$remoteName = ($remoteBase + '/PapusLauncher.zip')
$args = @(
    'copyto', $zip.FullName, $remoteName,
    '--header-upload', 'Cache-Control: no-cache',
    '--stats-one-line', '-v'
)

Write-Step "Publicando $($zip.Name) ($([math]::Round($zip.Length/1MB,1)) MB) en $remoteName"
if ($DryRun) {
    Write-Host ("rclone " + ($args -join ' '))
} else {
    $rclone = Get-Rclone
    & $rclone @args
    if ($LASTEXITCODE -ne 0) { throw "rclone fallo subiendo el launcher ($LASTEXITCODE)" }
}

$url = ($cfg.PublicBaseUrl.TrimEnd('/') -replace '/papus$', '/launcher/PapusLauncher.zip')

# --- Auto-update: core + version.json ---
$coreZip = Join-Path $paths.Dist 'launcher-core.zip'
if (Test-Path -LiteralPath $coreZip) {
    $coreRemote = ($remoteBase + '/launcher-core.zip')
    Write-Step "Publicando core de update ($([math]::Round((Get-Item -LiteralPath $coreZip).Length / 1MB, 1)) MB)"
    if (-not $DryRun) {
        $rclone = Get-Rclone
        & $rclone copyto $coreZip $coreRemote --header-upload 'Cache-Control: no-cache' --stats-one-line | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "rclone fallo subiendo launcher-core.zip ($LASTEXITCODE)" }
    }

    $hash = (Get-FileHash -LiteralPath $coreZip -Algorithm SHA256).Hash.ToLower()
    $version = [string]$cfg.LauncherVersion
    $versionJson = @"
{
  "version": "$version",
  "sha256": "$hash",
  "date": "$(Get-Date -Format 'yyyy-MM-dd HH:mm')"
}
"@
    $versionPath = Join-Path $paths.Dist 'version.json'
    [IO.File]::WriteAllText($versionPath, $versionJson, (New-Object System.Text.UTF8Encoding($false)))
    $versionRemote = ($remoteBase + '/version.json')
    Write-Step "Publicando version.json ($version)"
    if (-not $DryRun) {
        $rclone = Get-Rclone
        & $rclone copyto $versionPath $versionRemote --header-upload 'Cache-Control: no-cache' --stats-one-line | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "rclone fallo subiendo version.json ($LASTEXITCODE)" }
    }
} else {
    Write-Warn2 "no hay launcher-core.zip: los clientes no van a autoactualizarse"
}

Write-Step "Link para jugadores: $url"
Write-Step "Auto-update: $($url -replace 'PapusLauncher.zip$','version.json')"
