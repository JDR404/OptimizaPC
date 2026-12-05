# Papelera: ver, restaurar y eliminar elementos concretos. Lo carga Motor.psm1.
# Windows guarda cada elemento como $R<id> (contenido) y $I<id> (ruta original, tamano y fecha).

function Get-CarpetasPapelera {
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    foreach ($d in [IO.DriveInfo]::GetDrives()) {
        if ($d.DriveType -notin 'Fixed', 'Removable' -or -not $d.IsReady) { continue }
        $c = Join-Path $d.RootDirectory.FullName "`$Recycle.Bin\$sid"
        if ([IO.Directory]::Exists($c)) { $c }
    }
}

function Read-FichaPapelera([string]$Archivo) {
    $b = [IO.File]::ReadAllBytes($Archivo)
    if ($b.Length -lt 26) { return }
    $version = [BitConverter]::ToInt64($b, 0)
    if ($version -eq 2) {      # Windows 10 y 11
        $largo = [BitConverter]::ToInt32($b, 24)
        $bytesRuta = [math]::Min($largo * 2, $b.Length - 28)
        $ruta = [Text.Encoding]::Unicode.GetString($b, 28, $bytesRuta)
    } elseif ($version -eq 1) {  # Windows 7 y 8
        $ruta = [Text.Encoding]::Unicode.GetString($b, 24, $b.Length - 24)
    } else { return }
    [pscustomobject]@{ Ruta = $ruta.Split([char]0)[0]; Bytes = [double][BitConverter]::ToInt64($b, 8)
        Fecha = [datetime]::FromFileTime([BitConverter]::ToInt64($b, 16)) }
}

function Get-Papelera([string[]]$Carpetas) {
    if (-not $Carpetas) { $Carpetas = @(Get-CarpetasPapelera) }
    $lista = foreach ($c in $Carpetas) {
        foreach ($i in Get-ChildItem -LiteralPath $c -Force -File -Filter '$I*' -ErrorAction SilentlyContinue) {
            $contenido = Join-Path $c ('$R' + $i.Name.Substring(2))
            if (-not (Test-Path -LiteralPath $contenido)) { continue }
            try { $f = Read-FichaPapelera $i.FullName } catch { continue }
            if (-not $f) { continue }
            [pscustomobject]@{ Sel = $false; Nombre = [IO.Path]::GetFileName($f.Ruta)
                Tipo = $(if (Test-Path -LiteralPath $contenido -PathType Container) { 'Carpeta' } else { 'Archivo' })
                Bytes = $f.Bytes; Tamano = Format-Tamano $f.Bytes; Borrado = $f.Fecha.ToString('yyyy-MM-dd HH:mm')
                Origen = $f.Ruta; Contenido = $contenido; Ficha = $i.FullName }
        }
    }
    @($lista | Sort-Object Bytes -Descending)
}

# Solo se actua sobre archivos $R que esten dentro de una papelera.
function Test-ElementoPapelera($Elemento) {
    # Debe estar DENTRO de la papelera de una unidad (no basta con que el texto la mencione).
    # $script:PapeleraPrueba solo lo usan las pruebas automaticas, con una carpeta temporal propia.
    (Split-Path $Elemento.Contenido -Leaf).StartsWith('$R') -and
        ($Elemento.Contenido -match '^[A-Za-z]:\\\$Recycle\.Bin\\' -or
         ($script:PapeleraPrueba -and $Elemento.Contenido.StartsWith($script:PapeleraPrueba, [StringComparison]::OrdinalIgnoreCase)))
}

function Remove-DePapelera($Elementos) {
    $ok = 0; $bytes = 0.0; $avisos = @()
    foreach ($e in $Elementos) {
        if (-not (Test-ElementoPapelera $e)) { $avisos += "No es de la papelera: $($e.Contenido)"; continue }
        try {
            $item = Get-Item -LiteralPath $e.Contenido -Force -ErrorAction Stop
            if ($item.PSIsContainer) { Remove-Arbol $item }
            else { if ($item.IsReadOnly) { $item.IsReadOnly = $false }; $item.Delete() }
            Remove-Item -LiteralPath $e.Ficha -Force -ErrorAction Stop
            $ok++; $bytes += $e.Bytes
        } catch { $avisos += "$($e.Nombre): $($_.Exception.GetBaseException().Message)" }
    }
    [pscustomobject]@{ Hechos = $ok; Tamano = Format-Tamano $bytes; Avisos = $avisos }
}

function Restore-DePapelera($Elementos) {
    $ok = 0; $bytes = 0.0; $avisos = @()
    foreach ($e in $Elementos) {
        if (-not (Test-ElementoPapelera $e)) { $avisos += "No es de la papelera: $($e.Contenido)"; continue }
        if (Test-Path -LiteralPath $e.Origen) { $avisos += "$($e.Nombre): ya existe algo con ese nombre en su sitio original."; continue }
        try {
            [void][IO.Directory]::CreateDirectory((Split-Path $e.Origen -Parent))
            Move-Item -LiteralPath $e.Contenido -Destination $e.Origen -ErrorAction Stop
            Remove-Item -LiteralPath $e.Ficha -Force -ErrorAction Stop
            $ok++; $bytes += $e.Bytes
        } catch { $avisos += "$($e.Nombre): $($_.Exception.GetBaseException().Message)" }
    }
    [pscustomobject]@{ Hechos = $ok; Tamano = Format-Tamano $bytes; Avisos = $avisos }
}

function Clear-PapeleraCompleta {
    $antes = @(Get-Papelera)
    $r = Remove-DePapelera $antes
    # Windows actualiza su icono y limpia lo que quede sin ficha.
    try { Clear-RecycleBin -Force -ErrorAction Stop } catch {}
    $r
}
