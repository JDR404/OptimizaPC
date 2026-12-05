# Lecciones de ingeniería

| # | Lección | Causa raíz / evidencia | Qué se hizo |
|---|---|---|---|
| 1 | **"Protección activada" según el registro no significa que haya puntos.** | `RPSessionInterval` vale 1 aunque Windows borre los puntos; el tope de espacio real estaba al 1 %. | Se lee `Win32_ShadowStorage`; se verifica que el punto exista tras crearlo. |
| 2 | **Verificar por resultado, no por código de retorno.** | `Checkpoint-Computer` no falla cuando Windows no crea o borra el punto. | Comparación de números de secuencia antes/después. |
| 3 | **Una ruta "segura" por texto puede no serlo.** | Un enlace en una carpeta intermedia saltaba `Get-MotivoProteccion`. | Revisar ancestros por puntos de análisis; prueba de regresión. |
| 4 | **No dejar atajos de prueba en producción.** | `\opc_prueba_` aceptado por `Test-ElementoPapelera`. | Variable de módulo fijada solo por las pruebas. |
| 5 | **Los datos reales rompen las heurísticas "razonables".** | La primera versión ofrecía 400 carpetas vacías, casi todas estructura de proyectos; y `pnpm`, `BattlEye`… como "sobrantes". | Medir sobre el disco real **en solo lectura** antes de dar una función por buena. |
| 6 | **Hipótesis descartada también es resultado.** | Se sospechó de nombres 8.3; .NET los expande. | Se dejó una prueba de regresión, sin cambiar código. |
| 7 | **`Get-ChildItem -Recurse` es demasiado lento para decisiones por carpeta.** | Un análisis tardó más de 10 min por usarlo dentro de un bucle de ~120 carpetas. | Sustituido por enumeración en C# con salida anticipada. |
| 8 | **Las pruebas de PowerShell con rutas pasadas por la línea de Python/Bash se corrompen** (`\v`, `\r`, `\a` convertidos en control). | Fallo de escapes al generar código con scripts. | Editar los archivos con la herramienta de edición directa y comprobar el resultado. |

## Prácticas a evitar
- Borrar a partir de una ruta mostrada sin revalidar ancestros, tipo y existencia.
- Declarar "funciona" tras ejecutar solo en el equipo del autor.
- Mostrar "activada/correcto" leyendo un solo indicador indirecto.
