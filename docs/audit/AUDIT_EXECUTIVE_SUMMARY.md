# Resumen ejecutivo (auditoría parcial, 2026-12-05)

**Estado real:** OptimizaPC es un **Alpha** funcional (~1 800 líneas, PowerShell/WPF/C#). Hace lo que promete en el equipo donde se desarrolló, y sus operaciones de borrado tienen protecciones reales y probadas, pero no está listo para distribuirse a terceros.

**Lo que funciona (con evidencia):** análisis de disco sin seguir enlaces, protección de rutas del sistema, papelera propia, puntos de restauración (verificados en hardware real), 100 % local, sin dependencias externas y sin las "optimizaciones" peligrosas típicas (no hay limpiador de registro, ni liberador de RAM, ni toques a servicios).

**Hallazgos corregidos hoy:** enlace en carpeta intermedia que saltaba la protección (A-01, P1), rutas no válidas (A-02), puerta trasera de pruebas en la papelera (A-03), puntos de restauración que Windows borraba por falta de espacio (A-04), y falsos positivos de la nueva función de carpetas sobrantes (A-06/A-07), todo con pruebas de regresión.

**Corregido y verificado en hardware real:** B-01 (P1) — el modo administrador ya no ejecuta scripts de una carpeta que el usuario pueda modificar; se extraen en Archivos de programa (solo lectura para usuarios, comprobado con `icacls`).

**Riesgos abiertos principales:**
1. **B-03 (P2)** — sin cuarentena: lo borrado definitivamente no se recupera.
2. **B-04 (TOCTOU)** — corregido: se verifica la identidad del archivo antes de borrar.
3. **B-02 (P2)** — la limpieza de Windows Update no comprueba si hay una actualización en curso.

**Riesgo de pérdida de información:** bajo en el uso normal (nada viene marcado, todo se confirma, lo protegido no se muestra), pero **no nulo**: el borrado definitivo es irreversible y las "sobrantes" son suposiciones.

**Qué NO se hizo todavía:** auditoría de arquitectura, benchmarks sintéticos (10 k–1 M archivos), compatibilidad en otros equipos/Windows 10, revisión de GitHub/firma/competencia con fuentes oficiales, UX con herramientas de accesibilidad. Ver `AUDIT_FULL_REPORT.md` §3.

**Siguiente paso más importante:** cuarentena con manifiesto (B-03) y verificación de identidad antes de borrar (B-04).

Detalle: `AUDIT_FULL_REPORT.md` · cambios: `CHANGE_LOG_AUDIT.md` · límites: `KNOWN_LIMITATIONS.md` · plan: `ROADMAP.md`.
