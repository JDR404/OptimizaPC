# Resultados de pruebas (2026-12-05)

Equipo: Windows 11 Pro 10.0.26300 x64, SSD, `C:` ≈ 930 GB. Una sola máquina: **no hay resultados de otros equipos.**

## Pruebas automáticas
| Suite | Resultado | Qué cubre |
|---|---|---|
| `pruebas/Probar.ps1` | **0 fallos** (≈ 110 comprobaciones) | Limpieza sin seguir enlaces; tamaños; clasificación; protección de rutas (enlaces intermedios, rutas no válidas, 8.3, otra unidad); borrado y papelera propia; identidad antes de borrar; sobrantes y carpetas vacías; puntos de restauración con simulación; inicio; benchmark |
| `pruebas/Simular.ps1` | **0 fallos** en 5 escenarios | WMI dañado, usuario nuevo, Windows 32 bits, otra unidad, carpeta de solo lectura |
| `.exe` sin privilegios | 7 capturas, sin `errores.log` | Arranque y las 7 pestañas |
| `.exe` como administrador (UAC real) | 7 capturas, sin `errores.log`, ejecutado desde `Program Files` con permisos de solo lectura para usuarios | Corrección B-01 |

Estado de las pruebas: **aprobadas** las anteriores; **no implementadas**: pruebas de interfaz con clics reales en esta sesión, fuzzing, pruebas de carga de 10 k–1 M archivos, pruebas en Windows 10 / cuenta estándar real / Sandbox (no disponible), CI en GitHub (bloqueado por facturación). **No probado:** el guardia de Windows Update con una actualización real.

Debilidad encontrada en el propio arnés y corregida: `Probar.ps1` podía terminar en "0 fallos" tras una excepción a mitad (ahora cuenta como fallo).

## Mediciones en el disco real (solo lectura, una ejecución cada una)
| Medida | Valor |
|---|---|
| Análisis completo de `C:\` | 80 s (con el equipo en reposo) – 227 s (con pruebas ejecutándose a la vez) |
| `OpcDisco.Vacias()` | 0,4 s; 81 372 carpetas candidatas **antes** de filtrar |
| `Get-Sobrantes` completo | **6,8 s**, 216 resultados (la versión con filtro en PowerShell no terminó en varios minutos) |
| `HayRecientes` sobre AppData (arranque en frío) | 26 s para todas las carpetas de primer nivel |
| `Get-Clase` | ≈ 19 ms por llamada |

Limitaciones de estas mediciones: una sola repetición, sin control de caché de disco, sin medir CPU/RAM/E/S, sin los escenarios sintéticos del encargo. No son un benchmark reproducible; indican el orden de magnitud.
