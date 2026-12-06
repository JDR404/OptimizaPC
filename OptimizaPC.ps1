param(
    [string]$Captura  # solo para pruebas: guarda una imagen de la ventana y sale
)

# Si algo falla al abrir, se muestra el motivo en vez de cerrarse en silencio.
trap {
    $detalle = "$($_.Exception.Message)`n`n$($_.InvocationInfo.PositionMessage)"
    $registro = Join-Path "$env:LOCALAPPDATA" 'OptimizaPC\errores.log'
    try {
        New-Item -ItemType Directory -Force (Split-Path $registro) | Out-Null
        "$(Get-Date -Format s)  Windows $([Environment]::OSVersion.Version)  PowerShell $($PSVersionTable.PSVersion)`r`n$detalle`r`n" | Add-Content $registro -Encoding UTF8
    } catch {}
    if ($script:Abierta) { continue }  # la ventana ya funciona: se anota y se sigue
    if (-not $Captura) {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show("OptimizaPC no pudo abrirse en este equipo.`n`n$detalle`n`nQueda anotado en $registro", 'OptimizaPC')
    } else { Write-Host $detalle }
    exit 1
}
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') { throw 'Este equipo tiene PowerShell restringido por una política de seguridad.' }

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

# Una sola ventana: si ya hay una, se le pide que salga al frente y esta termina.
function Enter-InstanciaUnica {
    try {
        $nueva = $false
        $script:Candado = New-Object Threading.Mutex($false, 'Local\OptimizaPC_abierto', [ref]$nueva)
        if ($nueva) {
            $script:Llamada = New-Object Threading.EventWaitHandle($false, 'AutoReset', 'Local\OptimizaPC_mostrar')
            return $true
        }
        $script:Candado.Dispose()
    } catch [UnauthorizedAccessException] {}  # la abierta es de administrador
    $false
}
function Exit-InstanciaUnica {
    if ($script:Llamada) { $script:Llamada.Dispose(); $script:Llamada = $null }
    if ($script:Candado) { $script:Candado.Dispose(); $script:Candado = $null }
}
if (-not $Captura -and -not (Enter-InstanciaUnica)) {
    try { [void][Threading.EventWaitHandle]::OpenExisting('Local\OptimizaPC_mostrar').Set() }
    catch { [void][Windows.MessageBox]::Show('OptimizaPC ya está abierto. Búscalo en la barra de tareas.', 'OptimizaPC') }
    exit 0
}

$modulo = Join-Path $PSScriptRoot 'modulos\Motor.psm1'
Import-Module $modulo -Force -DisableNameChecking
. (Join-Path $PSScriptRoot 'modulos\Dialogos.ps1')

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="OptimizaPC" Width="1100" Height="720" MinWidth="900" MinHeight="560"
        WindowStartupLocation="CenterScreen" Background="#F4F6F8" FontFamily="Segoe UI" FontSize="13">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Padding" Value="14,7"/>
      <Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="Background" Value="#FFFFFF"/>
      <Setter Property="BorderBrush" Value="#B8C2CC"/>
    </Style>
    <Style TargetType="DataGrid">
      <Setter Property="AutoGenerateColumns" Value="False"/>
      <Setter Property="CanUserAddRows" Value="False"/>
      <Setter Property="CanUserDeleteRows" Value="False"/>
      <Setter Property="HeadersVisibility" Value="Column"/>
      <Setter Property="GridLinesVisibility" Value="Horizontal"/>
      <Setter Property="HorizontalGridLinesBrush" Value="#E3E8ED"/>
      <Setter Property="Background" Value="#FFFFFF"/>
      <Setter Property="RowBackground" Value="#FFFFFF"/>
      <Setter Property="BorderBrush" Value="#D5DCE3"/>
      <Setter Property="RowHeight" Value="28"/>
    </Style>
    <Style TargetType="TabItem"><Setter Property="Padding" Value="16,8"/></Style>
    <Style x:Key="Titulo" TargetType="TextBlock">
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="0,10,0,6"/>
    </Style>
    <Style x:Key="Celda" TargetType="TextBlock">
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="Margin" Value="6,0"/>
    </Style>
    <DataTemplate x:Key="Marca">
      <CheckBox IsChecked="{Binding Sel, Mode=TwoWay, UpdateSourceTrigger=PropertyChanged}"
                HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </DataTemplate>
    <DataTemplate x:Key="MarcaDisco">
      <CheckBox IsChecked="{Binding Sel, Mode=TwoWay, UpdateSourceTrigger=PropertyChanged}" IsEnabled="{Binding Borrable}"
                HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </DataTemplate>
  </Window.Resources>
  <DockPanel Margin="14">
    <DockPanel DockPanel.Dock="Top" Margin="0,0,0,10">
      <Button x:Name="BtnAdmin" DockPanel.Dock="Right" Content="Reiniciar como administrador" Margin="0"/>
      <StackPanel>
        <TextBlock Text="OptimizaPC" FontSize="22" FontWeight="Bold" Foreground="#1B3A57"/>
        <TextBlock x:Name="TxtEquipo" Foreground="#5B6B7A"/>
      </StackPanel>
    </DockPanel>
    <DockPanel DockPanel.Dock="Bottom" Margin="0,10,0,0">
      <Button x:Name="BtnCancelar" DockPanel.Dock="Right" Content="Cancelar" Padding="10,2" Margin="8,0,0,0" Visibility="Collapsed"/>
      <ProgressBar x:Name="Barra" DockPanel.Dock="Right" Width="180" Height="8" Visibility="Hidden"/>
      <TextBlock x:Name="TxtEstado" Text="Listo." Foreground="#5B6B7A" TextTrimming="CharacterEllipsis"/>
    </DockPanel>
    <TabControl x:Name="Pestanas">

      <TabItem Header="Rendimiento">
        <Grid Margin="10">
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/>
          </Grid.RowDefinitions>
          <StackPanel Orientation="Horizontal">
            <Button x:Name="BtnDiag" Content="Analizar equipo"/>
            <Button x:Name="BtnBench" Content="Medir rendimiento (15 s aprox.)"/>
          </StackPanel>
          <TextBlock x:Name="TxtResumen" Grid.Row="1" Margin="0,10,0,0" TextWrapping="Wrap" LineHeight="20"/>
          <Grid Grid.Row="2" Margin="0,8,0,0">
            <Grid.ColumnDefinitions><ColumnDefinition Width="3*"/><ColumnDefinition Width="10"/><ColumnDefinition Width="2*"/></Grid.ColumnDefinitions>
            <DataGrid x:Name="GridConsejos" IsReadOnly="True" RowHeight="NaN" MinRowHeight="28">
              <DataGrid.Columns>
                <DataGridTextColumn Header="Nivel" Binding="{Binding Nivel}" Width="60" ElementStyle="{StaticResource Celda}"/>
                <DataGridTextColumn Header="Recomendación" Binding="{Binding Recomendacion}" Width="*">
                  <DataGridTextColumn.ElementStyle>
                    <Style TargetType="TextBlock"><Setter Property="TextWrapping" Value="Wrap"/><Setter Property="Margin" Value="6,5"/></Style>
                  </DataGridTextColumn.ElementStyle>
                </DataGridTextColumn>
              </DataGrid.Columns>
              <DataGrid.RowStyle><Style TargetType="DataGridRow"><Setter Property="MinHeight" Value="28"/><Setter Property="Height" Value="NaN"/></Style></DataGrid.RowStyle>
            </DataGrid>
            <DataGrid x:Name="GridProcesos" Grid.Column="2" IsReadOnly="True">
              <DataGrid.Columns>
                <DataGridTextColumn Header="Proceso" Binding="{Binding Proceso}" Width="*" ElementStyle="{StaticResource Celda}"/>
                <DataGridTextColumn Header="RAM (MB)" Binding="{Binding RamMB}" Width="75" ElementStyle="{StaticResource Celda}"/>
                <DataGridTextColumn Header="CPU %" Binding="{Binding Cpu}" Width="60" ElementStyle="{StaticResource Celda}"/>
              </DataGrid.Columns>
            </DataGrid>
          </Grid>
          <TextBlock Grid.Row="3" Style="{StaticResource Titulo}" Text="Historial de pruebas (MB/s, más alto es mejor). Mide antes y después de optimizar."/>
          <DataGrid x:Name="GridHist" Grid.Row="4" IsReadOnly="True">
            <DataGrid.Columns>
              <DataGridTextColumn Header="Fecha" Binding="{Binding Fecha}" Width="*" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="CPU 1 hilo" Binding="{Binding CpuUnHilo}" Width="*" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="CPU todos" Binding="{Binding CpuTodos}" Width="*" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Memoria" Binding="{Binding Ram}" Width="*" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Disco escritura" Binding="{Binding DiscoEscritura}" Width="*" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Disco lectura" Binding="{Binding DiscoLectura}" Width="*" ElementStyle="{StaticResource Celda}"/>
            </DataGrid.Columns>
          </DataGrid>
        </Grid>
      </TabItem>

      <TabItem Header="Limpieza">
        <DockPanel Margin="10">
          <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="0,0,0,10">
            <Button x:Name="BtnAnalizar" Content="Analizar espacio"/>
            <Button x:Name="BtnLimpiar" Content="Borrar lo marcado" IsEnabled="False"/>
            <TextBlock x:Name="TxtLimpieza" VerticalAlignment="Center" FontWeight="SemiBold"/>
          </StackPanel>
          <DataGrid x:Name="GridLimpieza">
            <DataGrid.Columns>
              <DataGridTemplateColumn Header="" Width="40" CellTemplate="{StaticResource Marca}"/>
              <DataGridTextColumn Header="Categoría" Binding="{Binding Categoria}" Width="*" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Archivos" Binding="{Binding Archivos}" Width="90" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Tamaño" Binding="{Binding Tamano}" SortMemberPath="Bytes" Width="110" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Nota" Binding="{Binding Nota}" Width="260" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
            </DataGrid.Columns>
          </DataGrid>
        </DockPanel>
      </TabItem>

      <TabItem Header="Espacio en disco">
        <DockPanel Margin="10">
          <StackPanel DockPanel.Dock="Top">
            <StackPanel Orientation="Horizontal">
              <ComboBox x:Name="CmbDisco" Width="70" Margin="0,0,8,0" VerticalContentAlignment="Center"/>
              <Button x:Name="BtnMedir" Content="Analizar disco (unos minutos)"/>
              <Button x:Name="BtnSugerencias" Content="Sugerencias" IsEnabled="False"/>
              <Button x:Name="BtnCarpetas" Content="Explorar carpetas" IsEnabled="False"/>
              <Button x:Name="BtnGrandes" Content="Archivos grandes" IsEnabled="False"/>
              <Button x:Name="BtnSobrantes" Content="Carpetas sobrantes" IsEnabled="False"/>
              <Button x:Name="BtnSubir" Content="Subir un nivel" Visibility="Collapsed"/>
            </StackPanel>
            <TextBlock x:Name="TxtDisco" Margin="0,8,0,8" TextWrapping="Wrap" FontWeight="SemiBold"
                       Text="Pulsa Analizar disco para ver qué ocupa espacio y elegir qué borrar."/>
          </StackPanel>
          <DockPanel DockPanel.Dock="Bottom" Margin="0,8,0,0">
            <Button x:Name="BtnUbicacion" DockPanel.Dock="Right" Content="Abrir ubicación" Margin="0"/>
            <Button x:Name="BtnPapelera" DockPanel.Dock="Left" Content="Enviar a la papelera" IsEnabled="False"/>
            <Button x:Name="BtnEliminar" DockPanel.Dock="Left" Content="Eliminar / desinstalar" Foreground="#A31515" IsEnabled="False"/>
            <Button x:Name="BtnVerPapelera" DockPanel.Dock="Left" Content="Ver papelera"/>
            <TextBlock VerticalAlignment="Center" Foreground="#5B6B7A" TextWrapping="Wrap"
                       Text="La papelera no libera espacio hasta vaciarla."/>
          </DockPanel>
          <DataGrid x:Name="GridDisco" RowHeight="NaN" MinRowHeight="28">
            <DataGrid.Columns>
              <DataGridTemplateColumn Header="" Width="40" CellTemplate="{StaticResource MarcaDisco}"/>
              <DataGridTextColumn Header="Nombre" Binding="{Binding Nombre}" Width="230" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Tamaño" Binding="{Binding Tamano}" SortMemberPath="Bytes" Width="90" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Tipo" Binding="{Binding Tipo}" Width="70" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Qué es / consejo" Binding="{Binding Consejo}" Width="340" IsReadOnly="True">
                <DataGridTextColumn.ElementStyle>
                  <Style TargetType="TextBlock"><Setter Property="TextWrapping" Value="Wrap"/><Setter Property="Margin" Value="6,4"/></Style>
                </DataGridTextColumn.ElementStyle>
              </DataGridTextColumn>
              <DataGridTextColumn Header="Ruta" Binding="{Binding Ruta}" Width="*" MinWidth="250" IsReadOnly="True">
                <DataGridTextColumn.ElementStyle>
                  <Style TargetType="TextBlock" BasedOn="{StaticResource Celda}"><Setter Property="ToolTip" Value="{Binding Ruta}"/></Style>
                </DataGridTextColumn.ElementStyle>
              </DataGridTextColumn>
            </DataGrid.Columns>
          </DataGrid>
        </DockPanel>
      </TabItem>

      <TabItem x:Name="TabPapelera" Header="Papelera">
        <DockPanel Margin="10">
          <StackPanel DockPanel.Dock="Top">
            <StackPanel Orientation="Horizontal">
              <Button x:Name="BtnRecActualizar" Content="Actualizar"/>
              <Button x:Name="BtnRecTodos" Content="Marcar / desmarcar todo"/>
              <Button x:Name="BtnRecVer" Content="Ver elemento"/>
            </StackPanel>
            <TextBlock x:Name="TxtPapelera" Margin="0,8,0,8" FontWeight="SemiBold" TextWrapping="Wrap"/>
          </StackPanel>
          <DockPanel DockPanel.Dock="Bottom" Margin="0,8,0,0">
            <Button x:Name="BtnRecVaciar" DockPanel.Dock="Right" Content="Vaciar papelera" Foreground="#A31515" Margin="0"/>
            <Button x:Name="BtnRecRestaurar" DockPanel.Dock="Left" Content="Restaurar marcados"/>
            <Button x:Name="BtnRecEliminar" DockPanel.Dock="Left" Content="Eliminar marcados" Foreground="#A31515"/>
            <TextBlock/>
          </DockPanel>
          <DataGrid x:Name="GridRec">
            <DataGrid.Columns>
              <DataGridTemplateColumn Header="" Width="40" CellTemplate="{StaticResource Marca}"/>
              <DataGridTextColumn Header="Nombre" Binding="{Binding Nombre}" Width="280" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Tamaño" Binding="{Binding Tamano}" SortMemberPath="Bytes" Width="100" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Tipo" Binding="{Binding Tipo}" Width="75" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Eliminado el" Binding="{Binding Borrado}" Width="120" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Estaba en" Binding="{Binding Origen}" Width="*" MinWidth="250" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
            </DataGrid.Columns>
          </DataGrid>
        </DockPanel>
      </TabItem>

      <TabItem x:Name="TabRestaurar" Header="Restauración">
        <DockPanel Margin="10">
          <StackPanel DockPanel.Dock="Top">
            <TextBlock TextWrapping="Wrap" Margin="0,0,0,8"
                       Text="Un punto de restauración permite devolver Windows a como estaba (sistema, controladores, registro y programas). No guarda ni recupera tus documentos, fotos o videos."/>
            <TextBlock x:Name="TxtProteccion" FontWeight="SemiBold" Margin="0,0,0,8" TextWrapping="Wrap"/>
            <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
              <Button x:Name="BtnCrearPunto" Content="Crear punto de restauración"/>
              <Button x:Name="BtnProteger" Content="Activar protección" Visibility="Collapsed"/>
              <Button x:Name="BtnEspacio" Content="Ampliar espacio reservado" Visibility="Collapsed"/>
              <Button x:Name="BtnRestaurarWin" Content="Restaurar el sistema..."/>
              <Button x:Name="BtnPuntos" Content="Actualizar"/>
            </StackPanel>
          </StackPanel>
          <DataGrid x:Name="GridPuntos" IsReadOnly="True">
            <DataGrid.Columns>
              <DataGridTextColumn Header="Fecha" Binding="{Binding Fecha}" Width="150" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Descripción" Binding="{Binding Descripcion}" Width="*" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Número" Binding="{Binding Numero}" Width="90" ElementStyle="{StaticResource Celda}"/>
            </DataGrid.Columns>
          </DataGrid>
        </DockPanel>
      </TabItem>

      <TabItem Header="Optimizar">
        <DockPanel Margin="10">
          <StackPanel DockPanel.Dock="Top">
            <TextBlock Style="{StaticResource Titulo}" Margin="0,0,0,6" Text="Programas que arrancan con Windows (desactivar no desinstala y se puede revertir)"/>
            <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
              <Button x:Name="BtnInicio" Content="Actualizar lista"/>
              <Button x:Name="BtnDesactivar" Content="Desactivar marcados"/>
              <Button x:Name="BtnActivar" Content="Activar marcados"/>
            </StackPanel>
          </StackPanel>
          <StackPanel DockPanel.Dock="Bottom">
            <TextBlock Style="{StaticResource Titulo}" Text="Plan de energía"/>
            <StackPanel Orientation="Horizontal">
              <ComboBox x:Name="CmbPlan" Width="280" Margin="0,0,8,0" DisplayMemberPath="Nombre" VerticalContentAlignment="Center"/>
              <Button x:Name="BtnPlan" Content="Aplicar plan"/>
            </StackPanel>
            <TextBlock Style="{StaticResource Titulo}" Text="Mantenimiento"/>
            <WrapPanel>
              <Button x:Name="BtnDns" Content="Vaciar caché DNS"/>
              <Button x:Name="BtnDiscos" Content="Optimizar discos (admin)"/>
              <Button x:Name="BtnSfc" Content="Reparar archivos de Windows (SFC)"/>
              <Button x:Name="BtnDism" Content="Reparar imagen de Windows (DISM)"/>
              <Button x:Name="BtnComponentes" Content="Limpiar componentes de Windows (DISM)"/>
            </WrapPanel>
          </StackPanel>
          <DataGrid x:Name="GridInicio">
            <DataGrid.Columns>
              <DataGridTemplateColumn Header="" Width="40" CellTemplate="{StaticResource Marca}"/>
              <DataGridTextColumn Header="Nombre" Binding="{Binding Nombre}" Width="230" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Estado" Binding="{Binding Estado}" Width="100" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Origen" Binding="{Binding Origen}" Width="140" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Comando" Binding="{Binding Comando}" Width="*" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
            </DataGrid.Columns>
          </DataGrid>
        </DockPanel>
      </TabItem>

      <TabItem Header="Desinstalar">
        <DockPanel Margin="10">
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,10">
            <Button x:Name="BtnProgramas" DockPanel.Dock="Left" Content="Cargar programas"/>
            <Button x:Name="BtnDesinstalar" DockPanel.Dock="Left" Content="Desinstalar marcados" IsEnabled="False"/>
            <TextBlock DockPanel.Dock="Left" Text="Buscar:" VerticalAlignment="Center" Margin="8,0"/>
            <TextBox x:Name="TxtBuscar" Padding="4" VerticalContentAlignment="Center"/>
          </DockPanel>
          <DataGrid x:Name="GridProgramas">
            <DataGrid.Columns>
              <DataGridTemplateColumn Header="" Width="40" CellTemplate="{StaticResource Marca}"/>
              <DataGridTextColumn Header="Nombre" Binding="{Binding Nombre}" Width="*" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Editor" Binding="{Binding Editor}" Width="220" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Versión" Binding="{Binding Version}" Width="120" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Tamaño" Binding="{Binding Tamano}" SortMemberPath="Bytes" Width="100" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Instalado" Binding="{Binding Instalado}" Width="95" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
              <DataGridTextColumn Header="Tipo" Binding="{Binding Tipo}" Width="80" IsReadOnly="True" ElementStyle="{StaticResource Celda}"/>
            </DataGrid.Columns>
          </DataGrid>
        </DockPanel>
      </TabItem>
    </TabControl>
  </DockPanel>
</Window>
'@

$ventana = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$ui = @{}
$xaml.SelectNodes('//*[@*[local-name()="Name"]]') | ForEach-Object {
    $n = $_.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml')
    if ($n) { $ui[$n] = $ventana.FindName($n) }
}

# La ventana cabe tambien en pantallas pequenas o con zoom.
$area = [Windows.SystemParameters]::WorkArea
$ventana.MinWidth = [math]::Min($ventana.MinWidth, $area.Width)
$ventana.MinHeight = [math]::Min($ventana.MinHeight, $area.Height)
$ventana.Width = [math]::Min($ventana.Width, $area.Width)
$ventana.Height = [math]::Min($ventana.Height, $area.Height)

# ---- Tareas en segundo plano: la ventana no se congela --------------------
$espacio = [runspacefactory]::CreateRunspace()
$espacio.ApartmentState = 'STA'
$espacio.ThreadOptions = 'ReuseThread'
$espacio.Open()
$prep = [powershell]::Create()
$prep.Runspace = $espacio
[void]$prep.AddCommand('Import-Module').AddParameter('Name', $modulo).AddParameter('DisableNameChecking')
$prep.Invoke() | Out-Null
$prep.Dispose()

$script:Tarea = $null
$script:Cola = New-Object System.Collections.Queue

function Start-Tarea([string]$Mensaje, [scriptblock]$Trabajo, [object[]]$Argumentos, [scriptblock]$AlTerminar) {
    $script:Cola.Enqueue(@{ Mensaje = $Mensaje; Trabajo = $Trabajo; Argumentos = $Argumentos; AlTerminar = $AlTerminar })
    Step-Cola
}

function Step-Cola {
    if ($script:Tarea -or $script:Cola.Count -eq 0) { return }
    $t = $script:Cola.Dequeue()
    $ps = [powershell]::Create()
    $ps.Runspace = $espacio
    [void]$ps.AddScript($t.Trabajo.ToString())
    foreach ($a in $t.Argumentos) { [void]$ps.AddArgument($a) }
    $t.Ps = $ps
    $t.Manejador = $ps.BeginInvoke()
    $script:Tarea = $t
    $ui.TxtEstado.Text = $t.Mensaje
    $ui.Barra.Visibility = 'Visible'
    $ui.Barra.IsIndeterminate = $true
    $ui.Pestanas.IsEnabled = $false
}

$reloj = New-Object Windows.Threading.DispatcherTimer
$reloj.Interval = [timespan]::FromMilliseconds(150)
$reloj.Add_Tick({
    if ($script:Llamada -and $script:Llamada.WaitOne(0)) {
        # Alguien intento abrirla otra vez.
        if ($ventana.WindowState -eq 'Minimized') { $ventana.WindowState = 'Normal' }
        $ventana.Topmost = $true; $ventana.Topmost = $false
        [void]$ventana.Activate()
    }
    if ($script:Midiendo -and $script:Tarea) {
        $ui.BtnCancelar.Visibility = 'Visible'
        $ui.TxtEstado.Text = "Analizando el disco... $([OpcDisco]::Contados.ToString('N0')) archivos revisados"
    }
    if (-not $script:Tarea -or -not $script:Tarea.Manejador.IsCompleted) { return }
    $script:Midiendo = $false
    $ui.BtnCancelar.Visibility = 'Collapsed'
    $t = $script:Tarea
    $resultado = $null; $fallo = $null
    try { $resultado = @($t.Ps.EndInvoke($t.Manejador)) }
    catch { $fallo = $_.Exception.GetBaseException().Message }
    $t.Ps.Dispose()
    $script:Tarea = $null
    $ui.Barra.Visibility = 'Hidden'
    $ui.Barra.IsIndeterminate = $false
    $ui.Pestanas.IsEnabled = $true
    $ui.TxtEstado.Text = 'Listo.'
    if ($fallo) { Show-Aviso $fallo 'No se pudo completar' }
    elseif ($t.AlTerminar) {
        try { & $t.AlTerminar $resultado } catch { Show-Aviso $_.Exception.Message 'Error' }
    }
    Step-Cola
})
$reloj.Start()

function Show-Aviso([string]$Texto, [string]$Titulo = 'Aviso') {
    $ui.TxtEstado.Text = ($Texto -split "`n")[0]
    if (-not $Captura) { [void](Show-Dialogo -Titulo $Titulo -Mensaje $Texto -Duena $ventana) }
}

function Confirm-Accion {
    param([string]$Titulo, [string]$Boton, [string]$Resumen, [string]$Mensaje, [object[]]$Filas, [string[]]$Alertas, [switch]$Peligro)
    $tipo = if ($Peligro) { 'Peligro' } else { 'Pregunta' }
    Show-Dialogo -Tipo $tipo -Titulo $Titulo -Resumen $Resumen -Mensaje $Mensaje -Filas $Filas -Alertas $Alertas -Aceptar $Boton -Cancelar 'Cancelar' -Duena $ventana
}

function Format-Cantidad([int]$N, [string]$Uno, [string]$Varios) { if ($N -eq 1) { "1 $Uno" } else { "$N $Varios" } }
function Get-Total($Elementos) { Format-Tamano ($Elementos | Measure-Object Bytes -Sum).Sum }

function Get-Marcados($Grid) {
    [void]$Grid.CommitEdit()
    $Grid.ItemsSource | Where-Object { $_.Sel }
}

# ---- Rendimiento ----------------------------------------------------------
function Update-Historial {
    $ui.GridHist.ItemsSource = @(Get-Historial | Sort-Object Fecha -Descending)
}

function Update-Diagnostico {
    Start-Tarea 'Analizando el equipo...' { Get-Diagnostico } @() {
        param($res)
        $d = $res[0]; $r = $d.Resumen
        $discos = ($r.Discos | ForEach-Object { "$($_.Letra) $(Format-Tamano $_.Libre) libres de $(Format-Tamano $_.Total)" }) -join '   |   '
        $salud = ($r.Fisicos | ForEach-Object { "$($_.Nombre) ($($_.Tipo)): $(if ($_.Salud -eq 'Healthy') { 'correcto' } else { $_.Salud })" }) -join '   |   '
        $ui.TxtResumen.Text = @(
            "$($r.Cpu)  -  $($r.Nucleos)  -  uso actual $($r.UsoCpu)%"
            "RAM: $(Format-Tamano $r.RamUsada) de $(Format-Tamano $r.RamTotal) ($($r.PctRam)%)     Gráficos: $($r.Gpu)     Encendido: $($r.HorasEncendido) h"
            "Espacio: $discos"
            "Salud de los discos: $salud"
        ) -join "`n"
        $ui.TxtEquipo.Text = "$($r.Equipo)  -  $($r.Sistema)  -  $(if ($r.Admin) { 'Modo administrador' } else { 'Modo normal' })"
        $ui.GridConsejos.ItemsSource = @($d.Consejos)
        $ui.GridProcesos.ItemsSource = @($d.Procesos)
    }
}

$ui.BtnDiag.Add_Click({ Update-Diagnostico })
$ui.BtnBench.Add_Click({
    Start-Tarea 'Midiendo rendimiento: no uses el equipo durante unos segundos...' { Invoke-Benchmark } @() {
        param($res)
        Update-Historial
        $ui.TxtEstado.Text = 'Prueba terminada y guardada en el historial.'
    }
})

# ---- Limpieza -------------------------------------------------------------
function Update-Limpieza([string]$Mensaje) {
    $script:MensajeLimpieza = $Mensaje
    Start-Tarea 'Calculando espacio recuperable...' { Get-Limpieza } @() {
        param($res)
        $ui.GridLimpieza.ItemsSource = @($res)
        $ui.BtnLimpiar.IsEnabled = $true
        $total = ($res | Measure-Object Bytes -Sum).Sum
        $ui.TxtLimpieza.Text = if ($script:MensajeLimpieza) { $script:MensajeLimpieza } else { "Recuperable: $(Format-Tamano $total)" }
    }
}
$ui.BtnAnalizar.Add_Click({ Update-Limpieza })
$ui.BtnLimpiar.Add_Click({
    $m = @(Get-Marcados $ui.GridLimpieza)
    if (-not $m) { Show-Aviso 'No has marcado ninguna categoría.'; return }
    $filas = $m | ForEach-Object { New-Fila $_.Categoria $_.Tamano (Format-Cantidad $_.Archivos 'archivo' 'archivos') '' }
    $alertas = @('No pasa por la papelera: no se puede deshacer.')
    if ($m.Id -contains 'papelera') { $alertas += 'La papelera se vacía entera. Para revisarla antes, usa la pestaña Papelera.' }
    if (-not (Confirm-Accion -Peligro -Titulo '¿Borrar lo marcado?' -Resumen "Se liberarán hasta $(Get-Total $m)" -Filas $filas -Alertas $alertas -Boton 'Borrar')) { return }
    Start-Tarea 'Limpiando...' { param($ids) Clear-Limpieza $ids } @(, [string[]]$m.Id) {
        param($res)
        $r = $res[0]
        $texto = "Liberado: $($r.Liberado)  ($($r.Borrados) archivos; $($r.Saltados) en uso o protegidos)"
        if ($r.Avisos) { Show-Aviso ($r.Avisos -join "`n") }
        Update-Limpieza $texto
    }
})

# ---- Espacio en disco -----------------------------------------------------
Initialize-Disco
$script:Vista = ''
$script:Carpeta = "$env:SystemDrive\"
$ui.CmbDisco.ItemsSource = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -in 'Fixed', 'Removable' -and $_.IsReady } | ForEach-Object { $_.Name })
$ui.CmbDisco.SelectedItem = "$env:SystemDrive\"

function Set-Vista([string]$Vista, [string]$Carpeta) {
    $script:Vista = $Vista
    if ($Carpeta) { $script:Carpeta = $Carpeta }
    $ui.BtnSubir.Visibility = if ($Vista -eq 'Carpetas') { 'Visible' } else { 'Collapsed' }
    $ui.GridDisco.ItemsSource = $null
    Start-Tarea 'Preparando la lista...' {
        param($v, $c)
        if ($v -eq 'Sugerencias') { Get-Sugerencias } elseif ($v -eq 'Grandes') { Get-ArchivosGrandes } elseif ($v -eq 'Sobrantes') { Get-Sobrantes } else { Get-ContenidoCarpeta $c }
    } @($Vista, $script:Carpeta) {
        param($res)
        $ui.GridDisco.ItemsSource = @($res)
        foreach ($b in 'BtnSugerencias', 'BtnCarpetas', 'BtnGrandes', 'BtnSobrantes', 'BtnPapelera', 'BtnEliminar') { $ui[$b].IsEnabled = $true }
        $libre = Format-Tamano (New-Object IO.DriveInfo ([OpcDisco]::Raiz)).AvailableFreeSpace
        $que = switch ($script:Vista) {
            'Sugerencias' { 'Lo que más suele llenar el disco. Revisa cada consejo y marca solo lo que no quieras.' }
            'Grandes' { 'Archivos de más de 200 MB.' }
            'Sobrantes' { if (@($res).Count) { 'Carpetas vacías y datos de programas que parecen ya no estar instalados. Es una suposición: revisa cada una, mira su ruta y envíalas a la papelera.' } else { 'No se encontraron carpetas vacías ni datos sobrantes.' } }
            default { "$($script:Carpeta)  -  doble clic en una carpeta para entrar." }
        }
        $omitidas = if ([OpcDisco]::SinAcceso -gt 0) { " $([OpcDisco]::SinAcceso) carpetas no se pudieron leer (sin permiso o ruta demasiado larga): no se cuentan." } else { '' }
        $ui.TxtDisco.Text = "$($script:UltimoBorrado)  Libre: $libre.  $que$omitidas".Trim()
        $script:UltimoBorrado = ''
    }
}

$ui.BtnMedir.Add_Click({
    Start-Tarea 'Analizando el disco...' { param($r) Invoke-AnalisisDisco $r } @("$($ui.CmbDisco.SelectedItem)") {
        param($res)
        if ($res[0]) { Set-Vista 'Sugerencias' } else { $ui.TxtEstado.Text = 'Análisis cancelado.' }
    }
    $script:Midiendo = $true
})
$ui.BtnCancelar.Add_Click({ [OpcDisco]::Cancelar = $true })
$ui.BtnSugerencias.Add_Click({ Set-Vista 'Sugerencias' })
$ui.BtnGrandes.Add_Click({ Set-Vista 'Grandes' })
$ui.BtnSobrantes.Add_Click({ Set-Vista 'Sobrantes' })
$ui.BtnCarpetas.Add_Click({ Set-Vista 'Carpetas' ([OpcDisco]::Raiz) })
$ui.BtnSubir.Add_Click({
    $padre = [IO.Path]::GetDirectoryName($script:Carpeta)
    if ($padre) { Set-Vista 'Carpetas' $padre }
})
$ui.GridDisco.Add_MouseDoubleClick({
    $f = $ui.GridDisco.SelectedItem
    # Solo si el doble clic fue sobre una fila (no en encabezados ni barras).
    $o = $_.OriginalSource
    while ($o -and $o -isnot [Windows.Controls.DataGridRow]) {
        if ($o -is [Windows.Media.Visual]) { $o = [Windows.Media.VisualTreeHelper]::GetParent($o) } else { $o = $null }
    }
    if ($o -and $f -and $f.Tipo -eq 'Carpeta') { Set-Vista 'Carpetas' $f.Ruta }
})

# Abre un desinstalador y espera a que el usuario diga que termino.
function Start-Desinstalacion($Programa) {
    Start-Tarea "Desinstalando $($Programa.Nombre)..." { param($x) $x; Uninstall-Programa $x } @($Programa) {
        param($res)
        $p = $res[0]
        $ui.TxtEstado.Text = $res[1]
        if ($p.Tipo -ne 'Tienda') {
            Show-Aviso "Completa la desinstalación en la ventana de $($p.Nombre).`n`nCuando termine, pulsa Entendido aquí." 'Desinstalación en curso'
        }
    }
}

function Remove-Marcados([bool]$Definitivo) {
    $m = @(Get-Marcados $ui.GridDisco)
    if (-not $m) { Show-Aviso 'No has marcado nada.'; return }
    $programas = @($m | Where-Object Accion -eq 'Desinstalar')
    $archivos = @($m | Where-Object Accion -ne 'Desinstalar')
    if (-not $Definitivo -and $programas) {
        Show-Aviso 'Los programas no van a la papelera. Márcalos y usa "Eliminar / desinstalar".'
        return
    }
    $filas = @($programas | ForEach-Object { New-Fila $_.Nombre $_.Tamano $_.Ruta 'Se desinstalará: se abre su desinstalador.' })
    $filas += @($archivos | ForEach-Object { New-Fila $_.Nombre $_.Tamano $_.Ruta $_.Consejo })
    $cuantos = Format-Cantidad $m.Count 'elemento' 'elementos'
    $alertas = @()
    if (-not $Definitivo) {
        $titulo = "¿Enviar $cuantos a la papelera?"; $boton = 'Enviar a la papelera'
        $resumen = "$(Get-Total $m). Podrás recuperarlo; el espacio se libera al vaciar la papelera."
    } else {
        if ($programas -and $archivos) { $titulo = "¿Eliminar y desinstalar $($cuantos)?"; $boton = 'Eliminar y desinstalar' }
        elseif ($programas) { $titulo = "¿Desinstalar $(Format-Cantidad $programas.Count 'programa' 'programas')?"; $boton = 'Desinstalar' }
        else { $titulo = "¿Borrar $($cuantos) definitivamente?"; $boton = 'Borrar definitivamente' }
        $resumen = "Se liberarán hasta $(Get-Total $m)"
        if ($archivos) { $alertas += 'Lo que se borra no pasa por la papelera: no se puede deshacer.' }
    }
    if ($archivos | Where-Object { Test-EnOneDrive $_.Ruta }) { $alertas += 'Hay elementos de OneDrive: si está sincronizando, también se borran de la nube.' }
    $peligro = @{ Peligro = $Definitivo }
    if (-not (Confirm-Accion @peligro -Titulo $titulo -Resumen $resumen -Filas $filas -Alertas $alertas -Boton $boton)) { return }
    if ($archivos) {
        $script:Definitivo = $Definitivo
        $mano = (New-Object Windows.Interop.WindowInteropHelper $ventana).Handle
        $huellas = @{}; foreach ($a in $archivos) { if ($a.Huella) { $huellas[$a.Ruta] = $a.Huella } }
        Start-Tarea 'Borrando... puede tardar en carpetas grandes.' { param($rutas, $def, $v, $h) Remove-Elementos $rutas $def $v $h } @([string[]]$archivos.Ruta, $Definitivo, $mano, $huellas) {
            param($res)
            $r = $res[0]
            $que = if ($script:Definitivo) { 'Liberado' } else { 'Enviado a la papelera' }
            $mensaje = if ($r.Borrados) { "$($que): $($r.Tamano) ($($r.Borrados) elemento(s))." } else { 'No se eliminó nada.' }
            if ($r.Avisos) { Show-Aviso (($mensaje, '') + $r.Avisos -join "`n") }
            $script:UltimoBorrado = $mensaje
        }
    }
    foreach ($e in $programas) { Start-Desinstalacion $e.Programa }
    Start-Tarea 'Actualizando tamaños...' { param($rutas) Update-Medidas $rutas } @(, [string[]]@($programas | ForEach-Object Ruta)) {
        Set-Vista $script:Vista
    }
}
$ui.BtnPapelera.Add_Click({ Remove-Marcados $false })
$ui.BtnEliminar.Add_Click({ Remove-Marcados $true })
$ui.BtnUbicacion.Add_Click({
    $f = $ui.GridDisco.SelectedItem
    if ($f) { Start-Process explorer.exe "/select,`"$($f.Ruta)`"" }
})

# ---- Papelera -------------------------------------------------------------
function Update-Papelera([string]$Mensaje) {
    $script:MensajePapelera = $Mensaje
    Start-Tarea 'Leyendo la papelera...' { Get-Papelera } @() {
        param($res)
        $ui.GridRec.ItemsSource = @($res)
        $total = Format-Tamano ($res | Measure-Object Bytes -Sum).Sum
        $estado = if (@($res).Count) { "$(@($res).Count) elemento(s), $total. Doble clic para verlo." } else { 'La papelera está vacía. Lo borrado con Eliminar / desinstalar o desde Limpieza no pasa por aquí.' }
        $ui.TxtPapelera.Text = "$($script:MensajePapelera)  $estado".Trim()
    }
}

function Show-ElementoPapelera {
    $e = $ui.GridRec.SelectedItem
    if (-not $e) { $ui.TxtEstado.Text = 'Selecciona primero un elemento.'; return }
    # Solo se abren carpetas y formatos que no ejecutan nada.
    if ($e.Tipo -eq 'Carpeta') { Start-Process explorer.exe "`"$($e.Contenido)`"" }
    elseif ($e.Nombre -match '\.(jpe?g|png|gif|bmp|webp|heic|mp4|mkv|avi|mov|mp3|wav|m4a|txt|log|csv|pdf)$') {
        try { Start-Process -FilePath $e.Contenido -ErrorAction Stop } catch { Show-Aviso "No se pudo abrir: $($_.Exception.Message)" }
    } else { Show-Aviso "Este tipo de archivo no se abre desde aquí por seguridad.`n`nRestáuralo si necesitas revisarlo:`n$($e.Origen)" }
}

function Invoke-AccionPapelera([string]$Accion) {
    $m = @(Get-Marcados $ui.GridRec)
    if (-not $m) { Show-Aviso 'No has marcado nada.'; return }
    $filas = $m | ForEach-Object { New-Fila $_.Nombre $_.Tamano $_.Origen '' }
    $cuantos = Format-Cantidad $m.Count 'elemento' 'elementos'
    $ok = if ($Accion -eq 'Eliminar') {
        Confirm-Accion -Peligro -Titulo "¿Eliminar $($cuantos) para siempre?" -Resumen "Se liberarán $(Get-Total $m)" -Filas $filas -Alertas 'No se puede deshacer.' -Boton 'Eliminar para siempre'
    } else {
        Confirm-Accion -Titulo "¿Restaurar $($cuantos)?" -Resumen 'Vuelven a la carpeta donde estaban.' -Filas $filas -Boton 'Restaurar'
    }
    if (-not $ok) { return }
    $script:AccionPapelera = $Accion
    Start-Tarea "$Accion..." { param($a, $e) if ($a -eq 'Eliminar') { Remove-DePapelera $e } else { Restore-DePapelera $e } } @($Accion, $m) {
        param($res)
        $r = $res[0]
        $hecho = if ($script:AccionPapelera -eq 'Eliminar') { 'Eliminados' } else { 'Restaurados' }
        if ($r.Avisos) { Show-Aviso ($r.Avisos -join "`n") }
        Update-Papelera "$($hecho): $($r.Hechos) ($($r.Tamano))."
    }
}

$ui.BtnRecActualizar.Add_Click({ Update-Papelera })
$ui.BtnRecEliminar.Add_Click({ Invoke-AccionPapelera 'Eliminar' })
$ui.BtnRecRestaurar.Add_Click({ Invoke-AccionPapelera 'Restaurar' })
$ui.BtnRecVer.Add_Click({ Show-ElementoPapelera })
$ui.GridRec.Add_MouseDoubleClick({
    $o = $_.OriginalSource
    while ($o -and $o -isnot [Windows.Controls.DataGridRow]) {
        if ($o -is [Windows.Media.Visual]) { $o = [Windows.Media.VisualTreeHelper]::GetParent($o) } else { $o = $null }
    }
    if ($o) { Show-ElementoPapelera }
})
$ui.BtnRecTodos.Add_Click({
    [void]$ui.GridRec.CommitEdit()
    $items = @($ui.GridRec.ItemsSource)
    $valor = [bool]($items | Where-Object { -not $_.Sel })
    foreach ($i in $items) { $i.Sel = $valor }
    $ui.GridRec.Items.Refresh()
})
$ui.BtnRecVaciar.Add_Click({
    $items = @($ui.GridRec.ItemsSource)
    if (-not $items) { Show-Aviso 'La papelera ya está vacía.'; return }
    if (-not (Confirm-Accion -Peligro -Titulo '¿Vaciar toda la papelera?' -Resumen "$(Format-Cantidad $items.Count 'elemento' 'elementos'), $(Get-Total $items)" -Alertas 'Se elimina todo y no se puede deshacer.' -Boton 'Vaciar papelera')) { return }
    Start-Tarea 'Vaciando la papelera...' { Clear-PapeleraCompleta } @() {
        param($res)
        if ($res[0].Avisos) { Show-Aviso ($res[0].Avisos -join "`n") }
        Update-Papelera "Papelera vaciada: $($res[0].Tamano)."
    }
})
$ui.BtnVerPapelera.Add_Click({ $ui.Pestanas.SelectedItem = $ui.TabPapelera })
$ui.Pestanas.Add_SelectionChanged({
    if ($_.OriginalSource -eq $ui.Pestanas -and $ui.Pestanas.SelectedItem -eq $ui.TabPapelera -and -not $script:Tarea) { Update-Papelera }
})

# ---- Restauracion ---------------------------------------------------------
function Update-Restauracion {
    Start-Tarea 'Consultando puntos de restauración...' { Get-InfoRestauracion } @() {
        param($res)
        $i = $res[0]
        $ui.GridPuntos.ItemsSource = @($i.Puntos)
        $ui.BtnProteger.Visibility = if ($i.Admin -and $i.Estado -eq 'Desactivada') { 'Visible' } else { 'Collapsed' }
        $script:EspacioPuntos = $i.Espacio
        $ui.BtnEspacio.Visibility = if ($i.Admin -and $i.Espacio -and $i.Espacio.Bajo) { 'Visible' } else { 'Collapsed' }
        $ui.BtnCrearPunto.IsEnabled = $i.Estado -ne 'Bloqueada'
        $ui.TxtProteccion.Text = if ($i.Estado -eq 'Bloqueada') { 'Una política de este equipo tiene bloqueada la restauración del sistema.' }
            elseif (-not $i.Admin) { "Protección del sistema: $($i.Estado.ToLower()). Sin administrador solo se ve el registro de los puntos creados con esta app ($(@($i.Puntos).Count)); Windows únicamente deja listar todos los puntos a un administrador." }
            elseif ($i.Estado -eq 'Desactivada') { 'La protección del sistema está desactivada: actívala para poder crear puntos.' }
            else {
                $t = "Protección activada. $(Format-Cantidad @($i.Puntos).Count 'punto guardado' 'puntos guardados')."
                if ($i.Espacio) { $t += " Espacio reservado: $(Format-Tamano $i.Espacio.Maximo) de $(Format-Tamano $i.Espacio.Disco)." }
                if ($i.Espacio -and $i.Espacio.Bajo) { $t += ' Es muy poco: Windows borra los puntos antiguos (incluso el recién creado). Pulsa Ampliar espacio reservado.' }
                $t
            }
    }
}
$ui.BtnPuntos.Add_Click({ Update-Restauracion })
$ui.BtnCrearPunto.Add_Click({
    if (-not (Test-Admin)) { Show-Aviso "Para crear un punto de restauración, pulsa 'Reiniciar como administrador' (arriba a la derecha)." 'Se necesita administrador'; return }
    if ((Get-EstadoProteccion) -eq 'Desactivada') { Show-Aviso 'Primero pulsa Activar protección.' 'Protección desactivada'; return }
    $esp = Get-EspacioProteccion
    if ($esp -and $esp.Bajo) {
        if (Confirm-Accion -Titulo '¿Ampliar el espacio de los puntos?' -Mensaje "Windows solo reserva $(Format-Tamano $esp.Maximo) y borra los puntos para no pasarse. Se ampliará al 5 % del disco ($(Format-Tamano ([int64]($esp.Disco * 0.05)))). Es un tope: solo se usa lo que haga falta." -Boton 'Ampliar') {
            try { Set-EspacioProteccion 5 | Out-Null } catch { Show-Aviso $_.Exception.Message 'No se pudo ampliar'; return }
        }
    }
    if (-not (Confirm-Accion -Titulo '¿Crear un punto de restauración?' -Mensaje 'Puede tardar un par de minutos.' -Boton 'Crear punto')) { return }
    Start-Tarea 'Creando el punto de restauración...' { New-PuntoRestauracion } @() {
        param($res)
        Show-Aviso $res[0].Mensaje $(if ($res[0].Creado) { 'Punto creado' } else { 'No se creó' })
        Update-Restauracion
    }
})
$ui.BtnEspacio.Add_Click({
    $esp = $script:EspacioPuntos
    if (-not (Confirm-Accion -Titulo '¿Ampliar el espacio de los puntos?' -Mensaje "Ahora Windows reserva $(Format-Tamano $esp.Maximo) y borra los puntos antiguos para no pasarse. Se ampliará al 5 % del disco ($(Format-Tamano ([int64]($esp.Disco * 0.05)))). Es un tope: solo se usa lo que haga falta." -Boton 'Ampliar')) { return }
    Start-Tarea 'Ampliando el espacio reservado...' { Set-EspacioProteccion 5 } @() { param($res) Show-Aviso $res[0] 'Listo'; Update-Restauracion }
})
$ui.BtnProteger.Add_Click({
    if (-not (Confirm-Accion -Titulo '¿Activar la protección del sistema?' -Mensaje "Se activa en el disco $env:SystemDrive. Windows reservará parte del disco para guardar los puntos." -Boton 'Activar')) { return }
    Start-Tarea 'Activando la protección...' { Enable-Proteccion } @() { param($res) Show-Aviso $res[0] 'Listo'; Update-Restauracion }
})
$ui.BtnRestaurarWin.Add_Click({
    # El asistente de Windows muestra los puntos y pide confirmacion antes de cambiar nada.
    try { Start-Process rstrui.exe -ErrorAction Stop } catch { Show-Aviso "No se pudo abrir Restaurar sistema: $($_.Exception.Message)" }
})
$ui.Pestanas.Add_SelectionChanged({
    if ($_.OriginalSource -eq $ui.Pestanas -and $ui.Pestanas.SelectedItem -eq $ui.TabRestaurar -and -not $script:Tarea) { Update-Restauracion }
})

# ---- Optimizar ------------------------------------------------------------
function Update-Inicio {
    Start-Tarea 'Leyendo programas de inicio...' { Get-Inicio } @() { param($res) $ui.GridInicio.ItemsSource = @($res) }
}
function Update-Planes {
    $planes = @(Get-PlanesEnergia)
    $ui.CmbPlan.ItemsSource = $planes
    $ui.CmbPlan.SelectedItem = $planes | Where-Object Activo | Select-Object -First 1
}
function Switch-Inicio([bool]$Activar) {
    $m = @(Get-Marcados $ui.GridInicio)
    if (-not $m) { Show-Aviso 'No has marcado ningún programa.'; return }
    $verbo = if ($Activar) { 'Activar' } else { 'Desactivar' }
    $filas = $m | ForEach-Object { New-Fila $_.Nombre '' $_.Comando '' }
    $resumen = if ($Activar) { 'Volverán a abrirse al encender el equipo.' } else { 'No se desinstalan y puedes volver a activarlos.' }
    if (-not (Confirm-Accion -Titulo "¿$verbo $(Format-Cantidad $m.Count 'programa' 'programas') del arranque?" -Resumen $resumen -Filas $filas -Boton $verbo)) { return }
    Start-Tarea 'Aplicando cambios...' { param($e, $a) Set-Inicio $e $a } @($m, $Activar) {
        param($res)
        if ($res[0].Avisos) { Show-Aviso ($res[0].Avisos -join "`n") }
        Update-Inicio
    }
}
$ui.BtnInicio.Add_Click({ Update-Inicio })
$ui.BtnDesactivar.Add_Click({ Switch-Inicio $false })
$ui.BtnActivar.Add_Click({ Switch-Inicio $true })
$ui.BtnPlan.Add_Click({
    $p = $ui.CmbPlan.SelectedItem
    if (-not $p) { return }
    try { Set-PlanEnergia $p.Guid; Update-Planes; $ui.TxtEstado.Text = "Plan activo: $($p.Nombre)" }
    catch { Show-Aviso $_.Exception.Message }
})
$ui.BtnDns.Add_Click({ Start-Tarea 'Vaciando caché DNS...' { Clear-Dns } @() { param($res) Show-Aviso $res[0] } })
$ui.BtnDiscos.Add_Click({
    if (Confirm-Accion -Titulo '¿Optimizar los discos?' -Mensaje 'Puede tardar varios minutos.' -Boton 'Optimizar') {
        Start-Tarea 'Optimizando discos...' { Optimize-Discos } @() { param($res) Show-Aviso $res[0] }
    }
})
function Start-Consola([string]$Comando) {
    try { Start-Process cmd.exe -ArgumentList "/k $Comando" -Verb RunAs -ErrorAction Stop }
    catch { $ui.TxtEstado.Text = 'Se cancelo el permiso de administrador.' }
}
$ui.BtnSfc.Add_Click({ if (Confirm-Accion -Titulo '¿Reparar archivos de Windows?' -Mensaje 'Se abre una consola de administrador con sfc /scannow. Tarda de 10 a 20 minutos.' -Boton 'Reparar') { Start-Consola 'sfc /scannow' } })
# Metodo oficial de Microsoft (Learn: "Clean Up the WinSxS Folder"). Sin /ResetBase: no impide desinstalar actualizaciones.
$ui.BtnComponentes.Add_Click({
    if (Test-ActualizacionEnCurso) { [void][Windows.MessageBox]::Show('Windows está actualizando. Inténtalo cuando termine y reinicies.', 'OptimizaPC'); return }
    if (Confirm-Accion -Titulo '¿Limpiar componentes de Windows?' -Mensaje 'Se abre una consola de administrador con DISM /StartComponentCleanup (método oficial de Microsoft para reducir WinSxS). Puede tardar y no se puede deshacer, pero no impide desinstalar actualizaciones.' -Boton 'Limpiar') { Start-Consola 'DISM /Online /Cleanup-Image /StartComponentCleanup' }
})
$ui.BtnDism.Add_Click({ if (Confirm-Accion -Titulo '¿Reparar la imagen de Windows?' -Mensaje 'Se abre una consola de administrador con DISM /RestoreHealth. Usa internet.' -Boton 'Reparar') { Start-Consola 'DISM /Online /Cleanup-Image /RestoreHealth' } })

# ---- Desinstalar ----------------------------------------------------------
$script:Programas = @()
function Update-Filtro {
    $q = $ui.TxtBuscar.Text.Trim()
    $ui.GridProgramas.ItemsSource = @($script:Programas | Where-Object {
        -not $q -or "$($_.Nombre) $($_.Editor)".IndexOf($q, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
}
function Update-Programas {
    Start-Tarea 'Leyendo programas instalados...' { Get-Programas } @() {
        param($res)
        $script:Programas = @($res)
        Update-Filtro
        $ui.BtnDesinstalar.IsEnabled = $true
        $ui.TxtEstado.Text = "$($script:Programas.Count) programas y aplicaciones."
    }
}
$ui.BtnProgramas.Add_Click({ Update-Programas })
$ui.TxtBuscar.Add_TextChanged({ [void]$ui.GridProgramas.CommitEdit(); Update-Filtro })
$ui.BtnDesinstalar.Add_Click({
    [void]$ui.GridProgramas.CommitEdit()
    $m = @($script:Programas | Where-Object Sel)
    if (-not $m) { Show-Aviso 'No has marcado ningún programa.'; return }
    $filas = $m | ForEach-Object { New-Fila $_.Nombre $_.Tamano $_.Editor $(if ($_.Tipo -eq 'Tienda') { 'App de la Tienda: se quita directamente.' } else { 'Se abre su desinstalador.' }) }
    if (-not (Confirm-Accion -Peligro -Titulo "¿Desinstalar $(Format-Cantidad $m.Count 'programa' 'programas')?" -Filas $filas -Boton 'Desinstalar')) { return }
    foreach ($p in $m) { Start-Desinstalacion $p }
    Update-Programas
})

# ---- Arranque -------------------------------------------------------------
$ui.BtnAdmin.Add_Click({
    try {
        Exit-InstanciaUnica  # la nueva ventana necesita el turno
        if ($env:OPC_EXE -and (Test-Path -LiteralPath $env:OPC_EXE) -and $env:OPC_EXE -like '*.exe') {
            # Versión de un solo archivo: se eleva el .exe, que se extrae en una carpeta que solo un administrador puede modificar.
            Start-Process -FilePath $env:OPC_EXE -Verb RunAs -ErrorAction Stop
        } else {
            # Versión en carpeta (Iniciar.bat): ejecuta los scripts de esta carpeta. Solo se eleva si ningún usuario
            # normal puede modificarlos (si no, un programa sin privilegios podría cambiarlos antes).
            if ((Test-CarpetaEscribiblePorUsuarios $PSScriptRoot) -or (Test-CarpetaEscribiblePorUsuarios "$PSScriptRoot\modulos")) {
                [void](Enter-InstanciaUnica)
                $ui.TxtEstado.Text = 'Esta carpeta puede ser modificada por cualquier usuario: por seguridad no se eleva. Usa OptimizaPC.exe como administrador.'
                return
            }
            Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ErrorAction Stop -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSCommandPath`""
        }
        $ventana.Close()
    } catch {
        [void](Enter-InstanciaUnica)
        $ui.TxtEstado.Text = 'Se canceló el permiso de administrador.'
    }
})
if (Test-Admin) { $ui.BtnAdmin.Visibility = 'Collapsed' }

$ventana.Add_ContentRendered({
    $script:Abierta = $true
    Update-Historial
    Update-Planes
    Update-Diagnostico
    Update-Inicio
    if ($Captura) {
        Update-Limpieza
        Update-Programas
        Update-Papelera
        Update-Restauracion
        if ($env:OPC_CAPTURA_DISCO) { $ui.BtnMedir.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Button]::ClickEvent))) }
        $script:Paso = 0
        $foto = New-Object Windows.Threading.DispatcherTimer
        $foto.Interval = [timespan]::FromSeconds(1)
        $foto.Add_Tick({
            if ($script:Tarea -or $script:Cola.Count) { return }
            if ($script:Paso -gt 0) {
                $c = $ventana.Content
                $img = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$ventana.ActualWidth), ([int]$ventana.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
                $img.Render($ventana)
                $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
                $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($img))
                $s = [IO.File]::Create(($Captura -replace '\.png$', "_$($script:Paso).png"))
                $enc.Save($s); $s.Close()
                "Pestana $($script:Paso): consejos=$($ui.GridConsejos.Items.Count) limpieza=$($ui.GridLimpieza.Items.Count) inicio=$($ui.GridInicio.Items.Count) programas=$($ui.GridProgramas.Items.Count) estado=$($ui.TxtEstado.Text)" | Write-Host
            }
            if ($script:Paso -ge $ui.Pestanas.Items.Count) { $this.Stop(); $ventana.Close(); return }
            $ui.Pestanas.SelectedIndex = $script:Paso
            $script:Paso++
        })
        $foto.Start()
    }
})
$ventana.Add_Closed({ [OpcDisco]::Cancelar = $true; $reloj.Stop(); $espacio.Dispose(); Exit-InstanciaUnica })
[void]$ventana.ShowDialog()
