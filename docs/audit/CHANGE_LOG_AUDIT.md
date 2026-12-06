# Cambios de la auditoría

Todos en la rama `auditoria/2026-12-05`. **Nada se ha subido a GitHub.**

## Acciones sobre el equipo del usuario (para transparencia)

Se hicieron con autorización explícita del usuario o a petición suya, y solo en esta máquina:

| Acción | Motivo | Efecto |
|---|---|---|
| 3 ventanas de diagnóstico elevadas (UAC aceptado por el usuario) | Diagnosticar por qué los puntos de restauración desaparecían | Lectura de `vssadmin`, `Get-ComputerRestorePoint`, registros VSS/volsnap; creación de **2 puntos de restauración** (`diag OptimizaPC` y `OptimizaPC …`) |
| `vssadmin resize shadowstorage` | Subir el tope de 18,6 GB a 46,5 GB (5 % del disco) | Es un **tope**, no una reserva; reversible con el mismo comando |
| Pruebas automáticas | Verificar | Solo crean y borran dentro de carpetas temporales propias (`%TEMP%\opc_prueba_*`) y un archivo propio en la papelera real, que se elimina al terminar |
| Análisis completo de `C:\` en **solo lectura** | Ver falsos positivos reales de "sobrantes" | No se borró nada |

No se tocó el registro de Windows, servicios, Defender, Windows Update ni puntos de restauración preexistentes.

## Cambios de código

| Archivo | Cambio | Hallazgo |
|---|---|---|
| `modulos/Disco.ps1` | `AncestroEnlace`, validación de ruta absoluta/sin comodines/sin flujos, protección por enlace intermedio | A-01, A-02 |
| `modulos/Papelera.ps1` | `Test-ElementoPapelera` por ubicación; sin puerta trasera de pruebas | A-03 |
| `modulos/Restauracion.ps1` | Espacio reservado (`Get-/Set-EspacioProteccion`), registro propio de puntos | A-04, A-05 |
| `modulos/Disco.ps1` | `Get-Sobrantes` (carpetas vacías y datos de programas ausentes), `OpcDisco.Vacias`, `HayRecientes` | A-06, A-07 |
| `OptimizaPC.ps1` | Botón "Carpetas sobrantes", botón "Ampliar espacio reservado" | — |
| `pruebas/Probar.ps1` | +35 pruebas (incl. Steam) (enlaces, rutas, papelera, sobrantes, espacio de puntos) | todas |
