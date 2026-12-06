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

## Velocidad del recorrido: ¿hace falta Rust? (2026-12-05, `C:\`, 1,89 M archivos, 529 GB, NVMe)
Prueba aparte con un recorrido mínimo en C# usando `FindFirstFileEx` (la API nativa más rápida; Rust llamaría a la misma):

| Variante | Tiempo |
|---|---|
| Nativo mínimo, 1 hilo (en frío / en caliente) | 169 s / 120 s |
| Nativo mínimo, 4 hilos / 8 hilos | 74 s / **47 s** |
| Motor de OptimizaPC antes (1 hilo) | 140 s |
| Motor de OptimizaPC ahora (8 hilos, solo en SSD) | **83 s** |

**Conclusión (medida, una repetición por fila):** el motor en C# ya estaba a ~17 % del recorrido nativo de un hilo; el lenguaje no era el límite. La mejora vino de **recorrer en paralelo** (en `C:\Users/<usuario>`: 87,5 s → 34,4 s; en `C:\dev`: 5,5 s → 0,7 s, con efecto de caché). No se justifica reescribir en Rust. Una mejora mayor requeriría leer la MFT de NTFS (necesita administrador); **no implementado ni medido**.

Corrección de resultados: con 1 y 8 hilos coinciden archivos, carpetas vacías y archivos grandes. El total de bytes difirió 122 B en `C:\Users/<usuario>`; dos pasadas seguidas con **un solo hilo** también difieren (48 B), así que son archivos vivos modificándose durante el análisis, no un error del paralelismo. Prueba automática nueva con un árbol fijo: mismo resultado con 1 y 4 hilos.

Decisión de diseño: hilos = min(8, núcleos) **solo si Windows informa que el disco es SSD**; en cualquier otro caso (HDD, desconocido, extraíble) se usa 1 hilo. **No probado en HDD** (no hay uno disponible): la elección conservadora se basa en la práctica general, no en medición propia.
