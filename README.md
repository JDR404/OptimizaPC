# OptimizaPC

Herramienta para Windows 10/11 que mide el rendimiento, limpia, optimiza y desinstala. Esta escrita en PowerShell con interfaz WPF y no realiza conexiones de red.
No necesita instalar nada: usa PowerShell y las ventanas de Windows.

## Abrir

Doble clic en `Iniciar.bat`. Para las funciones marcadas como administrador, usa el boton
"Reiniciar como administrador".
Solo se abre una ventana: si ya esta abierto, volver a lanzarlo la trae al frente.

## Version de un solo archivo

`dist\OptimizaPC.exe` lleva todo dentro: se copia a cualquier PC y se abre con doble clic.
Deja sus archivos en `%LOCALAPPDATA%\OptimizaPC\app` (alli queda tambien el historial). Como administrador se extrae en `%ProgramFiles%\OptimizaPC\app`, una carpeta que un usuario normal no puede modificar.
Para generarlo despues de un cambio:

    powershell -ExecutionPolicy Bypass -File empaquetar\Construir.ps1

No esta firmado: en otro PC, Windows SmartScreen puede avisar ("Mas informacion" y "Ejecutar de todas formas")
y algun antivirus podria bloquearlo.

## Que hace

| Pestana | Funcion |
|---|---|
| Rendimiento | Estado del equipo, salud de discos, recomendaciones, procesos pesados y prueba de CPU, memoria y disco con historial |
| Limpieza | Temporales, cache de navegadores, volcados, informes de error, sombreadores, Windows Update y papelera |
| Espacio en disco | Mide todo el disco, muestra sugerencias, carpetas por tamano y archivos de mas de 200 MB. Se elige que eliminar: los archivos van a la papelera o se borran, y los programas y juegos se desinstalan desde ahi mismo |
| Papelera | Ver lo eliminado, restaurarlo, eliminar solo lo marcado o vaciarla |
| Restauracion | Crea puntos de restauracion de Windows (si Windows reserva muy poco espacio y borra los puntos, ofrece ampliarlo al 5 % del disco), activa la proteccion y abre el asistente para restaurar (como administrador). No son copia de archivos personales. Windows los guarda en una carpeta protegida y solo un administrador puede listarlos: sin administrador la pestana muestra el registro de los puntos creados con la app (`%LOCALAPPDATA%\OptimizaPC\puntos.json`) |
| Carpetas sobrantes (dentro de Espacio en disco) | Tras analizar, lista carpetas vacías y datos de programas que parecen ya no estar instalados (AppData). Es una suposición: nada viene marcado, se explica por qué y se envía a la papelera. También carpetas de juegos de Steam, Epic y Riot que ningún manifiesto reclama (siempre «Dudosa»). No ofrece carpetas vacías dentro de proyectos ni con nombre de estructura |
| Limpiar componentes de Windows (DISM) | Inicio → Mantenimiento. Abre una consola de administrador con `DISM /StartComponentCleanup` (método oficial de Microsoft, sin `/ResetBase`). Se niega si Windows está actualizando |
| Optimizar | Programas de inicio, plan de energia, cache DNS, optimizacion de discos, SFC y DISM |
| Desinstalar | Programas clasicos y apps de la Tienda, con buscador |

## Seguridad

- Nada se borra sin analizar, marcar y confirmar.
- La limpieza no sigue enlaces ni uniones, y deja los temporales de menos de 24 horas.
- Lo que afecta a Windows no se muestra, y las carpetas principales del usuario no se borran enteras.
  En OneDrive se puede eliminar, con aviso de que tambien puede borrarse de la nube.
  Un juego sin desinstalador registrado se quita borrando su carpeta.
- No toca contrasenas, cookies ni historial de los navegadores.
- Desactivar un programa de inicio usa el mismo mecanismo que el Administrador de tareas.
- Desinstalar ejecuta el desinstalador oficial.
- No incluye "limpiadores de registro" ni "aceleradores de RAM": no mejoran el rendimiento.
- Antes de borrar se revalida la ruta (sin enlaces en carpetas intermedias, sin carpetas de Windows ni Program Files de ninguna unidad) y se comprueba que no cambio desde que se mostro.
- Las sugerencias de carpetas sobrantes usan un puntaje explicable (pesos adaptados de Bulk Crap Uninstaller, Apache-2.0) y protegen carpetas con programas .exe, uso reciente y partidas guardadas. Los juegos instalados por Steam, Epic o Xbox no se ofrecen.
- Con `Iniciar.bat`, el boton de administrador solo funciona si ningun usuario normal puede modificar la carpeta; si no, usa `OptimizaPC.exe`.
- Detalle: `docs/SECURITY.md` y `docs/PRIVACY.md`.

## Limites

- No lee temperaturas de CPU ni GPU.
- No lista las tareas de inicio de las apps de la Tienda ni las tareas programadas.
- La prueba de rendimiento sirve para comparar este equipo consigo mismo, no contra otros.
- Solo probado en un equipo con Windows 11: falta Windows 10, cuentas estandar y discos HDD.
- El boton de limpiar componentes (DISM) no se ha ejecutado de verdad (pide administrador): solo se comprobo que el codigo carga.
- Las sugerencias de sobrantes son una suposicion, no una garantia. Detecta restos de Steam, Epic y Riot; EA, Battle.net y Ubisoft no se pueden leer de forma fiable.
- Los tamanos son logicos (lo que ocupan los archivos), no el espacio fisico en disco.
- Auditoria completa, limitaciones y hoja de ruta en `docs/audit/`.

## Pruebas

    powershell -ExecutionPolicy Bypass -File pruebas\Probar.ps1

    powershell -ExecutionPolicy Bypass -File pruebas\Simular.ps1

## Otros equipos

- Para usarlo en otro PC: copiar la carpeta completa y abrir `Iniciar.bat`. Requiere Windows 10 u 11.
- Si no abre, el motivo sale en pantalla y queda en `%LOCALAPPDATA%\OptimizaPC\errores.log`.
- `pruebas\Simular.ps1` imita equipos distintos: WMI danado, usuario nuevo, Windows de 32 bits, otra unidad y carpeta de solo lectura.
- `pruebas\ProbarEnSandbox.ps1` lo abre en un Windows limpio y desechable (necesita virtualizacion activada).
- `.github\workflows\probar.yml` ejecuta a mano las pruebas en Windows Server 2022 y 2025 (pestana Actions). Aun no se ha podido ejecutar: GitHub lo rechaza por un problema de facturacion de la cuenta.

## Estructura del proyecto

| Ruta | Contenido |
|---|---|
| `OptimizaPC.ps1` | Programa principal: ventana y pestanas |
| `modulos/` | `Motor.psm1` (mediciones, limpieza y optimizacion), `Disco.ps1`, `Papelera.ps1`, `Restauracion.ps1` y `Dialogos.ps1` |
| `empaquetar/` | `Construir.ps1` y `Lanzador.cs`: generan el ejecutable de un solo archivo en `dist\` |
| `pruebas/` | Pruebas automaticas (mas de 100 comprobaciones), simulacion de equipos distintos y prueba en Windows Sandbox |
| `docs/` | `SECURITY.md`, `PRIVACY.md` y `audit/` (informe de auditoria, pruebas, lecciones, investigacion y hoja de ruta) |
| `Iniciar.bat` | Lanzador de doble clic |

## Licencia

Repositorio publico para consulta; todos los derechos reservados (sin licencia de uso o redistribucion del codigo).
