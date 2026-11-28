# Abre OptimizaPC en un Windows limpio y desechable (Windows Sandbox).
# Requiere Windows Pro, virtualizacion activada en la BIOS y la caracteristica "Espacio aislado de Windows".
$sandbox = Join-Path $env:windir 'System32\WindowsSandbox.exe'
if (-not (Test-Path $sandbox)) {
    Write-Host 'Windows Sandbox no esta disponible en este equipo.'
    Write-Host '1. Activa la virtualizacion en la BIOS (en placas AMD suele llamarse SVM Mode).'
    Write-Host '2. En "Activar o desactivar las caracteristicas de Windows" marca "Espacio aislado de Windows" y reinicia.'
    exit 1
}
$origen = [Security.SecurityElement]::Escape((Split-Path $PSScriptRoot -Parent))
$config = Join-Path $env:TEMP 'OptimizaPC.wsb'
@"
<Configuration>
  <MappedFolders>
    <MappedFolder>
      <HostFolder>$origen</HostFolder>
      <SandboxFolder>C:\OptimizaPC</SandboxFolder>
      <ReadOnly>true</ReadOnly>
    </MappedFolder>
  </MappedFolders>
  <LogonCommand>
    <Command>cmd.exe /c start powershell.exe -NoExit -ExecutionPolicy Bypass -Command "C:\OptimizaPC\pruebas\Probar.ps1; C:\OptimizaPC\pruebas\Simular.ps1; Start-Process C:\OptimizaPC\Iniciar.bat"</Command>
  </LogonCommand>
</Configuration>
"@ | Set-Content $config -Encoding UTF8
Start-Process $sandbox "`"$config`""
