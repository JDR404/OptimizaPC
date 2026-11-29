# Puntos de restauracion de Windows. Lo carga Motor.psm1.
# Guardan archivos del sistema, controladores y registro; NO son copia de los archivos personales.

function Get-EstadoProteccion {
    $clave = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -ErrorAction SilentlyContinue
    $politica = Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\SystemRestore' -ErrorAction SilentlyContinue
    if ($politica.DisableSR -eq 1) { return 'Bloqueada' }
    if ($clave.RPSessionInterval -ge 1) { 'Activada' } else { 'Desactivada' }
}

function Get-PuntosRestauracion {
    if (-not (Test-Admin)) { return }
    Get-ComputerRestorePoint -ErrorAction SilentlyContinue | ForEach-Object {
        $fecha = [Management.ManagementDateTimeConverter]::ToDateTime($_.CreationTime)
        [pscustomobject]@{ Numero = [int]$_.SequenceNumber; Fecha = $fecha.ToString('yyyy-MM-dd HH:mm'); Descripcion = "$($_.Description)" }
    } | Sort-Object Numero -Descending
}

function Get-InfoRestauracion {
    [pscustomobject]@{ Admin = Test-Admin; Estado = Get-EstadoProteccion; Puntos = @(Get-PuntosRestauracion) }
}

# Activa la proteccion del disco de Windows (cambia un ajuste del sistema).
function Enable-Proteccion {
    if (-not (Test-Admin)) { throw 'Activar la protección requiere ejecutar como administrador.' }
    Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop
    "Protección del sistema activada en $env:SystemDrive"
}

function New-PuntoRestauracion([string]$Descripcion) {
    if (-not (Test-Admin)) { throw 'Crear un punto de restauración requiere ejecutar como administrador.' }
    if (-not $Descripcion) { $Descripcion = "OptimizaPC $(Get-Date -Format 'yyyy-MM-dd HH:mm')" }
    $antes = @(Get-PuntosRestauracion) | Select-Object -First 1
    $aviso = $null
    Checkpoint-Computer -Description $Descripcion -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningVariable aviso -WarningAction SilentlyContinue
    $ahora = @(Get-PuntosRestauracion) | Select-Object -First 1
    # Windows no avisa con error cuando no lo crea: se comprueba que haya uno nuevo.
    if ($ahora -and (-not $antes -or $ahora.Numero -gt $antes.Numero)) {
        return [pscustomobject]@{ Creado = $true; Mensaje = "Punto creado: $($ahora.Descripcion) ($($ahora.Fecha))" }
    }
    $motivo = if ($antes) { "Windows solo crea uno cada 24 horas y ya existe uno del $($antes.Fecha)." } else { "$aviso" }
    [pscustomobject]@{ Creado = $false; Mensaje = "No se creó un punto nuevo. $motivo".Trim() }
}
