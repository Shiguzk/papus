# New-ServersDat.ps1 - genera un servers.dat para Minecraft 1.21.1
# Dos detalles que rompen la carga si se hacen mal:
#   - NBT va SIN comprimir en 1.21.1 (gzip -> "Couldn't load server list").
#   - NBT es big-endian; BinaryWriter de .NET escribe little-endian.
param(
    [Parameter(Mandatory=$true)][string]$Address,
    [string]$Name = 'Papus',
    [Parameter(Mandatory=$true)][string]$Path
)

$ms = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter($ms)
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Write-NbtU16 {
    param([System.IO.BinaryWriter]$W, [int]$Value)
    $W.Write([byte](($Value -shr 8) -band 0xFF))
    $W.Write([byte]($Value -band 0xFF))
}

function Write-NbtI32 {
    param([System.IO.BinaryWriter]$W, [int64]$Value)
    $W.Write([byte](($Value -shr 24) -band 0xFF))
    $W.Write([byte](($Value -shr 16) -band 0xFF))
    $W.Write([byte](($Value -shr 8) -band 0xFF))
    $W.Write([byte]($Value -band 0xFF))
}

function Write-NbtName {
    param([System.IO.BinaryWriter]$W, [string]$Value)
    $bytes = $utf8.GetBytes($Value)
    Write-NbtU16 -W $W -Value $bytes.Length
    $W.Write($bytes)
}

function Write-NbtString {
    param([System.IO.BinaryWriter]$W, [string]$TagName, [string]$Value)
    $W.Write([byte]8)
    Write-NbtName -W $W -Value $TagName
    Write-NbtName -W $W -Value $Value
}

# TAG_Compound raiz, nombre vacio
$w.Write([byte]10)
Write-NbtU16 -W $w -Value 0

# "servers": TAG_List de TAG_Compound con 1 entrada
$w.Write([byte]9)
Write-NbtName -W $w -Value 'servers'
$w.Write([byte]10)              # tipo de elemento: compound
Write-NbtI32 -W $w -Value 1     # cantidad

Write-NbtString -W $w -TagName 'ip'   -Value $Address
Write-NbtString -W $w -TagName 'name' -Value $Name

# hidden = 0 -> el servidor se ve en la lista de multijugador
$w.Write([byte]1)
Write-NbtName -W $w -Value 'hidden'
$w.Write([byte]0)

$w.Write([byte]0)               # fin del compound de la entrada
$w.Write([byte]0)               # fin del compound raiz
$w.Flush()

$raw = $ms.ToArray()
$w.Dispose(); $ms.Dispose()

$dir = Split-Path -Parent $Path
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
[System.IO.File]::WriteAllBytes($Path, $raw)
Write-Host "servers.dat generado: $Path ($($raw.Length) bytes)"
