# patch-icon.ps1 - reemplaza el SVG del logo embebido (Application::logo()) por nuestro icono.
# Application::logo() carga QIcon(":/<LAUNCHER_SVGFILENAME>"), un SVG embebido como recurso Qt.
# Ese recurso es XML plano en el binario: se puede sobrescribir en el mismo hueco.
# Se embebe el PNG en base64 dentro de <image> (Qt lo renderiza).
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [Parameter(Mandatory = $true)][string]$Png,
    [int]$PngSize = 32
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$bytes = [IO.File]::ReadAllBytes($Exe)
$ascii = [Text.Encoding]::ASCII.GetString($bytes)

$xmlHead = '<?xml version="1.0" encoding="UTF-8" standalone="no"?>'
$marker = 'docname="org.prismlauncher.PrismLauncher.svg"'

$slots = @()
$from = 0
while (($i = $ascii.IndexOf($xmlHead, $from)) -ge 0) {
    $svgStart = $ascii.IndexOf('<svg', $i)
    if ($svgStart -ge 0 -and ($svgStart - $i) -lt 600) {
        $headLen = [Math]::Min(500, $ascii.Length - $svgStart)
        $head = $ascii.Substring($svgStart, $headLen)
        if ($head.Contains($marker)) {
            $svgEnd = $ascii.IndexOf('</svg>', $svgStart)
            if ($svgEnd -gt 0) {
                $slots += [pscustomobject]@{ Start = $i; Length = ($svgEnd + 6) - $i }
                $from = $svgEnd + 6
                continue
            }
        }
    }
    $from = $i + $xmlHead.Length
}
if ($slots.Count -eq 0) { throw "No encontre el SVG del logo en $Exe" }

$src = [System.Drawing.Image]::FromFile($Png)
$bmp = New-Object System.Drawing.Bitmap($PngSize, $PngSize)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.DrawImage($src, 0, 0, $PngSize, $PngSize)
$g.Dispose()
$ms = New-Object System.IO.MemoryStream
$bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
$b64 = [Convert]::ToBase64String($ms.ToArray())
$bmp.Dispose(); $ms.Dispose(); $src.Dispose()

$svg = '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="48" height="48" viewBox="0 0 48 48"><image width="48" height="48" xlink:href="data:image/png;base64,' + $b64 + '"/></svg>'

foreach ($slotInfo in $slots) {
    if ($svg.Length -gt $slotInfo.Length) {
        throw "El SVG nuevo ($($svg.Length)) no entra en el hueco $($slotInfo.Length) (bajar -PngSize)"
    }
    $padded = $svg.PadRight($slotInfo.Length, ' ')
    $out = [Text.Encoding]::ASCII.GetBytes($padded)
    [Array]::Copy($out, 0, $bytes, $slotInfo.Start, $slotInfo.Length)
}

[IO.File]::WriteAllBytes($Exe, $bytes)
Write-Host "icono de ventana: $($slots.Count) SVG reemplazados ($($svg.Length) bytes c/u)"
