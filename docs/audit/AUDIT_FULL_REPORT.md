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

### Abiertos (no corregidos todavía)

| ID | Sev. | Tipo | Hallazgo | Propuesta |
|---|---|---|---|---|
| B-01 | **P1** | P | **Elevación con código en carpeta escribible por el usuario.** Al pulsar "Reiniciar como administrador" se ejecuta `powershell -File "%LOCALAPPDATA%\OptimizaPC\app\OptimizaPC.ps1"` con privilegios. Cualquier proceso del mismo usuario puede reemplazar ese archivo (o los módulos) antes de que se acepte el UAC: ejecución con privilegios sin pasar por el UAC del atacante. En la versión con carpeta (`Iniciar.bat`) el riesgo es el mismo si la carpeta es del usuario. | Extraer la versión elevada a una ubicación con ACL solo-administrador (p. ej. `%ProgramFiles%`) tras verificar hash, o firmar los scripts y exigir firma. Requiere decisión de diseño: **propuesta, no implementada**. |
| B-02 | **P2** | C | La limpieza de "Descargas de Windows Update" borra a mano `SoftwareDistribution\Download` sin comprobar si hay una actualización en curso (Microsoft recomienda Liberador de espacio / Storage Sense). | No ofrecerla si `TiWorker`/`TrustedInstaller` están activos, o delegar en `cleanmgr`. Pendiente de investigar documentación oficial. |
| B-03 | **P2** | C | **No hay cuarentena ni deshacer**: lo borrado "definitivamente" y la limpieza de temporales no se pueden recuperar (la papelera es opcional y falla con archivos muy grandes). | Diseñar cuarentena con manifiesto (ruta, hash, fecha, estado) antes de añadir más borrado automático. |
| B-04 | **P2** | P | **TOCTOU** entre la lista mostrada y la ejecución: `Remove-Elementos` revalida protección y existencia, pero no la identidad (ID de archivo / fecha / tamaño) del elemento confirmado. | Guardar `FileId`+tamaño+fecha en el plan y comparar antes de borrar. |
| B-05 | **P2** | C | `Get-MotivoProteccion` solo conoce `$env:windir` y `$env:SystemDrive`. Otra unidad con Windows/Program Files no se protege por nombre (hay heurística de `Windows\System32`, pero no de Program Files de otra unidad). | Ampliar con las unidades fijas y probar con `subst`. |
| B-06 | **P3** | P | Archivos de OneDrive "solo en la nube" se omiten del tamaño (correcto), pero una carpeta con solo-nube puede aparecer como **vacía**? Se trató como contenido (`archivos++`), así que no se ofrece. Verificar con OneDrive real. | Prueba con archivos placeholder reales (no hay en el entorno actual). |
| B-07 | **P3** | L | Tamaño mostrado = tamaño lógico, no el ocupado en disco ni el recuperable (hard links, NTFS compression, sparse). | Documentar; medir tamaño en disco con `GetCompressedFileSize` en una fase posterior. |
| B-08 | **P3** | L | Sin rutas largas (>260): `System.IO` de .NET Framework falla con ellas; se cuentan como inaccesibles (`SinAcceso`). Falta informar al usuario del total omitido. | Mostrar "N carpetas no se pudieron leer" en la vista. |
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
| 8 Restauración | Hecha en lo que existe; cuarentena propuesta (B-03) |
| 9–10 Seguridad / privacidad | **Parcial**: B-01 es el hallazgo principal; privacidad: la app no envía datos a ningún sitio (no hay código de red; ver `KNOWN_LIMITATIONS.md`) |
| 11 Rendimiento | **Parcial**: medido un análisis real (ver `TEST_RESULTS.md`); sin benchmarks sintéticos de 1 M de archivos |
| 12 Compatibilidad | Solo Windows 11 Pro x64 probado de verdad; resto no verificado |
| 13–15 UX / optimizaciones / nuevas funciones | UX no auditada con herramientas de accesibilidad; optimizaciones revisadas (no hay las peligrosas); ideas en `ROADMAP.md` |
| 16–20 Dependencias / pruebas / GitHub / distribución / competencia | Dependencias: **ninguna externa**. Pruebas: ver `TEST_RESULTS.md`. GitHub, firma y competencia: **pendientes** (no se consultó documentación externa en esta sesión) |
| 21–27 | Este informe, `ROADMAP.md`, `KNOWN_LIMITATIONS.md`, `ENGINEERING_LESSONS.md` |

## 4. Madurez (evaluación inicial, criterios en `ROADMAP.md`)

No se calcula una puntuación numérica global: hay un hallazgo **P1 abierto (B-01)** y la auditoría es parcial; asignar un número daría una falsa precisión. Clasificación: **Alpha**. Funciona y las operaciones de borrado tienen protecciones reales y probadas, pero falta cuarentena, el actualizador/firma no existen, B-01 está abierto y solo se probó en un equipo.

**No está preparada para distribución pública** mientras B-01 y B-03 no se resuelvan.
