# Roadmap basado en los hallazgos

Estado: **propuesta**. Nada de esto está implementado salvo lo marcado "hecho" en `CHANGE_LOG_AUDIT.md`.

## Etapa 1 — Estabilización (siguiente)
| Elemento | Hallazgo | Decisión |
|---|---|---|
| Resolver elevación con scripts en carpeta escribible | B-01 (P1) | **Implementar inmediatamente** (requiere decidir dónde extraer la copia elevada y cómo verificarla) |
| Cuarentena con manifiesto y restauración | B-03 (P2) | Implementar próximamente; **antes** de ampliar el borrado automático |
| Plan de limpieza en dos etapas con identidad del archivo (FileId, tamaño, fecha) | B-04 | Implementar próximamente |
| Windows Update: no borrar si hay actualización en curso | B-02 | Investigar documentación oficial, luego implementar |
| Protección de otras unidades | B-05 | Implementar próximamente |
| Informar "N carpetas no se pudieron leer" | B-08 | Implementar próximamente |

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
| Residuos de videojuegos con evidencia (manifiestos de Steam/Epic/Riot, partidas guardadas protegidas) | Muy alto | Medio | Implementar próximamente |
| Historial y comparación entre análisis | Alto | Bajo | Implementar próximamente |
| Mapa visual (treemap) | Alto | Bajo | Investigar |
| Duplicados (tamaño → hash parcial → hash completo, nunca auto-seleccionar) | Alto | Medio | Investigar |
| Salud de discos (SMART vía API de Windows, solo si la expone) | Medio | Bajo | Investigar |
| Gestión de inicio con firma/editor | Medio | Medio | Posponer |
| Limpieza de registro, liberador de RAM, "optimizador de FPS", gestión de servicios | Dudoso | Alto | **Descartar** |

## Criterios de madurez (para puntuar cuando la auditoría esté completa)
Se puntuarán las 10 dimensiones del encargo con una lista de comprobación por dimensión (p. ej. Protección de datos: ¿cuarentena? ¿revalidación? ¿verificación de identidad? ¿restauración probada?). No se puntúa hoy porque falta evidencia en arquitectura, rendimiento, compatibilidad y distribución.
