# Genera dist\OptimizaPC.exe con el compilador que ya trae Windows (.NET Framework).
$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot -Parent
$csc = Join-Path $env:windir 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:windir 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$dist = Join-Path $raiz 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$salida = Join-Path $dist 'OptimizaPC.exe'

$incluir = @('OptimizaPC.ps1') + @(Get-ChildItem (Join-Path $raiz 'modulos') -File | ForEach-Object { "modulos/$($_.Name)" })
$argumentos = @('/nologo', '/target:winexe', '/optimize+', '/codepage:65001', "/out:$salida",
    '/reference:System.Windows.Forms.dll')
$argumentos += $incluir | ForEach-Object { "/resource:$(Join-Path $raiz $_),$_" }
$argumentos += Join-Path $PSScriptRoot 'Lanzador.cs'

& $csc @argumentos
if ($LASTEXITCODE -ne 0) { throw 'No se pudo compilar.' }
"Listo: $salida ($([math]::Round((Get-Item $salida).Length / 1KB)) KB, $($incluir.Count) archivos dentro)"
