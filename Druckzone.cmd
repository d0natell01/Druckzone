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
# erscheinen in der Liste und werden nacheinander gedruckt. Waehrend
# des Druckens koennen jederzeit weitere Dateien hinzugefuegt werden.
#
# Es kann mehrere Felder geben, jedes mit eigenem Drucker. Ein Feld kann
# auch auf mehreren Druckern gleichzeitig drucken. Jedes Feld
# laeuft als eigener Prozess; seine Einstellungen (Drucker, Position)
# liegen in %APPDATA%\Druckzone\zone-<Nr>.json.
# ---------------------------------------------------------------

$cfgDir = Join-Path $env:APPDATA 'Druckzone'
if (-not (Test-Path -LiteralPath $cfgDir)) { [void](New-Item -ItemType Directory -Path $cfgDir -Force) }

# Nummern aller eingerichteten Felder (zone-1.json, zone-2.json, ...)
function Get-ZoneIds {
    $ids = @()
    foreach ($f in @(Get-ChildItem -LiteralPath $cfgDir -Filter 'zone-*.json' -File -ErrorAction SilentlyContinue)) {
        if ($f.BaseName -match '^zone-(\d+)$') { $ids += [int]$Matches[1] }
    }
    @($ids | Sort-Object)
}

# Ein Feld als eigenen (unsichtbaren) PowerShell-Prozess starten
function Start-Zone($id) {
    if (-not $env:DZBOOT) { return }
    $old = $env:DZ_ID
    $env:DZ_ID = "$id"
    try {
        Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile -ExecutionPolicy Bypass -Command Invoke-Expression $env:DZBOOT'
    }
    finally { $env:DZ_ID = $old }
}

# Start per Doppelklick/Autostart: alle Felder starten. Start mit DZ_ID: genau dieses Feld.
$dzId = 1
if ($env:DZ_ID) { $dzId = [int]$env:DZ_ID }
else {
    try { Remove-Item -LiteralPath (Join-Path $cfgDir 'beenden.flag') -Force -ErrorAction SilentlyContinue } catch { }
    $dzAll = @(Get-ZoneIds)
    if ($dzAll.Count -eq 0) { $dzAll = @(1) }
    foreach ($dzOther in @($dzAll | Select-Object -Skip 1)) { Start-Zone $dzOther }
    $dzId = $dzAll[0]
}

# Jedes Feld nur einmal zulassen (z.B. Autostart + Doppelklick)
$dzCreated = $false
$dzMutex = New-Object System.Threading.Mutex($true, "Druckzone_Instanz_$dzId", [ref]$dzCreated)
if (-not $dzCreated) { return }

$cfgFile = Join-Path $cfgDir "zone-$dzId.json"

# Diagnose-Protokoll neben dieser Datei (hilft bei der Fehlersuche).
# Es wird nur geschrieben, wenn die Datei "Druckzone-Protokoll-<Nr>.txt" bereits
# existiert: leere Datei anlegen = einschalten, Datei loeschen = ausschalten.
$dzLogFile = $null
if ($env:DRUCKZONE) {
    $dzLogFile = Join-Path ([IO.Path]::GetDirectoryName($env:DRUCKZONE)) "Druckzone-Protokoll-$dzId.txt"
    if (-not (Test-Path -LiteralPath $dzLogFile)) { $dzLogFile = $null }
    else { try { if ((Get-Item -LiteralPath $dzLogFile).Length -gt 300KB) { Clear-Content -LiteralPath $dzLogFile } } catch { } }
}
function Write-DzLog($text) {
    if (-not $dzLogFile) { return }
    try { Add-Content -LiteralPath $dzLogFile -Value ("{0:dd.MM. HH:mm:ss.f}  {1}" -f (Get-Date), $text) -Encoding UTF8 } catch { }
}
Write-DzLog "=== Start Feld $dzId ==="
# Printers: Liste der Drucker dieses Feldes ('' = Windows-Standarddrucker)
# Hosts:    fest eingetragene Netzwerkadressen, Schluessel = Druckername
$cfg = @{ Printers = @(''); Hosts = @{}; Left = $null; Top = $null }
try {
    if (Test-Path -LiteralPath $cfgFile) {
        $dzJson = Get-Content -Raw -LiteralPath $cfgFile | ConvertFrom-Json
        $dzList = @()
        if ($null -ne $dzJson.Printers) { foreach ($dzN in @($dzJson.Printers)) { $dzList += [string]$dzN } }
        elseif ($null -ne $dzJson.Printer) { $dzList += [string]$dzJson.Printer }      # altes Format
        if ($dzList.Count -gt 0) { $cfg.Printers = @($dzList | Select-Object -Unique) }
        if ($dzJson.Hosts) {
            foreach ($dzP in $dzJson.Hosts.PSObject.Properties) { if ($dzP.Name -and $dzP.Value) { $cfg.Hosts[[string]$dzP.Name] = [string]$dzP.Value } }
        }
        elseif ($dzJson.Host -and $dzJson.Printer) { $cfg.Hosts[[string]$dzJson.Printer] = [string]$dzJson.Host }   # altes Format
        if ($null -ne $dzJson.Left) { $cfg.Left = [double]$dzJson.Left }
        if ($null -ne $dzJson.Top)  { $cfg.Top  = [double]$dzJson.Top }
    }
}
catch { }

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Drawing, System.Windows.Forms, Microsoft.VisualBasic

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
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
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
        Title="Druckzone" Width="330" Height="440"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" AllowDrop="True" ResizeMode="NoResize"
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
        <Button Name="BtnClose" DockPanel.Dock="Right" Content="x" ToolTip="Feld schliessen (bei mehreren Feldern: dieses Feld entfernen)"/>
        <Button Name="BtnClear" DockPanel.Dock="Right" Content="leeren" ToolTip="Fehler-Eintraege entfernen"/>
        <Button Name="BtnAuto" DockPanel.Dock="Right" Content="autostart: aus"
                ToolTip="Druckzone beim Windows-Start automatisch oeffnen (klicken zum Umschalten)"/>
        <Button Name="BtnAdd" DockPanel.Dock="Right" Content="+ feld"
                ToolTip="Weiteres Feld hinzufuegen, z.B. fuer einen anderen Drucker"/>
        <TextBlock Name="TxtTitle" Text="DRUCKZONE" Foreground="#3DDC84" FontSize="12" FontWeight="Bold"
                   VerticalAlignment="Center"/>
      </DockPanel>

      <StackPanel Grid.Row="1" Margin="0,8,0,0">
        <Button Name="BtnPrinter" HorizontalAlignment="Left" Margin="-5,0,0,4" FontSize="12" MaxWidth="305"
                Foreground="#3DDC84" ToolTip="Klicken, um den Drucker dieses Feldes zu waehlen">
          <TextBlock Name="TxtPrinter" Text="DRUCKER: -" TextTrimming="CharacterEllipsis"/>
        </Button>
        <TextBlock Name="TxtMain" Text="STATUS: BEREIT" Foreground="#E3EAE6" FontSize="14" FontWeight="Bold"/>
        <TextBlock Name="TxtSub" Text="" Foreground="#6F8478" FontSize="11" Margin="0,2,0,0"
                   TextTrimming="CharacterEllipsis"/>
        <TextBlock Name="TxtWarn" Text="" Foreground="#F0B040" FontSize="11" FontWeight="Bold" Margin="0,4,0,0"
                   TextWrapping="Wrap" Visibility="Collapsed"/>
      </StackPanel>

      <StackPanel Grid.Row="2" Margin="0,12,0,0">
        <TextBlock Name="TxtCurLabel" Text="AKTUELLES DOKUMENT" Foreground="#6F8478" FontSize="10"/>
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

      <StackPanel Grid.Row="5" Margin="0,8,0,0">
        <TextBlock Name="TxtPdf" Text="" Foreground="#4C5C54" FontSize="10" HorizontalAlignment="Center"
                   TextTrimming="CharacterEllipsis"/>
        <TextBlock Text="Strg halten = Feld mit der Maus bedienen" Foreground="#4C5C54"
                   FontSize="10" Margin="0,2,0,0" HorizontalAlignment="Center"/>
      </StackPanel>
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
$txtCurLabel = $win.FindName('TxtCurLabel')
$txtWarn  = $win.FindName('TxtWarn')
$txtPdf   = $win.FindName('TxtPdf')
$list     = $win.FindName('List')
$bar      = $win.FindName('Bar')
$btnClose = $win.FindName('BtnClose')
$btnClear = $win.FindName('BtnClear')
$btnAuto  = $win.FindName('BtnAuto')
$btnAdd   = $win.FindName('BtnAdd')
$btnPrinter = $win.FindName('BtnPrinter')
$txtPrinter = $win.FindName('TxtPrinter')
$txtTitle = $win.FindName('TxtTitle')
if ($dzId -gt 1) { $txtTitle.Text = "DRUCKZONE $dzId" }

# Jeder Eintrag: @{ Path; Name; State (wait|print|ok|err); Tb (TextBlock) }
$items = New-Object System.Collections.ArrayList
$st = @{ Cur = $null; Proc = $null; Started = $null; Known = @(); Printed = 0; Jobs = @(); LastActive = $null; Dirty = $false; Grace = 8; Sumatra = $false; Tick = 0; Removed = $false; UserClose = $false; StartedAt = (Get-Date); Seq = 0; PageInDoc = 0
         }

# Drucker dieses Feldes als Objekte:
#   Key ('' = Standarddrucker), Name (tatsaechlicher Name), Missing, PageInDoc, Snmp (Seitenzaehler-Abfrage)
$printers = New-Object System.Collections.ArrayList
function New-PrinterObject($key) {
    @{ Key = [string]$key; Name = $null; Resolved = $null; Missing = $false; PageInDoc = 0
       Snmp = @{ Host = $null; Ok = $false; Fails = 0; Counter = $null; Status = $null; Base = $null; LastChange = (Get-Date); NextPoll = (Get-Date) } }
}

# Alle Drucker, die das Feld betreffen: die eingestellten und solche, fuer die noch Eintraege in der Liste stehen
function Get-AllPrinters {
    $seen = New-Object System.Collections.ArrayList
    foreach ($p in $printers) { [void]$seen.Add($p); $p }
    foreach ($e in $items) {
        if (-not $e.P) { continue }
        $known = $false
        foreach ($q in $seen) { if ([object]::ReferenceEquals($q, $e.P)) { $known = $true; break } }
        if (-not $known) { [void]$seen.Add($e.P); $e.P }
    }
}

function Get-ShortName($name) {
    $t = [string]$name
    if ($t.Length -gt 22) { $t = $t.Substring(0, 21) + '~' }
    $t
}

$conv = New-Object Windows.Media.BrushConverter
$brush = @{
    idle  = $conv.ConvertFromString('#2F4A3A')
    drop  = $conv.ConvertFromString('#3DDC84')
    wait  = $conv.ConvertFromString('#8FA398')
    print = $conv.ConvertFromString('#E3EAE6')
    spool = $conv.ConvertFromString('#3DDC84')
    buffer = $conv.ConvertFromString('#3DDC84')
    ok    = $conv.ConvertFromString('#3DDC84')
    err   = $conv.ConvertFromString('#E06C6C')
    warn  = $conv.ConvertFromString('#F0B040')
}
$symbol = @{
    wait  = '[ .. ]'   # wartet im Feld
    print = '[ -> ]'   # wird an den Drucker gesendet
    spool = '[ >> ]'   # liegt in der Windows-Druckwarteschlange
    buffer = '[ >> ]'  # an den Drucker uebergeben, Drucker druckt noch (laut Seitenzaehler)
    ok    = '[ OK ]'
    err   = '[FAIL]'
}

function Get-DefaultPrinter {
    try { (Get-CimInstance Win32_Printer -Filter "Default=true" -ErrorAction Stop | Select-Object -First 1).Name }
    catch { $null }
}

# SumatraPDF suchen: neben dieser Datei (auch portable "SumatraPDF-x.y-64.exe")
# oder in den ueblichen Installationsordnern. Ohne SumatraPDF werden PDFs
# ueber das zugeordnete Standardprogramm gedruckt.
function Find-Sumatra {
    $dirs = @()
    if ($env:DRUCKZONE) { $dirs += [IO.Path]::GetDirectoryName($env:DRUCKZONE) }
    if ($env:LOCALAPPDATA) { $dirs += (Join-Path $env:LOCALAPPDATA 'SumatraPDF') }
    if ($env:ProgramFiles) { $dirs += (Join-Path $env:ProgramFiles 'SumatraPDF') }
    if (${env:ProgramFiles(x86)}) { $dirs += (Join-Path ${env:ProgramFiles(x86)} 'SumatraPDF') }
    foreach ($d in $dirs) {
        try {
            if (Test-Path -LiteralPath $d -PathType Container) {
                $exe = Get-ChildItem -LiteralPath $d -Filter 'SumatraPDF*.exe' -File -ErrorAction Stop |
                       Where-Object { $_.Name -notmatch 'install|uninstall' } |
                       Sort-Object Name -Descending | Select-Object -First 1
                if ($exe) { return $exe.FullName }
            }
        } catch { }
    }
    return $null
}

function Update-PdfInfo {
    if (Find-Sumatra) { $t = 'PDF: SumatraPDF' } else { $t = 'PDF: Standardprogramm' }
    $ok = @($printers | Where-Object { $_.Snmp.Ok })
    $no = @($printers | Where-Object { -not $_.Snmp.Ok })
    if ($printers.Count -le 1) {
        $p = $printers | Select-Object -First 1
        if ($p -and $p.Snmp.Ok) { $t += " - Drucker meldet Seiten ($($p.Snmp.Host))" }
        elseif ($p -and $p.Snmp.Host) { $t += " - Drucker antwortet nicht ($($p.Snmp.Host))" }
        else { $t += ' - keine Drucker-Rueckmeldung' }
    }
    else { $t += " - Seiten-Rueckmeldung: $($ok.Count) von $($printers.Count) Druckern" }
    $txtPdf.Text = $t
    $tip = $t
    foreach ($p in $printers) {
        if ($p.Snmp.Ok) { $tip += "`n$($p.Name): meldet Seiten ($($p.Snmp.Host))" }
        elseif ($p.Snmp.Host) { $tip += "`n$($p.Name): antwortet nicht ($($p.Snmp.Host))" }
        else { $tip += "`n$($p.Name): keine Netzwerkadresse gefunden" }
    }
    $txtPdf.ToolTip = $tip
}

# Warnungen eines Druckers, soweit der Treiber sie an Windows meldet.
function Get-PrinterWarningFor($po) {
    if (-not $po.Name) { return 'kein Drucker eingerichtet' }
    if ($po.Missing) { return "nicht gefunden - Druck angehalten" }
    try { $p = Get-CimInstance Win32_Printer -ErrorAction Stop | Where-Object { $_.Name -eq $po.Name } | Select-Object -First 1 }
    catch { return '' }
    if (-not $p) { return '' }
    $w = New-Object System.Collections.Generic.List[string]
    $state = [int64]0
    if ($p.PrinterState) { $state = [int64]$p.PrinterState }
    $des = -1
    if ($null -ne $p.DetectedErrorState) { $des = [int]$p.DetectedErrorState }

    if ($p.WorkOffline -or ($state -band 0x80) -or $des -eq 9 -or $p.ExtendedPrinterStatus -eq 7) { $w.Add('offline') }
    if (($state -band 0x10) -or $des -eq 4) { $w.Add('kein Papier') }
    elseif ($des -eq 3) { $w.Add('wenig Papier') }
    if (($state -band 0x40000) -or $des -eq 6) { $w.Add('Toner leer') }
    elseif (($state -band 0x20000) -or $des -eq 5) { $w.Add('Toner fast leer') }
    if (($state -band 0x8) -or $des -eq 8) { $w.Add('Papierstau') }
    if (($state -band 0x400000) -or $des -eq 7) { $w.Add('Klappe offen') }
    if ($state -band 0x1) { $w.Add('angehalten') }
    if ($state -band 0x100000) { $w.Add('Eingriff noetig') }
    if ($w.Count -eq 0 -and ($state -band 0x2)) { $w.Add('Druckerfehler') }
    return ($w -join ', ')
}

# Warnungen aller Drucker des Feldes in einer Zeile
function Get-PrinterWarning {
    $parts = @()
    foreach ($po in @(Get-AllPrinters)) {
        $w = Get-PrinterWarningFor $po
        if ($w) {
            if ($po.Name) { $parts += "$(Get-ShortName $po.Name): $w" } else { $parts += $w }
        }
    }
    return ($parts -join ' | ')
}

function Update-PrinterWarning {
    $warn = Get-PrinterWarning
    if ($warn) {
        $txtWarn.Text = "WARNUNG: $warn"
        $txtWarn.Visibility = 'Visible'
        $box.BorderBrush = $brush.warn
    }
    else {
        $txtWarn.Visibility = 'Collapsed'
        if ([object]::ReferenceEquals($box.BorderBrush, $brush.warn)) { $box.BorderBrush = $brush.idle }
    }
}

# Alle Auftraege der Windows-Druckwarteschlange (Name = "Drucker, Auftragsnummer")
function Get-Jobs {
    try { @(Get-CimInstance Win32_PrintJob -ErrorAction Stop) }
    catch { @() }
}

function Get-JobIds {
    @(@(Get-Jobs) | Where-Object { $_ } | ForEach-Object { $_.Name })
}

# ---- Rueckmeldung direkt vom Drucker (SNMP) --------------------------------
# Windows meldet einen Auftrag als erledigt, sobald er im Speicher des Druckers
# liegt. Netzwerkdrucker lassen sich aber direkt fragen: Seitenzaehler und
# Status (druckt / bereit). Damit bleibt ein Dokument in der Liste, bis seine
# Seiten wirklich gedruckt sind.
# Fertige SNMP-v2c-Abfrage (Community "public"):
#   1.3.6.1.2.1.43.10.2.1.4.1.1  Seitenzaehler (prtMarkerLifeCount)
#   1.3.6.1.2.1.25.3.5.1.1.1     Druckerstatus (hrPrinterStatus: 3 bereit, 4 druckt, 5 Aufwaermen)
$SnmpHex = '303C02010104067075626C6963A02F0202445A02010002010030233010060C2B060102012B0A02010401010500300F060B2B060102011903050101010500'
$SnmpRequest = New-Object byte[] ($SnmpHex.Length / 2)
for ($i = 0; $i -lt $SnmpRequest.Length; $i++) { $SnmpRequest[$i] = [Convert]::ToByte($SnmpHex.Substring($i * 2, 2), 16) }

# Liest ein BER-Element: liefert Tag, Laenge und Position des Inhalts
function Read-Tlv([byte[]]$d, [int]$pos) {
    $tag = $d[$pos]
    $b = $d[$pos + 1]
    $pos += 2
    if ($b -lt 0x80) { $len = [int]$b }
    else {
        $n = $b -band 0x7F
        $len = 0
        for ($i = 0; $i -lt $n; $i++) { $len = ($len * 256) + $d[$pos + $i] }
        $pos += $n
    }
    return @{ Tag = [int]$tag; Len = [int]$len; Pos = [int]$pos }
}

# Wertet die Antwort aus: @{ Counter; Status } (jeweils $null, wenn nicht geliefert)
function Read-SnmpResponse([byte[]]$d) {
    $vals = New-Object System.Collections.ArrayList
    $t = Read-Tlv $d 0;      $p = $t.Pos                 # Nachricht
    $t = Read-Tlv $d $p;     $p = $t.Pos + $t.Len        # Version
    $t = Read-Tlv $d $p;     $p = $t.Pos + $t.Len        # Community
    $t = Read-Tlv $d $p;     $p = $t.Pos                 # PDU
    if ($t.Tag -ne 0xA2) { return $null }
    $t = Read-Tlv $d $p;     $p = $t.Pos + $t.Len        # Request-ID
    $t = Read-Tlv $d $p;     $p = $t.Pos + $t.Len        # Fehlerstatus
    $t = Read-Tlv $d $p;     $p = $t.Pos + $t.Len        # Fehlerindex
    $t = Read-Tlv $d $p;     $p = $t.Pos                 # Varbind-Liste
    $end = $t.Pos + $t.Len
    while ($p -lt $end) {
        $t = Read-Tlv $d $p
        $next = $t.Pos + $t.Len                          # naechstes Varbind
        $o = Read-Tlv $d $t.Pos                          # OID
        $v = Read-Tlv $d ($o.Pos + $o.Len)               # Wert
        if (@(0x02, 0x41, 0x42, 0x43, 0x46) -contains $v.Tag) {
            $num = [int64]0
            for ($i = 0; $i -lt $v.Len; $i++) { $num = ($num * 256) + $d[$v.Pos + $i] }
            [void]$vals.Add($num)
        }
        else { [void]$vals.Add($null) }
        $p = $next
    }
    $res = @{ Counter = $null; Status = $null }
    if ($vals.Count -ge 1) { $res.Counter = $vals[0] }
    if ($vals.Count -ge 2) { $res.Status = $vals[1] }
    return $res
}

function Invoke-SnmpGet($printerHost) {
    $udp = New-Object System.Net.Sockets.UdpClient
    try {
        $udp.Client.ReceiveTimeout = 400
        $udp.Connect([string]$printerHost, 161)
        [void]$udp.Send($SnmpRequest, $SnmpRequest.Length)
        $ep = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, 0)
        $resp = $udp.Receive([ref]$ep)
        return (Read-SnmpResponse $resp)
    }
    catch { Write-DzLog "SNMP $printerHost : $($_.Exception.Message)"; return $null }
    finally { $udp.Close() }
}

# Netzwerkadresse des Druckers: im Feld festgelegt, sonst aus dem Windows-Anschluss
function Get-PrinterHost($po) {
    if (-not $po.Name) { return $null }
    if ($cfg.Hosts.ContainsKey($po.Name) -and $cfg.Hosts[$po.Name]) { return $cfg.Hosts[$po.Name] }
    $ipPattern = '(?<!\d)(\d{1,3}\.){3}\d{1,3}(?!\d)'
    try {
        $p = Get-CimInstance Win32_Printer -ErrorAction Stop | Where-Object { $_.Name -eq $po.Name } | Select-Object -First 1
        if (-not $p) { Write-DzLog "Host: Drucker '$($po.Name)' nicht in Win32_Printer"; return $null }
        Write-DzLog "Host: Drucker='$($p.Name)' Port='$($p.PortName)' Location='$($p.Location)' Comment='$($p.Comment)' Treiber='$($p.DriverName)'"
        try {
            $port = Get-CimInstance Win32_TCPIPPrinterPort -ErrorAction Stop | Where-Object { $_.Name -eq $p.PortName } | Select-Object -First 1
            if ($port) { Write-DzLog "Host: TCP/IP-Port HostAddress='$($port.HostAddress)' SNMPEnabled='$($port.SNMPEnabled)'" }
            else { Write-DzLog 'Host: kein Standard-TCP/IP-Port (evtl. WSD/USB)' }
            if ($port -and $port.HostAddress) { return [string]$port.HostAddress }
        } catch { Write-DzLog "Host: Fehler TCP/IP-Port: $($_.Exception.Message)" }
        foreach ($txt in @([string]$p.PortName, [string]$p.Location, [string]$p.Comment)) {
            if ($txt -match $ipPattern) { return $Matches[0] }
        }
    }
    catch { }
    return $null
}

function Update-Snmp($po) {
    $sn = $po.Snmp
    if (-not $sn.Host) { $sn.Ok = $false; return }
    $r = Invoke-SnmpGet $sn.Host
    if ($null -eq $r -or $null -eq $r.Counter) {
        if ($r -and $sn.Fails -lt 3) { Write-DzLog "SNMP $($sn.Host): Antwort ohne Seitenzaehler (Status=$($r.Status))" }
        $sn.Fails++
        if ($sn.Fails -ge 3) { $sn.Ok = $false; $sn.NextPoll = (Get-Date).AddSeconds(60) }
        return
    }
    $sn.Fails = 0
    $sn.Ok = $true
    if ($sn.Counter -ne $r.Counter -or $sn.Status -ne $r.Status) { Write-DzLog "SNMP $($sn.Host): Zaehler=$($r.Counter) Status=$($r.Status) Basis=$($sn.Base)" }
    if ($sn.Counter -ne $r.Counter) { $sn.Counter = $r.Counter; $sn.LastChange = Get-Date }
    $sn.Status = $r.Status
}

# Adresse eines Druckers neu bestimmen und einmal abfragen
function Reset-Snmp($po) {
    $sn = $po.Snmp
    $sn.Host = Get-PrinterHost $po
    $sn.Ok = $false; $sn.Fails = 0; $sn.Counter = $null; $sn.Status = $null; $sn.Base = $null
    $sn.NextPoll = Get-Date
    if ($sn.Host) { Update-Snmp $po }
    Write-DzLog "SNMP: Drucker='$($po.Name)' Host='$($sn.Host)' Ok=$($sn.Ok) Zaehler=$($sn.Counter) Status=$($sn.Status)"
}

function Get-PrinterNames {
    try { @(Get-CimInstance Win32_Printer -ErrorAction Stop | ForEach-Object { $_.Name } | Sort-Object) }
    catch { @() }
}

# Gleicht die Drucker-Objekte mit der Einstellung des Feldes ab und loest
# '' (Standarddrucker) in den tatsaechlichen Namen auf.
function Update-Printer {
    $names = @(Get-PrinterNames)
    $default = Get-DefaultPrinter

    $wanted = New-Object System.Collections.ArrayList
    foreach ($key in @($cfg.Printers)) {
        $po = $null
        foreach ($q in $printers) { if ($q.Key -eq [string]$key) { $po = $q; break } }
        if (-not $po) { $po = New-PrinterObject $key }
        [void]$wanted.Add($po)
    }
    $printers.Clear()
    foreach ($po in $wanted) { [void]$printers.Add($po) }

    foreach ($po in @(Get-AllPrinters)) {
        if ($po.Key) { $po.Name = $po.Key; $po.Missing = ($names -notcontains $po.Key) }
        else { $po.Name = $default; $po.Missing = (-not $default) }
        if ($po.Name -ne $po.Resolved) { $po.Resolved = $po.Name; Reset-Snmp $po }
    }

    # Anzeige im Feld
    $labels = @()
    $tip = ''
    $i = 0
    foreach ($po in $printers) {
        $i++
        $n = [string]$po.Name
        if (-not $n) { $n = 'keiner' }
        if (-not $po.Key) { $n += ' (Standard)' }
        $labels += $n
        if ($printers.Count -gt 1) { $tip += "($i) $n`n" } else { $tip += "$n`n" }
    }
    if ($printers.Count -gt 1) { $txtPrinter.Text = "$($printers.Count) DRUCKER: " + ($labels -join ' + ') }
    else { $txtPrinter.Text = 'DRUCKER: ' + ($labels -join '') }
    $btnPrinter.ToolTip = $tip + 'Klicken, um Drucker zu waehlen oder einen weiteren hinzuzufuegen'
}

function Save-Config {
    if ($st.Removed) { return }
    try {
        [pscustomobject]@{ Printers = @($cfg.Printers); Hosts = $cfg.Hosts; Left = $win.Left; Top = $win.Top } |
            ConvertTo-Json | Set-Content -LiteralPath $cfgFile -Encoding UTF8
    }
    catch { }
}

# Nur diesen einen Drucker verwenden
function Set-ZonePrinter($key) {
    $cfg.Printers = @([string]$key)
    Save-Config
    Update-Printer
    Update-PrinterWarning
    Update-PdfInfo
    Update-Header
}

# Einen weiteren Drucker dazunehmen oder wieder herausnehmen: jedes Dokument
# wird dann auf allen Druckern des Feldes gedruckt.
function Switch-ZonePrinter($key) {
    $key = [string]$key
    $list = New-Object System.Collections.ArrayList
    $found = $false
    foreach ($k in @($cfg.Printers)) {
        if ([string]$k -eq $key) { $found = $true } else { [void]$list.Add([string]$k) }
    }
    if (-not $found) { [void]$list.Add($key) }
    if ($list.Count -eq 0) { [void]$list.Add('') }
    $cfg.Printers = @($list.ToArray())
    Save-Config
    Update-Printer
    Update-PrinterWarning
    Update-PdfInfo
    Update-Header
}

# Eintraege fuer das Druckermenue (Feld und Infobereich nutzen dieselbe Liste)
#   Kind: set = nur dieser Drucker, add = zusaetzlich, sep = Trennlinie, head = Ueberschrift
function Get-PrinterMenuModel {
    $keys = @($cfg.Printers | ForEach-Object { [string]$_ })
    $single = ($keys.Count -eq 1)
    @{ Kind = 'head'; Text = 'Drucken auf (nur diesen):' }
    @{ Kind = 'set'; Key = ''; Text = 'Windows-Standarddrucker'; Checked = ($single -and $keys[0] -eq '') }
    $names = @(Get-PrinterNames)
    foreach ($n in $names) { @{ Kind = 'set'; Key = $n; Text = $n; Checked = ($single -and $keys[0] -eq $n) } }
    @{ Kind = 'sep' }
    @{ Kind = 'head'; Text = 'Zusaetzlich gleichzeitig drucken auf:' }
    foreach ($n in $names) { @{ Kind = 'add'; Key = $n; Text = "+ $n"; Checked = ((-not $single) -and ($keys -contains $n)) } }
}

function Add-Zone {
    try {
        $ids = @(Get-ZoneIds)
        $new = 2
        if ($ids.Count -gt 0) { $new = ($ids | Measure-Object -Maximum).Maximum + 1 }
        $left = $win.Left - $win.Width - 10
        if ($left -lt [Windows.SystemParameters]::VirtualScreenLeft) { $left = $win.Left + $win.Width + 10 }
        [pscustomobject]@{ Printers = @(''); Hosts = @{}; Left = $left; Top = $win.Top } |
            ConvertTo-Json | Set-Content -LiteralPath (Join-Path $cfgDir "zone-$new.json") -Encoding UTF8
        Start-Zone $new
    }
    catch { }
}

# Laeuft ausser diesem noch ein anderes Feld?
function Test-OtherZoneRunning {
    foreach ($id in @(Get-ZoneIds)) {
        if ($id -eq $dzId) { continue }
        try {
            $m = [System.Threading.Mutex]::OpenExisting("Druckzone_Instanz_$id")
            $m.Dispose()
            return $true
        }
        catch { }
    }
    return $false
}

# Ein Feld schliessen. Laufen noch andere Felder, wird dieses Feld entfernt und
# oeffnet sich beim naechsten Start nicht mehr. Das letzte Feld bleibt eingerichtet.
function Close-Zone {
    $st.UserClose = $true
    $win.Close()
}

# Alle Felder beenden, ohne die Einrichtung zu aendern (naechster Start = gleicher Stand)
$quitFlag = Join-Path $cfgDir 'beenden.flag'
function Close-AllZones {
    try { Set-Content -LiteralPath $quitFlag -Value (Get-Date).ToString('o') } catch { }
    $win.Close()
}

# ---- Seitenzahl pro Dokument -------------------------------------------
# PDF: aus der Datei gelesen (Seitenbaum "/Type /Pages ... /Count n", bei
# neueren PDFs in komprimierten Objekt-Streams). Bilder: 1 Seite. Andere
# Dateien: sobald der Auftrag in der Druckwarteschlange liegt (Angabe des Treibers).
$PdfLatin1 = [Text.Encoding]::GetEncoding(28591)

function Find-PdfCount($text) {
    $max = [int64]0
    foreach ($m in [regex]::Matches($text, '/Type\s*/Pages\b')) {
        # Das Woerterbuch "<< ... >>" um den Treffer herum ausschneiden
        $from = $text.LastIndexOf('<<', $m.Index, [StringComparison]::Ordinal)
        $to   = $text.IndexOf('>>', $m.Index + $m.Length, [StringComparison]::Ordinal)
        if ($from -lt 0) { $from = [Math]::Max(0, $m.Index - 400) }
        if ($to -lt 0 -or ($to - $from) -gt 2000000) { $to = [Math]::Min($text.Length, $m.Index + $m.Length + 400) }
        $chunk = $text.Substring($from, $to - $from)
        foreach ($c in [regex]::Matches($chunk, '/Count\s+(\d{1,6})\b')) {
            $n = [int64]$c.Groups[1].Value
            if ($n -gt $max) { $max = $n }
        }
    }
    return [int]$max
}

function Expand-PdfObjStreams($bytes, $text) {
    $sb = New-Object Text.StringBuilder
    $done = 0
    foreach ($m in [regex]::Matches($text, '/Type\s*/ObjStm')) {
        if ($done -ge 400) { break }
        $done++
        try {
            $p = $text.IndexOf('stream', $m.Index, [StringComparison]::Ordinal)
            if ($p -lt 0) { continue }
            $start = $p + 6
            if ($text[$start] -eq "`r") { $start++ }
            if ($text[$start] -eq "`n") { $start++ }
            $end = $text.IndexOf('endstream', $start, [StringComparison]::Ordinal)
            if ($end -le $start + 2) { continue }
            # zlib-Kopf (2 Bytes) ueberspringen, Rest ist Deflate
            $in  = New-Object IO.MemoryStream($bytes, ($start + 2), ($end - $start - 2))
            $ds  = New-Object IO.Compression.DeflateStream($in, [IO.Compression.CompressionMode]::Decompress)
            $out = New-Object IO.MemoryStream
            try { $ds.CopyTo($out) } catch { }
            [void]$sb.Append($PdfLatin1.GetString($out.ToArray()))
            [void]$sb.Append("`n")
            $ds.Dispose()
        }
        catch { }
    }
    return $sb.ToString()
}

function Get-PdfPages($path) {
    try {
        if ((Get-Item -LiteralPath $path).Length -gt 60MB) { return 0 }
        $bytes = [IO.File]::ReadAllBytes($path)
        $text  = $PdfLatin1.GetString($bytes)
        $n = Find-PdfCount $text
        if ($n -le 0) { $n = Find-PdfCount (Expand-PdfObjStreams $bytes $text) }
        if ($n -le 0) { $n = [regex]::Matches($text, '/Type\s*/Page(?![s\w])').Count }
        return $n
    }
    catch { return 0 }
}

function Update-PagesLabel($entry) {
    if ($entry.Pages -gt 0) { $entry.Pg.Text = "$($entry.Pages) S." } else { $entry.Pg.Text = '' }
}

# Seitenzahl aus der Datei ermitteln (einmal pro Eintrag)
function Resolve-Pages($entry) {
    if ($entry.PagesTried) { return }
    $entry.PagesTried = $true
    $ext = [IO.Path]::GetExtension($entry.Path).ToLower()
    if ($ext -eq '.pdf') {
        $n = Get-PdfPages $entry.Path
        if ($n -gt 0) { $entry.Pages = $n; $entry.PagesFixed = $true }
    }
    elseif ($ImageExt -contains $ext) { $entry.Pages = 1; $entry.PagesFixed = $true }
    Update-PagesLabel $entry
}

function Set-State($entry, $state, $msg) {
    Write-DzLog "Eintrag '$($entry.Name)' @$($entry.P.Name): $($entry.State) -> $state  (Seiten=$($entry.Pages) Job='$($entry.Job)') $msg"
    $entry.State = $state
    $tb = $entry.Tb
    $text = "$($symbol[$state]) $($entry.Mark)$($entry.Name)"
    if ($msg) { $text += "  -  $msg"; $tb.ToolTip = "$($entry.Path)`nDrucker: $($entry.P.Name)`n$msg`nKlicken = erneut drucken" }
    else { $tb.ToolTip = "$($entry.Path)`nDrucker: $($entry.P.Name)" }
    if ($state -eq 'err') { $tb.Cursor = [Windows.Input.Cursors]::Hand } else { $tb.Cursor = $null }
    $tb.Text = $text
    $tb.Foreground = $brush[$state]
    $tb.FontWeight = 'Normal'
}

# Ein Eintrag = ein Dokument auf einem Drucker. $mark ist z.B. "(2) " bei mehreren Druckern.
function Add-Entry($path, $po, $mark) {
    $tb = New-Object Windows.Controls.TextBlock
    $tb.FontSize = 12
    $tb.Margin = '0,2,0,2'
    $tb.TextTrimming = 'CharacterEllipsis'
    $tb.ToolTip = $path
    $pg = New-Object Windows.Controls.TextBlock
    $pg.FontSize = 11
    $pg.Margin = '8,2,0,2'
    $pg.Foreground = $brush.wait
    $pg.VerticalAlignment = 'Center'
    $row = New-Object Windows.Controls.DockPanel
    [Windows.Controls.DockPanel]::SetDock($pg, [Windows.Controls.Dock]::Right)
    [void]$row.Children.Add($pg)
    [void]$row.Children.Add($tb)
    $entry = @{ Path = $path; Name = [IO.Path]::GetFileName($path); State = 'wait'; Tb = $tb; Job = $null; Seq = 0; BufferedAt = $null
                Row = $row; Pg = $pg; Pages = 0; PagesTried = $false; PagesFixed = $false; P = $po; Mark = [string]$mark }
    Set-State $entry 'wait' $null
    # Klick auf einen Fehler-Eintrag: Druck erneut versuchen
    $tb.Tag = $entry
    $tb.Add_MouseLeftButtonDown({
        param($s, $e)
        $en = $s.Tag
        if ($en -and $en.State -eq 'err') {
            $en.Job = $null
            Set-State $en 'wait' $null
            Update-Header
            $e.Handled = $true
        }
    })
    [void]$list.Children.Add($row)
    [void]$items.Add($entry)
}

# Ein Dokument verschwindet erst aus der Liste, wenn sein Auftrag die
# Windows-Druckwarteschlange verlassen hat. Fehler bleiben stehen.
function Complete-Entry($entry) {
    Write-DzLog "Eintrag '$($entry.Name)' @$($entry.P.Name): fertig aus Zustand $($entry.State)  (Seiten=$($entry.Pages) SNMP-Ok=$($entry.P.Snmp.Ok) Zaehler=$($entry.P.Snmp.Counter) Basis=$($entry.P.Snmp.Base))"
    $st.Printed++
    $list.Children.Remove($entry.Row)
    $items.Remove($entry)
}

function Test-Idle {
    (-not $st.Cur) -and (@($items | Where-Object { $_.State -eq 'wait' -or $_.State -eq 'spool' -or $_.State -eq 'buffer' }).Count -eq 0)
}

# Dokumente, die an einen Drucker uebergeben sind, in Sendereihenfolge
# ($po = $null: fuer alle Drucker)
function Get-Pipeline($po) {
    @($items | Where-Object {
        ($_.State -eq 'spool' -or $_.State -eq 'buffer') -and (($null -eq $po) -or [object]::ReferenceEquals($_.P, $po))
    } | Sort-Object { $_.Seq })
}

function Update-Header {
    $waiting = @($items | Where-Object { $_.State -eq 'wait' }).Count
    $errors  = @($items | Where-Object { $_.State -eq 'err' }).Count
    $pipe    = @(Get-Pipeline $null)
    $total   = $st.Printed + $items.Count
    $done    = $st.Printed + $errors

    if ($items.Count -eq 0) { $txtHint.Visibility = 'Visible' } else { $txtHint.Visibility = 'Collapsed' }

    # Welches Dokument druckt jeder Drucker gerade?
    # Mit Rueckmeldung vom Drucker: das aelteste uebergebene Dokument.
    # Ohne: der Auftrag, den Windows als "wird gedruckt" meldet, sonst der aelteste.
    $actives = New-Object System.Collections.ArrayList
    foreach ($po in @(Get-AllPrinters)) {
        $pp = @(Get-Pipeline $po)
        if ($pp.Count -eq 0) { continue }
        $a = $null
        if ($po.Snmp.Ok) { $a = $pp[0] }
        else {
            $pairs = @(foreach ($e in $pp) {
                $j = $st.Jobs | Where-Object { $_ -and $_.Name -eq $e.Job } | Select-Object -First 1
                if ($j) { [pscustomobject]@{ Entry = $e; Job = $j } }
            })
            if ($pairs.Count -gt 0) {
                $pick = $pairs | Where-Object { ([string]$_.Job.JobStatus) -match 'Print|Druck' } |
                        Sort-Object { $_.Job.JobId } | Select-Object -First 1
                if (-not $pick) { $pick = $pairs | Sort-Object { $_.Job.JobId } | Select-Object -First 1 }
                $a = $pick.Entry
            }
        }
        if ($a) { [void]$actives.Add($a) }
    }
    foreach ($e in $pipe) {
        $isActive = $false
        foreach ($a in $actives) { if ([object]::ReferenceEquals($a, $e)) { $isActive = $true; break } }
        if ($isActive) { $e.Tb.FontWeight = 'Bold'; $e.Tb.Foreground = $brush.print }
        else { $e.Tb.FontWeight = 'Normal'; $e.Tb.Foreground = $brush.spool }
    }
    $active = $null
    if ($actives.Count -gt 0) { $active = $actives[0] }
    $activeJob = $null
    if ($active) { $activeJob = $st.Jobs | Where-Object { $_ -and $_.Name -eq $active.Job } | Select-Object -First 1 }
    if ($active -and -not [object]::ReferenceEquals($st.LastActive, $active)) { $active.Tb.BringIntoView() }
    $st.LastActive = $active

    $open = @($items | Where-Object { $_.State -ne 'err' })
    $pagesOpen = 0
    foreach ($e in $open) { $pagesOpen += $e.Pages }
    $pagesUnknown = @($open | Where-Object { $_.Pages -le 0 }).Count

    if ($actives.Count -gt 1) {
        # mehrere Drucker arbeiten gleichzeitig: je Drucker eine Zeile
        $txtCurLabel.Text = 'AKTUELLE DOKUMENTE - AM DRUCKER'
        $lines = @()
        foreach ($a in $actives) { $lines += "$($a.Mark)$($a.Name)" }
        $txtCur.Text = ($lines | Select-Object -First 2) -join "`n"
    }
    elseif ($active) {
        $txtCurLabel.Text = 'AKTUELLES DOKUMENT - AM DRUCKER'
        $txtCur.Text = "$($active.Mark)$($active.Name)"
        if ($active.Pages -gt 0) { $txtCurLabel.Text += " - $($active.Pages) S." }
    }
    elseif ($st.Cur) {
        $txtCurLabel.Text = 'AKTUELLES DOKUMENT - WIRD GESENDET'
        $txtCur.Text = "$($st.Cur.Mark)$($st.Cur.Name)"
    }
    else {
        $txtCurLabel.Text = 'AKTUELLES DOKUMENT'
        $txtCur.Text = '-'
    }

    if ($st.Cur -or $pipe.Count -gt 0) {
        $txtMain.Text = "STATUS: DRUCKE $([Math]::Min($done + 1, $total))/$total"
        $sub = "$waiting wartend, $($pipe.Count) am Drucker"
        if ($pagesOpen -gt 0) {
            if ($pagesUnknown -gt 0) { $sub += " - $pagesOpen+ Seiten" } else { $sub += " - $pagesOpen Seiten" }
        }
        if ($actives.Count -eq 1) {
            if ($active.P.Snmp.Ok -and $active.Pages -gt 0 -and $active.P.PageInDoc -ge 1) {
                # Seitenstand laut Seitenzaehler des Druckers
                $sub += " - Seite $([Math]::Min($active.P.PageInDoc, $active.Pages))/$($active.Pages)"
            }
            elseif ($activeJob) {
                # Seitenstand nur zeigen, wenn die Angaben des Treibers plausibel sind
                if ($activeJob.TotalPages -gt 0 -and $activeJob.PagesPrinted -le $activeJob.TotalPages) {
                    $sub += " - Seite $($activeJob.PagesPrinted)/$($activeJob.TotalPages)"
                }
                $jobStatus = ([string]$activeJob.JobStatus).Trim()
                if ($jobStatus) { $sub += " - $jobStatus" }
            }
        }
        $txtSub.Text = $sub
    }
    elseif ($total -gt 0 -and $waiting -eq 0) {
        $txtMain.Text = "STATUS: FERTIG $($done - $errors)/$total"
        if ($errors -gt 0) { $txtSub.Text = "$errors FEHLER - Details: Maus auf Eintrag" }
        else { $txtSub.Text = 'QUEUE: leer' }
    }
    else {
        $txtMain.Text = 'STATUS: BEREIT'
        $txtSub.Text  = 'QUEUE: leer'
    }

    if ($total -gt 0) { $bar.Value = $done / $total } else { $bar.Value = 0 }

    if ($tray) {
        $tipPrinter = (@($printers | ForEach-Object { [string]$_.Name }) -join ' + ')
        if ($tipPrinter.Length -gt 28) { $tipPrinter = $tipPrinter.Substring(0, 28) }
        $tip = "$tipPrinter - " + ($txtMain.Text -replace '^STATUS: ', '')
        if ($tip.Length -gt 60) { $tip = $tip.Substring(0, 60) }
        if ($tray.Text -ne $tip) { $tray.Text = $tip }
    }
}

function Print-Image($path, $printerName) {
    $img = [Drawing.Image]::FromFile($path)
    try {
        $doc = New-Object Drawing.Printing.PrintDocument
        $doc.DocumentName = [IO.Path]::GetFileName($path)
        if ($printerName) { $doc.PrinterSettings.PrinterName = $printerName }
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
    Resolve-Pages $entry
    $pname = [string]$entry.P.Name
    $txtCurLabel.Text = 'AKTUELLES DOKUMENT - WIRD GESENDET'
    $txtCur.Text = "$($entry.Mark)$($entry.Name)"
    try { $win.Dispatcher.Invoke([Action]{ }, [Windows.Threading.DispatcherPriority]::Render) } catch { }

    try {
        if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw 'Datei nicht gefunden' }
        if (-not $pname) { throw 'kein Drucker eingerichtet' }

        if ($ImageExt -contains $ext) {
            $before = Get-JobIds
            Print-Image $f $pname
            $new = @(Get-JobIds | Where-Object { $_ -and ($before -notcontains $_) -and ([string]$_).StartsWith("$pname,") })
            if ($new.Count -gt 0) { $entry.Job = $new[0]; $st.Seq++; $entry.Seq = $st.Seq; Set-State $entry 'spool' $null }
            else { Complete-Entry $entry }
            return
        }

        $st.Grace = 8
        $st.Sumatra = $false
        if ($ext -eq '.pdf') {
            $sumatra = Find-Sumatra
            if ($sumatra) {
                $psi = New-Object System.Diagnostics.ProcessStartInfo $sumatra
                $psi.Arguments = "-print-to `"$pname`" -silent `"$f`""
                $psi.UseShellExecute = $false
                $psi.CreateNoWindow = $true
                $st.Known   = Get-JobIds
                $st.Proc    = [System.Diagnostics.Process]::Start($psi)
                $st.Started = Get-Date
                $st.Cur     = $entry
                $st.Grace   = 2
                $st.Sumatra = $true
                return
            }
        }

        $psi = New-Object System.Diagnostics.ProcessStartInfo $f
        $verbs = @($psi.Verbs)
        if ($pname -eq (Get-DefaultPrinter) -and $verbs -contains 'print') {
            $psi.Verb = 'print'
        }
        elseif ($verbs -contains 'printto') {
            # "Drucken auf bestimmtem Drucker" des zugeordneten Programms
            $psi.Verb = 'printto'
            $psi.Arguments = "`"$pname`""
        }
        elseif ($verbs -contains 'print') { throw 'Programm kann nur auf dem Standarddrucker drucken' }
        else { throw 'kein Programm mit Druckfunktion' }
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
        $now = Get-Date
        $all = @(Get-AllPrinters)
        $pipeAll = @(Get-Pipeline $null)
        $spooled = @($pipeAll | Where-Object { $_.State -eq 'spool' })
        if ($st.Cur -or $spooled.Count -gt 0) { $st.Jobs = @(@(Get-Jobs) | Where-Object { $_ }) } else { $st.Jobs = @() }
        $jobNames = @($st.Jobs | Where-Object { $_ } | ForEach-Object { $_.Name })

        # Drucker direkt abfragen (Seitenzaehler), solange fuer ihn etwas unterwegs ist
        foreach ($po in $all) {
            $sn = $po.Snmp
            $busy = ($st.Cur -and [object]::ReferenceEquals($st.Cur.P, $po)) -or (@(Get-Pipeline $po).Count -gt 0)
            if ($busy -and $sn.Host -and $now -ge $sn.NextPoll) {
                $sn.NextPoll = $now.AddSeconds(1.5)
                Update-Snmp $po
            }
        }

        # Seitenzahl: pro Durchlauf eine wartende Datei auslesen (haelt das Feld fluessig) ...
        $todo = $items | Where-Object { -not $_.PagesTried -and $_.State -eq 'wait' } | Select-Object -First 1
        if ($todo) { Resolve-Pages $todo }
        # ... und bei Auftraegen in der Warteschlange die Angabe des Treibers uebernehmen.
        foreach ($e in $spooled) {
            if ($e.PagesFixed) { continue }
            $j = $st.Jobs | Where-Object { $_.Name -eq $e.Job } | Select-Object -First 1
            if ($j) {
                $n = [Math]::Max([int]$j.TotalPages, [int]$j.PagesPrinted)
                if ($n -gt $e.Pages) { $e.Pages = $n; Update-PagesLabel $e }
            }
        }

        # 1) Auftrag hat die Windows-Warteschlange verlassen:
        #    mit Rueckmeldung vom Drucker bleibt er stehen, bis seine Seiten gedruckt sind.
        foreach ($e in $spooled) {
            if ($jobNames -notcontains $e.Job) {
                if ($e.P.Snmp.Ok) { $e.BufferedAt = $now; Set-State $e 'buffer' $null }
                else { Complete-Entry $e }
            }
        }

        # 2) Je Drucker: gedruckte Seiten laut Seitenzaehler den Dokumenten der Reihe nach zuordnen
        foreach ($po in $all) {
            $sn = $po.Snmp
            $pipe = @(Get-Pipeline $po)
            $po.PageInDoc = 0
            if ($pipe.Count -eq 0) { $sn.Base = $null; continue }
            if (-not $sn.Ok) {
                foreach ($e in @($pipe | Where-Object { $_.State -eq 'buffer' })) { Complete-Entry $e }
                continue
            }
            if ($null -eq $sn.Base) { $sn.Base = $sn.Counter }
            $printed = $sn.Counter - $sn.Base
            foreach ($e in $pipe) {
                $pg = [Math]::Max(1, [int]$e.Pages)
                if ($e.State -eq 'buffer' -and $printed -ge $pg) {
                    $printed -= $pg
                    $sn.Base += $pg
                    Complete-Entry $e
                }
                else { break }
            }
            $po.PageInDoc = [int]$printed + 1

            # Sicherheitsnetz: Drucker ist fertig (Zaehler steht), aber es
            # stehen noch Dokumente da (z.B. weil eine Seitenzahl nicht stimmte).
            $rest = @(Get-Pipeline $po)
            $sending = ($st.Cur -and [object]::ReferenceEquals($st.Cur.P, $po))
            if ($rest.Count -gt 0 -and -not $sending -and @($rest | Where-Object { $_.State -eq 'spool' }).Count -eq 0) {
                $quiet  = ($now - $sn.LastChange).TotalSeconds
                $newest = ($rest | ForEach-Object { $_.BufferedAt } | Sort-Object | Select-Object -Last 1)
                $age    = ($now - $newest).TotalSeconds
                # Der vom Drucker gemeldete Status ist nicht verlaesslich (meldet "bereit",
                # waehrend er druckt). Massgebend ist deshalb nur der Seitenzaehler: erst
                # wenn er 2 Minuten stillsteht und keine Druckerwarnung ansteht, aufraeumen.
                $idle = ($quiet -ge 120) -and ($txtWarn.Visibility -ne 'Visible')
                if ($idle -and $age -ge 120) {
                    Write-DzLog "Sicherheitsnetz $($po.Name): Zaehler ruhig seit $([int]$quiet)s - $($rest.Count) Eintraege abgeschlossen"
                    foreach ($e in $rest) { Complete-Entry $e }
                    $sn.Base = $null
                }
            }
        }

        # 3) Laufende Uebergabe: warten, bis der Auftrag in der Warteschlange erscheint.
        if ($st.Cur) {
            $elapsed = ($now - $st.Started).TotalSeconds
            $prefix = "$($st.Cur.P.Name),"
            $new = @($jobNames | Where-Object { $_ -and ($st.Known -notcontains $_) -and ([string]$_).StartsWith($prefix) })
            if ($new.Count -gt 0) {
                $st.Cur.Job = $new[0]
                $st.Seq++
                $st.Cur.Seq = $st.Seq
                Set-State $st.Cur 'spool' $null
                $st.Cur = $null
                $st.Proc = $null
            }
            elseif (($elapsed -ge $WaitSeconds) -or ($st.Proc -and $st.Proc.HasExited -and $elapsed -ge $st.Grace)) {
                # Kein Auftrag gesehen (z.B. sehr kleines Dokument)
                if ($st.Sumatra -and $st.Proc -and $st.Proc.HasExited -and $st.Proc.ExitCode -ne 0) {
                    Set-State $st.Cur 'err' "SumatraPDF-Fehler (Code $($st.Proc.ExitCode))"
                }
                elseif ($st.Cur.P.Snmp.Ok) {
                    # trotzdem ueber den Seitenzaehler verfolgen
                    $st.Seq++
                    $st.Cur.Seq = $st.Seq
                    $st.Cur.BufferedAt = $now
                    Set-State $st.Cur 'buffer' $null
                }
                else { Complete-Entry $st.Cur }
                $st.Cur = $null
                $st.Proc = $null
            }
        }
        else {
            # naechstes wartendes Dokument, dessen Drucker vorhanden ist
            $next = $items | Where-Object { $_.State -eq 'wait' -and $_.P -and -not $_.P.Missing } | Select-Object -First 1
            if ($next) {
                # Vor dem ersten Dokument eines Druckers den Zaehlerstand als Ausgangspunkt merken
                $sn = $next.P.Snmp
                if (@(Get-Pipeline $next.P).Count -eq 0 -and $sn.Host -and ($sn.Ok -or $now -ge $sn.NextPoll)) {
                    Update-Snmp $next.P
                    if ($sn.Ok) { $sn.Base = $sn.Counter } else { $sn.Base = $null }
                }
                Start-Next $next
            }
        }

        # Druckerstatus und PDF-Programm etwa alle 5 Sekunden pruefen
        $st.Tick++
        if ($st.Tick % 17 -eq 1) {
            Update-Printer; Update-PrinterWarning; Update-PdfInfo
            # "Alle Felder beenden" von einem anderen Feld
            if ((Test-Path -LiteralPath $quitFlag) -and (Get-Item -LiteralPath $quitFlag).LastWriteTime -gt $st.StartedAt) {
                $win.Close()
                return
            }
        }

        if ($st.Cur -or $items.Count -gt 0 -or $st.Dirty) {
            $st.Dirty = ($st.Cur -or $items.Count -gt 0)
            Update-Header
        }
    }
    catch {
        Write-DzLog "Fehler im Takt: $($_.Exception.Message) @ $($_.InvocationInfo.ScriptLineNumber)"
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

$win.Add_DragLeave({ $box.BorderBrush = $brush.idle; $st.Tick = 0 })

$win.Add_Drop({
    param($s, $e)
    $box.BorderBrush = $brush.idle
    $st.Tick = 0
    if (-not $e.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) { return }

    $files = foreach ($p in $e.Data.GetData([Windows.DataFormats]::FileDrop)) {
        if (Test-Path -LiteralPath $p -PathType Container) {
            Get-ChildItem -LiteralPath $p -File -Recurse | ForEach-Object { $_.FullName }
        } else { $p }
    }
    if (Test-Idle) { $st.Printed = 0 }
    $targets = @($printers)
    foreach ($f in @($files | Sort-Object)) {
        $i = 0
        foreach ($po in $targets) {
            $i++
            if ($targets.Count -gt 1) { Add-Entry $f $po "($i) " } else { Add-Entry $f $po '' }
        }
    }
    Update-Header
})

$btnClear.Add_Click({
    foreach ($entry in @($items | Where-Object { $_.State -eq 'ok' -or $_.State -eq 'err' })) {
        $list.Children.Remove($entry.Row)
        $items.Remove($entry)
    }
    if (Test-Idle) { $st.Printed = 0 }
    Update-Header
})

$win.Add_MouseLeftButtonDown({ try { $win.DragMove(); Save-Config } catch {} })
$btnClose.Add_Click({ Close-Zone })
$win.Add_Closed({
    if ($st.UserClose -and (Test-OtherZoneRunning)) {
        # bewusst geschlossen, andere Felder laufen weiter: dieses Feld entfernen
        $st.Removed = $true
        try { Remove-Item -LiteralPath $cfgFile -Force } catch { }
    }
    else { Save-Config }
    $timer.Stop()
    $hoverTimer.Stop()
    if ($tray) { $tray.Visible = $false; $tray.Dispose() }
})

# Startposition: unten rechts
$area = [Windows.SystemParameters]::WorkArea
$win.Left = $area.Right - $win.Width - 20
$win.Top  = $area.Bottom - $win.Height - 20
# Gespeicherte Position verwenden, wenn sie noch auf einem Bildschirm liegt
if ($null -ne $cfg.Left -and $null -ne $cfg.Top) {
    $vsL = [Windows.SystemParameters]::VirtualScreenLeft
    $vsT = [Windows.SystemParameters]::VirtualScreenTop
    $vsR = $vsL + [Windows.SystemParameters]::VirtualScreenWidth
    $vsB = $vsT + [Windows.SystemParameters]::VirtualScreenHeight
    if ($cfg.Left -ge ($vsL - 50) -and $cfg.Left -le ($vsR - 100) -and $cfg.Top -ge ($vsT - 20) -and $cfg.Top -le ($vsB - 100)) {
        $win.Left = $cfg.Left
        $win.Top  = $cfg.Top
    }
}

# Autostart: Verknuepfung im Windows-Autostart-Ordner. Beim ersten Start wird
# sie automatisch angelegt; per Knopf "autostart" laesst sie sich abschalten.
$autoLnk    = Join-Path ([Environment]::GetFolderPath('Startup')) 'Druckzone.lnk'
$autoCfgDir = $cfgDir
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
            if (Test-Path -LiteralPath $icoPath) { $lnk.IconLocation = "$icoPath,0" }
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

# Eigenes Symbol (Drucker) fuer Taskleiste und Autostart-Verknuepfung.
# Es wird zur Laufzeit gezeichnet, damit das Tool eine einzige Datei bleibt.
$icoPath = Join-Path $autoCfgDir 'Druckzone.ico'

function New-DzIcon {
    $bg    = $conv.ConvertFromString('#0F1412')
    $green = $conv.ConvertFromString('#3DDC84')
    $paper = $conv.ConvertFromString('#E3EAE6')
    $tray  = $conv.ConvertFromString('#9FB0A6')
    $dv = New-Object Windows.Media.DrawingVisual
    $dc = $dv.RenderOpen()
    $dc.DrawRoundedRectangle($bg, $null, (New-Object Windows.Rect(0, 0, 256, 256)), 52, 52)
    $dc.DrawRectangle($tray, $null, (New-Object Windows.Rect(78, 40, 100, 66)))                 # Papierzufuhr
    $dc.DrawRoundedRectangle($green, $null, (New-Object Windows.Rect(34, 94, 188, 96)), 20, 20) # Gehaeuse
    $dc.DrawRectangle($paper, $null, (New-Object Windows.Rect(70, 148, 116, 74)))               # Ausdruck
    $dc.DrawRectangle($bg, $null, (New-Object Windows.Rect(88, 168, 80, 10)))                   # Textzeilen
    $dc.DrawRectangle($bg, $null, (New-Object Windows.Rect(88, 190, 54, 10)))
    $dc.DrawEllipse($bg, $null, (New-Object Windows.Point(194, 120)), 9, 9)                     # Statuslampe
    $dc.Close()
    $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap(256, 256, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($dv)
    $rtb.Freeze()
    return $rtb
}

function Save-DzIcon($bitmap, $path) {
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $ms = New-Object IO.MemoryStream
    $enc.Save($ms)
    $png = $ms.ToArray()
    $bw = New-Object IO.BinaryWriter ([IO.File]::Create($path))
    try {
        $bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]1)             # ICO-Kopf, 1 Bild
        $bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([byte]0) # 256x256
        $bw.Write([uint16]1); $bw.Write([uint16]32)
        $bw.Write([uint32]$png.Length); $bw.Write([uint32]22)
        $bw.Write($png, 0, $png.Length)
    }
    finally { $bw.Close() }
}

try {
    [void][DZNative]::SetCurrentProcessExplicitAppUserModelID('Druckzone.App')
    $dzIcon = New-DzIcon
    $win.Icon = $dzIcon
    if (-not (Test-Path -LiteralPath $autoCfgDir)) { [void](New-Item -ItemType Directory -Path $autoCfgDir -Force) }
    Save-DzIcon $dzIcon $icoPath
}
catch { }

# Symbol im Infobereich (neben der Uhr) statt in der Taskleiste. Windows erlaubt
# dort, es zu den ausgeblendeten Symbolen zu ziehen.
# Linksklick: Feld aus-/einblenden. Rechtsklick: Menue.
function Switch-Field {
    $hover.UserHidden = -not $hover.UserHidden
    if ($hover.UserHidden) {
        Set-Hidden $true
        $hover.Mode = 'user'
        if ($miToggle) { $miToggle.Text = 'Feld anzeigen' }
    }
    else {
        Set-Hidden $false
        $hover.Mode = 'out'
        if ($miToggle) { $miToggle.Text = 'Feld ausblenden' }
    }
}

$tray = $null
$miToggle = $null
try {
    $trayPng = New-Object IO.MemoryStream
    $trayEnc = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $trayEnc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($dzIcon))
    $trayEnc.Save($trayPng)
    $trayPng.Position = 0
    $trayBig   = New-Object System.Drawing.Bitmap $trayPng
    $traySmall = New-Object System.Drawing.Bitmap($trayBig, 32, 32)

    $tray = New-Object System.Windows.Forms.NotifyIcon
    $tray.Icon = [System.Drawing.Icon]::FromHandle($traySmall.GetHicon())
    $tray.Text = 'Druckzone'

    $trayMenu = New-Object System.Windows.Forms.ContextMenu
    $miToggle = $trayMenu.MenuItems.Add('Feld ausblenden')
    $miToggle.Add_Click({ Switch-Field })
    $miPrinter = $trayMenu.MenuItems.Add('Drucker dieses Feldes')
    $trayMenu.Add_Popup({
        try {
            $miPrinter.MenuItems.Clear()
            foreach ($m in @(Get-PrinterMenuModel)) {
                if ($m.Kind -eq 'sep') { [void]$miPrinter.MenuItems.Add('-'); continue }
                $it = $miPrinter.MenuItems.Add(($m.Text -replace '&', '&&'))
                if ($m.Kind -eq 'head') { $it.Enabled = $false; continue }
                $it.Checked = [bool]$m.Checked
                $it.Tag = $m.Key
                if ($m.Kind -eq 'set') { $it.Add_Click({ param($s, $e) Set-ZonePrinter $s.Tag }) }
                else { $it.Add_Click({ param($s, $e) Switch-ZonePrinter $s.Tag }) }
            }
        }
        catch { }
    })
    [void]$miPrinter.MenuItems.Add('Windows-Standarddrucker')
    $miHost = $trayMenu.MenuItems.Add('Drucker-Adresse (IP) festlegen ...')
    $miHost.Add_Click({
        try {
            foreach ($po in @($printers)) {
                if (-not $po.Name) { continue }
                $current = ''
                if ($cfg.Hosts.ContainsKey($po.Name)) { $current = [string]$cfg.Hosts[$po.Name] }
                if (-not $current) { $current = [string]$po.Snmp.Host }
                $msg = "IP-Adresse oder Name des Druckers '$($po.Name)'.`nDamit fragt das Feld den Seitenzaehler ab und sieht, was wirklich gedruckt ist.`nLeer lassen = automatisch ermitteln."
                $answer = ([string][Microsoft.VisualBasic.Interaction]::InputBox($msg, 'Druckzone', $current)).Trim()
                if ($answer) { $cfg.Hosts[$po.Name] = $answer } elseif ($cfg.Hosts.ContainsKey($po.Name)) { $cfg.Hosts.Remove($po.Name) }
                Reset-Snmp $po
            }
            Save-Config
            Update-PdfInfo
        }
        catch { }
    })
    [void]$trayMenu.MenuItems.Add('-')
    $miAdd = $trayMenu.MenuItems.Add('Weiteres Feld hinzufuegen')
    $miAdd.Add_Click({ Add-Zone })
    [void]$trayMenu.MenuItems.Add('-')
    $miQuit = $trayMenu.MenuItems.Add('Dieses Feld schliessen')
    $miQuit.Add_Click({ Close-Zone })
    $miQuitAll = $trayMenu.MenuItems.Add('Alle Felder beenden')
    $miQuitAll.Add_Click({ Close-AllZones })
    $tray.ContextMenu = $trayMenu
    $tray.Add_MouseClick({
        param($s, $e)
        if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Switch-Field }
    })
    $tray.Visible = $true
}
catch { }

if ($env:DRUCKZONE) { Set-Autostart (-not (Test-Path -LiteralPath $autoOff)) }
$btnAuto.Add_Click({ Set-Autostart (-not (Test-Path -LiteralPath $autoLnk)) })
$btnAdd.Add_Click({ Add-Zone })

# Klick auf "DRUCKER: ..." oeffnet die Druckerauswahl dieses Feldes
$btnPrinter.Add_Click({
    try {
        $cm = New-Object Windows.Controls.ContextMenu
        foreach ($m in @(Get-PrinterMenuModel)) {
            if ($m.Kind -eq 'sep') { [void]$cm.Items.Add((New-Object Windows.Controls.Separator)); continue }
            $mi = New-Object Windows.Controls.MenuItem
            $lbl = New-Object Windows.Controls.TextBlock
            $lbl.Text = $m.Text
            $mi.Header = $lbl
            if ($m.Kind -eq 'head') { $mi.IsEnabled = $false; [void]$cm.Items.Add($mi); continue }
            $mi.IsChecked = [bool]$m.Checked
            $mi.Tag = $m.Key
            if ($m.Kind -eq 'set') { $mi.Add_Click({ param($s, $e) Set-ZonePrinter $s.Tag }) }
            else { $mi.Add_Click({ param($s, $e) Switch-ZonePrinter $s.Tag }) }
            [void]$cm.Items.Add($mi)
        }
        $cm.PlacementTarget = $btnPrinter
        $cm.IsOpen = $true
    }
    catch { }
})

# Ausblenden, wenn die Maus ohne gedrueckte Taste ueber das Feld faehrt.
# Sichtbar bleibt es, wenn beim Hineinfahren eine Maustaste gedrueckt ist
# (Dateien werden gezogen) oder Strg gehalten wird.
$hover = @{ Hwnd = [IntPtr]::Zero; Mode = 'out'; UserHidden = $false }

function Set-Hidden($hidden) {
    if ($hidden) { $win.Opacity = 0 } else { $win.Opacity = 1 }
    [DZNative]::ClickThrough($hover.Hwnd, [bool]$hidden)
}

$hoverTimer = New-Object Windows.Threading.DispatcherTimer
$hoverTimer.Interval = [TimeSpan]::FromMilliseconds(80)
$hoverTimer.Add_Tick({
    try {
        if ($hover.Hwnd -eq [IntPtr]::Zero) { return }
        if ($hover.UserHidden) { return }   # ueber das Symbol im Infobereich ausgeblendet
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
Update-Printer
Save-Config
Update-Header
$timer.Start()
$ErrorActionPreference = 'Continue'
[void]$win.ShowDialog()
