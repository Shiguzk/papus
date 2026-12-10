# png-to-ico.ps1 - arma un .ico multi-tamano a partir de un PNG
# IMPORTANTE: para tamanos chicos Windows espera entradas BMP (DIB 32bpp), no PNG.
# Las entradas PNG solo estan soportadas para 256x256; con PNG en 16/32/48 Windows
# dibuja el icono recortado (barra de tareas).
param(
    [Parameter(Mandatory = $true)][string]$Png,
    [Parameter(Mandatory = $true)][string]$Out,
    [int[]]$Sizes = @(16, 24, 32, 48, 64, 128, 256)
)

Add-Type -AssemblyName System.Drawing

$src = [System.Drawing.Image]::FromFile($Png)
$items = New-Object System.Collections.ArrayList

foreach ($size in $Sizes) {
    $bmp = New-Object System.Drawing.Bitmap($size, $size)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.DrawImage($src, 0, 0, $size, $size)
    $g.Dispose()

    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)

    # BITMAPINFOHEADER (alto x2: XOR + AND)
    $bw.Write([int32]40)
    $bw.Write([int32]$size)
    $bw.Write([int32]($size * 2))
    $bw.Write([int16]1)
    $bw.Write([int16]32)
    $bw.Write([int32]0)
    $bw.Write([int32]($size * $size * 4))
    $bw.Write([int32]0)
    $bw.Write([int32]0)
    $bw.Write([int32]0)
    $bw.Write([int32]0)

    # XOR: BGRA de abajo hacia arriba
    for ($y = $size - 1; $y -ge 0; $y--) {
        for ($x = 0; $x -lt $size; $x++) {
            $c = $bmp.GetPixel($x, $y)
            $bw.Write([byte]$c.B)
            $bw.Write([byte]$c.G)
            $bw.Write([byte]$c.R)
            $bw.Write([byte]$c.A)
        }
    }

    # AND mask 1bpp, filas alineadas a 4 bytes
    $maskRow = [int]([math]::Ceiling($size / 32.0) * 4)
    $mask = New-Object byte[] ($maskRow * $size)
    for ($y = 0; $y -lt $size; $y++) {
        for ($x = 0; $x -lt $size; $x++) {
            if ($bmp.GetPixel($x, $y).A -eq 0) {
                $row = $size - 1 - $y
                $idx = $row * $maskRow + [int][math]::Floor($x / 8)
                $mask[$idx] = $mask[$idx] -bor (0x80 -shr ($x % 8))
            }
        }
    }
    $bw.Write($mask)

    $bw.Flush()
    [void]$items.Add([pscustomobject]@{ Size = $size; Data = $ms.ToArray() })
    $bw.Dispose(); $ms.Dispose(); $bmp.Dispose()
}
$src.Dispose()

$dir = Split-Path -Parent $Out
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }

$fs = [IO.File]::Create($Out)
$bw = New-Object IO.BinaryWriter($fs)
$bw.Write([uint16]0)
$bw.Write([uint16]1)
$bw.Write([uint16]$items.Count)

$offset = 6 + (16 * $items.Count)
foreach ($e in $items) {
    $dim = if ($e.Size -ge 256) { 0 } else { $e.Size }
    $bw.Write([byte]$dim)
    $bw.Write([byte]$dim)
    $bw.Write([byte]0)
    $bw.Write([byte]0)
    $bw.Write([uint16]1)
    $bw.Write([uint16]32)
    $bw.Write([uint32]$e.Data.Length)
    $bw.Write([uint32]$offset)
    $offset += $e.Data.Length
}
foreach ($e in $items) { $bw.Write($e.Data) }
$bw.Dispose(); $fs.Dispose()

Write-Host "ico: $Out ($((Get-Item -LiteralPath $Out).Length) bytes, $($items.Count) tamanos, DIB 32bpp)"
