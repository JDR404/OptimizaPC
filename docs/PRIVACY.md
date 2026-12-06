# Privacidad

Estado verificado el 2026-12-05 leyendo el código del repositorio (búsqueda de `Invoke-WebRequest`, `Invoke-RestMethod`, `WebClient`, `HttpClient`, `curl`: **sin resultados**).

- OptimizaPC **no tiene código propio que envíe datos a internet**: ni telemetría, ni cuentas, ni actualizaciones automáticas.
- Lo que guarda queda en tu equipo, en la carpeta `datos` (o la indicada por `OPC_DATOS`): `historial.json` (qué se limpió y cuándo) y `puntos.json` (puntos de restauración creados con la app). Puedes borrarlos cuando quieras.
- Las acciones que abren herramientas de Windows (`DISM /RestoreHealth`, restauración del sistema, desinstaladores de otros programas) pueden usar internet por su cuenta; eso lo hace Windows o el programa de terceros, no OptimizaPC.
- Límite: esto describe el código de este repositorio, no el comportamiento de Windows ni de programas de terceros, y no se ha hecho un análisis de tráfico de red.
