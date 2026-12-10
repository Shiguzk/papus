[CmdletBinding()]
param(
    [string]$Source
)

. (Join-Path $PSScriptRoot 'common.ps1')
$cfg = Get-LauncherConfig
$paths = Get-PackPaths $cfg
if (-not $Source) { $Source = $cfg.ClientSource }
if (-not (Test-Path -LiteralPath $Source)) { throw "No existe la instancia de origen: $Source" }

Write-Step "Exportando cliente desde $Source"
foreach ($d in @('pack\mods','pack\config','pack\resourcepacks','pack\shaderpacks','seed')) {
    New-Item -ItemType Directory -Force -Path (Join-Path $paths.PackRoot $d) | Out-Null
}

function Copy-Tree {
    param([string]$From, [string]$To, [string[]]$ExcludeFiles, [string[]]$ExcludeDirs)

    if (-not (Test-Path -LiteralPath $From)) { Write-Warn2 "No existe: $From"; return }
    $rcArgs = @($From, $To, '/MIR', '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/R:1', '/W:1')
    $ExcludeFiles += @('desktop.ini', 'Thumbs.db', '.DS_Store')
    $rcArgs += '/XF'
    $rcArgs += $ExcludeFiles
    if ($ExcludeDirs) {
        $rcArgs += '/XD'
        $rcArgs += $ExcludeDirs
    }
    & robocopy @rcArgs | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "robocopy fallo ($LASTEXITCODE) copiando $From" }
    Write-Ok "$From -> $To"
}

Copy-Tree (Join-Path $Source 'mods') (Join-Path $paths.PackRoot 'pack\mods') -ExcludeFiles @('servercore-*.jar')
Copy-Tree (Join-Path $Source 'config') (Join-Path $paths.PackRoot 'pack\config') -ExcludeFiles $cfg.ConfigExcludeFiles -ExcludeDirs $cfg.ConfigExcludeDirs
Copy-Tree (Join-Path $Source 'resourcepacks') (Join-Path $paths.PackRoot 'pack\resourcepacks')
Copy-Tree (Join-Path $Source 'shaderpacks') (Join-Path $paths.PackRoot 'pack\shaderpacks') -ExcludeFiles @('*.txt')

$optSrc = Join-Path $Source 'options.txt'
if (Test-Path -LiteralPath $optSrc) {
    Copy-Item -LiteralPath $optSrc -Destination (Join-Path $paths.Seed 'options.txt') -Force
    Write-Ok "seed: options.txt"
} else {
    Write-Warn2 "No existe options.txt en el cliente (se omite)"
}

if (-not $cfg.ServerAddress) {
    Write-Warn2 "ServerAddress vacia en config.json: no se genera servers.dat"
} else {
    & (Join-Path $PSScriptRoot 'New-ServersDat.ps1') -Address $cfg.ServerAddress -Name $cfg.PackName -Path (Join-Path $paths.Seed 'servers.dat')
    Write-Ok "seed: servers.dat -> $($cfg.ServerAddress)"
}

$mods = (Get-ChildItem -LiteralPath (Join-Path $paths.PackRoot 'pack\mods') -File -Filter *.jar).Count
$size = [math]::Round(((Get-ChildItem -LiteralPath $paths.Content -Recurse -File | Measure-Object Length -Sum).Sum / 1MB), 1)
Write-Step "Listo: $mods mods, $size MB en $($paths.Content)"
