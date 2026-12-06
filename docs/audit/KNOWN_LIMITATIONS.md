# Limitaciones conocidas

## Seguridad de los datos
- **Lo que se borra "definitivamente" no se puede recuperar** (no hay cuarentena). Usa "Enviar a la papelera" en la duda. La papelera de Windows no acepta archivos muy grandes.
- Los puntos de restauración de Windows **no son copia de seguridad de documentos, fotos o videos**. Devuelven sistema, controladores, registro y programas.
- Las carpetas "sobrantes" son una **suposición** (ningún programa instalado, en ejecución o del menú Inicio se parece; sin cambios en 30 días). Un programa portable o un juego sin lanzador puede aparecer. Revisar siempre la ruta.

## Escaneo
- El tamaño es el **lógico**, no el ocupado en disco ni el recuperable (hard links, compresión NTFS y archivos dispersos no se distinguen).
- Rutas de más de 260 caracteres: .NET Framework no las lee; se cuentan como no accesibles.
- Archivos solo-nube de OneDrive: no se leen ni descargan; no suman tamaño.
- No se sigue ningún enlace/unión (decisión de seguridad); lo que esté detrás no se mide.

## Privilegios
- Para ver todos los puntos de restauración, crearlos o cambiar el espacio reservado hace falta administrador.
- El `.exe` en modo administrador se extrae en `%ProgramFiles%\OptimizaPC\app` (queda esa carpeta pequeña tras la primera elevación; se puede borrar sin consecuencias). La versión en carpeta (`Iniciar.bat`) solo se eleva si la carpeta no es modificable por usuarios normales (A-15); si no, hay que usar el `.exe`.

## Compatibilidad (solo lo realmente probado)
| Entorno | Estado |
|---|---|
| Windows 11 Pro x64, español, usuario administrador local | **Probado** |
| Windows 11 con cuenta estándar | Simulado parcialmente (`Simular.ps1`), no probado con cuenta real |
| Windows 10, otras ediciones/idiomas, ARM64, equipos corporativos | **No verificado** |
| Windows Sandbox / máquina virtual | No disponible (virtualización desactivada en BIOS) |
| GitHub Actions | No ha podido ejecutarse (facturación) |

## Privacidad
- La app **no tiene código de red** (verificado por búsqueda) y no envía datos.
- Guarda localmente: historial de rendimiento, registro de puntos creados y `errores.log` en `%LOCALAPPDATA%\OptimizaPC`. El `errores.log` puede contener rutas con el nombre de usuario; no se comparte automáticamente.

## Distribución
- `.exe` sin firma digital: SmartScreen/antivirus pueden avisar. Sin instalador, sin actualizador, sin SBOM, sin LICENSE.
