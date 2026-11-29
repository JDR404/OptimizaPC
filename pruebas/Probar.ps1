# Pruebas seguras: solo borran archivos creados aqui mismo en una carpeta temporal.
Import-Module (Join-Path $PSScriptRoot '..\modulos\Motor.psm1') -Force -DisableNameChecking
$script:Fallos = 0
# El historial de las pruebas no se mezcla con el del usuario.
$histPrueba = Join-Path $env:TEMP "opc_hist_$PID.json"
& (Get-Module Motor) { param($h) $script:Historial = $h } $histPrueba
function Assert($Condicion, $Nombre) {
    if ($Condicion) { "  OK    $Nombre" } else { "  FALLA $Nombre"; $script:Fallos++ }
}

$base = Join-Path $env:TEMP "opc_prueba_$([guid]::NewGuid())"
$limpia = Join-Path $base 'limpiar'
$fuera = Join-Path $base 'fuera'
try {
    New-Item -ItemType Directory -Force "$limpia\sub", $fuera | Out-Null
    'viejo' | Set-Content "$limpia\sub\viejo.txt"
    'nuevo' | Set-Content "$limpia\nuevo.txt"
    'intocable' | Set-Content "$fuera\intocable.txt"
    (Get-Item "$limpia\sub\viejo.txt").LastWriteTime = (Get-Date).AddDays(-3)
    (Get-Item "$fuera\intocable.txt").LastWriteTime = (Get-Date).AddDays(-3)
    New-Item -ItemType Junction -Path "$limpia\enlace" -Target $fuera | Out-Null

    $r = Clear-Carpeta $limpia (Get-Date).AddHours(-24)
    Assert (-not (Test-Path "$limpia\sub\viejo.txt")) 'borra el archivo antiguo'
    Assert (Test-Path "$limpia\nuevo.txt") 'conserva el archivo reciente'
    Assert (Test-Path "$fuera\intocable.txt") 'no sigue uniones fuera de la carpeta'
    Assert (Test-Path $limpia) 'conserva la carpeta raiz'
    Assert ($r.Borrados -eq 1) 'cuenta un solo borrado'

    $a, $b = Split-Comando '"C:\Program Files\X\un.exe" /S'
    Assert ($a -eq 'C:\Program Files\X\un.exe' -and $b -eq '/S') 'comando con comillas'
    $a, $b = Split-Comando 'C:\Program Files\X\un.exe --quitar'
    Assert ($a -eq 'C:\Program Files\X\un.exe' -and $b -eq '--quitar') 'comando sin comillas'
    # Espacio en disco, con datos creados aqui
    $disco = Join-Path $base 'disco'
    New-Item -ItemType Directory -Force "$disco\proy\target\sub", "$disco\suelto" | Out-Null
    '[package]' | Set-Content "$disco\proy\Cargo.toml"
    foreach ($n in "$disco\proy\target\sub\a.bin", "$disco\suelto\b.mkv") { $f = [IO.File]::Create($n); $f.SetLength(3MB); $f.Close() }
    New-Item -ItemType Junction -Path "$disco\proy\target\enlace" -Target $fuera | Out-Null
    Assert (Invoke-AnalisisDisco $disco) 'analiza la carpeta'
    Assert ([OpcDisco]::Tamano($disco) -ge 6MB -and [OpcDisco]::Tamano($disco) -lt 7MB) 'suma tamanos sin seguir uniones'
    $v = @(Get-ContenidoCarpeta "$disco\proy")
    $t1 = $v | Where-Object Nombre -eq 'target'
    Assert ($t1.Borrable -and $t1.Consejo -like 'Compil*' -and $t1.Bytes -ge 3MB) 'reconoce una compilacion'
    $rm = Remove-Elementos @("$disco\proy\target") $true
    Assert ($rm.Borrados -eq 1 -and -not (Test-Path "$disco\proy\target")) 'borra definitivamente una carpeta'
    Assert (Test-Path "$fuera\intocable.txt") 'no borra a traves de una union'
    Assert ([OpcDisco]::Tamano($disco) -lt 4MB) 'actualiza el tamano tras borrar'
    $rm = Remove-Elementos @("$disco\suelto") $false
    Assert ($rm.Borrados -eq 1 -and -not (Test-Path "$disco\suelto")) 'envia una carpeta a la papelera'

    foreach ($r in "$env:windir\System32", $env:ProgramFiles, "$env:SystemDrive\", $env:USERPROFILE, "$env:USERPROFILE\Downloads",
        $env:LOCALAPPDATA, "$env:SystemDrive\pagefile.sys", "$env:SystemDrive\Users", $PSScriptRoot.Replace('\pruebas', ''), "$env:SystemDrive\dev") {
        if ($r -eq "$env:SystemDrive\dev" -and -not $PSScriptRoot.StartsWith("$r\", 'OrdinalIgnoreCase')) { continue }
        Assert ((Get-MotivoProteccion $r) -ne $null) "protege $r"
    }
    Assert ((Get-MotivoProteccion "$env:USERPROFILE\Downloads\peli.mkv") -eq $null) 'permite borrar una descarga'
    $rm = Remove-Elementos @("$env:windir\System32\kernel32.dll") $true
    Assert ($rm.Borrados -eq 0 -and (Test-Path "$env:windir\System32\kernel32.dll")) 'rechaza borrar algo protegido'

    # Juegos: carpetas de mentira dentro de una biblioteca temporal
    $lib = Join-Path $base 'biblioteca'
    New-Item -ItemType Directory -Force "$lib\ConDesinstalador\datos", "$lib\SinDesinstalador" | Out-Null
    foreach ($n in "$lib\ConDesinstalador\datos\a.bin", "$lib\SinDesinstalador\b.bin") { $f = [IO.File]::Create($n); $f.SetLength(3MB); $f.Close() }
    & (Get-Module Motor) { param($l) $script:LibPrueba = $l; function script:Get-Bibliotecas { $script:LibPrueba } } $lib
    $falsos = @([pscustomobject]@{ Nombre = 'Juego Demo'; Carpeta = "$lib\ConDesinstalador\datos" })
    [void](Invoke-AnalisisDisco $base)
    $c = Get-Clase "$lib\ConDesinstalador\datos\a.bin" $false $falsos
    Assert ($c.Estado -eq 'Programa' -and $c.Unidad -eq "$lib\ConDesinstalador") 'un archivo de un juego lleva a su desinstalador'
    Assert ((Get-Clase "$lib\SinDesinstalador" $true $falsos).Estado -eq 'Juego') 'juego sin desinstalador'
    Assert ((Get-Clase $lib $true $falsos).Estado -eq 'Contenedor') 'la biblioteca no se borra entera'
    Assert ((Get-Clase "$env:windir\System32" $true @()).Estado -eq 'Oculto') 'Windows no se muestra'
    Assert ((Get-Clase "$env:SystemDrive\pagefile.sys" $false @()).Estado -eq 'Oculto') 'pagefile no se muestra'
    Assert ((Get-Clase "$env:ProgramFiles\Common Files" $true @()).Estado -eq 'Oculto') 'archivos comunes no se muestran'
    Assert ((Get-Clase "$env:LOCALAPPDATA\Microsoft\Windows" $true @()).Estado -eq 'Oculto') 'datos de Windows no se muestran'
    Remove-Item "$lib\ConDesinstalador\datos\a.bin"
    Update-Medidas @("$lib\ConDesinstalador")
    Assert ([OpcDisco]::Tamano("$lib\ConDesinstalador") -eq 0 -and [OpcDisco]::Tamano($lib) -eq 3MB) 'vuelve a medir tras desinstalar'

    $od = Join-Path $base 'OneDrive\carpeta'
    New-Item -ItemType Directory -Force $od | Out-Null
    'x' | Set-Content "$od\a.zip"
    $rm = Remove-Elementos @("$od\a.zip") $true
    Assert ($rm.Borrados -eq 1 -and -not (Test-Path "$od\a.zip")) 'elimina un archivo de OneDrive si se pide'

    # Papelera: primero con una de mentira (formatos de Windows 7 y 10), luego con un archivo propio en la real
    $bin = Join-Path $base 'opc_prueba_bin'; New-Item -ItemType Directory $bin | Out-Null
    foreach ($ver in 1, 2) {
        $orig = "$base\origen\archivo$ver.txt"
        "dato$ver" | Set-Content "$bin\`$Rdemo$ver.txt"
        $ms = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $ms
        $w.Write([long]$ver); $w.Write([long]7); $w.Write((Get-Date).ToFileTime())
        if ($ver -eq 2) { $w.Write([int]($orig.Length + 1)); $w.Write([Text.Encoding]::Unicode.GetBytes("$orig`0")) }
        else { $campo = New-Object byte[] 520; [void][Text.Encoding]::Unicode.GetBytes($orig, 0, $orig.Length, $campo, 0); $w.Write($campo) }
        [IO.File]::WriteAllBytes("$bin\`$Idemo$ver.txt", $ms.ToArray())
    }
    $items = @(Get-Papelera @($bin))
    Assert ($items.Count -eq 2 -and ($items.Nombre -contains 'archivo1.txt') -and ($items.Nombre -contains 'archivo2.txt')) 'lee la papelera'
    $r = Restore-DePapelera @($items | Where-Object Nombre -eq 'archivo1.txt')
    Assert ($r.Hechos -eq 1 -and (Test-Path "$base\origen\archivo1.txt") -and -not (Test-Path "$bin\`$Idemo1.txt")) 'restaura a su sitio'
    $r = Remove-DePapelera @($items | Where-Object Nombre -eq 'archivo2.txt')
    Assert ($r.Hechos -eq 1 -and @(Get-Papelera @($bin)).Count -eq 0) 'elimina solo lo marcado'
    $r = Remove-DePapelera @([pscustomobject]@{ Contenido = "$fuera\intocable.txt"; Ficha = 'x'; Nombre = 'x'; Bytes = 0 })
    Assert ($r.Hechos -eq 0 -and (Test-Path "$fuera\intocable.txt")) 'no elimina nada fuera de la papelera'

    $mio = "$base\opc_real_$PID.txt"; 'real' | Set-Content $mio
    [void](Remove-Elementos @($mio) $false)
    $real = @(Get-Papelera | Where-Object Origen -eq $mio)
    Assert ($real.Count -eq 1) 'encuentra en la papelera real lo recien enviado'
    $r = Restore-DePapelera $real
    Assert ($r.Hechos -eq 1 -and (Test-Path $mio)) 'restaura desde la papelera real'
    [void](Remove-Elementos @($mio) $false)
    $r = Remove-DePapelera @(Get-Papelera | Where-Object Origen -eq $mio)
    Assert ($r.Hechos -eq 1 -and -not (Get-Papelera | Where-Object Origen -eq $mio)) 'elimina de la papelera real solo ese archivo'

    # Puntos de restauracion, simulados: no se crea ninguno real
    $m = Get-Module Motor
    $res = & $m {
        $script:Fake = New-Object System.Collections.ArrayList
        function script:Test-Admin { $true }
        function script:Get-ComputerRestorePoint { $script:Fake }
        function script:Checkpoint-Computer { param($Description, $RestorePointType, $ErrorAction, $WarningVariable, $WarningAction)
            if ($script:Fake.Count -eq 0) { [void]$script:Fake.Add([pscustomobject]@{ SequenceNumber = 7; Description = $Description
                CreationTime = [Management.ManagementDateTimeConverter]::ToDmtfDateTime((Get-Date)) }) } }
        New-PuntoRestauracion 'prueba'
        New-PuntoRestauracion 'otro'
    }
    Assert ($res[0].Creado -and $res[0].Mensaje -like '*prueba*') 'confirma el punto creado'
    Assert (-not $res[1].Creado -and $res[1].Mensaje -like '*24 horas*') 'avisa si Windows no crea otro'
    Import-Module (Join-Path $PSScriptRoot '..\modulos\Motor.psm1') -Force -DisableNameChecking
    & (Get-Module Motor) { param($h) $script:Historial = $h } $histPrueba

    $clave = "HKCU:\Software\OptimizaPC_prueba_$PID"
    $e = [pscustomobject]@{ Nombre = 'Demo'; ClaveEstado = $clave }
    [void](Set-Inicio @($e) $false)
    Assert ((Get-ItemProperty $clave).Demo[0] -eq 3) 'desactiva un inicio'
    [void](Set-Inicio @($e) $true)
    Assert ((Get-ItemProperty $clave).Demo[0] -eq 2) 'reactiva un inicio'
    Remove-Item $clave -Recurse
} finally {
    # Lo que las pruebas mandaron a la papelera tambien se quita (solo lo salido de esta carpeta).
    [void](Remove-DePapelera @(Get-Papelera | Where-Object { $_.Origen.StartsWith("$base\", [StringComparison]::OrdinalIgnoreCase) }))
    if (Test-Path "$base\disco\proy\target\enlace") { [IO.Directory]::Delete("$base\disco\proy\target\enlace") }
    if (Test-Path "$limpia\enlace") { [IO.Directory]::Delete("$limpia\enlace") }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}

Import-Module (Join-Path $PSScriptRoot '..\modulos\Motor.psm1') -Force -DisableNameChecking
& (Get-Module Motor) { param($h) $script:Historial = $h } $histPrueba
'--- Lecturas reales (no modifican nada) ---'
$d = Get-Diagnostico
Assert ($d.Resumen.RamTotal -gt 0) 'resumen del equipo'
Assert (@($d.Procesos).Count -gt 0) 'procesos pesados'
$l = @(Get-Limpieza); Assert ($l.Count -ge 6) "analisis de limpieza ($($l.Count) categorias)"
$l | Format-Table Categoria, Archivos, Tamano, Nota -AutoSize | Out-String -Width 160
$i = @(Get-Inicio); Assert ($i.Count -ge 0) "programas de inicio ($($i.Count))"
$p = @(Get-Programas); Assert ($p.Count -gt 0) "programas instalados ($($p.Count))"
Assert (@(Get-PlanesEnergia | Where-Object Activo).Count -eq 1) 'plan de energia activo'
$d.Consejos | Format-Table -Wrap | Out-String -Width 160
'--- Prueba de rendimiento ---'
$bench = Invoke-Benchmark
$bench | Format-List | Out-String
Assert ($bench.DiscoLectura -gt 0 -and $bench.CpuTodos -gt $bench.CpuUnHilo) 'prueba de rendimiento'
Assert (@(Get-Historial).Count -ge 1) 'historial guardado'
Remove-Item $histPrueba -ErrorAction SilentlyContinue
"Fallos: $script:Fallos"
exit $script:Fallos
