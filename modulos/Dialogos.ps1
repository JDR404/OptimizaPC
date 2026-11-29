# Ventanas de confirmacion y aviso. Solo interfaz: lo carga OptimizaPC.ps1.

$script:XamlDialogo = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="600" SizeToContent="Height" ResizeMode="NoResize" ShowInTaskbar="False"
        Background="#FFFFFF" FontFamily="Segoe UI" FontSize="13" UseLayoutRounding="True">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="MinWidth" Value="110"/>
      <Setter Property="Padding" Value="18,9"/>
      <Setter Property="Margin" Value="10,0,0,0"/>
      <Setter Property="Background" Value="#FFFFFF"/>
      <Setter Property="Foreground" Value="#22313F"/>
      <Setter Property="BorderBrush" Value="#B8C2CC"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Fondo" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="1" CornerRadius="6" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Fondo" Property="Opacity" Value="0.85"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Fondo" Property="BorderBrush" Value="#1B3A57"/><Setter TargetName="Fondo" Property="BorderThickness" Value="2"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <StackPanel>
    <Border x:Name="Cabecera" Padding="24,18">
      <DockPanel>
        <Border x:Name="Circulo" DockPanel.Dock="Left" Width="40" Height="40" CornerRadius="20" Margin="0,0,14,0" VerticalAlignment="Top">
          <TextBlock x:Name="Icono" Foreground="White" FontSize="20" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <StackPanel VerticalAlignment="Center">
          <TextBlock x:Name="Titulo" FontSize="19" FontWeight="Bold" Foreground="#16232F" TextWrapping="Wrap"/>
          <TextBlock x:Name="Resumen" FontSize="14" Foreground="#43515F" Margin="0,3,0,0" TextWrapping="Wrap"/>
        </StackPanel>
      </DockPanel>
    </Border>
    <ScrollViewer x:Name="Cuerpo" VerticalScrollBarVisibility="Auto" Padding="24,0">
      <StackPanel Margin="0,14,0,0">
        <TextBlock x:Name="Mensaje" TextWrapping="Wrap" LineHeight="20" Foreground="#22313F" Margin="0,0,0,6"/>
        <ItemsControl x:Name="Lista">
          <ItemsControl.ItemTemplate>
            <DataTemplate>
              <Border BorderBrush="#DDE3E9" BorderThickness="1" CornerRadius="8" Padding="14,10" Margin="0,0,0,8" Background="#FAFBFC">
                <StackPanel>
                  <DockPanel>
                    <TextBlock DockPanel.Dock="Right" Text="{Binding Tamano}" FontSize="14" FontWeight="Bold" Foreground="#16232F" Margin="12,0,0,0"/>
                    <TextBlock Text="{Binding Nombre}" FontSize="14" FontWeight="SemiBold" Foreground="#16232F" TextTrimming="CharacterEllipsis"/>
                  </DockPanel>
                  <TextBlock x:Name="Ruta" Text="{Binding Detalle}" Foreground="#6B7885" FontSize="12" TextWrapping="Wrap" Margin="0,2,0,0"/>
                  <TextBlock x:Name="Nota" Text="{Binding Nota}" Foreground="#8A5300" FontSize="12" TextWrapping="Wrap" Margin="0,5,0,0"/>
                </StackPanel>
              </Border>
              <DataTemplate.Triggers>
                <DataTrigger Binding="{Binding Detalle}" Value=""><Setter TargetName="Ruta" Property="Visibility" Value="Collapsed"/></DataTrigger>
                <DataTrigger Binding="{Binding Nota}" Value=""><Setter TargetName="Nota" Property="Visibility" Value="Collapsed"/></DataTrigger>
              </DataTemplate.Triggers>
            </DataTemplate>
          </ItemsControl.ItemTemplate>
        </ItemsControl>
        <TextBlock x:Name="Mas" Foreground="#6B7885" Margin="2,0,0,6"/>
      </StackPanel>
    </ScrollViewer>
    <StackPanel x:Name="Alertas" Margin="24,4,24,0"/>
    <Border Background="#F4F6F8" Padding="24,14" Margin="0,14,0,0">
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
        <Button x:Name="BtnNo"/>
        <Button x:Name="BtnSi"/>
      </StackPanel>
    </Border>
  </StackPanel>
</Window>
'@

# Fila de la lista de un dialogo.
function New-Fila([string]$Nombre, [string]$Tamano, [string]$Detalle, [string]$Nota) {
    [pscustomobject]@{ Nombre = $Nombre; Tamano = $Tamano; Detalle = $Detalle; Nota = $Nota }
}

# Devuelve $true solo si se pulsa el boton de aceptar. Cerrar o Esc equivale a cancelar.
function Show-Dialogo {
    param(
        [ValidateSet('Peligro', 'Pregunta', 'Info')][string]$Tipo = 'Info',
        [string]$Titulo, [string]$Resumen, [string]$Mensaje,
        [object[]]$Filas, [string[]]$Alertas,
        [string]$Aceptar = 'Entendido', [string]$Cancelar,
        $Duena, [scriptblock]$AlMostrar
    )
    [xml]$x = $script:XamlDialogo
    $d = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $x))
    $pincel = New-Object Windows.Media.BrushConverter
    $color = @{ Peligro = @('#FDECEC', '#B3261E', '!'); Pregunta = @('#E8F1FB', '#1F5F99', '?'); Info = @('#E8F1FB', '#1F5F99', 'i') }[$Tipo]
    $c = @{}
    foreach ($n in 'Cabecera', 'Circulo', 'Icono', 'Titulo', 'Resumen', 'Cuerpo', 'Mensaje', 'Lista', 'Mas', 'Alertas', 'BtnNo', 'BtnSi') { $c[$n] = $d.FindName($n) }

    $d.Title = 'OptimizaPC'
    $c.Cabecera.Background = $pincel.ConvertFromString($color[0])
    $c.Circulo.Background = $pincel.ConvertFromString($color[1])
    $c.Icono.Text = $color[2]
    $c.Titulo.Text = $Titulo
    foreach ($par in @(@('Resumen', $Resumen), @('Mensaje', $Mensaje))) {
        $c[$par[0]].Text = $par[1]
        if (-not $par[1]) { $c[$par[0]].Visibility = 'Collapsed' }
    }
    $visibles = @($Filas | Where-Object { $_ } | Select-Object -First 50)
    $c.Lista.ItemsSource = $visibles
    $resto = @($Filas | Where-Object { $_ }).Count - $visibles.Count
    if ($resto -gt 0) { $c.Mas.Text = "... y $resto más" } else { $c.Mas.Visibility = 'Collapsed' }
    $c.Cuerpo.MaxHeight = [math]::Max(120, [math]::Min(340, [Windows.SystemParameters]::WorkArea.Height - 330))
    if (-not $Mensaje -and -not $visibles) { $c.Cuerpo.Visibility = 'Collapsed' }

    foreach ($a in $Alertas | Where-Object { $_ }) {
        $caja = New-Object Windows.Controls.Border
        $caja.Background = $pincel.ConvertFromString('#FFF4DB'); $caja.BorderBrush = $pincel.ConvertFromString('#F0C36D')
        $caja.BorderThickness = '1'; $caja.CornerRadius = '8'; $caja.Padding = '14,9'; $caja.Margin = '0,6,0,0'
        $t = New-Object Windows.Controls.TextBlock
        $t.Text = $a; $t.TextWrapping = 'Wrap'; $t.Foreground = $pincel.ConvertFromString('#6B4200'); $t.FontWeight = 'SemiBold'
        $caja.Child = $t
        [void]$c.Alertas.Children.Add($caja)
    }

    $c.BtnSi.Content = $Aceptar
    $c.BtnSi.Background = $pincel.ConvertFromString($color[1]); $c.BtnSi.BorderBrush = $c.BtnSi.Background
    $c.BtnSi.Foreground = [Windows.Media.Brushes]::White
    $c.BtnSi.Add_Click({ [Windows.Window]::GetWindow($this).DialogResult = $true })
    if ($Cancelar) { $c.BtnNo.Content = $Cancelar; $c.BtnNo.IsCancel = $true }
    else { $c.BtnNo.Visibility = 'Collapsed'; $c.BtnSi.IsCancel = $true }
    # En acciones que borran, Enter cancela.
    $inicial = if ($Tipo -eq 'Peligro' -and $Cancelar) { $c.BtnNo } else { $c.BtnSi }
    $inicial.IsDefault = $true
    $d.Tag = @{ Inicial = $inicial; Prueba = $AlMostrar }
    $d.Add_ContentRendered({
        [void]$this.Tag.Inicial.Focus()
        if ($this.Tag.Prueba) { & $this.Tag.Prueba $this }
    })
    if ($Duena -and $Duena.IsVisible) { $d.Owner = $Duena; $d.WindowStartupLocation = 'CenterOwner' }
    else { $d.WindowStartupLocation = 'CenterScreen' }
    [bool]$d.ShowDialog()
}
