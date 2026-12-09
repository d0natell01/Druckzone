<# : Druckzone - Start per Doppelklick
@echo off
set "DRUCKZONE=%~f0"
if exist "%~f0.fehler.txt" del "%~f0.fehler.txt"
set "DZBOOT=$ErrorActionPreference='Stop'; try { Invoke-Expression (Get-Content -Raw -LiteralPath $env:DRUCKZONE) } catch { (($_ | Out-String) + $_.ScriptStackTrace) | Set-Content -LiteralPath ($env:DRUCKZONE + '.fehler.txt') }"
powershell -NoProfile -WindowStyle Hidden -Command "Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile -ExecutionPolicy Bypass -Command Invoke-Expression $env:DZBOOT'"
exit /b
#>

# ---------------------------------------------------------------
# Druckzone: Dateien oder Ordner auf das Feld ziehen. Alle Dateien
# erscheinen in der Liste und werden nacheinander auf dem
# Windows-Standarddrucker gedruckt. Waehrend des Druckens koennen
# jederzeit weitere Dateien hinzugefuegt werden.
# ---------------------------------------------------------------

# Nur eine Instanz zulassen (z.B. Autostart + Doppelklick)
$dzCreated = $false
$dzMutex = New-Object System.Threading.Mutex($true, 'Druckzone_Instanz', [ref]$dzCreated)
if (-not $dzCreated) { return }

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Drawing

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class DZNative {
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L; public int T; public int R; public int B; }
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int k);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
    public static bool CursorInside(IntPtr h) {
        POINT p; RECT r;
        if (!GetCursorPos(out p) || !GetWindowRect(h, out r)) return false;
        return p.X >= r.L && p.X < r.R && p.Y >= r.T && p.Y < r.B;
    }
    public static bool Down(int k) { return (GetAsyncKeyState(k) & 0x8000) != 0; }
    public static void ClickThrough(IntPtr h, bool on) {
        int s = GetWindowLong(h, -20);
        if (on) s |= 0x20; else s &= ~0x20;
        SetWindowLong(h, -20, s);
    }
}
'@

$WaitSeconds = 40      # max. Wartezeit pro Dokument, bis das naechste gestartet wird
$ImageExt    = @('.jpg', '.jpeg', '.png', '.bmp', '.gif', '.tif', '.tiff')

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="Druckzone" Width="330" Height="420"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="True" AllowDrop="True" ResizeMode="NoResize"
        FontFamily="Consolas">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Foreground" Value="#6F8478"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="Transparent" Padding="5,2">
              <ContentPresenter/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True">
          <Setter Property="Foreground" Value="#FFFFFF"/>
        </Trigger>
      </Style.Triggers>
    </Style>
  </Window.Resources>
  <Border Name="Box" CornerRadius="6" Background="#F00F1412" BorderBrush="#2F4A3A" BorderThickness="1">
    <Grid Margin="14,10,14,12">
      <Grid.RowDefinitions>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>

      <DockPanel Grid.Row="0">
        <Button Name="BtnClose" DockPanel.Dock="Right" Content="x" ToolTip="Schliessen"/>
        <Button Name="BtnClear" DockPanel.Dock="Right" Content="leeren" ToolTip="Fehler-Eintraege entfernen"/>
        <Button Name="BtnAuto" DockPanel.Dock="Right" Content="autostart: aus"
                ToolTip="Druckzone beim Windows-Start automatisch oeffnen (klicken zum Umschalten)"/>
        <TextBlock Text="DRUCKZONE" Foreground="#3DDC84" FontSize="12" FontWeight="Bold"
                   VerticalAlignment="Center"/>
      </DockPanel>

      <StackPanel Grid.Row="1" Margin="0,10,0,0">
        <TextBlock Name="TxtMain" Text="STATUS: BEREIT" Foreground="#E3EAE6" FontSize="14" FontWeight="Bold"/>
        <TextBlock Name="TxtSub" Text="" Foreground="#6F8478" FontSize="11" Margin="0,2,0,0"
                   TextTrimming="CharacterEllipsis"/>
      </StackPanel>

      <StackPanel Grid.Row="2" Margin="0,12,0,0">
        <TextBlock Text="AKTUELLES DOKUMENT" Foreground="#6F8478" FontSize="10"/>
        <TextBlock Name="TxtCur" Text="-" Foreground="#3DDC84" FontSize="13" FontWeight="Bold"
                   Margin="0,3,0,0" TextWrapping="Wrap" MaxHeight="34" TextTrimming="CharacterEllipsis"/>
      </StackPanel>

      <ProgressBar Name="Bar" Grid.Row="3" Height="3" Margin="0,10,0,10" Minimum="0" Maximum="1" Value="0"
                   Background="#1D2622" Foreground="#3DDC84" BorderThickness="0"/>

      <Border Grid.Row="4" CornerRadius="4" Background="#40000000" Padding="8,5">
        <Grid>
          <TextBlock Name="TxtHint" Text="Dateien hier ablegen" Foreground="#6F8478" FontSize="13"
                     HorizontalAlignment="Center" VerticalAlignment="Center" TextAlignment="Center"
                     TextWrapping="Wrap"/>
          <ScrollViewer Name="Scroll" VerticalScrollBarVisibility="Hidden" HorizontalScrollBarVisibility="Disabled">
            <StackPanel Name="List"/>
          </ScrollViewer>
        </Grid>
      </Border>

      <TextBlock Grid.Row="5" Text="Strg halten = Feld mit der Maus bedienen" Foreground="#4C5C54"
                 FontSize="10" Margin="0,8,0,0" HorizontalAlignment="Center"/>
    </Grid>
  </Border>
</Window>
'@

$win      = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$box      = $win.FindName('Box')
$txtMain  = $win.FindName('TxtMain')
$txtSub   = $win.FindName('TxtSub')
$txtHint  = $win.FindName('TxtHint')
$txtCur   = $win.FindName('TxtCur')
$list     = $win.FindName('List')
$bar      = $win.FindName('Bar')
$btnClose = $win.FindName('BtnClose')
$btnClear = $win.FindName('BtnClear')
$btnAuto  = $win.FindName('BtnAuto')

# Jeder Eintrag: @{ Path; Name; State (wait|print|ok|err); Tb (TextBlock) }
$items = New-Object System.Collections.ArrayList
$st = @{ Cur = $null; Proc = $null; Started = $null; Known = @(); Printed = 0 }

$conv = New-Object Windows.Media.BrushConverter
$brush = @{
    idle  = $conv.ConvertFromString('#2F4A3A')
    drop  = $conv.ConvertFromString('#3DDC84')
    wait  = $conv.ConvertFromString('#8FA398')
    print = $conv.ConvertFromString('#FFFFFF')
    ok    = $conv.ConvertFromString('#3DDC84')
    err   = $conv.ConvertFromString('#E06C6C')
}
$symbol = @{
    wait  = '[ .. ]'
    print = '[ >> ]'
    ok    = '[ OK ]'
    err   = '[FAIL]'
}

function Get-DefaultPrinter {
    try { (Get-CimInstance Win32_Printer -Filter "Default=true" -ErrorAction Stop | Select-Object -First 1).Name }
    catch { $null }
}

function Get-JobIds {
    try { @(Get-CimInstance Win32_PrintJob -ErrorAction Stop | ForEach-Object { $_.Name }) }
    catch { @() }
}

function Set-State($entry, $state, $msg) {
    $entry.State = $state
    $tb = $entry.Tb
    $text = "$($symbol[$state]) $($entry.Name)"
    if ($msg) { $text += "  -  $msg"; $tb.ToolTip = "$($entry.Path)`n$msg" }
    $tb.Text = $text
    $tb.Foreground = $brush[$state]
    if ($state -eq 'print') { $tb.FontWeight = 'Bold'; $tb.BringIntoView() } else { $tb.FontWeight = 'Normal' }
}

function Add-Entry($path) {
    $tb = New-Object Windows.Controls.TextBlock
    $tb.FontSize = 12
    $tb.Margin = '0,2,0,2'
    $tb.TextTrimming = 'CharacterEllipsis'
    $tb.ToolTip = $path
    $entry = @{ Path = $path; Name = [IO.Path]::GetFileName($path); State = 'wait'; Tb = $tb }
    Set-State $entry 'wait' $null
    [void]$list.Children.Add($tb)
    [void]$items.Add($entry)
}

# Gedruckte Dokumente verschwinden aus der Liste, Fehler bleiben stehen.
function Complete-Entry($entry) {
    $st.Printed++
    $list.Children.Remove($entry.Tb)
    $items.Remove($entry)
}

function Test-Idle {
    (-not $st.Cur) -and (@($items | Where-Object { $_.State -eq 'wait' }).Count -eq 0)
}

function Update-Header {
    $waiting = @($items | Where-Object { $_.State -eq 'wait' }).Count
    $errors  = @($items | Where-Object { $_.State -eq 'err' }).Count
    $total   = $st.Printed + $items.Count
    $done    = $st.Printed + $errors

    if ($items.Count -eq 0) { $txtHint.Visibility = 'Visible' } else { $txtHint.Visibility = 'Collapsed' }

    if ($st.Cur) {
        $txtMain.Text = "STATUS: DRUCKE $($done + 1)/$total"
        $txtSub.Text  = "QUEUE: $waiting wartend"
        $txtCur.Text  = $st.Cur.Name
    }
    elseif ($total -gt 0 -and $waiting -eq 0) {
        $txtMain.Text = "STATUS: FERTIG $($done - $errors)/$total"
        if ($errors -gt 0) { $txtSub.Text = "$errors FEHLER - Details: Maus auf Eintrag" }
        else { $txtSub.Text = 'QUEUE: leer' }
        $txtCur.Text = '-'
    }
    else {
        $txtMain.Text = 'STATUS: BEREIT'
        $p = Get-DefaultPrinter
        if ($p) { $txtSub.Text = "PRINTER: $p" } else { $txtSub.Text = 'PRINTER: kein Standarddrucker!' }
        $txtCur.Text = '-'
    }

    if ($total -gt 0) { $bar.Value = $done / $total } else { $bar.Value = 0 }
}

function Print-Image($path) {
    $img = [Drawing.Image]::FromFile($path)
    try {
        $doc = New-Object Drawing.Printing.PrintDocument
        $doc.DocumentName = [IO.Path]::GetFileName($path)
        $doc.PrintController = New-Object Drawing.Printing.StandardPrintController
        $doc.DefaultPageSettings.Landscape = ($img.Width -gt $img.Height)
        $doc.Add_PrintPage({
            param($s, $e)
            $b = $e.MarginBounds
            $r = [Math]::Min($b.Width / $img.Width, $b.Height / $img.Height)
            $w = [int]($img.Width * $r)
            $h = [int]($img.Height * $r)
            $x = $b.Left + [int](($b.Width - $w) / 2)
            $y = $b.Top + [int](($b.Height - $h) / 2)
            $e.Graphics.DrawImage($img, $x, $y, $w, $h)
        }.GetNewClosure())
        $doc.Print()
    }
    finally { $img.Dispose() }
}

function Start-Next($entry) {
    $f   = $entry.Path
    $ext = [IO.Path]::GetExtension($f).ToLower()
    Set-State $entry 'print' $null
    $txtCur.Text = $entry.Name
    try { $win.Dispatcher.Invoke([Action]{ }, [Windows.Threading.DispatcherPriority]::Render) } catch { }

    try {
        if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw 'Datei nicht gefunden' }

        if ($ImageExt -contains $ext) {
            Print-Image $f
            Complete-Entry $entry
            return
        }

        $psi = New-Object System.Diagnostics.ProcessStartInfo $f
        if (@($psi.Verbs) -notcontains 'print') { throw 'kein Programm mit Druckfunktion' }
        $psi.Verb = 'print'
        $psi.UseShellExecute = $true
        $psi.WindowStyle = 'Hidden'
        $psi.WorkingDirectory = [IO.Path]::GetDirectoryName($f)

        $st.Known   = Get-JobIds
        $st.Proc    = [System.Diagnostics.Process]::Start($psi)
        $st.Started = Get-Date
        $st.Cur     = $entry
    }
    catch {
        Set-State $entry 'err' $_.Exception.Message
    }
}

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(300)
$timer.Add_Tick({
    try {
        if ($st.Cur) {
            $elapsed = ((Get-Date) - $st.Started).TotalSeconds
            $finished = $false
            if ($st.Proc -and $st.Proc.HasExited -and $elapsed -ge 2) { $finished = $true }
            elseif ($elapsed -ge $WaitSeconds) { $finished = $true }
            else {
                $new = @(Get-JobIds | Where-Object { $st.Known -notcontains $_ })
                if ($new.Count -gt 0 -and $elapsed -ge 1) { $finished = $true }
            }
            if ($finished) {
                Complete-Entry $st.Cur
                $st.Cur = $null
                $st.Proc = $null
                Update-Header
            }
        }
        else {
            $next = $items | Where-Object { $_.State -eq 'wait' } | Select-Object -First 1
            if ($next) {
                Start-Next $next
                Update-Header
            }
        }
    }
    catch {
        if ($st.Cur) { Set-State $st.Cur 'err' $_.Exception.Message }
        $st.Cur = $null
        $st.Proc = $null
        Update-Header
    }
})

$win.Add_DragEnter({
    param($s, $e)
    if ($e.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) {
        $e.Effects = [Windows.DragDropEffects]::Copy
        $box.BorderBrush = $brush.drop
    } else {
        $e.Effects = [Windows.DragDropEffects]::None
    }
    $e.Handled = $true
})

$win.Add_DragLeave({ $box.BorderBrush = $brush.idle })

$win.Add_Drop({
    param($s, $e)
    $box.BorderBrush = $brush.idle
    if (-not $e.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) { return }

    $files = foreach ($p in $e.Data.GetData([Windows.DataFormats]::FileDrop)) {
        if (Test-Path -LiteralPath $p -PathType Container) {
            Get-ChildItem -LiteralPath $p -File -Recurse | ForEach-Object { $_.FullName }
        } else { $p }
    }
    if (Test-Idle) { $st.Printed = 0 }
    foreach ($f in @($files | Sort-Object)) { Add-Entry $f }
    Update-Header
})

$btnClear.Add_Click({
    foreach ($entry in @($items | Where-Object { $_.State -eq 'ok' -or $_.State -eq 'err' })) {
        $list.Children.Remove($entry.Tb)
        $items.Remove($entry)
    }
    if (Test-Idle) { $st.Printed = 0 }
    Update-Header
})

$win.Add_MouseLeftButtonDown({ try { $win.DragMove() } catch {} })
$btnClose.Add_Click({ $win.Close() })
$win.Add_Closed({ $timer.Stop(); $hoverTimer.Stop() })

# Startposition: unten rechts
$area = [Windows.SystemParameters]::WorkArea
$win.Left = $area.Right - $win.Width - 20
$win.Top  = $area.Bottom - $win.Height - 20

# Autostart: Verknuepfung im Windows-Autostart-Ordner. Beim ersten Start wird
# sie automatisch angelegt; per Knopf "autostart" laesst sie sich abschalten.
$autoLnk    = Join-Path ([Environment]::GetFolderPath('Startup')) 'Druckzone.lnk'
$autoCfgDir = Join-Path $env:APPDATA 'Druckzone'
$autoOff    = Join-Path $autoCfgDir 'autostart.aus'

function Set-Autostart($on) {
    try {
        if (-not (Test-Path -LiteralPath $autoCfgDir)) { [void](New-Item -ItemType Directory -Path $autoCfgDir -Force) }
        if ($on) {
            $shell = New-Object -ComObject WScript.Shell
            $lnk = $shell.CreateShortcut($autoLnk)
            $lnk.TargetPath = $env:DRUCKZONE
            $lnk.WorkingDirectory = [IO.Path]::GetDirectoryName($env:DRUCKZONE)
            $lnk.WindowStyle = 7
            $lnk.Description = 'Druckzone'
            $lnk.Save()
            if (Test-Path -LiteralPath $autoOff) { Remove-Item -LiteralPath $autoOff -Force }
        }
        else {
            if (Test-Path -LiteralPath $autoLnk) { Remove-Item -LiteralPath $autoLnk -Force }
            Set-Content -LiteralPath $autoOff -Value 'aus'
        }
    }
    catch { }
    if (Test-Path -LiteralPath $autoLnk) { $btnAuto.Content = 'autostart: an' } else { $btnAuto.Content = 'autostart: aus' }
}

if ($env:DRUCKZONE) { Set-Autostart (-not (Test-Path -LiteralPath $autoOff)) }
$btnAuto.Add_Click({ Set-Autostart (-not (Test-Path -LiteralPath $autoLnk)) })

# Ausblenden, wenn die Maus ohne gedrueckte Taste ueber das Feld faehrt.
# Sichtbar bleibt es, wenn beim Hineinfahren eine Maustaste gedrueckt ist
# (Dateien werden gezogen) oder Strg gehalten wird.
$hover = @{ Hwnd = [IntPtr]::Zero; Mode = 'out' }

function Set-Hidden($hidden) {
    if ($hidden) { $win.Opacity = 0 } else { $win.Opacity = 1 }
    [DZNative]::ClickThrough($hover.Hwnd, [bool]$hidden)
}

$hoverTimer = New-Object Windows.Threading.DispatcherTimer
$hoverTimer.Interval = [TimeSpan]::FromMilliseconds(80)
$hoverTimer.Add_Tick({
    try {
        if ($hover.Hwnd -eq [IntPtr]::Zero) { return }
        $inside = [DZNative]::CursorInside($hover.Hwnd)
        if (-not $inside) {
            if ($hover.Mode -eq 'hide') { Set-Hidden $false }
            $hover.Mode = 'out'
            return
        }
        $button = [DZNative]::Down(1) -or [DZNative]::Down(2)
        $ctrl   = [DZNative]::Down(0x11)
        if ($hover.Mode -eq 'out') {
            if ($button -or $ctrl) { $hover.Mode = 'keep' }
            else { $hover.Mode = 'hide'; Set-Hidden $true }
        }
        elseif ($hover.Mode -eq 'hide' -and $ctrl) {
            $hover.Mode = 'keep'
            Set-Hidden $false
        }
    }
    catch { }
})

$win.Add_Loaded({
    [void]$win.Activate()
    $hover.Hwnd = (New-Object Windows.Interop.WindowInteropHelper $win).Handle
    $hoverTimer.Start()
})
Update-Header
$timer.Start()
$ErrorActionPreference = 'Continue'
[void]$win.ShowDialog()
