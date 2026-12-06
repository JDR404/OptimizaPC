# Motor de OptimizaPC: toda la logica, sin interfaz.

$script:Raiz = Split-Path $PSScriptRoot -Parent
$script:Historial = Join-Path $script:Raiz 'datos\historial.json'
# Si la carpeta del programa es de solo lectura, el historial va a la del usuario.
$script:HistorialAlterno = Join-Path "$env:LOCALAPPDATA" 'OptimizaPC\historial.json'
if (-not (Test-Path $script:Historial) -and (Test-Path $script:HistorialAlterno)) { $script:Historial = $script:HistorialAlterno }
# La version de un solo archivo guarda sus datos aparte del codigo, igual con o sin administrador.
if ($env:OPC_DATOS) { $script:Historial = Join-Path $env:OPC_DATOS 'historial.json'; $script:HistorialAlterno = $script:Historial }

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Format-Tamano([double]$Bytes) {
    if ($Bytes -ge 1GB) { return '{0:N2} GB' -f ($Bytes / 1GB) }
    if ($Bytes -ge 1MB) { return '{0:N1} MB' -f ($Bytes / 1MB) }
    '{0:N0} KB' -f ($Bytes / 1KB)
}

# ---------------------------------------------------------------- Rendimiento

# Un PC con contadores danados o sin cierto servicio no debe tumbar el analisis.
function Get-Dato([scriptblock]$Consulta, $SiFalla) {
    try { $r = & $Consulta; if ($null -eq $r) { $SiFalla } else { $r } } catch { $SiFalla }
}

function Get-Resumen {
    $os = Get-Dato { Get-CimInstance Win32_OperatingSystem -ErrorAction Stop }
    $cpu = Get-Dato { Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1 }
    $uso = Get-Dato { (Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop).PercentProcessorTime } $cpu.LoadPercentage
    if ($os) {
        $sistema = $os.Caption
        $ramTotal = [double]$os.TotalVisibleMemorySize * 1KB
        $ramUsada = $ramTotal - [double]$os.FreePhysicalMemory * 1KB
        $horas = [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalHours, 1)
    } else {
        $sistema = [Environment]::OSVersion.VersionString
        $ramTotal = 0.0; $ramUsada = 0.0
        $horas = [math]::Round([Math]::Abs([Environment]::TickCount) / 3600000, 1)
    }
    $discos = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady -and $_.TotalSize } | ForEach-Object {
        [pscustomobject]@{ Letra = $_.Name.TrimEnd('\'); Libre = [double]$_.AvailableFreeSpace; Total = [double]$_.TotalSize
            PctLibre = [math]::Round(100 * $_.AvailableFreeSpace / $_.TotalSize) }
    })
    $fisicos = @(Get-Dato { Get-PhysicalDisk -ErrorAction Stop | ForEach-Object {
        [pscustomobject]@{ Nombre = $_.FriendlyName; Tipo = "$($_.MediaType)"; Salud = "$($_.HealthStatus)"; Total = [double]$_.Size }
    } } @())
    [pscustomobject]@{
        Equipo = $env:COMPUTERNAME
        Sistema = $sistema
        Cpu = $(if ($cpu.Name) { $cpu.Name.Trim() } else { 'Procesador no identificado' })
        Nucleos = $(if ($cpu.NumberOfCores) { "$($cpu.NumberOfCores) núcleos / $($cpu.NumberOfLogicalProcessors) hilos" } else { "$([Environment]::ProcessorCount) hilos" })
        Gpu = Get-Dato { @(Get-CimInstance Win32_VideoController -ErrorAction Stop).Name -join ', ' } 'no identificados'
        UsoCpu = [int]$uso
        RamTotal = [double]$ramTotal
        RamUsada = [double]$ramUsada
        PctRam = $(if ($ramTotal) { [math]::Round(100 * $ramUsada / $ramTotal) } else { 0 })
        HorasEncendido = $horas
        Discos = $discos
        Fisicos = $fisicos
        Admin = Test-Admin
    }
}

function Get-ProcesosPesados([int]$Cuantos = 15) {
    $hilos = [Environment]::ProcessorCount
    $datos = Get-Dato { Get-CimInstance Win32_PerfFormattedData_PerfProc_Process -ErrorAction Stop }
    if (-not $datos) {
        # Sin contadores de rendimiento: solo memoria.
        return Get-Process | Group-Object ProcessName | ForEach-Object {
            [pscustomobject]@{ Proceso = $_.Name; Instancias = $_.Count
                RamMB = [math]::Round(($_.Group | Measure-Object WorkingSet64 -Sum).Sum / 1MB); Cpu = '-' }
        } | Sort-Object RamMB -Descending | Select-Object -First $Cuantos
    }
    $datos |
        Where-Object { $_.Name -ne '_Total' -and $_.Name -ne 'Idle' } |
        Group-Object { $_.Name -replace '#\d+$', '' } |
        ForEach-Object {
            $ram = ($_.Group | Measure-Object WorkingSetPrivate -Sum).Sum
            $cpu = ($_.Group | Measure-Object PercentProcessorTime -Sum).Sum
            [pscustomobject]@{ Proceso = $_.Name; Instancias = $_.Count
                RamMB = [math]::Round($ram / 1MB); Cpu = [math]::Round($cpu / $hilos, 1) }
        } | Sort-Object RamMB -Descending | Select-Object -First $Cuantos
}

function Test-ReinicioPendiente {
    (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
    (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
}

function Get-Diagnostico {
    $r = Get-Resumen
    $consejos = New-Object System.Collections.Generic.List[object]
    $nuevo = { param($nivel, $texto) $consejos.Add([pscustomobject]@{ Nivel = $nivel; Recomendacion = $texto }) }

    foreach ($d in $r.Discos) {
        if ($d.PctLibre -lt 10) { & $nuevo 'Alto' "El disco $($d.Letra) solo tiene $($d.PctLibre)% libre. Usa Limpieza y Espacio en disco." }
        elseif ($d.PctLibre -lt 20) { & $nuevo 'Medio' "El disco $($d.Letra) tiene $($d.PctLibre)% libre. Conviene liberar espacio." }
    }
    foreach ($f in $r.Fisicos) {
        if ($f.Salud -ne 'Healthy') { & $nuevo 'Alto' "El disco '$($f.Nombre)' reporta estado '$($f.Salud)'. Haz copia de seguridad ya." }
        if ($f.Tipo -eq 'HDD') { & $nuevo 'Info' "'$($f.Nombre)' es un disco mecánico (HDD). Si Windows esta ahi, pasar a SSD es la mejora más notable." }
    }
    if ($r.PctRam -ge 80) { & $nuevo 'Medio' "La memoria RAM está al $($r.PctRam)%. Revisa los procesos pesados y los programas de inicio." }
    if ($r.UsoCpu -ge 80) { & $nuevo 'Medio' "El procesador está al $($r.UsoCpu)% en este momento. Revisa que proceso lo consume." }
    $activos = @(Get-Dato { Get-Inicio | Where-Object Activo } @()).Count
    if ($activos -gt 8) { & $nuevo 'Medio' "Hay $activos programas que arrancan con Windows. Desactiva los que no necesites." }
    if ($r.HorasEncendido -gt 168) { & $nuevo 'Bajo' "El equipo lleva $([math]::Round($r.HorasEncendido / 24)) días sin reiniciar." }
    if (Test-ReinicioPendiente) { & $nuevo 'Medio' 'Windows tiene un reinicio pendiente por actualizaciones.' }
    $cortes = @(Get-Dato { Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41
        StartTime = (Get-Date).AddDays(-30) } -ErrorAction Stop } @()).Count
    if ($cortes -ge 3) { & $nuevo 'Medio' "Windows se apagó sin cerrar bien $cortes veces en 30 días. Si no fue por cortar la corriente, revisa fuente, temperaturas y drivers." }
    if ($consejos.Count -eq 0) { & $nuevo 'OK' 'No se detectaron problemas evidentes.' }

    [pscustomobject]@{ Resumen = $r; Consejos = $consejos.ToArray(); Procesos = @(Get-ProcesosPesados) }
}

# ---------------------------------------------------------------- Prueba de rendimiento

$script:CodigoBench = @'
using System;
using System.IO;
using System.Diagnostics;
using System.Threading;
using System.Runtime.InteropServices;
using System.Security.Cryptography;

public static class OpcBench {
    static double HashMBs(int hilos, double segundos) {
        long total = 0;
        var lista = new Thread[hilos];
        var reloj = Stopwatch.StartNew();
        for (int i = 0; i < hilos; i++) {
            lista[i] = new Thread(() => {
                var datos = new byte[1 << 20];
                using (var sha = SHA256.Create()) {
                    while (reloj.Elapsed.TotalSeconds < segundos) { sha.ComputeHash(datos); Interlocked.Increment(ref total); }
                }
            });
            lista[i].Start();
        }
        foreach (var t in lista) t.Join();
        return total / reloj.Elapsed.TotalSeconds;
    }
    public static double CpuUno() { return HashMBs(1, 2.0); }
    public static double CpuTodos() { return HashMBs(Environment.ProcessorCount, 3.0); }
    public static double Ram() {
        var a = new byte[64 << 20];
        var b = new byte[64 << 20];
        Buffer.BlockCopy(a, 0, b, 0, a.Length);
        var reloj = Stopwatch.StartNew();
        long copias = 0;
        while (reloj.Elapsed.TotalSeconds < 1.5) { Buffer.BlockCopy(a, 0, b, 0, a.Length); copias++; }
        return copias * 64.0 / reloj.Elapsed.TotalSeconds;
    }
    // Sin cache de Windows: requiere buffer alineado a 4096.
    public static double[] Disco(string ruta, int mb) {
        const FileOptions SinCache = (FileOptions)0x20000000;
        int bloque = 1 << 20;
        var crudo = new byte[bloque + 4096];
        new Random(1).NextBytes(crudo);
        var pin = GCHandle.Alloc(crudo, GCHandleType.Pinned);
        try {
            long dir = pin.AddrOfPinnedObject().ToInt64();
            int desp = (int)((4096 - dir % 4096) % 4096);
            var reloj = Stopwatch.StartNew();
            using (var f = new FileStream(ruta, FileMode.CreateNew, FileAccess.Write, FileShare.None, 1, SinCache | FileOptions.WriteThrough)) {
                for (int i = 0; i < mb; i++) f.Write(crudo, desp, bloque);
            }
            double escritura = mb / reloj.Elapsed.TotalSeconds;
            reloj.Restart();
            using (var f = new FileStream(ruta, FileMode.Open, FileAccess.Read, FileShare.None, 1, SinCache | FileOptions.SequentialScan)) {
                while (f.Read(crudo, desp, bloque) > 0) { }
            }
            double lectura = mb / reloj.Elapsed.TotalSeconds;
            return new double[] { escritura, lectura };
        } finally {
            pin.Free();
            if (File.Exists(ruta)) File.Delete(ruta);
        }
    }
}
'@

function Invoke-Benchmark {
    if (-not ('OpcBench' -as [type])) { Add-Type -TypeDefinition $script:CodigoBench -Language CSharp }
    $unidad = [IO.Path]::GetPathRoot($env:TEMP)
    if ((New-Object IO.DriveInfo $unidad).AvailableFreeSpace -lt 2GB) { throw "Se necesitan al menos 2 GB libres en $unidad para la prueba." }
    $archivo = Join-Path $env:TEMP ("opc_bench_{0}.tmp" -f [guid]::NewGuid())
    $cpu1 = [OpcBench]::CpuUno()
    $cpuN = [OpcBench]::CpuTodos()
    $ram = [OpcBench]::Ram()
    $disco = [OpcBench]::Disco($archivo, 512)
    $res = [pscustomobject]@{
        Fecha = (Get-Date).ToString('yyyy-MM-dd HH:mm')
        CpuUnHilo = [math]::Round($cpu1)
        CpuTodos = [math]::Round($cpuN)
        Ram = [math]::Round($ram)
        DiscoEscritura = [math]::Round($disco[0])
        DiscoLectura = [math]::Round($disco[1])
    }
    $todo = @(Get-Historial) + $res | Select-Object -Last 50
    $guardar = {
        New-Item -ItemType Directory -Force (Split-Path $script:Historial) -ErrorAction Stop | Out-Null
        ConvertTo-Json -InputObject @($todo) | Set-Content $script:Historial -Encoding UTF8 -ErrorAction Stop
    }
    try { & $guardar } catch { $script:Historial = $script:HistorialAlterno; & $guardar }
    $res
}

function Get-Historial {
    if (-not (Test-Path $script:Historial)) { return }
    $json = Get-Content $script:Historial -Raw -Encoding UTF8 | ConvertFrom-Json
    # Windows PowerShell 5.1 a veces guarda una lista como { "value": [...], "Count": n }: se acepta ese formato.
    if ($json -and $json.PSObject.Properties['value']) { $json = $json.value }
    $json | ForEach-Object { $_ }
}

# ---------------------------------------------------------------- Limpieza

function Get-CategoriasLimpieza {
    $l = $env:LOCALAPPDATA
    $nav = { param($base) if (Test-Path $base) {
        Get-ChildItem $base -Directory -ErrorAction SilentlyContinue | ForEach-Object {
            foreach ($s in 'Cache', 'Code Cache', 'GPUCache') { Join-Path $_.FullName $s } } } }
    $firefox = @(Get-ChildItem "$l\Mozilla\Firefox\Profiles" -Directory -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'cache2' })
    $c = { param($id, $nombre, $rutas, $horas, $admin, $proceso, $marcar)
        [pscustomobject]@{ Id = $id; Nombre = $nombre; Rutas = @($rutas); Horas = $horas; Admin = $admin; Proceso = $proceso; Marcar = $marcar } }
    & $c 'tempUsuario' 'Temporales del usuario (más de 24 h)' $env:TEMP 24 $false $null $true
    & $c 'tempWindows' 'Temporales de Windows (más de 24 h)' "$env:windir\Temp" 24 $true $null $true
    & $c 'wupdate' 'Descargas de Windows Update (más de 7 días)' "$env:windir\SoftwareDistribution\Download" 168 $true $null $false
    & $c 'volcados' 'Volcados de errores' @("$l\CrashDumps", "$env:windir\Minidump") 0 $false $null $true
    & $c 'informes' 'Informes de errores de Windows' @("$l\Microsoft\Windows\WER\ReportArchive", "$l\Microsoft\Windows\WER\ReportQueue") 0 $false $null $true
    & $c 'shaders' 'Caché de sombreadores (se regenera al jugar)' @("$l\D3DSCache", "$l\AMD\DxCache", "$l\AMD\DxcCache", "$l\NVIDIA\DXCache") 0 $false $null $false
    & $c 'chrome' 'Caché de Chrome (sin tocar claves ni historial)' (& $nav "$l\Google\Chrome\User Data") 0 $false 'chrome' $true
    & $c 'edge' 'Caché de Edge (sin tocar claves ni historial)' (& $nav "$l\Microsoft\Edge\User Data") 0 $false 'msedge' $true
    & $c 'firefox' 'Caché de Firefox' $firefox 0 $false 'firefox' $true
}

# Recorre una carpeta sin seguir enlaces ni uniones (evita salirse de ella).
function Get-ArchivosSeguro([string]$Ruta) {
    if (-not (Test-Path -LiteralPath $Ruta -PathType Container)) { return }
    $inicio = New-Object IO.DirectoryInfo $Ruta
    if ($inicio.Attributes -band [IO.FileAttributes]::ReparsePoint) { return }
    $pila = New-Object System.Collections.Generic.Stack[System.IO.DirectoryInfo]
    $pila.Push($inicio)
    while ($pila.Count -gt 0) {
        $dir = $pila.Pop()
        try { $hijos = $dir.GetFileSystemInfos() } catch { continue }
        foreach ($h in $hijos) {
            if ($h.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($h -is [IO.DirectoryInfo]) { $pila.Push($h) } else { $h }
        }
    }
}

function Get-TamanoPapelera {
    try {
        $items = (New-Object -ComObject Shell.Application).NameSpace(10).Items()
        $suma = 0.0; $n = 0
        foreach ($i in $items) { $suma += $i.Size; $n++ }
        [pscustomobject]@{ Bytes = $suma; Archivos = $n }
    } catch { [pscustomobject]@{ Bytes = 0; Archivos = 0 } }
}

# Windows esta instalando o preparando una actualizacion: no se toca su carpeta de descargas.
function Test-ActualizacionEnCurso {
    [bool](Get-Process -Name TiWorker, TrustedInstaller, MoUsoCoreWorker, wusa -ErrorAction SilentlyContinue)
}

function Get-Limpieza {
    $admin = Test-Admin
    foreach ($cat in Get-CategoriasLimpieza) {
        # Los navegadores solo se listan si tienen carpetas de cache en este equipo.
        if ($cat.Proceso -and -not ($cat.Rutas | Where-Object { $_ -and (Test-Path -LiteralPath $_) })) { continue }
        $limite = (Get-Date).AddHours(-$cat.Horas)
        $bytes = 0.0; $n = 0
        foreach ($ruta in $cat.Rutas) {
            foreach ($f in Get-ArchivosSeguro $ruta) {
                if ($f.LastWriteTime -le $limite) { $bytes += $f.Length; $n++ }
            }
        }
        $nota = ''
        if ($cat.Admin -and -not $admin) { $nota = 'Requiere administrador' }
        elseif ($cat.Proceso -and (Get-Process $cat.Proceso -ErrorAction SilentlyContinue)) { $nota = 'Cierra el navegador antes de limpiar' }
        elseif ($cat.Id -eq 'wupdate' -and (Test-ActualizacionEnCurso)) { $nota = 'Windows está actualizando: inténtalo más tarde' }
        [pscustomobject]@{ Sel = ($cat.Marcar -and -not $nota -and $n -gt 0); Id = $cat.Id; Categoria = $cat.Nombre
            Archivos = $n; Bytes = $bytes; Tamano = Format-Tamano $bytes; Nota = $nota }
    }
    $p = Get-TamanoPapelera
    [pscustomobject]@{ Sel = $false; Id = 'papelera'; Categoria = 'Papelera de reciclaje (borrado definitivo)'
        Archivos = $p.Archivos; Bytes = $p.Bytes; Tamano = Format-Tamano $p.Bytes; Nota = '' }
}

function Clear-Carpeta([string]$Ruta, [datetime]$Limite) {
    $bytes = 0.0; $ok = 0; $saltados = 0
    foreach ($f in @(Get-ArchivosSeguro $Ruta)) {
        if ($f.LastWriteTime -gt $Limite) { continue }
        try {
            $len = $f.Length
            if ($f.IsReadOnly) { $f.IsReadOnly = $false }
            $f.Delete()
            $bytes += $len; $ok++
        } catch { $saltados++ }
    }
    # Carpetas que quedaron vacias (nunca la raiz ni enlaces).
    if (Test-Path -LiteralPath $Ruta) {
        Get-ChildItem -LiteralPath $Ruta -Directory -Recurse -Force -Attributes !ReparsePoint -ErrorAction SilentlyContinue |
            Sort-Object { $_.FullName.Length } -Descending | ForEach-Object {
                try { if ($_.CreationTime -le $Limite -and $_.GetFileSystemInfos().Count -eq 0) { $_.Delete() } } catch {}
            }
    }
    [pscustomobject]@{ Bytes = $bytes; Borrados = $ok; Saltados = $saltados }
}

function Clear-Limpieza([string[]]$Id) {
    $bytes = 0.0; $ok = 0; $saltados = 0; $avisos = @()
    $admin = Test-Admin
    foreach ($cat in Get-CategoriasLimpieza | Where-Object { $Id -contains $_.Id }) {
        if ($cat.Admin -and -not $admin) { $avisos += "$($cat.Nombre): requiere administrador."; continue }
        if ($cat.Proceso -and (Get-Process $cat.Proceso -ErrorAction SilentlyContinue)) { $avisos += "$($cat.Nombre): el navegador está abierto."; continue }
        if ($cat.Id -eq 'wupdate' -and (Test-ActualizacionEnCurso)) { $avisos += "$($cat.Nombre): Windows está actualizando, se omite."; continue }
        foreach ($ruta in $cat.Rutas) {
            $r = Clear-Carpeta $ruta (Get-Date).AddHours(-$cat.Horas)
            $bytes += $r.Bytes; $ok += $r.Borrados; $saltados += $r.Saltados
        }
    }
    if ($Id -contains 'papelera') {
        $p = Get-TamanoPapelera
        if ($p.Archivos -gt 0) {
            try { Clear-RecycleBin -Force -ErrorAction Stop; $bytes += $p.Bytes; $ok += $p.Archivos }
            catch { $avisos += "Papelera: $($_.Exception.Message)" }
        }
    }
    [pscustomobject]@{ Bytes = $bytes; Liberado = Format-Tamano $bytes; Borrados = $ok; Saltados = $saltados; Avisos = $avisos }
}

. (Join-Path $PSScriptRoot 'Disco.ps1')
. (Join-Path $PSScriptRoot 'Papelera.ps1')
. (Join-Path $PSScriptRoot 'Restauracion.ps1')

# ---------------------------------------------------------------- Programas de inicio

function Get-Inicio {
    $cv = 'Software\Microsoft\Windows\CurrentVersion'
    $aprob = "$cv\Explorer\StartupApproved"
    $origenes = @(
        @{ Origen = 'Usuario';  Ruta = "HKCU:\$cv\Run"; Estado = "HKCU:\$aprob\Run" }
        @{ Origen = 'Equipo';   Ruta = "HKLM:\$cv\Run"; Estado = "HKLM:\$aprob\Run" }
        @{ Origen = 'Equipo (32 bits)'; Ruta = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Estado = "HKLM:\$aprob\Run32" }
        @{ Origen = 'Carpeta de usuario'; Carpeta = [Environment]::GetFolderPath('Startup'); Estado = "HKCU:\$aprob\StartupFolder" }
        @{ Origen = 'Carpeta del equipo'; Carpeta = [Environment]::GetFolderPath('CommonStartup'); Estado = "HKLM:\$aprob\StartupFolder" }
    )
    foreach ($o in $origenes) {
        $entradas = @()
        if ($o.Ruta) {
            $k = Get-Item $o.Ruta -ErrorAction SilentlyContinue
            if ($k) { $entradas = @($k.GetValueNames() | Where-Object { $_ } | ForEach-Object { @{ Nombre = $_; Comando = "$($k.GetValue($_))" } }) }
        } elseif ($o.Carpeta) {
            $entradas = @(Get-ChildItem $o.Carpeta -File -ErrorAction SilentlyContinue | Where-Object Name -ne 'desktop.ini' |
                ForEach-Object { @{ Nombre = $_.Name; Comando = $_.FullName } })
        }
        $estado = Get-Item $o.Estado -ErrorAction SilentlyContinue
        foreach ($e in $entradas) {
            $activo = $true
            if ($estado) {
                $v = $estado.GetValue($e.Nombre)
                if ($v -is [byte[]] -and $v.Length -gt 0) { $activo = ($v[0] % 2) -eq 0 }
            }
            [pscustomobject]@{ Sel = $false; Nombre = $e.Nombre; Activo = $activo; Estado = $(if ($activo) { 'Activo' } else { 'Desactivado' })
                Origen = $o.Origen; Comando = $e.Comando; ClaveEstado = $o.Estado }
        }
    }
}

# Mismo mecanismo que el Administrador de tareas: no borra nada y se puede revertir.
function Set-Inicio($Elementos, [bool]$Activar) {
    $ok = 0; $avisos = @()
    foreach ($e in $Elementos) {
        try {
            $datos = New-Object byte[] 12
            if ($Activar) { $datos[0] = 2 }
            else { $datos[0] = 3; [BitConverter]::GetBytes((Get-Date).ToFileTime()).CopyTo($datos, 4) }
            if (-not (Test-Path $e.ClaveEstado)) { New-Item $e.ClaveEstado -Force -ErrorAction Stop | Out-Null }
            New-ItemProperty -Path $e.ClaveEstado -Name $e.Nombre -PropertyType Binary -Value $datos -Force -ErrorAction Stop | Out-Null
            $ok++
        } catch { $avisos += "$($e.Nombre): no se pudo cambiar (prueba como administrador)." }
    }
    [pscustomobject]@{ Cambiados = $ok; Avisos = $avisos }
}

# ---------------------------------------------------------------- Optimizacion

function Get-PlanesEnergia {
    powercfg /list | ForEach-Object {
        if ($_ -match '([0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})\s+\((.+)\)\s*(\*)?') {
            [pscustomobject]@{ Guid = $Matches[1]; Nombre = $Matches[3]; Activo = [bool]$Matches[4] }
        }
    }
}

function Set-PlanEnergia([string]$Guid) {
    powercfg /setactive $Guid
    if ($LASTEXITCODE -ne 0) { throw 'Windows no permitió cambiar el plan de energia.' }
}

function Clear-Dns { Clear-DnsClientCache -ErrorAction Stop; 'Caché DNS vaciada.' }

function Optimize-Discos {
    if (-not (Test-Admin)) { throw 'Optimizar los discos requiere ejecutar como administrador.' }
    $log = foreach ($v in Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' -and $_.FileSystem -eq 'NTFS' }) {
        try { Optimize-Volume -DriveLetter $v.DriveLetter -ErrorAction Stop; "Unidad $($v.DriveLetter): optimizada." }
        catch { "Unidad $($v.DriveLetter): $($_.Exception.Message)" }
    }
    $log -join "`n"
}

# ---------------------------------------------------------------- Programas instalados

function Get-ProgramasClasicos {
    $claves = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
              'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
              'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    Get-ItemProperty $claves -ErrorAction SilentlyContinue | Where-Object {
        $_.DisplayName -and $_.UninstallString -and $_.SystemComponent -ne 1 -and -not $_.ParentKeyName
    } | ForEach-Object {
        $bytes = [double]$_.EstimatedSize * 1KB
        $fecha = "$($_.InstallDate)" -replace '^(\d{4})(\d{2})(\d{2})$', '$1-$2-$3'
        $carpeta = "$($_.InstallLocation)".Trim().Trim('"').Replace('/', '\').TrimEnd('\')
        # Sin carpeta registrada: la del desinstalador, si esta dentro de Archivos de programa.
        if (-not $carpeta -and $_.UninstallString -match '^"?([A-Za-z]:\\Program Files[^"]*?)\\[^\\"]+\.exe') {
            $posible = $Matches[1]
            if ($posible -ne $env:ProgramFiles -and $posible -ne ${env:ProgramFiles(x86)}) { $carpeta = $posible }
        }
        [pscustomobject]@{ Sel = $false; Nombre = $_.DisplayName; Editor = "$($_.Publisher)"; Version = "$($_.DisplayVersion)"
            Bytes = $bytes; Tamano = $(if ($bytes) { Format-Tamano $bytes } else { '' }); Instalado = $fecha
            Tipo = 'Programa'; Comando = $_.UninstallString; Clave = $_.PSChildName; Carpeta = $carpeta }
    }
}

function Get-Programas {
    $clasicos = Get-ProgramasClasicos
    $tienda = @()
    try {
        $tienda = Get-AppxPackage -ErrorAction Stop | Where-Object {
            -not $_.IsFramework -and -not $_.NonRemovable -and -not $_.IsResourcePackage -and $_.SignatureKind -eq 'Store'
        } | ForEach-Object {
            [pscustomobject]@{ Sel = $false; Nombre = $_.Name; Editor = ($_.Publisher -replace '^CN=([^,]+).*', '$1'); Version = $_.Version
                Bytes = 0.0; Tamano = ''; Instalado = ''; Tipo = 'Tienda'; Comando = $_.PackageFullName; Clave = $_.PackageFullName }
        }
    } catch {}
    @($clasicos) + @($tienda) | Sort-Object Nombre -Unique
}

function Split-Comando([string]$Comando) {
    $c = [Environment]::ExpandEnvironmentVariables($Comando.Trim())
    if ($c -match '^"([^"]+)"\s*(.*)$') { return @($Matches[1], $Matches[2]) }
    if ($c -match '^(.+?\.exe)(\s+.*)?$') { return @($Matches[1], "$($Matches[2])".Trim()) }
    @('cmd.exe', "/c $c")
}

# Abre el desinstalador oficial de cada programa; no borra carpetas a la fuerza.
function Uninstall-Programa($Programa) {
    if ($Programa.Tipo -eq 'Tienda') {
        Remove-AppxPackage -Package $Programa.Comando -ErrorAction Stop
        return "$($Programa.Nombre): desinstalado."
    }
    if ($Programa.Comando -match 'msiexec' -and $Programa.Comando -match '\{[0-9A-Fa-f\-]{36}\}') {
        $exe = 'msiexec.exe'; $argumentos = "/x $($Matches[0])"
    } else {
        $exe, $argumentos = Split-Comando $Programa.Comando
    }
    # Sin esperar: lanzadores como Steam, Ubisoft o Riot quedan abiertos.
    $p = @{ FilePath = $exe; ErrorAction = 'Stop' }
    if ($argumentos) { $p.ArgumentList = $argumentos }
    Start-Process @p
    "$($Programa.Nombre): se abrió su desinstalador."
}

# Una carpeta que cualquier usuario puede modificar no sirve para ejecutar scripts como administrador:
# un proceso sin privilegios podria cambiarlos antes de que se eleven. Se mira la lista de permisos (ACL).
function Test-CarpetaEscribiblePorUsuarios([string]$Carpeta) {
    $malos = 'S-1-1-0', 'S-1-5-11', 'S-1-5-32-545'   # Todos, Usuarios autenticados, Usuarios
    $escritura = [Security.AccessControl.FileSystemRights]'WriteData, AppendData, Delete, DeleteSubdirectoriesAndFiles, ChangePermissions, TakeOwnership'
    try {
        foreach ($regla in (Get-Acl -LiteralPath $Carpeta -ErrorAction Stop).Access) {
            if ($regla.AccessControlType -ne 'Allow') { continue }
            if ($regla.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly) { continue }   # solo afecta a lo de dentro, no a esta carpeta
            $sid = try { $regla.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value } catch { continue }   # identidad que no se resuelve: no es ninguna de las tres
            if ($malos -contains $sid -and ($regla.FileSystemRights -band $escritura)) { return $true }
        }
        return $false
    } catch { return $true }   # si no se puede comprobar, se trata como no seguro
}

Export-ModuleMember -Function *
