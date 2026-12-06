# Investigación: ¿ya existe una solución? (2026-12-05)

Regla de trabajo: antes de inventar algo, buscar a fondo si ya existe; si existe y su licencia lo permite, usarla o adaptarla citando la fuente; si no, inventarla y medirla.
Límite honesto: las fuentes son búsquedas web y lectura de código público en una sesión; las cifras de los fabricantes son suyas, no independientes. No se probaron las herramientas de terceros en este equipo.

## 1. Detectar sobras de programas (carpetas abandonadas)
**Existe:** Bulk Crap Uninstaller (BCU, Apache-2.0). Su escáner de "junk" puntúa cada hallazgo con **factores positivos y negativos** y los traduce a un nivel (código leído: `ConfidenceRecords.cs`, `ConfidenceCollection.cs`): carpeta vacía +4, sin subcarpetas +2, ejecutables presentes −4, muchos archivos −2, nombre del programa/editor aún en uso −4, usada por una app de nombre parecido −2, directamente dentro de una carpeta conocida −1, directorio aún en uso −7. Niveles: < 0 Mala, < 2 Dudosa, < 5 Buena, ≥ 5 Muy buena. Cada hallazgo muestra *por qué* tiene esa puntuación.

| | Antes (OptimizaPC) | Después |
|---|---|---|
| Decisión | Regla sí/no inventada: "ningún programa se parece y nada cambió en 30 días" | Puntaje sumando factores públicos de BCU + antigüedad (propia) |
| Explicación | "Posible sobrante" genérico | Nivel + evidencia factor por factor |
| Ejecutables | No se miraban | −4 (datos de una app portable ya no se ofrecen salvo mucha otra evidencia) |
| Orden | Por tamaño | Por confianza y luego por tamaño |

**Pros:** explicable, calibrado por un proyecto con años de uso, y coincide con el requisito de "confianza explicable, sin porcentajes inventados". **Contras:** BCU puntúa residuos de un programa *concreto* que se desinstaló (tiene nombre, editor, ruta de instalación); OptimizaPC no sabe qué programa estuvo, así que le faltan los factores `CompanyNameMatch`/`ExplicitConnection` y la confianza máxima es menor. Los pesos se calibraron para otro caso de uso: **no se garantiza** que sean óptimos aquí. Decisión: **adoptado y adaptado** (con cita en el código); sin la parte que necesita saber el programa desinstalado.

## 2. Velocidad del escaneo de disco
**Existe:** WizTree lee la MFT de NTFS directamente (solo con administrador); eDirStat (Rust, MIT en la versión 1.0.2 consultada) hace lo mismo y `ntfs-reader` (MIT/Apache-2.0) es una biblioteca de lectura de la MFT que también exige privilegios elevados. Las velocidades de WizTree son cifras del fabricante.
**Medido aquí:** el recorrido en C# estaba cerca del mínimo de un hilo; en paralelo, 140 s → 83 s (ver `TEST_RESULTS.md`).
**Pros de leer la MFT:** segundos en vez de minutos. **Contras:** exige administrador (y el modo administrador tiene su propio riesgo), solo NTFS, hay que interpretar estructuras de disco (rutas, hard links, archivos residentes), y el parser de otra persona entra en la cadena de confianza. Decisión: **pospuesto**; si se aborda, valorar `ntfs-reader`/eDirStat como referencia y mantener el recorrido normal como alternativa sin administrador. No se cambia de lenguaje.

## 3. Limpiar temporales con reglas ya hechas
**Existe:** BleachBit lee `winapp2.ini` (reglas comunitarias, más de 2400 limpiadores en su documentación) y su formato propio CleanerML, sin licencia restrictiva (según su documentación); el formato `winapp2.ini` no tiene descripciones, tiene errores conocidos (claves de registro inválidas) y se advierte de hacer copias antes de usarlo.
| | Antes | Después |
|---|---|---|
| Reglas | Lista corta propia (temporales, WER, caché de navegadores, WU) | Sin cambio |

**Pros de importar reglas externas:** muchísimas aplicaciones cubiertas. **Contras:** reglas escritas por la comunidad que **borran**, sin descripciones, con errores conocidos; incluye claves de registro (fuera del enfoque de OptimizaPC); un archivo de reglas manipulado es una superficie de ataque (fase de seguridad del encargo). Decisión: **no importar** reglas automáticas. Posible futuro: un conjunto pequeño, revisado a mano, versionado dentro del repositorio.

## 4. Limpieza de Windows Update
**Existe (oficial):** `DISM /Online /Cleanup-Image /StartComponentCleanup` (Microsoft Learn, "Clean Up the WinSxS Folder"), con `/ResetBase` para eliminar versiones reemplazadas (con la advertencia de que impide desinstalar las actualizaciones existentes). **No** se encontró guía oficial para vaciar `SoftwareDistribution` a mano; solo recetas de la comunidad (parar servicios y borrar). Storage Sense: oficial, apagado por defecto; la búsqueda no detalló qué carpetas exactas limpia.
| | Antes | Después |
|---|---|---|
| Descargas de Windows Update | Borrado manual de `SoftwareDistribution\Download` | Igual, pero omitido si hay una actualización en curso (A-09) |

**Pros de usar DISM:** método soportado por Microsoft. **Contras:** tarda, necesita administrador, y `StartComponentCleanup` no es lo mismo que vaciar la carpeta de descargas. Decisión: mantener el borrado con la guarda; **investigar** ofrecer DISM como acción aparte (ya existe el botón de reparación DISM; la limpieza de componentes no se ofrece).

## 5. Juegos de Steam (residuos)
**Existe:** cada juego instalado tiene un `appmanifest_<id>.acf` en `steamapps` y su carpeta en `steamapps\common\<installdir>`; herramientas de la comunidad (p. ej. Steam Library Manager) borran lo que no tiene manifiesto. **Advertencia de la propia comunidad:** una carpeta sin manifiesto puede ser un juego copiado a mano que se quiere *volver a vincular*, no basura. La búsqueda no cubrió `shadercache`, `workshop` ni descargas parciales.
| | Antes | Después |
|---|---|---|
| Steam | Carpetas de `common` se tratan como "juego sin desinstalador" | Sin cambio todavía |

Decisión: **implementar próximamente** con cautela: leer los `.acf` (formato de texto) para marcar "carpeta sin manifiesto" como *Dudosa* y explicarlo; nunca marcarla. Pendiente de investigar los otros launchers (Epic, EA, Ubisoft, GOG, Battle.net, Riot) uno por uno.

## 6. Duplicados
**Existe:** fclones y Czkawka (Rust) usan una **cascada**: agrupar por tamaño → quitar hard links (mismo inode) → hash parcial pequeño → hash completo solo de lo que sobrevive. Los detalles (2 KB de prehash, MetroHash 128 bits) varían según la versión consultada.
Decisión: si se hace, **replicar la cascada en C#** (no hace falta Rust), sin seleccionar nunca por defecto. Prioridad baja: el valor es real pero el riesgo de borrar archivos personales es el más alto del proyecto.

## 7. Firma digital y SmartScreen
**Existe:** SignPath Foundation ofrece firma gratuita a proyectos de código abierto. Requisitos encontrados: **sin componentes propietarios**, compilaciones automatizadas ligadas al repositorio, licencia de código abierto (OSI), repositorio público, autenticación multifactor, política de firma publicada y aparece como editor "SignPath Foundation". La página oficial de solicitud **no se consultó**: verificar antes de aplicar.
| | Antes | Después |
|---|---|---|
| Firma | `.exe` sin firmar | Pendiente |

**Contras para este proyecto ahora:** el repositorio es **privado** y no tiene licencia; la compilación está en un script local y CI no funciona (facturación). Decisión: **posponer** hasta decidir hacerlo público y elegir licencia. Es la mejora de confianza más rentable para terceros, pero depende de decisiones del propietario, no de código.

## 8. Otros lanzadores (investigado 2026-12-05)
Búsqueda web + inspección de este equipo (solo lectura). Fuentes de terceros; ninguna oficial del fabricante salvo donde se indica.
| Lanzador | Qué se encontró | Decisión |
|---|---|---|
| Riot Games | No hay documentación pública. En este equipo, `ProgramData\Riot Games\Metadata\<producto>\<producto>.product_settings.yaml` contiene `product_install_full_path` (la ruta puede ser más profunda que la carpeta del juego: `VALORANT/live`). | **Implementado** (`Get-RiotSinManifiesto`): una carpeta de `Riot Games` está reclamada si alguna ruta de instalación es ella o está dentro; `Riot Client*` nunca se ofrece. Medido: 0 candidatas en este PC (sin falsos positivos). Formato no oficial: puede cambiar. |
| EA app | El wiki de GameFinder indica que los datos de instalación están en `ProgramData\EA Desktop` en un archivo **cifrado**. | **Descartado**: descifrar datos de otro programa no es aceptable ni estable. |
| Battle.net | `ProgramData\Battle.net\Agent\product.db` es un protobuf binario; la comunidad avisa de que se corrompe. Sin esquema oficial. | **Descartado** por ahora (formato binario no documentado). |
| Ubisoft Connect | Clave `HKLM\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs\<id>` según fuentes de terceros que no coinciden en los nombres de valores. En este PC la clave `7013` existe pero **no devolvió valores legibles**. | **Descartado**: no verificable aquí. |
| GOG Galaxy | No instalado en este equipo; no se pudo verificar. | Pendiente. |

Fuentes: GameFinder (EA Desktop) https://github.com/erri120/GameFinder/wiki/EA-Desktop · game-scanner (Battle.net) https://docs.rs/crate/game-scanner/1.1.0/source/src/blizzard/db.rs · Riot soporte https://support.riotgames.com/riot/performance/uninstall-and-reinstall-games · Ubisoft (terceros) https://dev.to/sakshatshinde/a-simple-way-to-find-installed-game-s-uplay-ids-with-python-3jf6

## Resumen de decisiones
| Tema | Decisión |
|---|---|
| Puntaje de confianza (BCU) | **Implementado** |
| Recorrido en paralelo | **Implementado** |
| Lectura de MFT | Pospuesto |
| Importar reglas winapp2/BleachBit | Descartado (riesgo > beneficio) |
| DISM para componentes | Investigar |
| Manifiestos de Steam | **Implementado** (2026-12-05): carpetas de `steamapps\common` que ningún `appmanifest_*.acf` reclama, siempre "Dudosa (0)", nunca marcadas; se omiten si son recientes (30 días), si hay un manifiesto ilegible o si la biblioteca no tiene ninguno. Medido en solo lectura: 41 candidatas en este PC, las revisadas son restos pequeños (2–4 MB) de juegos instalados en otra biblioteca. Otros launchers: pendientes. |
| Duplicados con cascada | Posponer |
| Firma con SignPath | Posponer (requiere repo público y licencia) |

## Fuentes consultadas
- WizTree / lectura de la MFT: https://www.ghacks.net/2017/08/31/wiztree-3-0-released-fastest-large-file-finder-for-windows/ · eDirStat https://docs.rs/crate/edirstat/2.0.0 · `ntfs-reader` https://docs.rs/crate/ntfs-reader/latest/source/README.md
- BCU (código): https://github.com/BCUninstaller/Bulk-Crap-Uninstaller/tree/master/source/UninstallTools/Junk/Confidence
- BleachBit / winapp2: https://docs.bleachbit.org/doc/winapp2ini.html · https://github.com/MoscaDotTo/Winapp2
- Microsoft, WinSxS: https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/clean-up-the-winsxs-folder · Storage Sense: https://learn.microsoft.com/windows/configuration/storage/storage-sense
- fclones: https://github.com/pkolaczk/fclones · Czkawka: https://github.com/qarmin/czkawka
- SignPath para código abierto: https://signpath.org/ · https://about.signpath.io/product/open-source
- Steam (foros de la comunidad, no documentación oficial): https://steamcommunity.com/discussions/forum/1/595137242880589986
