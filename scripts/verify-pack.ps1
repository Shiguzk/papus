[CmdletBinding()]
param(
    [string]$BaseUrl,
    [int]$Sample = 6,
    [switch]$All,
    [string]$CheckFile
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # sin esto Invoke-WebRequest va lentisimo archivo por archivo
. (Join-Path $PSScriptRoot 'common.ps1')
$cfg = Get-LauncherConfig
if (-not $BaseUrl) { $BaseUrl = $cfg.PublicBaseUrl }
$BaseUrl = $BaseUrl.TrimEnd('/')

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('papus-verify-' + [guid]::NewGuid().ToString('n').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

function Get-RemoteFile([string]$Url, [string]$Dest) {
    Invoke-WebRequest -Uri $Url -OutFile $Dest -UseBasicParsing -TimeoutSec 300
}

function Get-SectionHash([string]$Toml, [string]$Section, [string]$Key) {
    $inSection = $false
    foreach ($line in ($Toml -split '\r?\n')) {
        if ($line -match '^\s*\[([^\]]+)\]\s*$') { $inSection = ($matches[1] -eq $Section); continue }
        if ($inSection -and $line -match ('^\s*' + [regex]::Escape($Key) + '\s*=\s*"([^"]+)"')) { return $matches[1] }
    }
    return $null
}

try {
    Write-Step "Verificando $BaseUrl"

    $packTmp = Join-Path $tmp 'pack.toml'
    Get-RemoteFile -Url ($BaseUrl + '/pack.toml') -Dest $packTmp
    $pack = Get-Content -LiteralPath $packTmp -Raw -Encoding UTF8
    Write-Ok "pack.toml responde"

    $indexFile = Get-SectionHash $pack 'index' 'file'
    $indexHash = Get-SectionHash $pack 'index' 'hash'
    if (-not $indexFile) { throw "pack.toml no declara [index] file" }
    if (-not $indexHash) { throw "pack.toml no declara [index] hash (el instalador lo rechaza)" }

    $indexTmp = Join-Path $tmp 'index.toml'
    Get-RemoteFile -Url ($BaseUrl + '/' + $indexFile) -Dest $indexTmp
    $realIndexHash = (Get-FileHash -LiteralPath $indexTmp -Algorithm SHA256).Hash.ToLower()

    if ($realIndexHash -ne $indexHash.ToLower()) {
        throw "El hash de index.toml no coincide (pack.toml=$indexHash, real=$realIndexHash). Se subio el indice antes que los archivos."
    }
    Write-Ok "index.toml coincide con el hash de pack.toml"

    $indexText = Get-Content -LiteralPath $indexTmp -Raw -Encoding UTF8
    $entries = @()
    $current = $null
    foreach ($line in ($indexText -split '\r?\n')) {
        if ($line -match '^\s*\[\[files\]\]') { if ($current) { $entries += $current }; $current = @{}; continue }
        if ($current -and $line -match '^\s*file\s*=\s*"(.+)"') { $current.file = $matches[1] }
        if ($current -and $line -match '^\s*hash\s*=\s*"(.+)"') { $current.hash = $matches[1] }
    }
    if ($current) { $entries += $current }
    Write-Ok "$($entries.Count) archivos en el indice"

    if ($CheckFile) {
        $entries = @($entries | Where-Object { $_.file -like $CheckFile })
        if ($entries.Count -eq 0) { throw "Ningun archivo del indice coincide con '$CheckFile'" }
    }

    $toCheck = $entries
    if (-not $All -and $entries.Count -gt $Sample) {
        $toCheck = @($entries | Get-Random -Count $Sample)
    }

    Write-Step "Verificando $($toCheck.Count) archivo(s) por HTTP"
    $bad = 0
    $i = 0
    foreach ($e in $toCheck) {
        $i++
        if ($All -and ($i % 50) -eq 0) { Write-Host "  ... $i/$($toCheck.Count)" }
        $url = $BaseUrl + '/' + $e.file
        $dst = Join-Path $tmp 'file.bin'
        try {
            Get-RemoteFile -Url $url -Dest $dst
            $h = (Get-FileHash -LiteralPath $dst -Algorithm SHA256).Hash.ToLower()
            if ($h -eq $e.hash.ToLower()) {
                if (-not $All) { Write-Host ("  ok    {0}" -f $e.file) -ForegroundColor DarkGray }
            } else {
                Write-Warn2 "hash distinto: $($e.file)"
                $bad++
            }
        } catch {
            Write-Warn2 "no descarga: $($e.file) ($($_.Exception.Message))"
            $bad++
        }
        Remove-Item -LiteralPath $dst -Force -ErrorAction SilentlyContinue
    }

    if ($bad -gt 0) { throw "FALLO: $bad archivo(s) con problemas en el pack publicado." }
    Write-Step "Pack OK: $BaseUrl/pack.toml"
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
