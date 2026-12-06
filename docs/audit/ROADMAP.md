# Roadmap basado en los hallazgos

Estado: **propuesta**. Nada de esto está implementado salvo lo marcado "hecho" en `CHANGE_LOG_AUDIT.md`.

## Etapa 1 — Estabilización (siguiente)
| Elemento | Hallazgo | Decisión |
|---|---|---|
| Elevación con scripts en carpeta escribible | B-01 (P1) | **Hecho** (extracción en Archivos de programa, verificado) |
| Cuarentena con manifiesto y restauración | B-03 | **Descartar** (duplica la papelera y ocupa el espacio a liberar). Se mantiene Papelera / Eliminar definitivamente con confirmación |
| Identidad del archivo entre lista y borrado | B-04 | **Hecho** (huella). El plan formal en dos etapas sigue pendiente |
| Windows Update: no borrar si hay actualización en curso | B-02 | **Hecho** (guardia por procesos; falta probarlo con una actualización real) |
| Protección de otras unidades | B-05 | **Hecho** |
| Informar "N carpetas no se pudieron leer" | B-08 | **Hecho** |

## Etapa 2 — Consolidación
- Separar la lógica de `OptimizaPC.ps1` (UI y lógica mezcladas) sin reescribir.
- Modelo de evidencia por elemento (regla, evidencia, confianza explicable, riesgo, acción) para las "sobrantes" y sugerencias.
- Tamaño en disco vs lógico (`GetCompressedFileSize`), hard links.
- Registro (`errores.log`) con redacción de rutas personales antes de poder compartirlo.

## Etapa 3 — Distribución pública
LICENSE, SECURITY.md, PRIVACY.md, CHANGELOG, SHA-256 de cada release, firma digital (o reporte de falsos positivos), pruebas en CI cuando haya facturación, instalador/desinstalador. **No publicar** hasta cerrar B-01 y B-03.

## Etapa 4 — Expansión (solo con valor demostrado)
| Idea | Valor | Riesgo | Decisión |
|---|---|---|---|
| Residuos de videojuegos con evidencia (manifiestos de Steam/Epic/Riot, partidas guardadas protegidas) | Muy alto | Medio | Steam y Epic implementados (A-14, A-17); Riot implementado (A-19); EA, Battle.net y Ubisoft descartados por formato (ver FEATURE_RESEARCH §8); GOG pendiente |
| Historial y comparación entre análisis | Alto | Bajo | Implementar próximamente |
| Mapa visual (treemap) | Alto | Bajo | Investigar |
| Duplicados (tamaño → hash parcial → hash completo, nunca auto-seleccionar) | Alto | Medio | Investigar |
| Salud de discos (SMART vía API de Windows, solo si la expone) | Medio | Bajo | Investigar |
| Gestión de inicio con firma/editor | Medio | Medio | Posponer |
| Limpieza de registro, liberador de RAM, "optimizador de FPS", gestión de servicios | Dudoso | Alto | **Descartar** |

## Criterios de madurez (para puntuar cuando la auditoría esté completa)
Se puntuarán las 10 dimensiones del encargo con una lista de comprobación por dimensión (p. ej. Protección de datos: ¿cuarentena? ¿revalidación? ¿verificación de identidad? ¿restauración probada?). No se puntúa hoy porque falta evidencia en arquitectura, rendimiento, compatibilidad y distribución.
