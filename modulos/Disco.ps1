# Espacio en disco: medir, explicar y borrar lo que elija el usuario. Lo carga Motor.psm1.

$script:CodigoDisco = @'
using System;
using System.IO;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;

public static class OpcDisco {
    const long Grande = 200L << 20;
    static Dictionary<string,long> carpetas = new Dictionary<string,long>(StringComparer.OrdinalIgnoreCase);
    static Dictionary<string,long> grandes = new Dictionary<string,long>(StringComparer.OrdinalIgnoreCase);
    static Dictionary<string,int> cuenta = new Dictionary<string,int>(StringComparer.OrdinalIgnoreCase);
    public static int Contados;
    // Hilos del recorrido: >1 solo en SSD (en discos mecanicos empeora). Lo fija quien llama.
    public static int Hilos = 1;
    public static volatile bool Cancelar;
    public static string Raiz = "";
    public static int SinAcceso;

    public static bool Analizar(string raiz) {
        lock (carpetas) { carpetas.Clear(); grandes.Clear(); cuenta.Clear(); }
        Contados = 0; SinAcceso = 0; Cancelar = false; Raiz = "";
        int n0; Sumar(new DirectoryInfo(raiz), 0, out n0);
        if (Cancelar) return false;
        Raiz = raiz;
        return true;
    }

    // Archivos que estan solo en la nube: no ocupan espacio local.
    public static bool SoloNube(FileAttributes a) { return ((int)a & 0x400000) != 0 || ((int)a & 0x1000) != 0; }

    // No se siguen enlaces ni uniones; OneDrive usa puntos de analisis en carpetas normales.
    public static bool Seguir(DirectoryInfo d) {
        return (d.Attributes & FileAttributes.ReparsePoint) == 0 || d.FullName.IndexOf("\\OneDrive", StringComparison.OrdinalIgnoreCase) >= 0;
    }

    static long Sumar(DirectoryInfo d, int nivel, out int archivos) {
        archivos = 0;
        if (Cancelar) return 0;
        long total = 0; int cont = 0;
        FileSystemInfo[] hijos;
        try { hijos = d.GetFileSystemInfos(); } catch { Interlocked.Increment(ref SinAcceso); archivos = 1; return 0; }
        var subs = new List<DirectoryInfo>();
        foreach (var h in hijos) {
            try {
                var sub = h as DirectoryInfo;
                if (sub != null) {
                    if (Seguir(sub)) subs.Add(sub);
                    else cont++;   // un enlace cuenta como contenido: nunca se ofrece como vacia
                }
                else {
                    Interlocked.Increment(ref Contados); cont++;
                    if (SoloNube(h.Attributes)) continue;
                    long t = ((FileInfo)h).Length;
                    total += t;
                    if (t >= Grande) lock (carpetas) grandes[h.FullName] = t;
                }
            } catch { }
        }
        // Solo los dos primeros niveles se reparten entre hilos; el resto sigue en el hilo que lo recibio.
        if (Hilos > 1 && nivel < 2 && subs.Count > 1) {
            long suma = 0; int c2 = 0;
            Parallel.ForEach(subs, new ParallelOptions { MaxDegreeOfParallelism = Hilos }, s => {
                int k; long t = Sumar(s, nivel + 1, out k);
                Interlocked.Add(ref suma, t); Interlocked.Add(ref c2, k);
            });
            total += suma; cont += c2;
        } else {
            foreach (var s in subs) { int k; total += Sumar(s, nivel + 1, out k); cont += k; }
        }
        archivos = cont;
        if (Cancelar) archivos = 1;   // medida a medias: no fiable
        lock (carpetas) { carpetas[d.FullName.TrimEnd('\\')] = total; cuenta[d.FullName.TrimEnd('\\')] = archivos; }
        return total;
    }

    public static long Tamano(string ruta) {
        long t;
        lock (carpetas) return carpetas.TryGetValue(ruta.TrimEnd('\\'), out t) ? t : -1;
    }

    // Carpetas sin ningun archivo dentro (solo subcarpetas vacias). Se devuelve la de mas arriba de cada rama.
    public static string[] Vacias() { return Vacias(new string[0]); }

    // $excluir: carpetas (Windows, Program Files...) cuyo contenido ni se considera.
    public static string[] Vacias(string[] excluir) {
        var salida = new List<string>();
        lock (carpetas) foreach (var p in cuenta) {
            if (p.Value != 0) continue;
            bool fuera = false;
            foreach (var e in excluir) {
                string b = e.TrimEnd('\\');
                if (p.Key.Equals(b, StringComparison.OrdinalIgnoreCase) || p.Key.StartsWith(b + "\\", StringComparison.OrdinalIgnoreCase)) { fuera = true; break; }
            }
            if (fuera) continue;
            string padre = Path.GetDirectoryName(p.Key);
            int n;
            if (padre != null && cuenta.TryGetValue(padre.TrimEnd('\\'), out n) && n == 0) continue;
            salida.Add(p.Key);
        }
        return salida.ToArray();
    }

    public static string[] Buscar(string nombre, long minimo) {
        var salida = new List<string>();
        string fin = "\\" + nombre;
        lock (carpetas) foreach (var p in carpetas)
            if (p.Value >= minimo && p.Key.EndsWith(fin, StringComparison.OrdinalIgnoreCase)) salida.Add(p.Key);
        return salida.ToArray();
    }

    public static KeyValuePair<string,long>[] ArchivosGrandes() {
        lock (carpetas) {
            var l = new List<KeyValuePair<string,long>>(grandes);
            l.Sort((a, b) => b.Value.CompareTo(a.Value));
            return l.ToArray();
        }
    }

    // Descuenta algo ya borrado sin tener que volver a medir todo el disco.
    public static void Quitar(string ruta, long bytes) {
        ruta = ruta.TrimEnd('\\');
        string dentro = ruta + "\\";
        lock (carpetas) {
            var fueraC = new List<string>();
            foreach (var k in cuenta.Keys)
                if (k.Equals(ruta, StringComparison.OrdinalIgnoreCase) || k.StartsWith(dentro, StringComparison.OrdinalIgnoreCase)) fueraC.Add(k);
            foreach (var k in fueraC) cuenta.Remove(k);
            foreach (var mapa in new[] { carpetas, grandes }) {
                var fuera = new List<string>();
                foreach (var k in mapa.Keys)
                    if (k.Equals(ruta, StringComparison.OrdinalIgnoreCase) || k.StartsWith(dentro, StringComparison.OrdinalIgnoreCase)) fuera.Add(k);
                foreach (var k in fuera) mapa.Remove(k);
            }
            for (var p = Path.GetDirectoryName(ruta); p != null; p = Path.GetDirectoryName(p)) {
                string k = p.TrimEnd('\\');
                if (carpetas.ContainsKey(k)) carpetas[k] = Math.Max(0, carpetas[k] - bytes);
            }
        }
    }

    // Vuelve a medir una sola carpeta (tras desinstalar) y corrige las de arriba.
    public static void Remedir(string ruta) {
        long antes = Tamano(ruta);
        if (antes < 0) return;
        Quitar(ruta, antes);
        if (!Directory.Exists(ruta)) return;
        Cancelar = false;
        int kk; long ahora = Sumar(new DirectoryInfo(ruta), 2, out kk);
        lock (carpetas)
            for (var p = Path.GetDirectoryName(ruta.TrimEnd('\\')); p != null; p = Path.GetDirectoryName(p)) {
                string k = p.TrimEnd('\\');
                if (carpetas.ContainsKey(k)) carpetas[k] += ahora;
            }
    }

    // Resumen de una carpeta para puntuar si es un sobrante: [0]=1 si algun archivo cambio despues de $limite
    // (o hubo un error: lo seguro es "en uso"), [1]=1 si hay .exe, [2]=archivos (tope 5000), [3]=1 si tiene subcarpetas,
    // [4]=fecha del archivo mas reciente (ticks UTC). Sale en cuanto detecta uso reciente.
    public static long[] Perfil(string ruta, DateTime limite) {
        long reciente = 0, exes = 0, archivos = 0, subdirs = 0, nuevo = 0, guardados = 0;
        var pila = new Stack<string>(); pila.Push(ruta);
        while (pila.Count > 0 && reciente == 0) {
            try {
                string actual = pila.Pop();
                foreach (var h in new DirectoryInfo(actual).EnumerateFileSystemInfos()) {
                    if (h is DirectoryInfo) {
                        if (actual == ruta) subdirs = 1;
                        // Partidas guardadas (Unreal usa Saved\SaveGames, muchos juegos "saves"): datos personales.
                        string dn = h.Name;
                        if (dn.Equals("SaveGames", StringComparison.OrdinalIgnoreCase) || dn.Equals("Saves", StringComparison.OrdinalIgnoreCase) ||
                            dn.Equals("Save", StringComparison.OrdinalIgnoreCase) || dn.Equals("SavedGames", StringComparison.OrdinalIgnoreCase) ||
                            dn.Equals("Saved Games", StringComparison.OrdinalIgnoreCase)) guardados = 1;
                        if ((h.Attributes & FileAttributes.ReparsePoint) == 0) pila.Push(h.FullName);
                    } else {
                        if (archivos < 5000) archivos++;
                        if (h.Name.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) exes = 1;
                        if (h.Name.EndsWith(".sav", StringComparison.OrdinalIgnoreCase) || h.Name.EndsWith(".save", StringComparison.OrdinalIgnoreCase)) guardados = 1;
                        long t = h.LastWriteTimeUtc.Ticks; if (t > nuevo) nuevo = t;
                        if (h.LastWriteTime > limite) { reciente = 1; break; }
                    }
                }
            } catch { reciente = 1; }
        }
        return new long[] { reciente, exes, archivos, subdirs, nuevo, guardados };
    }

    // True si algun archivo de dentro se modifico despues de $limite. Sale en cuanto encuentra uno,
    // no sigue enlaces y ante un error de acceso lo trata como "en uso" (lo seguro).
    public static bool HayRecientes(string ruta, DateTime limite) {
        var pila = new Stack<string>(); pila.Push(ruta);
        while (pila.Count > 0) {
            try {
                var d = new DirectoryInfo(pila.Pop());
                foreach (var h in d.EnumerateFileSystemInfos()) {
                    if (h is DirectoryInfo) { if ((h.Attributes & FileAttributes.ReparsePoint) == 0) pila.Push(h.FullName); }
                    else if (h.LastWriteTime > limite) return true;
                }
            } catch { return true; }
        }
        return false;
    }

    // Devuelve la primera carpeta ANTERIOR a la ruta que sea un enlace o union (no cuenta la propia ruta
    // ni los puntos de analisis de OneDrive). Borrar a traves de ella tocaria archivos de otro sitio.
    public static string AncestroEnlace(string ruta) {
        try {
            for (var p = Path.GetDirectoryName(ruta.TrimEnd('\\')); !string.IsNullOrEmpty(p); p = Path.GetDirectoryName(p)) {
                if (Path.GetPathRoot(p).TrimEnd('\\').Equals(p.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase)) break;
                var d = new DirectoryInfo(p);
                if (d.Exists && (d.Attributes & FileAttributes.ReparsePoint) != 0
                    && p.IndexOf("\\OneDrive", StringComparison.OrdinalIgnoreCase) < 0) return p;
            }
        } catch { }
        return null;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct Operacion {
        public IntPtr ventana; public uint funcion; public IntPtr origen; public IntPtr destino;
        public ushort opciones; public bool anulado; public IntPtr mapas; public string titulo;
    }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHFileOperation(ref Operacion op);

    // Papelera de Windows. Con WANTNUKEWARNING, si algo no cabe, Windows pregunta antes de borrarlo del todo.
    // Devuelve 0 si fue bien, -1 si se cancelo, o el codigo de error de Windows.
    public static int Reciclar(string ruta, IntPtr ventana) {
        var op = new Operacion();
        op.ventana = ventana;              // para que sus preguntas salgan delante
        op.funcion = 3;                    // FO_DELETE
        op.opciones = 0x40 | 0x4000;       // ALLOWUNDO | WANTNUKEWARNING
        op.origen = Marshal.StringToHGlobalUni(ruta + "\0");
        try { int codigo = SHFileOperation(ref op); return op.anulado ? -1 : codigo; }
        finally { Marshal.FreeHGlobal(op.origen); }
    }
}
'@

function Initialize-Disco {
    if (-not ('OpcDisco' -as [type])) { Add-Type -TypeDefinition $script:CodigoDisco -Language CSharp }
}

# Hilos para recorrer una unidad: solo se paraleliza en SSD/NVMe; en cualquier otro caso, uno.
function Get-HilosDisco([string]$Ruta) {
    try {
        $tipo = (Get-Partition -DriveLetter $Ruta.Substring(0, 1) -ErrorAction Stop | Get-Disk | Get-PhysicalDisk -ErrorAction Stop | Select-Object -First 1).MediaType
        if ("$tipo" -eq 'SSD') { return [math]::Max(1, [math]::Min(8, [Environment]::ProcessorCount)) }
    } catch { }
    1
}

function Invoke-AnalisisDisco([string]$Ruta) {
    Initialize-Disco
    [OpcDisco]::Hilos = Get-HilosDisco $Ruta
    [OpcDisco]::Analizar($Ruta)
}

# ---------------------------------------------------------------- Protecciones

# Devuelve por que no se puede borrar una ruta, o $null si se puede.
function Get-MotivoProteccion([string]$Ruta) {
    # Solo rutas absolutas de una unidad local, sin comodines ni flujos alternativos (archivo:flujo).
    if ($Ruta -notmatch '^[A-Za-z]:\\' -or $Ruta -match '[*?<>|"]' -or $Ruta.Substring(2) -match ':') { return 'Ruta no válida' }
    $r = [IO.Path]::GetFullPath($Ruta).TrimEnd('\')
    $raiz = [IO.Path]::GetPathRoot("$r\").TrimEnd('\')
    # Una carpeta intermedia que sea un enlace llevaria el borrado fuera de lo que se ve.
    Initialize-Disco
    $enlace = [OpcDisco]::AncestroEnlace($r)
    if ($enlace) { return "La ruta pasa por un enlace o unión ($enlace): no se toca" }
    $dentro ={ param($base) $base -and ($r -eq $base.TrimEnd('\') -or $r.StartsWith($base.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) }
    $contiene = { param($otra) $otra -eq $r -or $otra.StartsWith($r + '\', [StringComparison]::OrdinalIgnoreCase) }

    if ($r -eq $raiz) { return 'Es un disco completo' }
    if ((& $dentro $env:windir)) { return 'Es de Windows' }
    foreach ($p in $env:ProgramFiles, ${env:ProgramFiles(x86)}) {
        if (& $dentro $p) { return 'Programa o juego instalado: quítalo desde Desinstalar o su lanzador' }
    }
    if (& $dentro $env:ProgramData) { return 'Datos de programas instalados' }
    foreach ($j in "$raiz\Riot Games", "$raiz\XboxGames") { if (& $dentro $j) { return 'Juego instalado: quítalo desde su lanzador' } }
    foreach ($s in 'Recovery', 'System Volume Information', '$Recycle.Bin', 'Boot', 'EFI', '$WinREAgent') {
        if (& $dentro "$raiz\$s") { return 'Es del sistema' }
    }
    # Lo mismo en cualquier otra unidad (otro Windows instalado, o programas en D:\Program Files).
    if ((& $dentro "$raiz\Windows") -and (Test-Path -LiteralPath "$raiz\Windows\System32")) { return 'Es de Windows' }
    foreach ($s in 'Program Files', 'Program Files (x86)') {
        if (& $dentro "$raiz\$s") { return 'Programa o juego instalado: quítalo desde Desinstalar o su lanzador' }
    }
    if (& $dentro "$raiz\ProgramData") { return 'Datos de programas instalados' }
    if ([IO.Path]::GetDirectoryName($r).TrimEnd('\') -eq $raiz -and -not [IO.Directory]::Exists($r) -and
        ($raiz -eq $env:SystemDrive -or (Split-Path $r -Leaf) -match '^(pagefile|swapfile|hiberfil)\.sys$')) { return 'Archivo del sistema en la raíz del disco' }

    # Otros usuarios y carpetas principales: se puede borrar su contenido, no la carpeta entera.
    $usuario = $env:USERPROFILE.TrimEnd('\')
    $usuarios = [IO.Path]::GetDirectoryName($usuario)
    if ((& $dentro $usuarios) -and -not (& $dentro $usuario) -and $r -ne $usuarios) { return 'Pertenece a otro usuario' }
    $principales = @($usuarios, $usuario, "$usuario\AppData", $env:APPDATA, $env:LOCALAPPDATA, "$usuario\AppData\LocalLow",
        "$usuario\Downloads", "$usuario\Videos", "$usuario\Pictures", "$usuario\Documents", "$usuario\Desktop", "$usuario\Music",
        $env:OneDrive, "$env:OneDrive\Escritorio", "$env:OneDrive\Documentos", "$env:OneDrive\Imágenes",
        [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments'), [Environment]::GetFolderPath('MyPictures'))
    foreach ($p in $principales) { if ($p -and $p.TrimEnd('\') -eq $r) { return 'Carpeta principal: entra y elige lo de dentro' } }
    if (& $contiene $script:Raiz) { return 'Contiene OptimizaPC' }
    foreach ($s in "$env:LOCALAPPDATA\Microsoft", "$env:APPDATA\Microsoft", "$env:LOCALAPPDATA\Packages") {
        if (& $dentro $s) { return 'Datos que usa Windows' }
    }
    # Imagenes de Windows montadas o copiadas en la raiz (por ejemplo C:\Mount\Windows).
    $partes = $r.Substring($raiz.Length).TrimStart('\').Split('\')
    if ($partes[0] -and (Test-Path -LiteralPath "$raiz\$($partes[0])\Windows\System32")) { return 'Contiene una instalación de Windows' }
    $null
}

function Test-EnOneDrive([string]$Ruta) { $Ruta -match '\\OneDrive[^\\]*(\\|$)' }

# ---------------------------------------------------------------- Juegos y programas

# Carpetas donde los lanzadores instalan juegos, en todas las unidades del equipo.
function Get-Bibliotecas {
    $lista = New-Object System.Collections.Generic.List[string]
    foreach ($pf in $env:ProgramFiles, ${env:ProgramFiles(x86)}) {
        if (-not $pf) { continue }  # Windows de 32 bits no tiene la segunda
        foreach ($s in 'EA Games', 'Epic Games\Games', 'Grinding Gear Games', 'Steam\steamapps\common', 'Ubisoft\Ubisoft Game Launcher\games') { $lista.Add("$pf\$s") }
    }
    if ($env:ProgramFiles) { $lista.Add("$env:ProgramFiles\Epic Games") }
    foreach ($u in [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) {
        $l = $u.Name.TrimEnd('\')
        foreach ($s in 'Riot Games', 'SteamLibrary\steamapps\common', 'EA Games') { $lista.Add("$l\$s") }
        if ($l -ne $env:SystemDrive) { $lista.Add("$l\Epic Games") }
    }
    # Bibliotecas de Steam puestas en carpetas propias.
    $vdf = "${env:ProgramFiles(x86)}\Steam\steamapps\libraryfolders.vdf"
    if (Test-Path -LiteralPath $vdf) {
        foreach ($m in [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"')) {
            $lista.Add($m.Groups[1].Value.Replace('\\', '\').TrimEnd('\') + '\steamapps\common')
        }
    }
    $lista | Select-Object -Unique
}

# Carpetas steamapps de todas las bibliotecas de Steam encontradas (las que existen).
function Get-SteamApps {
    $r = New-Object System.Collections.Generic.List[string]
    foreach ($c in Get-Bibliotecas) {
        if ($c -match '\\steamapps\\common$') {
            $s = Split-Path $c -Parent
            if ([IO.Directory]::Exists($s) -and -not $r.Contains($s)) { $r.Add($s) }
        }
    }
    $r.ToArray()
}

# Carpetas de steamapps\common que ningun appmanifest_*.acf reclama (juego desinstalado a medias o copiado a mano).
# La comunidad advierte que una carpeta sin manifiesto puede ser un juego que se quiere re-vincular, asi que
# solo se ofrece como "Dudosa" y nunca viene marcada. Si la biblioteca no tiene ningun manifiesto legible no se
# ofrece nada: no se puede distinguir "sin manifiesto" de "no se pudo leer".
function Get-SteamSinManifiesto([string[]]$SteamApps, [int]$Dias = 30) {
    $ahora = Get-Date
    foreach ($s in $SteamApps) {
        $manif = @(Get-ChildItem -LiteralPath $s -Filter 'appmanifest_*.acf' -File -ErrorAction SilentlyContinue)
        if ($manif.Count -eq 0) { continue }
        $usadas = New-Object System.Collections.Generic.HashSet[string] ([StringComparer]::OrdinalIgnoreCase)
        $ilegible = $false
        foreach ($m in $manif) {
            try {
                $t = [IO.File]::ReadAllText($m.FullName)
                $x = [regex]::Match($t, '"installdir"\s+"([^"]+)"')
                if ($x.Success) { [void]$usadas.Add($x.Groups[1].Value.Replace('\\', '\')) } else { $ilegible = $true }
            } catch { $ilegible = $true }
        }
        if ($ilegible) { continue }   # un manifiesto que no se entiende podria reclamar cualquier carpeta
        $comun = "$s\common"
        if (-not [IO.Directory]::Exists($comun)) { continue }
        foreach ($d in Get-ChildItem -LiteralPath $comun -Directory -Force -ErrorAction SilentlyContinue) {
            if ($d.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($usadas.Contains($d.Name)) { continue }
            if (($ahora - $d.LastWriteTime).TotalDays -lt $Dias) { continue }   # puede estar descargandose
            $d
        }
    }
}

# Epic Games: cada juego instalado tiene un .item (JSON) con InstallLocation en la carpeta de manifiestos del lanzador.
# Mismas cautelas que con Steam: solo Dudosa, nada si no hay manifiestos o alguno no se entiende.
function Get-EpicSinManifiesto([string[]]$Bibliotecas, [string]$CarpetaManifiestos, [int]$Dias = 30) {
    if (-not [IO.Directory]::Exists($CarpetaManifiestos)) { return }
    $items = @(Get-ChildItem -LiteralPath $CarpetaManifiestos -Filter *.item -File -ErrorAction SilentlyContinue)
    if ($items.Count -eq 0) { return }
    $usadas = New-Object System.Collections.Generic.HashSet[string] ([StringComparer]::OrdinalIgnoreCase)
    foreach ($i in $items) {
        try {
            $j = [IO.File]::ReadAllText($i.FullName) | ConvertFrom-Json -ErrorAction Stop
            if (-not $j.InstallLocation) { return }
            [void]$usadas.Add(([string]$j.InstallLocation).TrimEnd('\', '/').Replace('/', '\'))
        } catch { return }   # un manifiesto ilegible podria reclamar cualquier carpeta
    }
    $ahora = Get-Date
    foreach ($b in $Bibliotecas) {
        if (-not [IO.Directory]::Exists($b)) { continue }
        foreach ($d in Get-ChildItem -LiteralPath $b -Directory -Force -ErrorAction SilentlyContinue) {
            if ($d.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($d.Name -match '^(Launcher|DirectXRedist|EpicOnlineServices|\.egstore|Directx)$') { continue }
            if ($usadas.Contains($d.FullName.TrimEnd('\'))) { continue }
            if (($ahora - $d.LastWriteTime).TotalDays -lt $Dias) { continue }
            $d
        }
    }
}

# Riot Games: cada producto tiene Metadata\<producto>\<producto>.product_settings.yaml con product_install_full_path
# (verificado en este equipo; no es documentacion oficial). La ruta puede ser mas profunda que la carpeta del juego
# (p. ej. "Riot Games/VALORANT/live"), asi que una carpeta esta reclamada si alguna ruta de instalacion es ella o esta dentro.
function Get-RiotSinManifiesto([string[]]$Bibliotecas, [string]$CarpetaMetadata, [int]$Dias = 30) {
    if (-not [IO.Directory]::Exists($CarpetaMetadata)) { return }
    $yamls = @(Get-ChildItem -LiteralPath $CarpetaMetadata -Recurse -Filter '*.product_settings.yaml' -File -ErrorAction SilentlyContinue)
    if ($yamls.Count -eq 0) { return }
    $rutas = New-Object System.Collections.Generic.List[string]
    foreach ($y in $yamls) {
        try {
            $m = [regex]::Match([IO.File]::ReadAllText($y.FullName), 'product_install_full_path:\s*"([^"]+)"')
            if (-not $m.Success) { return }   # un producto sin ruta legible podria reclamar cualquier carpeta
            $rutas.Add($m.Groups[1].Value.Replace('/', '\').TrimEnd('\'))
        } catch { return }
    }
    $ahora = Get-Date
    foreach ($b in $Bibliotecas) {
        if (-not [IO.Directory]::Exists($b)) { continue }
        foreach ($d in Get-ChildItem -LiteralPath $b -Directory -Force -ErrorAction SilentlyContinue) {
            if ($d.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($d.Name -match '^Riot Client') { continue }   # el propio lanzador (y sus copias .old) no es un juego
            $p = $d.FullName.TrimEnd('\')
            if (@($rutas | Where-Object { $_ -eq $p -or $_.StartsWith("$p\", [StringComparison]::OrdinalIgnoreCase) -or $p.StartsWith("$_\", [StringComparison]::OrdinalIgnoreCase) }).Count) { continue }
            if (($ahora - $d.LastWriteTime).TotalDays -lt $Dias) { continue }
            $d
        }
    }
}

# Nombres de juegos que los lanzadores SI tienen instalados (Steam: name/installdir; Epic: DisplayName; Xbox: carpetas).
# Sirven para no ofrecer como sobrante los datos de un juego que esta instalado por una tienda sin desinstalador clasico.
function Get-NombresJuegosInstalados([string[]]$SteamApps, [string]$EpicManifiestos, [string[]]$XboxCarpetas) {
    foreach ($s in $SteamApps) {
        foreach ($m in Get-ChildItem -LiteralPath $s -Filter 'appmanifest_*.acf' -File -ErrorAction SilentlyContinue) {
            try {
                $t = [IO.File]::ReadAllText($m.FullName)
                foreach ($c in '"name"\s+"([^"]+)"', '"installdir"\s+"([^"]+)"') { $x = [regex]::Match($t, $c); if ($x.Success) { $x.Groups[1].Value } }
            } catch { }
        }
    }
    if ($EpicManifiestos -and [IO.Directory]::Exists($EpicManifiestos)) {
        foreach ($i in Get-ChildItem -LiteralPath $EpicManifiestos -Filter *.item -File -ErrorAction SilentlyContinue) {
            try {
                $j = [IO.File]::ReadAllText($i.FullName) | ConvertFrom-Json -ErrorAction Stop
                if ($j.DisplayName) { [string]$j.DisplayName }
                if ($j.InstallLocation) { Split-Path ([string]$j.InstallLocation) -Leaf }
            } catch { }
        }
    }
    foreach ($x in $XboxCarpetas) {
        if ([IO.Directory]::Exists($x)) { foreach ($d in Get-ChildItem -LiteralPath $x -Directory -ErrorAction SilentlyContinue) { $d.Name } }
    }
}

function Find-Programa([string]$Carpeta, $Programas) {
    $porRuta = @($Programas | Where-Object { $_.Carpeta -and
        ($_.Carpeta -eq $Carpeta -or $_.Carpeta.StartsWith("$Carpeta\", [StringComparison]::OrdinalIgnoreCase)) })
    if ($porRuta.Count -eq 1) { return $porRuta[0] }
    if ($porRuta.Count -gt 1) { return $null }  # varios programas en la misma carpeta: no adivinar
    $nombre = Split-Path $Carpeta -Leaf
    $porNombre = @($Programas | Where-Object { $_.Nombre.Trim() -eq $nombre })
    if ($porNombre.Count -eq 1) { return $porNombre[0] }
}

# Decide que se puede hacer con una ruta:
#   Libre = borrar    Programa = desinstalar    Juego = borrar su carpeta (no tiene desinstalador)
#   Contenedor = solo se entra    Oculto = afecta a Windows, no se muestra
function Get-Clase([string]$Ruta, [bool]$EsCarpeta, $Programas) {
    $r = [IO.Path]::GetFullPath($Ruta).TrimEnd('\')
    $bajo = { param($base) $r.StartsWith("$base\", [StringComparison]::OrdinalIgnoreCase) }
    # $ruta es igual a $base o esta dentro.
    $bajo2 = { param($ruta, $base) $ruta -eq $base -or $ruta.StartsWith("$base\", [StringComparison]::OrdinalIgnoreCase) }
    $clase = { param($estado, $unidad, $programa) [pscustomobject]@{ Estado = $estado; Unidad = $unidad; Programa = $programa } }

    foreach ($b in Get-Bibliotecas) {
        if (& $bajo $b) {
            $unidad = "$b\" + $r.Substring($b.Length + 1).Split('\')[0]
            if (-not [IO.Directory]::Exists($unidad)) { return & $clase 'Oculto' }
            $p = Find-Programa $unidad $Programas
            if ($p) { return & $clase 'Programa' $unidad $p }
            return & $clase 'Juego' $unidad
        }
        if ($EsCarpeta -and [IO.Directory]::Exists($b) -and ($r -eq $b -or $b.StartsWith("$r\", [StringComparison]::OrdinalIgnoreCase))) {
            return & $clase 'Contenedor'
        }
    }
    foreach ($pf in @($env:ProgramFiles, ${env:ProgramFiles(x86)} | Where-Object { $_ })) {
        if ($r -eq $pf) { return & $clase 'Contenedor' }
        if (& $bajo $pf) {
            $nombre = $r.Substring($pf.Length + 1).Split('\')[0]
            $unidad = "$pf\$nombre"
            if ($nombre -match '^(Common Files|Microsoft.*|Windows.*|Internet Explorer|AMD|NVIDIA.*|Intel|Realtek|ModifiableWindowsApps|Reference Assemblies|MSBuild|dotnet|Uninstall Information|Riot Vanguard)$') { return & $clase 'Oculto' }
            if (-not [IO.Directory]::Exists($unidad)) { return & $clase 'Oculto' }
            # La unidad es la carpeta exacta donde se instalo el programa, no la del fabricante.
            $propios = @($Programas | Where-Object { $_.Carpeta -and (& $bajo2 $_.Carpeta $unidad) -and
                ($r -eq $_.Carpeta -or (& $bajo $_.Carpeta)) } | Sort-Object { $_.Carpeta.Length })
            if ($propios) {
                $carpeta = $propios[0].Carpeta
                $mismos = @($propios | Where-Object { $_.Carpeta -eq $carpeta })
                if ($mismos.Count -gt 1) {
                    # Varios en la misma carpeta (programa y complemento): solo vale el que se llama como ella.
                    $clave = (Split-Path $carpeta -Leaf) -replace '[^\p{L}\p{N}]', ''
                    $mismos = @($mismos | Where-Object { ($_.Nombre -replace '[^\p{L}\p{N}]', '') -like "$clave*" })
                }
                if ($mismos.Count -eq 1) { return & $clase 'Programa' $carpeta $mismos[0] }
                return & $clase 'Oculto'
            }
            if ($EsCarpeta -and @($Programas | Where-Object { $_.Carpeta -and (& $bajo2 $_.Carpeta $r) -and $_.Carpeta -ne $r })) { return & $clase 'Contenedor' }
            $p = Find-Programa $unidad $Programas
            if ($p -and (-not $p.Carpeta -or $p.Carpeta -eq $unidad)) { return & $clase 'Programa' $unidad $p }
            return & $clase 'Oculto'
        }
    }
    $motivo = Get-MotivoProteccion $r
    if (-not $motivo) { return & $clase 'Libre' }
    if ($EsCarpeta -and $motivo -match '^(Carpeta principal|Contiene OptimizaPC|Es un disco)') { return & $clase 'Contenedor' }
    & $clase 'Oculto'
}

function Get-Consejo([string]$Ruta, [bool]$EsCarpeta) {
    if (Test-EnOneDrive $Ruta) { return 'OneDrive: si sincroniza, borrar aquí también borra en la nube' }
    $nombre = Split-Path $Ruta -Leaf
    $padre = Split-Path $Ruta -Parent
    if ($EsCarpeta -and $nombre -eq 'target' -and (Test-Path -LiteralPath "$padre\Cargo.toml")) { return 'Compilación: se vuelve a generar al compilar' }
    if ($EsCarpeta -and $nombre -eq 'node_modules' -and (Test-Path -LiteralPath "$padre\package.json")) { return 'Dependencias: se reinstalan con npm' }
    if ($Ruta -match '\\\.gradle\\caches$|\\npm-cache$|\\\.uv-cache$') { return 'Caché de desarrollo: se vuelve a descargar' }
    if ($Ruta -match '\\Lightroom CC\\Data\\TemporaryEdits') { return 'Lightroom: confirma antes que esas ediciones estén guardadas' }
    if ($Ruta -match '\\AppData\\') { return 'Datos de un programa: no borres si no sabes qué es' }
    if (-not $EsCarpeta -and $nombre -match '\.(mkv|mp4|avi|mov|360|wmv)$') { return 'Video: borra si ya no lo quieres' }
    if (-not $EsCarpeta -and $nombre -match '\.(zip|rar|7z|iso|exe|msi)$') { return 'Instalador o comprimido: suele poder volver a descargarse' }
    if ($Ruta -match '\\Downloads\\') { return 'Descarga: borra si ya no la necesitas' }
    ''
}

# Identifica lo que el usuario vio en la lista. Se vuelve a calcular antes de borrar: si cambio
# (otro archivo con el mismo nombre, un enlace en su lugar, contenido modificado) no se toca.
function Get-Huella([string]$Ruta) {
    $i = Get-Item -LiteralPath $Ruta -Force -ErrorAction SilentlyContinue
    if (-not $i) { return $null }
    $enlace = [bool]($i.Attributes -band [IO.FileAttributes]::ReparsePoint)
    if ($i.PSIsContainer) { "D|$($i.CreationTimeUtc.Ticks)|$enlace" }
    else { "F|$($i.CreationTimeUtc.Ticks)|$($i.Length)|$($i.LastWriteTimeUtc.Ticks)|$enlace" }
}

# Devuelve la fila a mostrar, o nada si la ruta afecta a Windows.
function New-Elemento([string]$Ruta, [double]$Bytes, [bool]$EsCarpeta, [string]$Nombre, $Programas) {
    $c = Get-Clase $Ruta $EsCarpeta $Programas
    if ($c.Estado -eq 'Oculto') { return }
    $tipo = if ($EsCarpeta) { 'Carpeta' } else { 'Archivo' }
    $accion = 'Borrar'; $borrable = $true
    switch ($c.Estado) {
        'Libre' { $consejo = Get-Consejo $Ruta $EsCarpeta }
        'Contenedor' { $consejo = 'Doble clic para entrar y elegir lo de dentro'; $borrable = $false }
        default {
            # Un archivo de un juego se muestra como el juego completo.
            $Ruta = $c.Unidad; $Bytes = [OpcDisco]::Tamano($Ruta)
            if ($c.Estado -eq 'Programa') {
                $tipo = 'Programa'; $accion = 'Desinstalar'; $Nombre = $c.Programa.Nombre
                $consejo = 'Se quita con su desinstalador oficial'
            } else {
                $tipo = 'Juego'; $Nombre = Split-Path $Ruta -Leaf
                $consejo = 'Sin desinstalador registrado: se borra su carpeta. El lanzador puede seguir mostrándolo'
            }
        }
    }
    if (-not $Nombre) { $Nombre = Split-Path $Ruta -Leaf }
    [pscustomobject]@{ Sel = $false; Nombre = $Nombre; Tipo = $tipo; Bytes = $Bytes
        Tamano = $(if ($Bytes -lt 0) { '?' } else { Format-Tamano $Bytes }); Consejo = $consejo
        Borrable = $borrable; Accion = $accion; Programa = $c.Programa; Ruta = $Ruta; Huella = $(if ($borrable) { Get-Huella $Ruta }) }
}

# ---------------------------------------------------------------- Vistas

function Get-ContenidoCarpeta([string]$Ruta) {
    Initialize-Disco
    $programas = @(Get-ProgramasClasicos)
    $dir = New-Object IO.DirectoryInfo $Ruta
    try { $hijos = $dir.GetFileSystemInfos() } catch { throw "No se puede abrir $Ruta (prueba como administrador)." }
    $lista = foreach ($h in $hijos) {
        if ($h -is [IO.DirectoryInfo]) {
            if (-not [OpcDisco]::Seguir($h)) { continue }
            New-Elemento $h.FullName ([OpcDisco]::Tamano($h.FullName)) $true $h.Name $programas
        } else {
            $bytes = if ([OpcDisco]::SoloNube($h.Attributes)) { 0 } else { $h.Length }
            if ($bytes -ge 1MB) { New-Elemento $h.FullName $bytes $false $h.Name $programas }
        }
    }
    @($lista | Sort-Object Bytes -Descending | Select-Object -First 400)
}

function Get-ArchivosGrandes {
    Initialize-Disco
    $programas = @(Get-ProgramasClasicos)
    $vistas = @{}
    $lista = foreach ($f in [OpcDisco]::ArchivosGrandes() | Select-Object -First 600) {
        $e = New-Elemento $f.Key $f.Value $false '' $programas
        if ($e -and -not $vistas[$e.Ruta]) { $vistas[$e.Ruta] = $true; $e }
    }
    @($lista | Sort-Object Bytes -Descending | Select-Object -First 300)
}

# Lo que normalmente explica un disco lleno, de mayor a menor. Nada viene marcado.
function Get-Sugerencias {
    Initialize-Disco
    $programas = @(Get-ProgramasClasicos)
    $lista = New-Object System.Collections.Generic.List[object]
    $vistas = @{}
    $agregar = { param($ruta, $bytes, $esCarpeta, $nombre)
        $e = New-Elemento $ruta $bytes $esCarpeta $nombre $programas
        if ($e -and $e.Borrable -and -not $vistas[$e.Ruta]) { $vistas[$e.Ruta] = $true; $lista.Add($e) } }
    $carpeta = { param($ruta, $minimo, $nombre)
        $t = [OpcDisco]::Tamano($ruta); if ($t -ge $minimo) { & $agregar $ruta $t $true $nombre } }
    $u = $env:USERPROFILE

    foreach ($p in [OpcDisco]::Buscar('target', 500MB)) {
        if (Test-Path -LiteralPath "$(Split-Path $p)\Cargo.toml") { & $agregar $p ([OpcDisco]::Tamano($p)) $true "target de $(Split-Path (Split-Path $p) -Leaf)" }
    }
    foreach ($p in [OpcDisco]::Buscar('node_modules', 500MB)) {
        if ($p -notmatch 'node_modules.*node_modules' -and $p -notmatch '\\AppData\\|\\Program Files') {
            & $agregar $p ([OpcDisco]::Tamano($p)) $true "node_modules de $(Split-Path (Split-Path $p) -Leaf)" }
    }
    & $carpeta "$u\.gradle\caches" 1GB 'Caché de Gradle'
    & $carpeta "$env:LOCALAPPDATA\npm-cache" 1GB 'Caché de npm'
    & $carpeta "$env:LOCALAPPDATA\Adobe\Lightroom CC\Data\TemporaryEdits" 1GB 'Ediciones temporales de Lightroom'

    foreach ($f in [OpcDisco]::ArchivosGrandes()) {
        $enSistema = [OpcDisco]::Raiz.StartsWith($env:SystemDrive, [StringComparison]::OrdinalIgnoreCase)
        if ($f.Value -ge 1GB -and (-not $enSistema -or $f.Key.StartsWith("$u\", [StringComparison]::OrdinalIgnoreCase)) -and
            $f.Key -notmatch '\\AppData\\|\\\.android\\') { & $agregar $f.Key $f.Value $false }
    }

    # Juegos y programas grandes.
    $raices = @(@(Get-Bibliotecas) + $env:ProgramFiles + ${env:ProgramFiles(x86)} | Where-Object {
        $_ -and $_.StartsWith([OpcDisco]::Raiz.Substring(0, 2), [StringComparison]::OrdinalIgnoreCase) })
    foreach ($r in $raices) {
        Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue | ForEach-Object { & $carpeta $_.FullName 1GB '' }
    }
    @($lista.ToArray() | Sort-Object Bytes -Descending)
}

# Carpetas vacias y datos de programas que ya no estan instalados. Nada viene marcado.
# Los sobrantes son una suposicion (ningun programa instalado se llama parecido): por eso van a la papelera.
function Get-Sobrantes {
    param($Programas = $null, [string[]]$Raices = @("$env:LOCALAPPDATA", "$env:APPDATA", "$env:USERPROFILE\AppData\LocalLow"),
        [int]$DiasVacias = 2, [int]$DiasSobrantes = 30, [string[]]$SteamApps = $null, [string[]]$EpicBibliotecas = $null, [string]$EpicManifiestos = '', [string[]]$RiotBibliotecas = $null, [string]$RiotMetadata = '', [string[]]$ExcluirSistema = $null, [string]$ExcluirVacias = '\\AppData\\|\\\.git(\\|$)|\\node_modules(\\|$)|\\target(\\|$)|\\build(\\|$)|\\\.[^\\]+(\\|$)|\\__pycache__|\\site-packages|\\msys64(\\|$)|\\flutter(\\|$)|\\\.?pgdata|\\OneDrive|\\steamapps|\\Epic Games')
    Initialize-Disco
    if ($null -eq $Programas) { $Programas = @(Get-ProgramasClasicos) }
    $limpia = { param($t) ($t -replace '[^\p{L}\p{N}]', '').ToLowerInvariant() }
    $lista = New-Object System.Collections.Generic.List[object]
    $vistas = @{}
    $esProyecto = @{}
    $ahora = Get-Date

    # 1) Carpetas sin ningun archivo
    $raizSistema = $env:SystemDrive
    $sistema = if ($null -ne $ExcluirSistema) { $ExcluirSistema } else {
        @($env:windir, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, "$raizSistema\`$Recycle.Bin",
          "$raizSistema\System Volume Information", "$raizSistema\Recovery", $env:APPDATA, $env:LOCALAPPDATA) | Where-Object { $_ } }
    foreach ($v in [OpcDisco]::Vacias([string[]]@($sistema))) {
        if ($v -match $ExcluirVacias -or $vistas[$v]) { continue }
        if ([IO.Path]::GetDirectoryName($v) -eq "$raizSistema\" -or [IO.Path]::GetDirectoryName($v) -eq $raizSistema) {
            if ((Split-Path $v -Leaf) -match '^(PerfLogs|inetpub|Intel|Config\.Msi|MSOCache|OneDriveTemp|Windows\.old|Documents and Settings)$') { continue }
        }
        if ((Split-Path $v -Leaf) -match '^\$') { continue }
        # Estructura que un programa o proyecto suele esperar encontrar: no se ofrece aunque este vacia.
        if ((Split-Path $v -Leaf) -match '^(tmp|temp|data|logs?|cache|backup|migrations|media|renders?|output|assets|tests?|unit|lib|bin|plugins?|modules?|public|storage|uploads|docs?|src|config|resources?|specs?|examples?|incremental)$|^[#.]') { continue }
        $info = Get-Item -LiteralPath $v -Force -ErrorAction SilentlyContinue
        if (-not $info -or ($ahora - $info.LastWriteTime).TotalDays -lt $DiasVacias) { continue }
        $enProyecto = $false
        for ($a = Split-Path $v -Parent; $a; $a = Split-Path $a -Parent) {
            if (-not $esProyecto.ContainsKey($a)) {   # cada carpeta se mira una sola vez
                $es = $false
                foreach ($m in 'package.json', 'Cargo.toml', 'composer.json', 'pubspec.yaml', 'go.mod', 'pom.xml', 'build.gradle', 'project.godot', 'requirements.txt', 'pyproject.toml', 'Makefile', 'CMakeLists.txt', '.git') {
                    if ([IO.File]::Exists("$a\$m") -or [IO.Directory]::Exists("$a\$m")) { $es = $true; break }
                }
                $esProyecto[$a] = $es
            }
            if ($esProyecto[$a]) { $enProyecto = $true; break }
            if ($a -eq $env:USERPROFILE) { break }
        }
        if ($enProyecto) { continue }
        if ($lista.Count -ge 400) { break }
        $e = New-Elemento $v 0 $true '' $Programas
        if ($e -and $e.Borrable -and $e.Tipo -eq 'Carpeta') {
            $e.Consejo = 'Carpeta vacía (sin ningún archivo): se puede borrar sin perder nada'
            $vistas[$v] = $true; $lista.Add($e)
        }
    }
    $vacias = @($lista.ToArray() | Sort-Object Ruta | Select-Object -First 400)

    # 2) Datos de programas que ya no estan: ningun programa instalado, en ejecucion o del menu Inicio se parece
    $claves = New-Object System.Collections.Generic.HashSet[string]
    foreach ($p in $Programas) { foreach ($t in $p.Nombre, $p.Editor, $(if ($p.Carpeta) { Split-Path $p.Carpeta -Leaf })) { $k = & $limpia $t; if ($k.Length -ge 3) { [void]$claves.Add($k) } } }
    foreach ($p in Get-Process -ErrorAction SilentlyContinue) { $k = & $limpia $p.ProcessName; if ($k.Length -ge 3) { [void]$claves.Add($k) } }
    foreach ($m in "$env:ProgramData\Microsoft\Windows\Start Menu\Programs", "$env:APPDATA\Microsoft\Windows\Start Menu\Programs") {
        Get-ChildItem -LiteralPath $m -Recurse -Filter *.lnk -ErrorAction SilentlyContinue | ForEach-Object { $k = & $limpia $_.BaseName; if ($k.Length -ge 3) { [void]$claves.Add($k) } }
    }
    try { foreach ($a in Get-AppxPackage -ErrorAction Stop) { $k = & $limpia ($a.Name -replace '^.*\.', ''); if ($k.Length -ge 4) { [void]$claves.Add($k) } } } catch { }
    if ($null -eq $SteamApps) { $SteamApps = @(Get-SteamApps) }
    $epicM = if ($EpicManifiestos) { $EpicManifiestos } else { "$env:ProgramData\Epic\EpicGamesLauncher\Data\Manifests" }
    $xbox = @(foreach ($u in [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) { "$($u.Name)XboxGames" })
    foreach ($n in Get-NombresJuegosInstalados $SteamApps $epicM $xbox) { $k = & $limpia $n; if ($k.Length -ge 3) { [void]$claves.Add($k) } }
    $sistema = '^(Microsoft.*|Packages|Temp.*|Programs|D3DSCache|CrashDumps|ConnectedDevices|PlaceholderTileLogoFolder|VirtualStore|History|Comms|Publishers|Apps|Low|NVIDIA.*|Intel.*|AMD.*|Package Cache|Windows.*|pip|NuGet|nuget|OptimizaPC|Claude.*|Anthropic.*|SquirrelTemp|pnpm|npm|yarn|go-build|pypa|dotslash|BattlEye|EasyAntiCheat.*|ConnectedDevices.*|Downloaded Installations|Discovery|\.dart.*|\.cargo|\.rustup|\.nuget|\.gradle|\.m2|\.docker|node-gyp|electron.*|CrashRpt|CEF|Programs|.*[Cc]ache.*|.*[Tt]emp)$'
    $sobrantes = New-Object System.Collections.Generic.List[object]
    foreach ($raiz in $Raices) {
        if (-not (Test-Path -LiteralPath $raiz)) { continue }
        foreach ($c in Get-ChildItem -LiteralPath $raiz -Directory -Force -ErrorAction SilentlyContinue) {
            if ($c.Name -match $sistema -or ($c.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
            $dias = [int]($ahora - $c.LastWriteTime).TotalDays
            if ($dias -lt $DiasSobrantes) { continue }
            $bytes = [OpcDisco]::Tamano($c.FullName)
            if ($bytes -lt 100KB) { continue }   # -1 = fuera del disco analizado
            $n = (& $limpia $c.Name) -replace '(electron)?updater$', ''
            if ($n.Length -lt 3) { continue }
            $coincide = $false
            foreach ($k in $claves) { if ($k.Contains($n) -or ($k.Length -ge 4 -and $n.Contains($k))) { $coincide = $true; break } }
            if ($coincide) { continue }
            # Una carpeta con algun archivo cambiado hace poco esta en uso, aunque la carpeta en si no cambie.
            $p = [OpcDisco]::Perfil($c.FullName, $ahora.AddDays(-$DiasSobrantes))
            if ($p[0] -eq 1) { continue }
            # Puntaje explicable. Pesos adaptados de Bulk Crap Uninstaller (Apache-2.0, Klocman/BCUninstaller,
            # ConfidenceRecords.cs): ejecutables -4, muchos archivos -2, sin subcarpetas +2, directamente dentro de
            # una carpeta conocida -1. La antiguedad (+1/+2) es propia.
            $puntos = New-Object System.Collections.Generic.List[string]; $suma = -1
            $puntos.Add('dentro de AppData (-1)')
            if ($p[1] -eq 1) { $suma -= 4; $puntos.Add('contiene programas .exe (-4)') }
            # Propio (no esta en BCU): las partidas guardadas son datos personales, protegidos por defecto.
            if ($p[5] -eq 1) { $suma -= 5; $puntos.Add('contiene partidas guardadas (-5)') }
            if ($p[2] -gt 300) { $suma -= 2; $puntos.Add('muchos archivos (-2)') }
            if ($p[3] -eq 0) { $suma += 2; $puntos.Add('sin subcarpetas (+2)') }
            $edad = [int]($ahora - [DateTime]::new($p[4], 'Utc')).TotalDays
            if ($edad -ge 365) { $suma += 2; $puntos.Add("sin cambios hace $edad días (+2)") }
            elseif ($edad -ge 180) { $suma += 1; $puntos.Add("sin cambios hace $edad días (+1)") }
            else { $puntos.Add("sin cambios hace $edad días (0)") }
            $nivel = if ($suma -lt 0) { 'Mala' } elseif ($suma -lt 2) { 'Dudosa' } elseif ($suma -lt 5) { 'Buena' } else { 'Muy buena' }
            if ($nivel -eq 'Mala') { continue }   # la evidencia en contra pesa mas: no se ofrece
            $e = New-Elemento $c.FullName $bytes $true $c.Name $Programas
            if ($e -and $e.Borrable) {
                $e.Consejo = "Posible sobrante, confianza $nivel ($suma): ningún programa instalado, en ejecución o del menú Inicio se llama así. Evidencia: $($puntos -join '; '). Si dudas, envíalo a la papelera"
                $e | Add-Member -NotePropertyName Puntaje -NotePropertyValue $suma
                $sobrantes.Add($e)
            }
        }
    }
    # 3) Juegos de Steam sin manifiesto (siempre "Dudosa": puede ser un juego copiado a mano)
    if ($null -eq $SteamApps) { $SteamApps = @(Get-SteamApps) }
    foreach ($d in Get-SteamSinManifiesto $SteamApps $DiasSobrantes) {
        $bytes = [OpcDisco]::Tamano($d.FullName)
        if ($bytes -lt 0) { $bytes = 0 }
        $e = New-Elemento $d.FullName $bytes $true $d.Name $Programas
        if ($e -and $e.Borrable) {
            $e.Consejo = 'Posible sobrante, confianza Dudosa (0): carpeta de juego de Steam que ningún manifiesto (appmanifest) reclama. Puede ser un juego desinstalado a medias, o uno copiado a mano que quieras volver a vincular desde Steam. Si dudas, envíalo a la papelera'
            $e | Add-Member -NotePropertyName Puntaje -NotePropertyValue 0
            $sobrantes.Add($e)
        }
    }
    if ($null -eq $EpicBibliotecas) {
        $EpicBibliotecas = @(Get-Bibliotecas | Where-Object { $_ -match '\\Epic Games(\\Games)?$' })
    }
    $epicManif = if ($EpicManifiestos) { $EpicManifiestos } else { "$env:ProgramData\Epic\EpicGamesLauncher\Data\Manifests" }
    foreach ($d in Get-EpicSinManifiesto $EpicBibliotecas $epicManif $DiasSobrantes) {
        $bytes = [OpcDisco]::Tamano($d.FullName)
        if ($bytes -lt 0) { $bytes = 0 }
        $e = New-Elemento $d.FullName $bytes $true $d.Name $Programas
        if ($e -and $e.Borrable) {
            $e.Consejo = 'Posible sobrante, confianza Dudosa (0): carpeta de Epic Games que ningún manifiesto del lanzador reclama. Puede ser un juego desinstalado a medias o uno copiado a mano. Si dudas, envíalo a la papelera'
            $e | Add-Member -NotePropertyName Puntaje -NotePropertyValue 0
            $sobrantes.Add($e)
        }
    }
    if ($null -eq $RiotBibliotecas) { $RiotBibliotecas = @(Get-Bibliotecas | Where-Object { $_ -match '\\Riot Games$' }) }
    $riotM = if ($RiotMetadata) { $RiotMetadata } else { "$env:ProgramData\Riot Games\Metadata" }
    foreach ($d in Get-RiotSinManifiesto $RiotBibliotecas $riotM $DiasSobrantes) {
        $bytes = [OpcDisco]::Tamano($d.FullName)
        if ($bytes -lt 0) { $bytes = 0 }
        $e = New-Elemento $d.FullName $bytes $true $d.Name $Programas
        if ($e -and $e.Borrable) {
            $e.Consejo = 'Posible sobrante, confianza Dudosa (0): carpeta de Riot Games que ningún producto registrado del lanzador reclama. Puede ser un juego desinstalado a medias. Si dudas, envíalo a la papelera'
            $e | Add-Member -NotePropertyName Puntaje -NotePropertyValue 0
            $sobrantes.Add($e)
        }
    }
    @(@($sobrantes.ToArray() | Sort-Object @{ e = 'Puntaje'; Descending = $true }, @{ e = 'Bytes'; Descending = $true }) + $vacias)
}

# ---------------------------------------------------------------- Borrado

# Borra una carpeta sin entrar en enlaces ni uniones: del enlace se quita solo el enlace.
function Remove-Arbol([IO.DirectoryInfo]$Dir) {
    if ($Dir.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        # En OneDrive las carpetas normales tambien son puntos de analisis; solo los enlaces se quitan sin entrar.
        if (-not (Test-EnOneDrive $Dir.FullName) -or (Get-Item -LiteralPath $Dir.FullName -Force).LinkType) { $Dir.Delete(); return }
    }
    foreach ($h in $Dir.GetFileSystemInfos()) {
        try {
            if ($h -is [IO.DirectoryInfo]) { Remove-Arbol $h }
            else {
                if ($h.Attributes -band [IO.FileAttributes]::ReadOnly) { $h.Attributes = 'Normal' }
                $h.Delete()
            }
        } catch {}  # en uso o sin permiso: la carpeta queda y se avisa al final
    }
    $Dir.Attributes = 'Directory'
    $Dir.Delete()
}

function Remove-Elementos([string[]]$Rutas, [bool]$Definitivo, [IntPtr]$Ventana = [IntPtr]::Zero, $Huellas = $null) {
    Initialize-Disco
    $ok = 0; $bytes = 0.0; $avisos = @(); $borradas = @(); $programas = $null
    foreach ($r in $Rutas) {
        # Debe ser exactamente lo que se mostro y confirmo (si se paso la huella de la lista).
        if ($Huellas -and $Huellas.ContainsKey($r) -and $Huellas[$r] -and $Huellas[$r] -ne (Get-Huella $r)) {
            $avisos += "Cambió desde que lo revisaste, no se toca: $r"; continue
        }
        $motivo = Get-MotivoProteccion $r
        if ($motivo) {
            # Unica excepcion: la carpeta completa de un juego que no tiene desinstalador.
            if (-not $programas) { $programas = @(Get-ProgramasClasicos) }
            $c = Get-Clase $r $true $programas
            if (-not ($c.Estado -eq 'Juego' -and $c.Unidad -eq $r.TrimEnd('\'))) { $avisos += "Protegido, no se toca: $r ($motivo)"; continue }
        }
        if (-not (Test-Path -LiteralPath $r)) { continue }
        $item = Get-Item -LiteralPath $r -Force
        $antes = if ($item.PSIsContainer) { [math]::Max(0, [OpcDisco]::Tamano($item.FullName)) } else { $item.Length }
        try {
            if (-not $Definitivo) {
                $codigo = [OpcDisco]::Reciclar($item.FullName, $Ventana)
                if ($codigo -eq -1) { throw 'Se canceló el envío a la papelera' }
                if ($codigo -ne 0) { throw "Windows no pudo enviarlo a la papelera (código $codigo). Prueba con Eliminar / desinstalar" }
            }
            elseif ($item.PSIsContainer) { Remove-Arbol $item }
            else { if ($item.IsReadOnly) { $item.IsReadOnly = $false }; $item.Delete() }
        } catch { $avisos += "$r`n   $($_.Exception.GetBaseException().Message.TrimEnd('.'))." }
        if ((Test-Path -LiteralPath $r) -and -not ($avisos -like "$r*")) { $avisos += "$r`n   Sigue en el disco: puede haber archivos en uso o sin permiso." }
        if (-not (Test-Path -LiteralPath $r)) {
            $ok++; $bytes += $antes; $borradas += $r
            [OpcDisco]::Quitar($item.FullName, [long]$antes)
        }
    }
    [pscustomobject]@{ Borrados = $ok; Bytes = $bytes; Tamano = Format-Tamano $bytes; Rutas = $borradas; Avisos = $avisos }
}

function Update-Medidas([string[]]$Rutas) {
    Initialize-Disco
    foreach ($r in $Rutas) { [OpcDisco]::Remedir($r) }
}
