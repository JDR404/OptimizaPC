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

    # Carpetas vacias y sobrantes de programas
    $sb = Join-Path $base 'sobrantes'
    $datos = Join-Path $sb 'Local'
    New-Item -ItemType Directory -Force "$sb\vacia\sub\mas", "$sb\conArchivo\sub", "$sb\reciente", "$datos\ProgramaViejoXyz", "$datos\JuegoInstalado", "$datos\Pequena" | Out-Null
    'x' | Set-Content "$sb\conArchivo\sub\a.txt"
    New-Item -ItemType Junction -Path "$sb\conEnlace" -Target $fuera | Out-Null
    foreach ($n in "$datos\ProgramaViejoXyz\a.bin", "$datos\JuegoInstalado\b.bin") { $f = [IO.File]::Create($n); $f.SetLength(2MB); $f.Close() }
    New-Item -ItemType Directory -Force "$datos\JuegoConPartidasQwe\Saved\SaveGames" | Out-Null
    $f = [IO.File]::Create("$datos\JuegoConPartidasQwe\config.bin"); $f.SetLength(2MB); $f.Close()
    'partida' | Set-Content "$datos\JuegoConPartidasQwe\Saved\SaveGames\slot1.sav"
    New-Item -ItemType Directory -Force "$datos\ConExeQwe" | Out-Null
    $f = [IO.File]::Create("$datos\ConExeQwe\programa.exe"); $f.SetLength(2MB); $f.Close()
    'x' | Set-Content "$datos\Pequena\a.txt"
    foreach ($f in Get-ChildItem $datos -Recurse -File) { $f.LastWriteTime = (Get-Date).AddDays(-60) }
    foreach ($d in Get-ChildItem $sb -Recurse -Directory -Force) { if ($d.Name -ne 'reciente') { $d.LastWriteTime = (Get-Date).AddDays(-60) } }
    New-Item -ItemType Directory -Force "$sb\proyecto\carpetaVaciaXyz", "$sb\suelta\data" | Out-Null
    '{}' | Set-Content "$sb\proyecto\package.json"
    New-Item -ItemType Directory -Force "$datos\EnUsoAbc" | Out-Null
    $f = [IO.File]::Create("$datos\EnUsoAbc\vivo.bin"); $f.SetLength(2MB); $f.Close()
    (Get-Item "$datos\EnUsoAbc").LastWriteTime = (Get-Date).AddDays(-60)
    [void](Invoke-AnalisisDisco $sb)
    $fp = @([pscustomobject]@{ Nombre = 'Juego Instalado Pro'; Editor = 'Otro'; Carpeta = '' })
    $so = @(Get-Sobrantes -Programas $fp -Raices @($datos) -ExcluirVacias 'zzz_nada' -ExcluirSistema @())
    $rutas = @($so.Ruta)
    Assert ($rutas -contains "$sb\vacia") 'detecta una carpeta vacia (con subcarpetas vacias)'
    Assert ($rutas -notcontains "$sb\vacia\sub") 'solo ofrece la carpeta vacia de mas arriba'
    Assert ($rutas -notcontains "$sb\conArchivo" -and $rutas -notcontains "$sb\conArchivo\sub") 'no ofrece carpetas con archivos'
    Assert ($rutas -notcontains "$sb\proyecto\carpetaVaciaXyz") 'no ofrece vacias dentro de un proyecto de software'
    Assert ($rutas -notcontains "$sb\suelta\data") 'no ofrece vacias con nombre de estructura (data, logs...)'
    Assert ($rutas -notcontains "$sb\reciente") 'no ofrece una vacia recien creada'
    Assert ($rutas -notcontains "$sb\conEnlace") 'no ofrece una carpeta que contiene un enlace'
    Assert ($rutas -contains "$datos\ProgramaViejoXyz") 'detecta datos de un programa que ya no esta'
    $viejo = $so | Where-Object Ruta -eq "$datos\ProgramaViejoXyz"
    Assert ($viejo.Consejo -like '*confianza Dudosa (1)*' -and $viejo.Consejo -like '*Evidencia:*sin subcarpetas (+2)*') 'el sobrante muestra su confianza y la evidencia'
    Assert ($rutas -notcontains "$datos\JuegoConPartidasQwe") 'no ofrece datos de un juego con partidas guardadas'
    Assert ($rutas -notcontains "$datos\ConExeQwe") 'no ofrece una carpeta con programas .exe (evidencia en contra pesa mas)'
    Assert ($rutas -notcontains "$datos\JuegoInstalado") 'no ofrece datos de un programa instalado'
    Assert ($rutas -notcontains "$datos\EnUsoAbc") 'no ofrece una carpeta con archivos modificados hace poco'
    Assert ($rutas -notcontains "$datos\Pequena") 'no ofrece sobrantes minimos'
    Assert (-not ($so | Where-Object { -not $_.Borrable })) 'todo lo ofrecido se puede borrar'
    $rm = Remove-Elementos @("$sb\vacia") $true
    Assert ($rm.Borrados -eq 1 -and -not (Test-Path "$sb\vacia")) 'borra una carpeta vacia'
    Assert (@([OpcDisco]::Vacias()) -notcontains "$sb\vacia") 'actualiza la lista de vacias tras borrar'

    # Steam: carpetas de steamapps\common sin appmanifest (siempre Dudosa, nunca las que tienen manifiesto)
    $st = Join-Path $base 'steamfalso\steamapps'
    New-Item -ItemType Directory -Force "$st\common\JuegoConManifiesto", "$st\common\JuegoHuerfano", "$st\common\HuerfanoReciente" | Out-Null
    foreach ($n in "$st\common\JuegoConManifiesto\a.bin", "$st\common\JuegoHuerfano\b.bin", "$st\common\HuerfanoReciente\c.bin") { $f = [IO.File]::Create($n); $f.SetLength(2MB); $f.Close() }
    '"AppState"{"installdir" "JuegoConManifiesto"}' | Set-Content "$st\appmanifest_111.acf"
    foreach ($d in "$st\common\JuegoConManifiesto", "$st\common\JuegoHuerfano") { (Get-Item $d).LastWriteTime = (Get-Date).AddDays(-60) }
    $dl = Join-Path $base 'steamfalso\Local'
    New-Item -ItemType Directory -Force "$dl\JuegoConManifiesto", "$dl\JuegoSinTiendaQwe" | Out-Null
    foreach ($n in "$dl\JuegoConManifiesto\a.bin", "$dl\JuegoSinTiendaQwe\b.bin") { $f = [IO.File]::Create($n); $f.SetLength(2MB); $f.Close(); (Get-Item $n).LastWriteTime = (Get-Date).AddDays(-60) }
    foreach ($d in "$dl\JuegoConManifiesto", "$dl\JuegoSinTiendaQwe") { (Get-Item $d).LastWriteTime = (Get-Date).AddDays(-60) }
    [void](Invoke-AnalisisDisco (Join-Path $base 'steamfalso'))
    $sd = @(Get-Sobrantes -Programas $fp -Raices @($dl) -ExcluirVacias 'zzz_nada' -ExcluirSistema @() -SteamApps @($st) -EpicBibliotecas @())
    Assert (@($sd.Ruta) -notcontains "$dl\JuegoConManifiesto") 'datos de un juego instalado por Steam (sin desinstalador clasico) no se ofrecen'
    Assert (@($sd.Ruta) -contains "$dl\JuegoSinTiendaQwe") 'datos de un juego que ninguna tienda tiene si se ofrecen'
    $sv = @(Get-Sobrantes -Programas $fp -Raices @() -ExcluirVacias 'zzz_nada' -ExcluirSistema @() -SteamApps @($st))
    Assert (@($sv.Ruta) -contains "$st\common\JuegoHuerfano") 'Steam: ofrece la carpeta sin manifiesto'
    Assert (@($sv.Ruta) -notcontains "$st\common\JuegoConManifiesto") 'Steam: no ofrece un juego con manifiesto'
    Assert (@($sv.Ruta) -notcontains "$st\common\HuerfanoReciente") 'Steam: no ofrece una carpeta reciente (puede estar descargandose)'
    Assert (($sv | Where-Object Ruta -eq "$st\common\JuegoHuerfano").Consejo -like '*confianza Dudosa (0)*') 'Steam: siempre Dudosa y explicada'
    'basura' | Set-Content "$st\appmanifest_222.acf"
    $sv = @(Get-Sobrantes -Programas $fp -Raices @() -ExcluirVacias 'zzz_nada' -ExcluirSistema @() -SteamApps @($st))
    Assert (@($sv.Ruta) -notcontains "$st\common\JuegoHuerfano") 'Steam: con un manifiesto ilegible no ofrece nada'

    # Riot: ruta de instalacion mas profunda que la carpeta del juego; el lanzador nunca se ofrece
    $rt = Join-Path $base 'riotfalso'; $rtl = "$rt\Riot Games"; $rtm = "$rt\Metadata"
    New-Item -ItemType Directory -Force "$rtl\VALORANT\live", "$rtl\JuegoViejo", "$rtl\Riot Client.old", "$rtl\Reciente", "$rtm\valorant.live" | Out-Null
    foreach ($n in "$rtl\VALORANT\live\a.bin", "$rtl\JuegoViejo\b.bin", "$rtl\Riot Client.old\c.bin", "$rtl\Reciente\d.bin") { $f = [IO.File]::Create($n); $f.SetLength(2MB); $f.Close() }
    ('product_install_full_path: "' + ("$rtl\VALORANT\live" -replace '\\', '/') + '"') | Set-Content "$rtm\valorant.live\valorant.live.product_settings.yaml"
    foreach ($d in "$rtl\VALORANT", "$rtl\JuegoViejo", "$rtl\Riot Client.old") { (Get-Item $d).LastWriteTime = (Get-Date).AddDays(-60) }
    [void](Invoke-AnalisisDisco $rt)
    $rv = @(Get-Sobrantes -Programas $fp -Raices @() -ExcluirVacias 'zzz_nada' -ExcluirSistema @() -SteamApps @() -EpicBibliotecas @() -RiotBibliotecas @($rtl) -RiotMetadata $rtm)
    Assert (@($rv.Ruta) -contains "$rtl\JuegoViejo") 'Riot: ofrece la carpeta que ningun producto reclama'
    Assert (@($rv.Ruta) -notcontains "$rtl\VALORANT") 'Riot: no ofrece un juego cuya ruta de instalacion esta dentro de su carpeta'
    Assert (@($rv.Ruta) -notcontains "$rtl\Riot Client.old" -and @($rv.Ruta) -notcontains "$rtl\Reciente") 'Riot: no ofrece el lanzador ni lo reciente'
    'sin ruta' | Set-Content "$rtm\valorant.live\otro.product_settings.yaml"
    $rv = @(Get-Sobrantes -Programas $fp -Raices @() -ExcluirVacias 'zzz_nada' -ExcluirSistema @() -SteamApps @() -EpicBibliotecas @() -RiotBibliotecas @($rtl) -RiotMetadata $rtm)
    Assert (@($rv.Ruta) -notcontains "$rtl\JuegoViejo") 'Riot: con un producto ilegible no ofrece nada'

    # Elevacion desde carpeta: solo si ningun usuario normal puede modificarla
    Assert (-not (Test-CarpetaEscribiblePorUsuarios $env:ProgramFiles)) 'Program Files no es modificable por usuarios normales'
    $ac = Join-Path $base 'acl'; New-Item -ItemType Directory -Force $ac | Out-Null
    [void](icacls $ac /grant '*S-1-5-32-545:(OI)(CI)M')
    Assert (Test-CarpetaEscribiblePorUsuarios $ac) 'detecta una carpeta modificable por el grupo Usuarios'
    Assert (Test-CarpetaEscribiblePorUsuarios "$base\no_existe_xyz") 'si no puede comprobarse, se trata como no segura'

    # Epic: carpetas de la biblioteca que ningun .item reclama
    $ep = Join-Path $base 'epicfalso'; $epl = "$ep\Epic Games"; $epm = "$ep\Manifests"
    New-Item -ItemType Directory -Force "$epl\Reclamado", "$epl\Huerfano", "$epl\Launcher", $epm | Out-Null
    foreach ($n in "$epl\Reclamado\a.bin", "$epl\Huerfano\b.bin", "$epl\Launcher\c.bin") { $f = [IO.File]::Create($n); $f.SetLength(2MB); $f.Close() }
    (@{ InstallLocation = "$epl\Reclamado" } | ConvertTo-Json) | Set-Content "$epm\a.item"
    foreach ($d in "$epl\Reclamado", "$epl\Huerfano", "$epl\Launcher") { (Get-Item $d).LastWriteTime = (Get-Date).AddDays(-60) }
    [void](Invoke-AnalisisDisco $ep)
    $ev = @(Get-Sobrantes -Programas $fp -Raices @() -ExcluirVacias 'zzz_nada' -ExcluirSistema @() -SteamApps @() -EpicBibliotecas @($epl) -EpicManifiestos $epm)
    Assert (@($ev.Ruta) -contains "$epl\Huerfano") 'Epic: ofrece la carpeta sin manifiesto'
    Assert (@($ev.Ruta) -notcontains "$epl\Reclamado" -and @($ev.Ruta) -notcontains "$epl\Launcher") 'Epic: no ofrece juegos con manifiesto ni el lanzador'
    'no es json' | Set-Content "$epm\b.item"
    $ev = @(Get-Sobrantes -Programas $fp -Raices @() -ExcluirVacias 'zzz_nada' -ExcluirSistema @() -SteamApps @() -EpicBibliotecas @($epl) -EpicManifiestos $epm)
    Assert (@($ev.Ruta) -notcontains "$epl\Huerfano") 'Epic: con un manifiesto ilegible no ofrece nada'

    # Regresion (auditoria): una carpeta intermedia que es un enlace no debe permitir borrar fuera de ella
    $real = Join-Path $base 'destinoReal'; $zona = Join-Path $base 'zonaEnlace'
    New-Item -ItemType Directory -Force "$real\sub", $zona | Out-Null
    'importante' | Set-Content "$real\sub\a.txt"
    New-Item -ItemType Junction -Path "$zona\enlace" -Target $real | Out-Null
    Assert ((Get-MotivoProteccion "$zona\enlace\sub\a.txt") -like 'La ruta pasa por un enlace*') 'detecta un enlace en una carpeta intermedia'
    $rm = Remove-Elementos @("$zona\enlace\sub\a.txt") $true
    Assert ($rm.Borrados -eq 0 -and (Test-Path "$real\sub\a.txt")) 'no borra a traves de un enlace intermedio (definitivo)'
    $rm = Remove-Elementos @("$zona\enlace\sub") $false
    Assert ($rm.Borrados -eq 0 -and (Test-Path "$real\sub\a.txt")) 'no envia a la papelera a traves de un enlace intermedio'
    Assert ((Get-MotivoProteccion "$zona\enlace") -eq $null) 'el propio enlace si se puede quitar (solo el enlace)'
    foreach ($mala in 'relativa\a.txt', "$zona\*.txt", "$zona\a.txt:flujo", '\\?\C:\x\a.txt', '\\servidor\recurso\a.txt') {
        Assert ((Get-MotivoProteccion $mala) -eq 'Ruta no válida') "rechaza la ruta no valida: $mala"
    }
    $corto = (New-Object -ComObject Scripting.FileSystemObject).GetFolder($env:ProgramFiles).ShortPath
    Assert ((Get-MotivoProteccion "$corto\Algo\x.dll") -ne $null) 'protege Program Files escrito con nombre corto 8.3'
    $ajeno = [pscustomobject]@{ Contenido = "$base\origen\`$Rtrampa.txt"; Ficha = 'x'; Nombre = 'x'; Bytes = 0 }
    Assert (-not (Test-ElementoPapelera $ajeno)) 'la papelera no acepta rutas que solo parecen de papelera'
    # Recorrido en paralelo: mismo resultado que con un hilo (arbol fijo, sin archivos vivos)
    $par = Join-Path $base 'paralelo'
    foreach ($a in 1..4) { foreach ($b in 1..4) { foreach ($c in 1..3) {
        New-Item -ItemType Directory -Force "$par\a$a\b$b\c$c" | Out-Null
        if (($a + $b + $c) % 3) { [IO.File]::WriteAllBytes("$par\a$a\b$b\c$c\f.bin", (New-Object byte[] ($a * 1000 + $b * 10 + $c))) }
    } } }
    $res = foreach ($h in 1, 4) {
        [OpcDisco]::Hilos = $h
        [void][OpcDisco]::Analizar($par)
        "$([OpcDisco]::Tamano($par))|$([OpcDisco]::Contados)|$(@([OpcDisco]::Vacias()).Count)|$([OpcDisco]::Tamano("$par\a2\b3"))"
    }
    [OpcDisco]::Hilos = 1
    Assert ($res[0] -eq $res[1] -and $res[0] -match '^\d+\|\d+\|[1-9]') "el recorrido en paralelo da lo mismo que con un hilo ($($res[0]))"
    # Regresion (auditoria B-04): solo se borra lo mismo que se mostro y confirmo
    $tc = Join-Path $base 'toctou'; New-Item -ItemType Directory -Force "$tc\carpeta", "$tc\otro" | Out-Null
    'contenido' | Set-Content "$tc\archivo.txt"; 'x' | Set-Content "$tc\carpeta\dentro.txt"; 'y' | Set-Content "$tc\otro\z.txt"
    $h = @{}; foreach ($r in "$tc\archivo.txt", "$tc\carpeta") { $h[$r] = Get-Huella $r }
    Start-Sleep -Milliseconds 50
    'contenido distinto y mas largo' | Set-Content "$tc\archivo.txt"             # el archivo cambia tras la lista
    Remove-Item "$tc\carpeta" -Recurse -Force                                       # la carpeta se reemplaza por un enlace
    New-Item -ItemType Junction -Path "$tc\carpeta" -Target "$tc\otro" | Out-Null
    $rm = Remove-Elementos @("$tc\archivo.txt", "$tc\carpeta") $true ([IntPtr]::Zero) $h
    Assert ($rm.Borrados -eq 0 -and (Test-Path "$tc\archivo.txt") -and (Test-Path "$tc\otro\z.txt")) 'no borra lo que cambio despues de la lista (archivo y enlace)'
    Assert (@($rm.Avisos | Where-Object { $_ -like 'Cambi*' }).Count -eq 2) 'avisa de cada elemento que cambio'
    $h2 = @{ "$tc\archivo.txt" = (Get-Huella "$tc\archivo.txt") }
    $rm = Remove-Elementos @("$tc\archivo.txt") $true ([IntPtr]::Zero) $h2
    Assert ($rm.Borrados -eq 1 -and -not (Test-Path "$tc\archivo.txt")) 'borra lo que sigue igual a lo mostrado'
    Assert ((@(Get-ContenidoCarpeta $tc | Where-Object Nombre -eq 'otro')[0].Huella) -like 'D|*') 'la lista incluye la huella de cada elemento'
    # Regresion (auditoria B-05): otra unidad con Windows y Program Files tambien se protege
    $letra = ([char[]](90..70) | Where-Object { -not (Test-Path "$($_):\") } | Select-Object -First 1)
    if ($letra) {
        $otra = Join-Path $base 'otraUnidad'
        New-Item -ItemType Directory -Force "$otra\Windows\System32", "$otra\Program Files\App", "$otra\Datos" | Out-Null
        subst "${letra}:" $otra
        try {
            Assert ((Get-MotivoProteccion "${letra}:\Windows\System32\a.dll") -eq 'Es de Windows') 'protege el Windows de otra unidad'
            Assert ((Get-MotivoProteccion "${letra}:\Program Files\App\a.dll") -like 'Programa*') 'protege Program Files de otra unidad'
            Assert ((Get-MotivoProteccion "${letra}:\Datos\a.txt") -eq $null) 'permite datos normales en otra unidad'
        } finally { subst "${letra}:" /d }
    } else { '  OMITIDA  no hay letra de unidad libre para la prueba de otra unidad' }
    $od = Join-Path $base 'OneDrive\carpeta'
    New-Item -ItemType Directory -Force $od | Out-Null
    'x' | Set-Content "$od\a.zip"
    $rm = Remove-Elementos @("$od\a.zip") $true
    Assert ($rm.Borrados -eq 1 -and -not (Test-Path "$od\a.zip")) 'elimina un archivo de OneDrive si se pide'

    # Papelera: primero con una de mentira (formatos de Windows 7 y 10), luego con un archivo propio en la real
    $bin = Join-Path $base 'opc_prueba_bin'; New-Item -ItemType Directory $bin | Out-Null
    & (Get-Module Motor) { param($b) $script:PapeleraPrueba = $b } $bin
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
} catch {
    # Una excepcion a mitad de las pruebas no puede terminar en "0 fallos": cuenta como fallo.
    Assert $false "excepcion inesperada: $($_.Exception.Message) (linea $($_.InvocationInfo.ScriptLineNumber))"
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
