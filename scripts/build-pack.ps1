[CmdletBinding()]
param(
    [string]$Version
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'common.ps1')
$cfg = Get-LauncherConfig
$paths = Get-PackPaths $cfg

if (-not (Test-Path -LiteralPath $paths.Content)) { throw "No existe la carpeta del pack: $($paths.Content)" }
$fileList = @(Get-ChildItem -LiteralPath $paths.Content -Recurse -File -ErrorAction SilentlyContinue)
if ($fileList.Count -eq 0) { throw "El pack esta vacio. Corre primero export-client.ps1" }

if (-not $Version) { $Version = (Get-Date -Format 'yyyy.MM.dd-HHmm') }
New-Item -ItemType Directory -Force -Path $paths.Build | Out-Null

Write-Step "Generando indice ($($fileList.Count) archivos)"

$skip = @('desktop.ini', 'thumbs.db', '.ds_store')
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('hash-format = "sha256"')

$total = 0L
$i = 0
foreach ($f in ($fileList | Sort-Object FullName)) {
    if ($skip -contains $f.Name.ToLower()) { continue }
    $i++
    if (($i % 100) -eq 0) { Write-Host "  ... $i/$($fileList.Count)" }
    $rel = $f.FullName.Substring($paths.Content.Length + 1).Replace('\', '/')
    $hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLower()
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('[[files]]')
    [void]$sb.AppendLine('file = "' + $rel + '"')
    [void]$sb.AppendLine('hash = "' + $hash + '"')
    $total += $f.Length
}

$utf8 = New-Object System.Text.UTF8Encoding($false)

[IO.File]::WriteAllText((Join-Path $paths.Build 'index.toml'), $sb.ToString(), $utf8)
$indexHash = (Get-FileHash -LiteralPath (Join-Path $paths.Build 'index.toml') -Algorithm SHA256).Hash.ToLower()

$packToml = @"
name = "$($cfg.PackName)"
author = "$($cfg.PackAuthor)"
version = "$Version"
pack-format = "packwiz:1.1.0"

[index]
file = "index.toml"
hash = "$indexHash"
hash-format = "sha256"

[versions]
minecraft = "$($cfg.MinecraftVersion)"
neoforge = "$($cfg.NeoForgeVersion)"
"@
[IO.File]::WriteAllText((Join-Path $paths.Build 'pack.toml'), $packToml, $utf8)

$manifest = [pscustomobject]@{
    version    = $Version
    createdAt  = (Get-Date).ToString('o')
    fileCount  = $i
    totalBytes = $total
    totalMb    = [math]::Round($total / 1MB, 1)
    packUrl    = ($cfg.PublicBaseUrl.TrimEnd('/') + '/pack.toml')
}
$manifest | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $paths.Build 'manifest.json') -Encoding UTF8

Write-Ok "version $Version, $i archivos, $($manifest.totalMb) MB"
Write-Ok "URL futura: $($manifest.packUrl)"
