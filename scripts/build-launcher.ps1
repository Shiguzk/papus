[CmdletBinding()]
param(
    [switch]$SkipDownload,
    [switch]$NoJre,
    [string]$PackUrl
)

. (Join-Path $PSScriptRoot 'common.ps1')
$cfg = Get-LauncherConfig
$paths = Get-PackPaths $cfg

if (-not $PackUrl) { $PackUrl = $cfg.PublicBaseUrl.TrimEnd('/') + '/pack.toml' }
$packUrl = $PackUrl
if ($packUrl -like '*REEMPLAZAR*') { throw "Configura PublicBaseUrl en config.json antes de armar el launcher." }

foreach ($d in @($paths.Vendor, $paths.Dist, $paths.Build)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }

# --- Descargas ---
$prismZip = Join-Path $paths.Vendor ("PineconeMC-" + $cfg.PineconeMcVersion + ".zip")
if (-not (Test-Path -LiteralPath $prismZip)) {
    if ($SkipDownload) { throw "Falta $prismZip (y se paso -SkipDownload)" }
    Write-Step "Descargando PineconeMC $($cfg.PineconeMcVersion)"
    Invoke-WebRequest -Uri $cfg.PineconeMcUrl -OutFile $prismZip
    Write-Ok "descargado"
}

$pwJar = Join-Path $paths.Vendor 'packwiz-installer-bootstrap.jar'
if (-not (Test-Path -LiteralPath $pwJar)) {
    if ($SkipDownload) { throw "Falta $pwJar (y se paso -SkipDownload)" }
    Write-Step "Descargando packwiz-installer-bootstrap"
    Invoke-WebRequest -Uri 'https://github.com/packwiz/packwiz-installer-bootstrap/releases/latest/download/packwiz-installer-bootstrap.jar' -OutFile $pwJar
    Write-Ok "descargado"
}

$pwInstaller = Join-Path $paths.Vendor 'packwiz-installer.jar'
if (-not (Test-Path -LiteralPath $pwInstaller)) {
    if ($SkipDownload) { throw "Falta $pwInstaller (y se paso -SkipDownload)" }
    Write-Step "Descargando packwiz-installer $($cfg.PackwizInstallerVersion)"
    $pwUrl = 'https://github.com/packwiz/packwiz-installer/releases/download/v' + $cfg.PackwizInstallerVersion + '/packwiz-installer.jar'
    Invoke-WebRequest -Uri $pwUrl -OutFile $pwInstaller
    Write-Ok "descargado"
}

# --- Stage ---
$stageRoot = Join-Path $paths.Build 'launcher'
$stage = Join-Path $stageRoot 'PapusLauncher'
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null

Write-Step "Armando PapusLauncher"
Expand-Archive -LiteralPath $prismZip -DestinationPath $stage -Force
$exe = Get-ChildItem -LiteralPath $stage -Recurse -File -Filter '*.exe' |
    Where-Object { $_.Name -notlike '*updater*' -and $_.Name -notlike '*filelink*' } |
    Sort-Object Length -Descending | Select-Object -First 1
if (-not $exe) { throw "No encontre el ejecutable del launcher dentro de $prismZip" }
Write-Ok "ejecutable: $($exe.Name)"
$appDir = $exe.DirectoryName
$exeRel = $exe.FullName.Substring($stage.Length + 1)

# --- Marca propia y sin auto-update de Prism ---
# El updater del fork se baja las releases de ElyPrism/PineconeMC desde GitHub. Lo sacamos:
# updaterEnabled() exige que exista <bin>_updater.exe, asi que sin ese archivo no consulta nada.
# El launcher solo cambia cuando publicamos un ZIP nuevo en R2.
Get-ChildItem -LiteralPath $appDir -File -Filter '*_updater.exe' -ErrorAction SilentlyContinue | Remove-Item -Force
$brandExe = 'PapucalipsisApp.exe'
if ($exe.Name -ne $brandExe) {
    Rename-Item -LiteralPath $exe.FullName -NewName $brandExe -Force
    Write-Ok "renombrado a $brandExe"
}
$exe = Get-Item -LiteralPath (Join-Path $appDir $brandExe)
$exeRel = $exe.FullName.Substring($stage.Length + 1)

# Task Manager muestra el FileDescription del recurso de version, no el nombre del archivo.
# Sin esto sigue diciendo "PineconeMC" aunque el .exe se llame distinto.
$rcedit = Join-Path $paths.Vendor 'rcedit.exe'
if (Test-Path -LiteralPath $rcedit) {
    foreach ($bin in (Get-ChildItem -LiteralPath $appDir -File -Filter '*.exe')) {
        & $rcedit $bin.FullName --set-version-string FileDescription 'Papucalipsis Launcher' --set-version-string ProductName 'Papucalipsis Launcher' --set-version-string CompanyName 'Papus' --set-file-version '1.0.0.0' --set-product-version '1.0.0.0' 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "rcedit fallo con $($bin.Name)" }
    }
    Write-Ok ("recurso de version: " + (Get-Item $exe.FullName).VersionInfo.FileDescription)
}

# --- Icono del launcher ---
# Fuente: theme\launcher-icon.png. Se convierte a .ico multi-tamano en cada build, asi
# reemplazar el PNG alcanza para cambiar el icono del .exe y de la barra de tareas.
$iconPng = Join-Path $paths.Root 'theme\launcher-icon.png'
$iconIco = Join-Path $paths.Vendor 'launcher.ico'
if (Test-Path -LiteralPath $iconPng) {
    & (Join-Path $PSScriptRoot 'png-to-ico.ps1') -Png $iconPng -Out $iconIco | Out-Null
    if (Test-Path -LiteralPath $rcedit) {
        & $rcedit $exe.FullName --set-icon $iconIco 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "rcedit fallo seteando el icono" }
        $displayVersion = [string]$cfg.LauncherVersion
        $vParts = $displayVersion.Split('.')
        if ($vParts.Count -ge 2) { $displayVersion = $vParts[0] + '.' + $vParts[1] }
        & (Join-Path $PSScriptRoot 'patch-brand.ps1') -Exe $exe.FullName -Name 'Papucalipsis' -Version $displayVersion | Out-Null
        Write-Ok "marca del binario: Papucalipsis 1.0"
        & (Join-Path $PSScriptRoot 'patch-icon.ps1') -Exe $exe.FullName -Png $iconPng | Out-Null
        Write-Ok "icono de ventana: SVG embebido reemplazado"
    } else {
        Write-Warn2 "falta rcedit: no se pudo aplicar el icono al .exe"
    }
} else {
    Write-Warn2 "falta theme\launcher-icon.png: se mantiene el icono original"
}

if (-not (Test-Path -LiteralPath (Join-Path $appDir 'portable.txt'))) {
    New-Item -ItemType File -Path (Join-Path $appDir 'portable.txt') -Force | Out-Null
}

# Evita el dialogo "usaste Prism/PolyMC/MultiMC antes, queres migrar?" que bloquea el --launch.
# Prism lo saltea si existe <Nombre>_nomigrate.txt en la carpeta de datos.
foreach ($marker in @('Prism Launcher_nomigrate.txt', 'PolyMC_nomigrate.txt', 'MultiMC_nomigrate.txt')) {
    New-Item -ItemType File -Path (Join-Path $appDir $marker) -Force | Out-Null
}

$instDir = Join-Path $appDir 'instances\Papus'
$mcDir = Join-Path $instDir '.minecraft'
New-Item -ItemType Directory -Force -Path $mcDir | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $instDir 'icons') | Out-Null

if ($cfg.IconSource -and (Test-Path -LiteralPath $cfg.IconSource)) {
    Copy-Item -LiteralPath $cfg.IconSource -Destination (Join-Path $instDir 'icons\papus.png') -Force
} else {
    Write-Warn2 "No encontre el icono: $($cfg.IconSource)"
}

Copy-Item -LiteralPath $pwJar -Destination (Join-Path $mcDir 'packwiz-installer-bootstrap.jar') -Force
Copy-Item -LiteralPath $pwInstaller -Destination (Join-Path $mcDir 'packwiz-installer.jar') -Force

# Copia del options.txt del pack para reaplicar SOLO las teclas en cada arranque.
$seedOpts = Join-Path $paths.Seed 'options.txt'
if (Test-Path -LiteralPath $seedOpts) { Copy-Item -LiteralPath $seedOpts -Destination (Join-Path $mcDir 'papus-options.txt') -Force }

foreach ($f in @('options.txt', 'servers.dat')) {
    $s = Join-Path $paths.Seed $f
    if (Test-Path -LiteralPath $s) { Copy-Item -LiteralPath $s -Destination (Join-Path $mcDir $f) -Force }
    else { Write-Warn2 "seed\$f no existe (se omite)" }
}

$mmc = @"
{
  "formatVersion": 1,
  "components": [
    { "uid": "net.minecraft", "version": "$($cfg.MinecraftVersion)", "important": true },
    { "uid": "net.neoforged", "version": "$($cfg.NeoForgeVersion)", "important": true }
  ]
}
"@
[IO.File]::WriteAllText((Join-Path $instDir 'mmc-pack.json'), $mmc, (New-Object System.Text.UTF8Encoding($false)))

$instanceTemplate = @'
InstanceType=OneSix
name=Papus
iconKey=papus
OverrideMemory=true
MinMemAlloc=__MINMEM__
MaxMemAlloc=__MAXMEM__
OverrideJavaLocation=true
JavaPath=jre/bin/javaw.exe
JoinServerOnLaunch=__AUTOJOIN__
JoinServerOnLaunchAddress=__SERVERADDR__
OverrideCommands=true
PreLaunchCommand=powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "$INST_MC_DIR/prelaunch.ps1" -McDir "$INST_MC_DIR" -Java "$INST_JAVA"
'@
$autoJoin = 'true'
if ($null -ne $cfg.AutoJoin -and -not $cfg.AutoJoin) { $autoJoin = 'false' }
$instanceCfg = $instanceTemplate.Replace('__MINMEM__', [string]$cfg.MinMemMb)
$instanceCfg = $instanceCfg.Replace('__MAXMEM__', [string]$cfg.MaxMemMb)
$instanceCfg = $instanceCfg.Replace('__AUTOJOIN__', $autoJoin)
$instanceCfg = $instanceCfg.Replace('__SERVERADDR__', [string]$cfg.ServerAddress)
$instanceCfg = $instanceCfg.Replace('__PACKURL__', $packUrl)
[IO.File]::WriteAllText((Join-Path $instDir 'instance.cfg'), $instanceCfg, (New-Object System.Text.UTF8Encoding($false)))

# --- prelaunch: reaplica las teclas del pack y despues corre packwiz ---
# Se llama desde PreLaunchCommand. Va en un .ps1 aparte porque Prism no usa shell: no se
# pueden encadenar comandos con && en el propio PreLaunchCommand.
$prelaunch = @'
param(
    [Parameter(Mandatory = $true)][string]$McDir,
    [Parameter(Mandatory = $true)][string]$Java
)

$ErrorActionPreference = 'Stop'
$log = Join-Path $McDir 'prelaunch.log'
function Log([string]$m) {
    try { Add-Content -LiteralPath $log -Value ((Get-Date -Format 'HH:mm:ss') + '  ' + $m) } catch { }
}

# --- Teclas: salen siempre del pack; el resto de los ajustes queda como lo dejo el jugador ---
try {
    $seed = Join-Path $McDir 'papus-options.txt'
    $opts = Join-Path $McDir 'options.txt'
    if (Test-Path -LiteralPath $seed) {
        $keys = @{}
        foreach ($l in [IO.File]::ReadAllLines($seed)) {
            if ($l -match '^(key_[^:]+):(.*)$') { $keys[$matches[1]] = $matches[2] }
        }
        if ($keys.Count -gt 0) {
            $lines = @()
            if (Test-Path -LiteralPath $opts) { $lines = [IO.File]::ReadAllLines($opts) }
            $out = New-Object System.Collections.ArrayList
            $seen = @{}
            foreach ($l in $lines) {
                if ($l -match '^(key_[^:]+):' -and $keys.ContainsKey($matches[1])) {
                    [void]$out.Add($matches[1] + ':' + $keys[$matches[1]])
                    $seen[$matches[1]] = $true
                } else {
                    [void]$out.Add($l)
                }
            }
            foreach ($k in $keys.Keys) {
                if (-not $seen.ContainsKey($k)) { [void]$out.Add($k + ':' + $keys[$k]) }
            }
            [IO.File]::WriteAllLines($opts, $out, (New-Object System.Text.UTF8Encoding($false)))
            Log ('teclas aplicadas: ' + $keys.Count)
        }
    }
} catch { Log ('ERROR teclas: ' + $_.Exception.Message) }

# --- packwiz: sincroniza mods y configs ---
$bootstrap = Join-Path $McDir 'packwiz-installer-bootstrap.jar'
$main = Join-Path $McDir 'packwiz-installer.jar'
try {
    # ArgumentList NO cita solo: hay que armar la linea a mano para rutas con espacios.
    $argLine = '-jar "{0}" --bootstrap-no-update --bootstrap-main-jar "{1}" --pack-folder "{2}" --title "Papus Launcher" "{3}"' -f $bootstrap, $main, $McDir, '__PACKURL__'
    $p = Start-Process -FilePath $Java -ArgumentList $argLine -PassThru -Wait
    Log ('packwiz salio con ' + $p.ExitCode)
    exit $p.ExitCode
} catch {
    Log ('ERROR packwiz: ' + $_.Exception.Message)
    exit 1
}
'@
$prelaunch = $prelaunch.Replace('__PACKURL__', $packUrl)
[IO.File]::WriteAllText((Join-Path $mcDir 'prelaunch.ps1'), $prelaunch, (New-Object System.Text.UTF8Encoding($false)))
# --- Tema ---
$themeDir = Join-Path $appDir 'themes\papus'
New-Item -ItemType Directory -Force -Path $themeDir | Out-Null
$themePath = Join-Path $paths.Root 'theme\papus.json'
if (Test-Path -LiteralPath $themePath) {
    Copy-Item -LiteralPath $themePath -Destination (Join-Path $themeDir 'theme.json') -Force
}
$themeCss = Join-Path $paths.Root 'theme\themeStyle.css'
if (Test-Path -LiteralPath $themeCss) {
    Copy-Item -LiteralPath $themeCss -Destination (Join-Path $themeDir 'themeStyle.css') -Force
}

# --- JRE ---
$jreDir = Join-Path $appDir 'jre'
if ($cfg.BundleJre -and -not $NoJre -and -not (Test-Path -LiteralPath (Join-Path $jreDir 'bin\javaw.exe'))) {
    $jreZip = Join-Path $paths.Vendor 'temurin21-jre-win-x64.zip'
    if (-not (Test-Path -LiteralPath $jreZip)) {
        if ($SkipDownload) { throw "Falta $jreZip (y se paso -SkipDownload)" }
        Write-Step "Descargando JRE 21 (Temurin)"
        Invoke-WebRequest -Uri 'https://api.adoptium.net/v3/binary/latest/21/ga/windows/x64/jre/hotspot/normal/eclipse?project=jdk' -OutFile $jreZip
    }
    Write-Step "Extrayendo JRE"
    $tmpJre = Join-Path $paths.Vendor 'jre-extract'
    if (Test-Path -LiteralPath $tmpJre) { Remove-Item -LiteralPath $tmpJre -Recurse -Force }
    Expand-Archive -LiteralPath $jreZip -DestinationPath $tmpJre -Force
    $javaw = Get-ChildItem -LiteralPath $tmpJre -Recurse -File -Filter 'javaw.exe' | Select-Object -First 1
    if (-not $javaw) { throw "El ZIP del JRE no contiene javaw.exe" }
    $jreSrc = Split-Path -Parent $javaw.DirectoryName
    if (Test-Path -LiteralPath $jreDir) { Remove-Item -LiteralPath $jreDir -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $jreDir | Out-Null
    Get-ChildItem -LiteralPath $jreSrc -Force | Move-Item -Destination $jreDir -Force
    Remove-Item -LiteralPath $tmpJre -Recurse -Force -ErrorAction SilentlyContinue
    Write-Ok "JRE incluido"
}

$leeme = @'
PAPUS LAUNCHER
==============

1. Descomprimi esta carpeta donde quieras (no dentro de Program Files).
2. Abri "PapucalipsisLauncher.exe" con doble clic.
3. La primera vez te pide una cuenta:
   - Si tenes Minecraft original: "Add account" -> Microsoft y entra con tu cuenta.
   - Si no tenes cuenta paga: "Add account" -> "Add offline account" y escribi tu nick
     EXACTAMENTE igual que en el servidor.
   - Si te equivocas de nick, borra esa cuenta en "Accounts" y agrega una nueva.
4. Pedile a un admin que agregue ese nick a la whitelist del servidor.
5. Elegi la instancia "Papus" y apreta "Launch".
   - La primera vez descarga Minecraft (unos 900 MB) y despues los mods (unos 950 MB).
     Puede tardar bastante; deja la ventana de consola abierta.
   - Cuando termina, entra solo al servidor.
6. Las proximas veces: abri "PapucalipsisLauncher.exe", "Launch" y listo.

Si Windows muestra "Windows protegio tu PC", elegi "Mas informacion" -> "Ejecutar de todas formas".

Si el juego no abre por Java, abri Settings > Java y elegi la que esta en la carpeta "jre".
'@
[IO.File]::WriteAllText((Join-Path $stage 'LEEME.txt'), $leeme, (New-Object System.Text.UTF8Encoding($true)))
Copy-Item -LiteralPath (Join-Path $paths.Root 'LICENSE') -Destination (Join-Path $stage 'LICENSE') -Force -ErrorAction SilentlyContinue
Copy-Item -LiteralPath (Join-Path $paths.Root 'NOTICE.txt') -Destination (Join-Path $stage 'NOTICE.txt') -Force -ErrorAction SilentlyContinue

# --- Bootstrap: PapucalipsisLauncher.exe (actualiza desde R2 y arranca Prism) ---
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$bootSrc = Join-Path $PSScriptRoot 'launcher-bootstrap.cs'
$bootExe = Join-Path $stage 'PapucalipsisLauncher.exe'
if (-not (Test-Path -LiteralPath $csc)) { throw "No encontre csc.exe (framework 4.x)" }
& $csc /nologo /target:winexe /optimize+ /out:$bootExe /r:System.dll /r:System.Core.dll /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll $bootSrc
if ($LASTEXITCODE -ne 0) { throw "csc fallo compilando el bootstrap ($LASTEXITCODE)" }
if (Test-Path -LiteralPath $rcedit) {
    & $rcedit $bootExe --set-version-string FileDescription 'Papucalipsis Launcher' --set-version-string ProductName 'Papucalipsis Launcher' --set-version-string CompanyName 'Papus' --set-file-version "$($cfg.LauncherVersion).0" --set-product-version "$($cfg.LauncherVersion).0" --set-icon $iconIco 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "rcedit fallo con el bootstrap" }
}
[IO.File]::WriteAllText((Join-Path $appDir 'launcher-version.txt'), [string]$cfg.LauncherVersion, (New-Object System.Text.UTF8Encoding($false)))
Write-Ok "bootstrap: PapucalipsisLauncher.exe v$($cfg.LauncherVersion)"

# --- Nucleo para auto-update (sin JRE, instancias, librerias ni assets) ---
$coreDir = Join-Path $paths.Build 'launcher-core'
if (Test-Path -LiteralPath $coreDir) { Remove-Item -LiteralPath $coreDir -Recurse -Force }
$roboArgs = @($appDir, $coreDir, '/E', '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/R:1', '/W:1', '/XD', 'jre', 'instances', 'libraries', 'assets', 'logs', '/XF', 'accounts.json', '*.cfg', 'launcher-version.txt', 'PapucalipsisLauncher.exe', '*.log')
robocopy @roboArgs | Out-Null
# El icono de la instancia vive en instances/, que esta excluido del core: lo copiamos a mano
# para que el auto-update tambien lo refresque.
$instIconSrc = Join-Path $instDir 'icons'
if (Test-Path -LiteralPath $instIconSrc) {
    $instIconDst = Join-Path $coreDir 'instances\Papus\icons'
    New-Item -ItemType Directory -Force -Path $instIconDst | Out-Null
    Copy-Item -Path (Join-Path $instIconSrc '*') -Destination $instIconDst -Force
}
$coreZip = Join-Path $paths.Dist 'launcher-core.zip'
if (Test-Path -LiteralPath $coreZip) { Remove-Item -LiteralPath $coreZip -Force }
if ($tar) {
    & $tar.Source -a -c -f $coreZip -C $coreDir '.'
    if ($LASTEXITCODE -ne 0) { throw "tar fallo creando launcher-core.zip" }
} else {
    Compress-Archive -Path (Join-Path $coreDir '*') -DestinationPath $coreZip -CompressionLevel Optimal
}
Write-Ok "core de update: launcher-core.zip ($([math]::Round((Get-Item -LiteralPath $coreZip).Length / 1MB, 1)) MB)"

# --- ZIP ---
$stamp = Get-Date -Format 'yyyyMMdd'
$zipPath = Join-Path $paths.Dist ("PapusLauncher-" + $stamp + ".zip")
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
$tar = Get-Command tar.exe -ErrorAction SilentlyContinue
if ($tar) {
    & $tar.Source -a -c -f $zipPath -C $stageRoot 'PapusLauncher'
    if ($LASTEXITCODE -ne 0) { throw "tar fallo creando el ZIP" }
} else {
    Compress-Archive -Path $stage -DestinationPath $zipPath -CompressionLevel Optimal
}

$mb = [math]::Round((Get-Item -LiteralPath $zipPath).Length / 1MB, 1)
Write-Step "Listo: $zipPath ($mb MB)"
Write-Host "  pack: $packUrl"