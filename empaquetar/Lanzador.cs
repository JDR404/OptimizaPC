// Lanzador de OptimizaPC: lleva los scripts dentro, los deja en la carpeta del usuario y los abre.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Text;
using System.Windows.Forms;

[assembly: AssemblyTitle("OptimizaPC")]
[assembly: AssemblyProduct("OptimizaPC")]
[assembly: AssemblyDescription("Limpiar, desinstalar y revisar el rendimiento de un PC con Windows")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

static class Lanzador {
    [STAThread]
    static int Main(string[] args) {
        try {
            // Con privilegios de administrador los scripts se ejecutan desde Archivos de programa, donde un
            // usuario normal no puede modificarlos. Sin privilegios, desde la carpeta del usuario.
            // (Si no, cualquier programa del usuario podria cambiar los scripts antes de aceptar el aviso UAC.)
            bool elevado = new System.Security.Principal.WindowsPrincipal(System.Security.Principal.WindowsIdentity.GetCurrent())
                .IsInRole(System.Security.Principal.WindowsBuiltInRole.Administrator);
            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            string destino = elevado
                ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"OptimizaPC\app")
                : Path.Combine(local, @"OptimizaPC\app");
            Extraer(destino);

            string powershell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            if (!File.Exists(powershell)) throw new FileNotFoundException("Este equipo no tiene Windows PowerShell.");

            var orden = new StringBuilder("-NoProfile -ExecutionPolicy Bypass -STA -File \"" + Path.Combine(destino, "OptimizaPC.ps1") + "\"");
            foreach (var a in args) orden.Append(" \"").Append(a.Replace("\"", "")).Append('"');

            var inicio = new ProcessStartInfo(powershell, orden.ToString());
            inicio.UseShellExecute = false;
            inicio.CreateNoWindow = true;
            inicio.WorkingDirectory = destino;
            // La app vuelve a pedir administrador abriendo este mismo .exe (no sus scripts) y guarda sus datos
            // siempre en la misma carpeta del usuario, con o sin privilegios.
            inicio.EnvironmentVariables["OPC_EXE"] = Application.ExecutablePath;
            inicio.EnvironmentVariables["OPC_DATOS"] = Path.Combine(local, @"OptimizaPC\datos");
            var proceso = Process.Start(inicio);
            // Con argumentos (pruebas) se espera y se devuelve el resultado.
            if (args.Length == 0) return 0;
            proceso.WaitForExit();
            return proceso.ExitCode;
        } catch (Exception e) {
            MessageBox.Show("OptimizaPC no pudo abrirse en este equipo.\n\n" + e.Message, "OptimizaPC",
                            MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    // Cada vez se comparan los archivos: asi un .exe nuevo actualiza los anteriores
    // y un archivo alterado vuelve a su version original. El historial (datos) no se toca.
    static void Extraer(string destino) {
        var propio = Assembly.GetExecutingAssembly();
        foreach (string nombre in propio.GetManifestResourceNames()) {
            byte[] contenido;
            using (var origen = propio.GetManifestResourceStream(nombre))
            using (var memoria = new MemoryStream()) { origen.CopyTo(memoria); contenido = memoria.ToArray(); }

            string ruta = Path.Combine(destino, nombre.Replace('/', '\\'));
            if (File.Exists(ruta) && Iguales(File.ReadAllBytes(ruta), contenido)) continue;
            Directory.CreateDirectory(Path.GetDirectoryName(ruta));
            File.WriteAllBytes(ruta, contenido);
        }
    }

    static bool Iguales(byte[] a, byte[] b) {
        if (a.Length != b.Length) return false;
        for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
        return true;
    }
}
