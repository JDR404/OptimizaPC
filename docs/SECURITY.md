# Seguridad

## Principios de diseño (verificados con pruebas en `pruebas/Probar.ps1`)
- Nada se borra sin que lo veas y confirmes; por defecto todo va a la **papelera de Windows**. El borrado definitivo es una opción explícita.
- Antes de borrar se revalida la ruta: unidad válida, sin comodines ni flujos alternativos, sin enlaces ni uniones en ninguna carpeta intermedia, no protegida (Windows, Program Files, ProgramData de cualquier unidad) y con la misma "huella" que cuando se mostró (evita borrar algo que cambió entre medias).
- Los enlaces simbólicos y uniones nunca se siguen; solo se quita el enlace.
- Archivos solo en la nube (OneDrive) no se tocan.
- Sugerencias como "carpetas sobrantes" son siempre **Dudosa/Buena/Muy buena con la evidencia explicada** y **nunca vienen marcadas**.
- Con permisos de administrador: la versión `.exe` se extrae en `%ProgramFiles%\OptimizaPC\app` (solo modificable por administradores). La versión en carpeta (`Iniciar.bat`) **solo se eleva si ningún usuario normal puede modificar la carpeta**; si no, la app lo explica y no eleva.
- Sin código de red propio (ver `PRIVACY.md`).

## Limitaciones conocidas
- El `.exe` **no está firmado**: Windows SmartScreen puede avisar. Firmar requiere decisiones del propietario (ver `docs/audit/ROADMAP.md`).
- No se ha probado en otros equipos, Windows 10 ni cuentas estándar.
- No existe auditoría externa; este documento describe controles propios, no una certificación.

## Informar de un fallo
Repositorio privado: avisa directamente al propietario con los pasos para reproducirlo. No envíes datos personales reales.
