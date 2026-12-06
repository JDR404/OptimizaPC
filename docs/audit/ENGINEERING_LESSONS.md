# Lecciones de ingeniería

| # | Lección | Causa raíz / evidencia | Qué se hizo |
|---|---|---|---|
| 1 | **"Protección activada" según el registro no significa que haya puntos.** | `RPSessionInterval` vale 1 aunque Windows borre los puntos; el tope de espacio real estaba al 1 %. | Se lee `Win32_ShadowStorage`; se verifica que el punto exista tras crearlo. |
| 2 | **Verificar por resultado, no por código de retorno.** | `Checkpoint-Computer` no falla cuando Windows no crea o borra el punto. | Comparación de números de secuencia antes/después. |
| 3 | **Una ruta "segura" por texto puede no serlo.** | Un enlace en una carpeta intermedia saltaba `Get-MotivoProteccion`. | Revisar ancestros por puntos de análisis; prueba de regresión. |
| 4 | **No dejar atajos de prueba en producción.** | `\opc_prueba_` aceptado por `Test-ElementoPapelera`. | Variable de módulo fijada solo por las pruebas. |
| 5 | **Los datos reales rompen las heurísticas "razonables".** | La primera versión ofrecía 400 carpetas vacías, casi todas estructura de proyectos; y `pnpm`, `BattlEye`… como "sobrantes". | Medir sobre el disco real **en solo lectura** antes de dar una función por buena. |
| 6 | **Hipótesis descartada también es resultado.** | Se sospechó de nombres 8.3; .NET los expande. | Se dejó una prueba de regresión, sin cambiar código. |
| 7 | **Comprobar "¿hay archivos recientes?" por carpeta se hace mejor en C#.** | `Get-ChildItem -Recurse` por carpeta candidata es lento en PowerShell 5.1. (La causa principal del tiempo total fue otra: ver lección 10.) | Sustituido por `OpcDisco.HayRecientes`, con salida anticipada. No se midió por separado el beneficio exacto. |
| 8 | **Las pruebas de PowerShell con rutas pasadas por la línea de Python/Bash se corrompen** (`\v`, `\r`, `\a` convertidos en control). | Fallo de escapes al generar código con scripts. | Editar los archivos con la herramienta de edición directa y comprobar el resultado. |

| 9 | **Un arnés de pruebas puede decir "0 fallos" cuando algo se rompió.** | `Probar.ps1` usaba `try/finally` sin `catch`: una excepción a mitad cortaba el resto y se imprimía "Fallos: 0". Se vio al introducir un error a propósito sin querer. | Añadido `catch` que cuenta la excepción como fallo. Regla: toda prueba de este proyecto debe poder fallar de forma visible. |
| 10 | **Medir antes de optimizar, y medir bien.** | La función tardaba minutos; no era el recorrido por archivos sino que `Vacias()` devolvía **81 371** candidatas filtradas una a una en PowerShell. Dos mediciones iniciales fueron inútiles por tragarme su propia salida (`[void]`). | Filtro de rutas del sistema en C#; mediciones registradas a archivo con hora. |
| 11 | **Una lista vacía de PowerShell es `$null` al salir de un `if`.** | `[string[]]$x` con `$x = if (...) { @() }` pasó `null` a C#. | `[string[]]@($x)`. |
| 12 | **Un puntaje que casi siempre da lo mismo no aporta confianza.** | En el disco real, 46 de 47 sobrantes quedaron "Dudosa" con el mismo puntaje (casi toda la evidencia es la antigüedad). | Se documentó que el puntaje distingue poco; la protección fuerte viene de las reglas negativas (ejecutables, uso reciente, partidas guardadas), no del número. |
| 13 | **Revisar los datos reales después de implementar, no solo antes.** | La primera versión del puntaje mostraba carpetas de juegos con partidas guardadas. | Factor de partidas guardadas + prueba de regresión. |
| 14 | **Antes de llamar "límite" a un resultado, comprobar si era un acierto.** | Se anotó que `Gears5` y `Tiny Tina's` "seguían apareciendo" como defecto; al mirar el disco eran restos reales de juegos no instalados en ninguna tienda. | Se corrigió la documentación y se añadió la detección de juegos de tiendas para el caso contrario (falso positivo real). |

## Prácticas a evitar
- Borrar a partir de una ruta mostrada sin revalidar ancestros, tipo y existencia.
- Declarar "funciona" tras ejecutar solo en el equipo del autor.
- Mostrar "activada/correcto" leyendo un solo indicador indirecto.
