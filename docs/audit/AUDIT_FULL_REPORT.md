# OptimizaPC — Informe de auditoría (fase inicial)

Fecha: 2026-12-05. Línea base: commit `0878b4a` en `main` (rama de trabajo: `auditoria/2026-12-05`, **sin push**).
Estado de este documento: **auditoría parcial**. Se indica en cada sección qué se verificó con evidencia y qué quedó pendiente.
Nada de lo marcado "pendiente" debe leerse como aprobado.

## 0. Línea base

| Dato | Valor |
|---|---|
| Tecnología | PowerShell 5.1 + WPF (XAML), un bloque C# compilado en memoria (`OpcDisco`, `OpcBench`), lanzador C# (`empaquetar/Lanzador.cs`) |
| Tamaño | ~1 800 líneas de código propio (OptimizaPC.ps1 ≈ 860, Disco.ps1 ≈ 560, Motor.psm1 ≈ 470, resto menor) |
| Git | `main`, remoto `origin` privado; sin tags ni releases; sin LICENSE, SECURITY, CONTRIBUTING, CHANGELOG |
| CI | `.github/workflows/probar.yml` solo manual; **nunca ha podido ejecutarse** (facturación de la cuenta) |
| Pruebas | `pruebas/Probar.ps1` (motor), `pruebas/Simular.ps1` (5 escenarios), `ProbarEnSandbox.ps1` (no ejecutable: virtualización desactivada en BIOS) |
| Entorno de la auditoría | Windows 11 Pro 10.0.26300, usuario sin elevación salvo tres diagnósticos puntuales autorizados (ver `CHANGE_LOG_AUDIT.md`) |

## 1. Inventario funcional (verificado leyendo el código)

| Función | Estado | Evidencia |
|---|---|---|
| Benchmark CPU/RAM/disco + historial | Implementada | `Motor.psm1` (`OpcBench`, `Invoke-Benchmark`) |
| Limpieza de temporales / caché / WU / papelera | Implementada | `Get-CategoriasLimpieza`, `Clear-Limpieza` |
| Análisis de disco, sugerencias, archivos grandes | Implementada | `Disco.ps1` |
| Desinstalar programas (clásicos + Tienda) | Implementada | `Uninstall-Programa` (ejecuta el desinstalador registrado) |
| Juegos sin desinstalador: borrar su carpeta | Implementada | `Get-Clase` → `Juego` |
| Papelera: ver / restaurar / eliminar / vaciar | Implementada | `Papelera.ps1` |
| Puntos de restauración | Implementada y verificada en hardware real (ver §6) | `Restauracion.ps1` |
| Carpetas vacías y sobrantes de programas | **Nueva, esta sesión** | `Get-Sobrantes` |
| Programas de inicio (activar/desactivar) | Implementada, reversible | `Get-Inicio` / `Set-Inicio` (StartupApproved) |
| Plan de energía, DNS, optimizar discos, SFC, DISM | Implementadas | `Motor.psm1`, `OptimizaPC.ps1` |
| Cuarentena propia, historial de limpiezas, treemap, duplicados, salud SMART | **No existen** | — |
| Actualizador, instalador, firma digital | **No existen** | solo `.exe` portable sin firmar |

No hay: limpiador de registro, "liberador de RAM", desactivación de servicios, borrado de Prefetch, ajustes TCP. Confirmado por búsqueda (`Set-Service`, `Prefetch`, `SysMain`, `reg add`: sin resultados). Es un punto a favor del proyecto.

## 2. Hallazgos

Leyenda: **C** confirmado con prueba reproducible · **P** potencial · **H** hipótesis · **L** limitación conocida.

### Corregidos en esta sesión

| ID | Sev. | Tipo | Hallazgo | Evidencia | Corrección / prueba |
|---|---|---|---|---|---|
| A-01 | **P1** | C | La protección de rutas no detectaba un **enlace/unión en una carpeta intermedia**. `Get-MotivoProteccion("…\Descargas\enlace\sub\a.txt")` devolvía "permitido" aunque `enlace` apuntara fuera. `Remove-Elementos` habría borrado el archivo real del destino. | Reproducido en carpeta temporal propia antes del cambio (`via enlace padre: []`). | `OpcDisco.AncestroEnlace` + chequeo en `Get-MotivoProteccion`. Pruebas `detecta un enlace en una carpeta intermedia`, `no borra a traves de un enlace intermedio` (definitivo y papelera). |
| A-02 | **P2** | C | Rutas no normalizadas aceptadas: relativas, con comodines, con flujo alterno (`a.txt:flujo`), `\\?\…`, UNC. | Revisión de código. | Rechazo explícito (`Ruta no válida`) + 5 pruebas. |
| A-03 | **P2** | C | `Test-ElementoPapelera` contenía una **puerta trasera de pruebas en producción** (`\opc_prueba_`) y comparaba por texto, no por ubicación (`C:\x\$Recycle.Bin\y\$Rz` pasaba). | Revisión de código. | Ahora exige `^X:\$Recycle.Bin\`; el atajo de pruebas es una variable de módulo que solo fijan las pruebas. Prueba `la papelera no acepta rutas que solo parecen de papelera`. |
| A-04 | **P2** | C | Puntos de restauración: Windows reservaba **1 % del disco (18,6 GB)** y borraba el punto recién creado; la app no lo detectaba y decía "protección activada". | Registro `volsnap` evento 33 a las 10:36, 12:40 y 15:26; punto de las 11:02 desaparecido. | Detección del espacio, ampliación al 5 % con confirmación, verificación de que el punto existe tras crearlo. Verificado en hardware real como administrador. |
| A-05 | **P3** | C | Sin administrador no se veía ningún punto (Windows solo deja listarlos a un administrador). | Comportamiento observado. | Registro propio `%LOCALAPPDATA%\OptimizaPC\puntos.json`, claramente rotulado como "creados con esta app". |
| A-06 | **P2** | C | Nueva función de carpetas vacías ofrecía carpetas **dentro de proyectos** (`GrimorioAZ\migrations`, `SyncroNotify\tests\unit`, `laragon\…\#innodb_temp`): borrarlas puede romper el programa. | Ejecución en solo lectura sobre el disco real: 400 candidatas, casi todas estructura de proyectos. | Se excluyen vacías con nombre de estructura, dentro de proyectos (marcadores `package.json`, `Cargo.toml`, `.git`…), recientes, en AppData/OneDrive/dotfolders. 3 pruebas. |
| A-07 | **P2** | C | Falsos positivos de "sobrante": `pnpm`, `npm`, `go-build`, `pypa`, `BattlEye`, `EasyAntiCheat`, `ConnectedDevicesPlatform`, y una carpeta de 10,8 GB posiblemente en uso. | Ejecución real en solo lectura. | Lista de exclusión; regla "ningún archivo modificado en 30 días" con salida anticipada; contraste con programas instalados, procesos, accesos del menú Inicio y paquetes de la Tienda. Siguen siendo **suposiciones**: van siempre a la papelera, nada viene marcado. |
| A-08 | **P1** | C (por diseño) | **B-01 — elevación con código en carpeta escribible por el usuario.** "Reiniciar como administrador" ejecutaba `powershell -File %LOCALAPPDATA%\OptimizaPC\app\OptimizaPC.ps1`: cualquier proceso del mismo usuario podía sustituir esos scripts antes del UAC y ejecutarse con privilegios. | Revisión de código + ACL de `%LOCALAPPDATA%` (propiedad del usuario). | El `.exe` ahora se eleva a sí mismo y, **si es administrador**, extrae los scripts en `%ProgramFiles%\OptimizaPC\app`. **Verificado en hardware real:** `icacls` muestra a *Usuarios* solo con lectura/ejecución (`RX`); la app abrió con 7 capturas y sin `errores.log`; la carpeta de prueba se eliminó después. Los datos (historial) siguen en `%LOCALAPPDATA%\OptimizaPC\datos`. **Límite:** la versión en carpeta (`Iniciar.bat`) mantiene el comportamiento anterior y requiere que su carpeta sea de confianza. |
| A-09 | **P2** | C | **B-02** — La limpieza de "Descargas de Windows Update" borraba `SoftwareDistribution\Download` sin comprobar si Windows estaba actualizando. | Revisión de código. | Se omite (y se avisa) si hay `TiWorker`, `TrustedInstaller`, `MoUsoCoreWorker` o `wusa` en ejecución. Comprobado solo a nivel de código y de pruebas de la lista; **no probado con una actualización real en curso**. |
| A-10 | **P2** | C | **B-05** — La protección por nombre solo conocía la unidad del sistema: `D:\Windows` o `D:\Program Files` no se reconocían. | Revisión de código. | Protección extendida a cualquier unidad. 3 pruebas con una unidad `subst` temporal. |
| A-11 | **P3** | C | **B-08** — Las carpetas sin permiso o con ruta larga se contaban en silencio. | Revisión de código. | La vista muestra "N carpetas no se pudieron leer"; no se interpretan como vacías (ya era así). |
| A-12 | **P2** | C | **B-04 (TOCTOU)** — Entre la lista y el borrado, el elemento podía cambiar (contenido modificado, o sustituido por un enlace) y se borraba igual. | Prueba reproducida antes de corregir en el diseño: `Remove-Elementos` solo validaba protección y existencia. | Cada fila guarda una huella (fecha de creación, tamaño, última modificación, si es enlace); se recalcula justo antes de borrar y, si difiere, no se toca y se avisa. Pruebas con archivo modificado y carpeta sustituida por un enlace. **Límite:** una carpeta cuyo contenido interno cambie sigue considerándose la misma (solo se vigila su identidad). |
| A-13 | **P2** | C | **Sobrantes ofrecía datos de juegos con partidas guardadas** (`FortniteGame`, etc.). El requisito del encargo es proteger por defecto partidas, mods y configuración personal. | Ejecución real en solo lectura: 74 sobrantes. | Puntaje explicable (pesos adaptados de BCU, Apache-2.0) + factor propio −5 si hay `SaveGames`/`Saves`/`*.sav`: 47 sobrantes, 0 muy buenos, 1 buena, 46 dudosas. **Revisado después (A-18):** `Tiny Tina's Wonderlands` y `Gears5` contienen solo caché de shaders y configuración, y los juegos no están instalados en Steam, Epic ni Xbox: ofrecerlos era correcto, no un fallo. La regla sigue siendo una heurística, no una garantía. Todo va siempre a la papelera, nada viene marcado. |
| A-14 | **P3** | C | Restos de juegos de Steam (carpetas en `steamappsmmon` sin `appmanifest`) no se detectaban. | Investigación: formato `.acf` con `installdir`; la comunidad advierte que puede ser un juego copiado a mano. | `Get-SteamSinManifiesto`: siempre Dudosa (0), nunca marcada; omite recientes, manifiestos ilegibles y bibliotecas sin manifiestos. 5 pruebas nuevas; medido: 41 candidatas en este PC (restos de 2–4 MB). |
| A-15 | **P2** | C | Con `Iniciar.bat` el botón de administrador ejecutaba scripts de una carpeta que cualquier usuario podía modificar (escalada de privilegios). | Límite documentado desde A-02. | `Test-CarpetaEscribiblePorUsuarios` (ACL): solo se eleva si Todos/Usuarios autenticados/Usuarios no tienen escritura; si no, mensaje y sin elevar. 3 pruebas (en esta carpeta de desarrollo ya no eleva: usar el `.exe`). |
| A-16 | **P3** | M | Faltaba limpieza oficial de componentes de Windows. | Microsoft Learn: `DISM /StartComponentCleanup`. | Botón "Limpiar componentes de Windows (DISM)": confirmación, guarda de actualización en curso, sin `/ResetBase`. No ejecutado aquí (abre consola de administrador): solo se verificó que el código carga. |
| A-17 | **P3** | C | Restos de Epic Games no se detectaban. | `.item` JSON con `InstallLocation`. | `Get-EpicSinManifiesto`: Dudosa, mismas cautelas que Steam; 3 pruebas; en este PC no hay candidatas. |
| A-18 | **P3** | C | Datos de juegos instalados por una tienda (sin desinstalador clásico) podían ofrecerse como sobrantes. | Se investigó el caso `Gears5`/`Tiny Tina's`: no estaban instalados (verificado en Steam, Epic, Xbox y paquetes Appx), así que era correcto. | `Get-NombresJuegosInstalados` (Steam name/installdir, Epic DisplayName, `XboxGames`) alimenta la lista de programas conocidos: lo instalado por una tienda ya no se ofrece. 2 pruebas; real: 88 sobrantes (47 + 41 de Steam), 87 Dudosa. |
| A-19 | **P3** | C | Restos de Riot Games no se detectaban. | Investigación + inspección local (ver FEATURE_RESEARCH §8): EA cifrado, Battle.net binario, Ubisoft no verificable → descartados. | `Get-RiotSinManifiesto` con `product_install_full_path`; 4 pruebas; 0 candidatas en este PC. |

### Abiertos (no corregidos todavía)

| ID | Sev. | Tipo | Hallazgo | Propuesta |
|---|---|---|---|---|
| B-01b | **P3** | L | Residual de A-08: el `.exe` en sí está donde el usuario lo guardó; quien lo reemplace antes del UAC controla lo que se eleva. Es el modelo normal de cualquier ejecutable (el UAC muestra la ruta y que no está firmado). Solo la firma digital lo resuelve. | Firma digital (Etapa 3). |
| B-03 | **P4** | Decisión | **Sin cuarentena propia — se decidió no implementarla.** El usuario ya elige entre "Enviar a la papelera" (recuperable) y "Eliminar definitivamente" (con confirmación). Una cuarentena duplicaría la papelera y ocuparía el espacio que se quiere liberar. Límites reales y menores: archivos demasiado grandes para la papelera (Windows pregunta antes), unidades extraíbles sin papelera (limitación de Windows) y la limpieza de temporales, que borra archivos regenerables. | Mantener las dos opciones; documentar. |
| B-06 | **P3** | P | Archivos de OneDrive "solo en la nube" se omiten del tamaño (correcto), pero una carpeta con solo-nube puede aparecer como **vacía**? Se trató como contenido (`archivos++`), así que no se ofrece. Verificar con OneDrive real. | Prueba con archivos placeholder reales (no hay en el entorno actual). |
| B-07 | **P3** | L | Tamaño mostrado = tamaño lógico, no el ocupado en disco ni el recuperable (hard links, NTFS compression, sparse). | Documentar; medir tamaño en disco con `GetCompressedFileSize` en una fase posterior. |
| B-09 | **P3** | P | `Uninstall-Programa` ejecuta la cadena registrada por el instalador (comportamiento estándar de Windows). Claves en HKCU son escribibles por el usuario. | Aceptable; documentar. |
| B-10 | **P3** | L | `Start-Consola` usa `cmd /k` con comandos fijos del programa (SFC/DISM); sin entrada del usuario. Sin riesgo de inyección hoy. | Mantener comandos constantes. |
| B-11 | **P4** | — | Sin LICENSE, SECURITY.md, CHANGELOG, política de privacidad, firma digital, SBOM. | Etapa de distribución. |

### Hipótesis descartadas (con prueba)

- **Nombres cortos 8.3 evaden la protección** (`C:\PROGRA~1\…`): **descartada**. .NET `GetFullPath` los expande; `Get-MotivoProteccion` protege igual. Ahora hay prueba de regresión.

## 3. Resumen de fases del encargo

| Fase | Estado |
|---|---|
| 0 Línea base | Hecha (parcial: sin revisión de dependencias externas porque no hay) |
| 1 Ingeniería inversa / inventario | Hecha a nivel de módulos |
| 2 Arquitectura | **Pendiente** (observación: un `.ps1` de 860 líneas mezcla UI y lógica; el motor está separado en módulos, lo cual es correcto) |
| 3 Motor de escaneo | **Parcial**: enlaces, nube, acceso denegado revisados; faltan hard links, sparse, EFS, ADS, rutas largas, medios extraíbles |
| 4 Clasificación | **Parcial**: se mejoró `Sobrantes`; falta el modelo de evidencia/confianza por elemento |
| 5 Residuos de juegos | **Pendiente** (solo existe la detección por bibliotecas conocidas) |
| 6 Motor de limpieza | **Parcial**: A-01/A-02 corregidos; plan en dos etapas y TOCTOU (B-04) pendientes |
| 7 Política de protección | **Parcial**: centralizada en `Get-MotivoProteccion`; falta cubrir perfiles de navegador, claves SSH, gestores de contraseñas, VM |
| 8 Restauración | Hecha en lo que existe; cuarentena propia descartada (B-03, ver decisión) |
| 9–10 Seguridad / privacidad | **Parcial**: B-01 es el hallazgo principal; privacidad: la app no envía datos a ningún sitio (no hay código de red; ver `KNOWN_LIMITATIONS.md`) |
| 11 Rendimiento | **Parcial**: medido un análisis real (ver `TEST_RESULTS.md`); sin benchmarks sintéticos de 1 M de archivos |
| 12 Compatibilidad | Solo Windows 11 Pro x64 probado de verdad; resto no verificado |
| 13–15 UX / optimizaciones / nuevas funciones | UX no auditada con herramientas de accesibilidad; optimizaciones revisadas (no hay las peligrosas); ideas en `ROADMAP.md` |
| 16–20 Dependencias / pruebas / GitHub / distribución / competencia | Dependencias: **ninguna externa**. Pruebas: ver `TEST_RESULTS.md`. GitHub, firma y competencia: **pendientes** (no se consultó documentación externa en esta sesión) |
| 21–27 | Este informe, `ROADMAP.md`, `KNOWN_LIMITATIONS.md`, `ENGINEERING_LESSONS.md` |

## 4. Madurez (evaluación inicial, criterios en `ROADMAP.md`)

No se calcula una puntuación numérica global: hay un hallazgo **P1 abierto (B-01)** y la auditoría es parcial; asignar un número daría una falsa precisión. Clasificación: **Alpha**. Funciona y las operaciones de borrado tienen protecciones reales y probadas, pero falta cuarentena, el actualizador/firma no existen, B-01 está abierto y solo se probó en un equipo.

**Sigue sin estar preparada para distribución pública**: faltan firma digital, licencia, instalador/actualizador, pruebas en otros equipos y CI. No hay hallazgos P0/P1 abiertos.
