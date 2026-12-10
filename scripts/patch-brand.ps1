# patch-brand.ps1 - reemplaza el nombre y la version compilados en el .exe de PineconeMC
# El titulo de la ventana sale de BuildConfig (setApplicationDisplayName), no del recurso de
# version: hay que parchear los literales en el binario.
#   - "PineconeMC" (nombre)  -> va seguido de 6 ceros y "Allows the launcher"
#   - "%1.%2.%3" (formato de version) -> se reemplaza por una cadena fija
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [string]$Name = 'Papucalipsis',
    [string]$Version = '1.0'
)

$ErrorActionPreference = 'Stop'
$bytes = [IO.File]::ReadAllBytes($Exe)

function Replace-AsciiLiteral {
    param(
        [byte[]]$Bytes,
        [string]$Old,
        [string]$New,
        [string]$NextText = '',
        [int]$Pad = 0
    )
    $pat = [Text.Encoding]::ASCII.GetBytes($Old)
    $suf = if ($NextText) { [Text.Encoding]::ASCII.GetBytes($NextText) } else { [byte[]]@() }
    for ($i = 0; $i -le $Bytes.Length - $pat.Length; $i++) {
        $ok = $true
        for ($j = 0; $j -lt $pat.Length; $j++) {
            if ($Bytes[$i + $j] -ne $pat[$j]) { $ok = $false; break }
        }
        if (-not $ok) { continue }

        $padOk = $true
        for ($j = 0; $j -lt $Pad; $j++) {
            if ($Bytes[$i + $pat.Length + $j] -ne 0) { $padOk = $false; break }
        }
        if (-not $padOk) { continue }

        if ($suf.Length -gt 0) {
            $at = $i + $pat.Length + $Pad
            for ($j = 0; $j -lt $suf.Length; $j++) {
                if ($Bytes[$at + $j] -ne $suf[$j]) { $ok = $false; break }
            }
            if (-not $ok) { continue }
        }

        $nb = [Text.Encoding]::ASCII.GetBytes($New)
        $room = $pat.Length + $Pad
        if ($nb.Length -ge $room) { throw "No entra '$New' en '$Old' (hace falta mas lugar)" }

        # Limpiar TODO el hueco (patron + relleno) antes de escribir, si no quedan restos
        # del literal viejo (ej: "1.0" + "%2.%3").
        for ($j = 0; $j -lt $room; $j++) { $Bytes[$i + $j] = 0 }
        [Array]::Copy($nb, 0, $Bytes, $i, $nb.Length)
        return $i
    }
    throw "No encontre el literal '$Old' en $Exe (cambio el binario upstream?)"
}


function Replace-Exact {
    param([byte[]]$Bytes, [string]$Old, [string]$New)
    if ($Old.Length -ne $New.Length) { throw "Replace-Exact: '$Old' y '$New' deben medir igual" }
    $pat = [Text.Encoding]::ASCII.GetBytes($Old)
    $nb = [Text.Encoding]::ASCII.GetBytes($New)
    $n = 0
    for ($i = 0; $i -le $Bytes.Length - $pat.Length; $i++) {
        $ok = $true
        for ($j = 0; $j -lt $pat.Length; $j++) { if ($Bytes[$i + $j] -ne $pat[$j]) { $ok = $false; break } }
        if ($ok) { [Array]::Copy($nb, 0, $Bytes, $i, $nb.Length); $n++ }
    }
    return $n
}

$off1 = Replace-AsciiLiteral -Bytes $bytes -Old 'PineconeMC' -New $Name -NextText 'Allows the launcher' -Pad 6
$off2 = Replace-AsciiLiteral -Bytes $bytes -Old '%1.%2.%3' -New $Version -Pad 0

# Referencias visibles restantes (todas de igual largo para no correr bytes)
# El copyright del upstream se deja intacto: borrarlo viola la GPL-3.0.
$nCopy = 0
$nSrv  = Replace-Exact -Bytes $bytes -Old 'ervers to pineconemc.ru' -New 'ervers to Papucalipsis '
# Etiqueta de log del chequeo de red (visible en la consola del launcher). "PapucalipsisNetCheck" mide igual.
$nNet  = Replace-Exact -Bytes $bytes -Old 'PineconeNetworkCheck' -New 'PapucalipsisNetCheck'
# Clave interna de configuracion (no se muestra). Instalacion nueva, asi que no hay valores guardados.
$nKey  = Replace-AsciiLiteral -Bytes $bytes -Old 'PineconeAutoServers' -New 'PapusAutoServers'
# Client ID de nuestra app de Azure (device code); mismo largo que el original.
$nClient = Replace-Exact -Bytes $bytes -Old 'c36a9fb6-4f2a-41ff-90bd-ae7cc92031eb' -New '680862c0-1ef3-4f3e-b1b6-c98899c5c8d1'


[IO.File]::WriteAllBytes($Exe, $bytes)
Write-Host "brand: nombre 0x$($off1.ToString('x')), version 0x$($off2.ToString('x')), copyright=$nCopy, servidores=$nSrv, red=$nNet, clave=$nKey, cliente=$nClient -> $Name $Version"
