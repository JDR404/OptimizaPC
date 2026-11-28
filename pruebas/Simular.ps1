# Imita equipos distintos a este y comprueba que el motor sigue funcionando.
# Cada escenario corre en un PowerShell aparte. Solo se borra lo que la propia prueba crea.
param([string]$Escenario)

$modulo = Join-Path $PSScriptRoot '..\modulos\Motor.psm1'
if (-not $Escenario) {
    $total = 0
    foreach ($e in 'sinContadores', 'usuarioNuevo', 'windows32', 'otraUnidad', 'soloLectura') {
        "=== $e"
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -Escenario $e
        $total += $LASTEXITCODE
    }
    "Fallos en total: $total"
    exit $total
}

$script:Fallos = 0
function Assert($Condicion, $Nombre) { if ($Condicion) { "  OK    $Nombre" } else { "  FALLA $Nombre"; $script:Fallos++ } }
$base = Join-Path $env:TEMP "opc_sim_$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force $base | Out-Null
$letra = $null
try {
    if ($Escenario -eq 'usuarioNuevo') {
        # Perfil recien creado, sin navegadores, juegos ni OneDrive.
        foreach ($v in 'USERPROFILE', 'LOCALAPPDATA', 'APPDATA', 'TEMP') {
            $c = Join-Path $base $v; New-Item -ItemType Directory $c | Out-Null; Set-Item "Env:\$v" $c
        }
        Remove-Item Env:\OneDrive -ErrorAction SilentlyContinue
    }
    if ($Escenario -eq 'windows32') { Remove-Item 'Env:\ProgramFiles(x86)' -ErrorAction SilentlyContinue }
    Import-Module $modulo -Force -DisableNameChecking
    $Error.Clear()

    switch ($Escenario) {
        'sinContadores' {
            # Equipo con WMI danado y sin el servicio de discos.
            & (Get-Module Motor) {
                function script:Get-CimInstance { throw 'WMI no disponible' }
                function script:Get-PhysicalDisk { throw 'servicio no disponible' }
                function script:Get-AppxPackage { throw 'sin Tienda' }
                function script:Get-WinEvent { throw 'registro no disponible' }
            }
            $d = Get-Diagnostico
            Assert ($d.Resumen.Discos.Count -ge 1) 'muestra los discos sin WMI'
            Assert (@($d.Procesos).Count -gt 0) 'lista procesos sin contadores'
            Assert (@($d.Consejos).Count -ge 1) 'da recomendaciones'
            Assert (@(Get-Programas).Count -gt 0) 'lista programas sin la Tienda'
        }
        'usuarioNuevo' {
            $l = @(Get-Limpieza)
            Assert (-not ($l | Where-Object Id -in 'chrome', 'edge', 'firefox')) 'no muestra navegadores que no estan'
            Assert (@(Get-Inicio) -ne $null) 'lee los programas de inicio'
            [void](Invoke-AnalisisDisco $env:USERPROFILE)
            Assert (@(Get-Sugerencias).Count -eq 0) 'sin sugerencias en un perfil vacio'
            Assert (@(Get-ContenidoCarpeta $env:USERPROFILE).Count -eq 0) 'carpeta vacia sin errores'
        }
        'windows32' {
            [void](Invoke-AnalisisDisco $base)
            Assert (@(Get-Bibliotecas).Count -gt 0) 'bibliotecas de juegos sin Program Files (x86)'
            Assert ((Get-Clase $base $true @()) -ne $null) 'clasifica carpetas'
            Assert (@(Get-Sugerencias).Count -eq 0) 'sugerencias sin errores'
            Assert (@(Get-ProgramasClasicos).Count -gt 0) 'lista programas'
        }
        'otraUnidad' {
            $letra = 'Z', 'Y', 'X', 'W' | Where-Object { -not (Test-Path "$($_):\") } | Select-Object -First 1
            subst "$($letra):" $base
            New-Item -ItemType Directory "$($letra):\SteamLibrary\steamapps\common\JuegoDemo" | Out-Null
            foreach ($n in "$($letra):\SteamLibrary\steamapps\common\JuegoDemo\a.bin", "$($letra):\video.mkv", "$($letra):\pagefile.sys") {
                $f = [IO.File]::Create($n); $f.SetLength(5MB); $f.Close() }
            Assert (Invoke-AnalisisDisco "$($letra):\") 'analiza otra unidad'
            $v = @(Get-ContenidoCarpeta "$($letra):\")
            Assert (($v | Where-Object Nombre -eq 'video.mkv').Borrable) 'permite borrar un archivo suelto de otra unidad'
            Assert (-not ($v | Where-Object Nombre -eq 'pagefile.sys')) 'oculta la memoria virtual de otra unidad'
            Assert ((Get-Clase "$($letra):\SteamLibrary\steamapps\common\JuegoDemo" $true @()).Estado -in 'Juego', 'Libre') 'trata el juego de otra unidad'
            $r = Remove-Elementos @("$($letra):\video.mkv") $true
            Assert ($r.Borrados -eq 1) 'borra en otra unidad'
        }
        'soloLectura' {
            $ocupado = Join-Path $base 'ocupado'; 'x' | Set-Content $ocupado
            & (Get-Module Motor) { param($a, $b) $script:Historial = $a; $script:HistorialAlterno = $b } "$ocupado\historial.json" "$base\alterno\historial.json"
            [void](Invoke-Benchmark)
            Assert (Test-Path "$base\alterno\historial.json") 'guarda el historial en otra carpeta si no puede escribir'
        }
    }
} catch {
    "  FALLA error inesperado: $($_.Exception.Message)  $($_.InvocationInfo.PositionMessage)"; $script:Fallos++
} finally {
    if ($letra) { subst "$($letra):" /d }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
exit $script:Fallos
