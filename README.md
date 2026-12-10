# Papucalipsis Launcher

Launcher del servidor Papucalipsis (Minecraft NeoForge 1.21.1), basado en
[PineconeMC / ElyPrismLauncher / Prism Launcher](https://github.com/ElyPrismLauncher/Launcher),
distribuido bajo GNU GPL v3 (ver `LICENSE`).

- `feed.xml`: noticias que muestra el launcher (GitHub Pages).
- `scripts/`: build y parches que generan nuestra version del launcher.
- `NOTICE.txt`: atribuciones y detalle de las modificaciones.

## Uso

1. Descargar el launcher desde el link del servidor.
2. Descomprimir y abrir `PapucalipsisLauncher.exe`.
3. Agregar cuenta (Microsoft o "Add offline account" con tu nick).
4. Elegir la instancia Papus y apretar Launch.

## Build

Los scripts de `scripts/` generan el ZIP del launcher y el paquete de auto-update.
Requieren Windows, PowerShell 5.1, rclone (para publicar) y el .NET Framework 4.x (csc).
Las credenciales no se publican: van en un archivo local fuera del repo.
