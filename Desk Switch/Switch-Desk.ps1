# build 11a (10j + unsaved-icon fix), 2026-10-27
# Swaps the shortcuts on the on-screen desktop.
# Pages are folders next to this script, listed in pages.psd1.
# The screen path comes from Windows, so this folder can move with the user.
# Icon spots stay on the desk monitor while it is connected.

param(
    [string]$Profile,
    [string]$AddPage,
    [string]$RemovePage,
    [string]$ResetPage,
    [string]$SnapPage,
    [switch]$ResetAll,
    [switch]$WatchDisplays,
    [switch]$Translate,
    [switch]$FlipScreens,
    [switch]$Seed,
    [switch]$PickRemove,
    [switch]$RepairButtons,
    [switch]$RestoreActive,
    [string]$TakePage,
    [string]$TakeList
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Screen = [Environment]::GetFolderPath('Desktop')
$Public = [Environment]::GetFolderPath('CommonDesktopDirectory')
$Parked = Join-Path $Root 'Parked'
$LogPath = Join-Path $Root 'switch.log'
$PagesFile = Join-Path $Root 'pages.psd1'
$SnapshotFile = Join-Path $Root 'screen-snapshot.txt'
$OwnedFile = Join-Path $Root 'screen-owned.txt'
$ExplainedFile = Join-Path $Root 'save-explained.txt'
$script:KeptFresh = @()
$OriginalWall = Join-Path $Root 'original-wallpaper.txt'
$ReservedDirs = @('icons', 'Parked', 'launch')
$script:GatherNote = ''
$SkipFileNames = @('desktop.ini', 'thumbs.db', 'ABOUT.txt')

function Write-Log([string]$Message) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -LiteralPath $LogPath -Value $line -Encoding UTF8
}

function Show-Note([string]$Message) {
    if (-not $Message) { return }
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show(
        $Message,
        'Desk Switch',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information)
}

function Get-KeptLabel([string]$Name) {
    if ([System.IO.Path]::GetExtension($Name) -eq '.lnk') {
        return [System.IO.Path]::GetFileNameWithoutExtension($Name)
    }
    return $Name
}

function Get-FirstSaveText([string]$Layout, [string[]]$Names) {
    $labels = @($Names | ForEach-Object { Get-KeptLabel $_ } | Where-Object { $_ })
    $tail = 'Clicking a different layout button is what saves them.'
    if ($labels.Count -eq 1) {
        return "$Layout kept $($labels[0]). It hides on the other layouts. $tail"
    }
    if ($labels.Count -gt 4) {
        return "$Layout kept $($labels.Count) shortcuts. They hide on the other layouts. $tail"
    }
    if ($labels.Count -eq 2) {
        return "$Layout kept $($labels[0]) and $($labels[1]). They hide on the other layouts. $tail"
    }
    $last = $labels[$labels.Count - 1]
    $lead = ($labels[0..($labels.Count - 2)] -join ', ')
    return "$Layout kept $lead, and $last. They hide on the other layouts. $tail"
}

function Read-LayoutChoice($Pages) {
    $choices = @($Pages | Where-Object {
        -not $_.Fixed -and $_.Name -ne 'Clear' -and $_.Name -ne 'Settings and Configs'
    })
    if ($choices.Count -eq 0) {
        Show-Note 'Add a layout first. Clear and Settings and Configs stay.'
        return $null
    }
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Remove a layout'
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true
    $form.ShowInTaskbar = $true
    $form.ClientSize = New-Object System.Drawing.Size 380, 230
    $label = New-Object System.Windows.Forms.Label
    $label.Text = 'Choose the layout to remove. Its shortcuts move into Parked.'
    $label.SetBounds(12, 12, 356, 36)
    $list = New-Object System.Windows.Forms.ListBox
    $list.SetBounds(12, 52, 356, 120)
    foreach ($choice in $choices) { [void]$list.Items.Add($choice.Name) }
    $list.SelectedIndex = 0
    $remove = New-Object System.Windows.Forms.Button
    $remove.Text = 'Remove'
    $remove.SetBounds(196, 186, 80, 28)
    $remove.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Cancel'
    $cancel.SetBounds(284, 186, 80, 28)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.AcceptButton = $remove
    $form.CancelButton = $cancel
    $form.Controls.AddRange(@($label, $list, $remove, $cancel))
    $form.Add_Shown({ $this.Activate() })
    $answer = $form.ShowDialog()
    $form.Dispose()
    if ($answer -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
    return [string]$list.SelectedItem
}

function Copy-Exact([string]$Source, [string]$Destination) {
    $parent = Split-Path -Parent $Destination
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent | Out-Null
    }
    $srcItem = Get-Item -LiteralPath $Source -Force
    if ($srcItem.PSIsContainer) {
        if ($srcItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
            if (Test-Path -LiteralPath $Destination) { Remove-Exact $Destination }
            New-Item -ItemType Junction -Path $Destination -Target $Parked | Out-Null
            return
        }
        if (Test-Path -LiteralPath $Destination) {
            Remove-Item -LiteralPath $Destination -Recurse -Force
        }
        Copy-Item -LiteralPath $Source -Destination $Destination -Recurse -Force
        return
    }
    # File.Copy fails on OneDrive placeholders while OneDrive.exe is not running.
    $inStream = [System.IO.File]::Open($Source, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
    try {
        $outStream = [System.IO.File]::Create($Destination)
        try { $inStream.CopyTo($outStream) }
        finally { $outStream.Dispose() }
    }
    finally { $inStream.Dispose() }
    $srcLen = ([System.IO.FileInfo]$Source).Length
    $dstLen = ([System.IO.FileInfo]$Destination).Length
    if ($srcLen -ne $dstLen) { throw "Copy size mismatch: $Source" }
}

function Remove-Exact([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
        # Remove the link only. Recurse would delete everything inside Parked.
        cmd /c "rmdir `"$Path`"" | Out-Null
        return
    }
    if ($item.PSIsContainer) {
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
    else {
        [System.IO.File]::Delete($Path)
    }
}

function Test-ReservedFile([string]$Name) {
    if ($SkipFileNames -contains $Name) { return $true }
    return $Name -match '^(?i)wallpaper(-\d+)?\.(jpg|jpeg|png|bmp)$'
}

function Get-PageFiles([string]$Page) {
    $dir = Join-Path $Root $Page
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    # Reset positions stays in the Launchers folder and is not a desktop icon.
    @(Get-ChildItem -LiteralPath $dir -Force | Where-Object {
        -not (Test-ReservedFile $_.Name) -and $_.Name -notin @('Reset positions', 'Parking Bin', 'Bin')
    })
}

function Read-NameList([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    @( [System.IO.File]::ReadAllLines($Path) | Where-Object { $_ -ne '' } )
}

function Write-NameList([string]$Path, [string[]]$Names) {
    $text = ($Names | Where-Object { $_ }) -join "`r`n"
    [System.IO.File]::WriteAllText($Path, $text)
}

function Load-Pages {
    if (-not (Test-Path -LiteralPath $PagesFile)) { throw "Missing $PagesFile" }
    $data = Import-PowerShellDataFile -LiteralPath $PagesFile
    @($data.Pages)
}

# CORE v2: global free-placement setting. Off unless pages.psd1 says FreePlacement = $true.
function Get-FreePlacement {
    if (-not (Test-Path -LiteralPath $PagesFile)) { return $false }
    try { return [bool](Import-PowerShellDataFile -LiteralPath $PagesFile).FreePlacement }
    catch { return $false }
}

function Save-Pages($List) {
    $free = Get-FreePlacement
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('@{')
    # CORE v2: keep the free-placement setting when pages are rewritten.
    if ($free) { $lines.Add('    FreePlacement = $true') } else { $lines.Add('    FreePlacement = $false') }
    $lines.Add('    Pages = @(')
    foreach ($page in $List) {
        $lines.Add('    @{')
        $lines.Add("        Name = '$($page.Name.Replace("'", "''"))'")
        $lines.Add("        Button = '$($page.Button.Replace("'", "''"))'")
        $lines.Add("        Hotkey = '$($page.Hotkey)'")
        $lines.Add("        Letter = '$($page.Letter)'")
        $lines.Add("        Idle = '$($page.Idle)'")
        $lines.Add("        On = '$($page.On)'")
        $lines.Add("        Bar = '$($page.Bar)'")
        if ($page.Fixed) { $lines.Add('        Fixed = $true') }
        $lines.Add('    }')
    }
    $lines.Add('    )')
    $lines.Add('}')
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllLines($PagesFile, $lines, $utf8)
}

function Get-WallFiles([string]$Page) {
    $dir = Join-Path $Root $Page
    $result = @{ Base = $null; Numbered = @{} }
    if (-not (Test-Path -LiteralPath $dir)) { return $result }
    foreach ($ext in @('jpg', 'jpeg', 'png', 'bmp')) {
        $base = Join-Path $dir "wallpaper.$ext"
        if (-not $result.Base -and (Test-Path -LiteralPath $base)) { $result.Base = $base }
        Get-ChildItem -LiteralPath $dir -Filter "wallpaper-*.$ext" -File -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.BaseName -match '^wallpaper-(\d+)$') {
                $n = [int]$Matches[1]
                if ($n -ge 1 -and -not $result.Numbered.ContainsKey($n)) { $result.Numbered[$n] = $_.FullName }
            }
        }
    }
    return $result
}

function Ensure-Wall {
    if ([type]::GetType('DeskWall')) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
[ComImport, Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")]
public class DesktopWallpaperClass {}
[ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IDesktopWallpaper {
    void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID, [MarshalAs(UnmanagedType.LPWStr)] string wallpaper);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetMonitorDevicePathAt(uint monitorIndex);
    void GetMonitorDevicePathCount(out uint count);
    void GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitorID, out RECT rect);
    void SetBackgroundColor(uint color);
    void GetBackgroundColor(out uint color);
    void SetPosition(int position);
}
[StructLayout(LayoutKind.Sequential)]
public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
public static class DeskWall {
    static IDesktopWallpaper Api() {
        return (IDesktopWallpaper)(object)new DesktopWallpaperClass();
    }
    public static string List() {
        var desk = Api();
        uint count;
        desk.GetMonitorDevicePathCount(out count);
        var sb = new StringBuilder();
        for (uint i = 0; i < count; i++) {
            try {
                string id = desk.GetMonitorDevicePathAt(i);
                RECT rect;
                desk.GetMonitorRECT(id, out rect);
                sb.AppendLine(rect.Left + "," + rect.Top + "," + rect.Right + "," + rect.Bottom + "|" + id);
            } catch { }
        }
        return sb.ToString();
    }
    public static void SetFill() { Api().SetPosition(4); }
    public static void SetAll(string path) { Api().SetWallpaper(null, path); }
    public static void SetOne(string monitorId, string path) { Api().SetWallpaper(monitorId, path); }
}
'@
}

function Get-ScreenFlip {
    $path = Join-Path $Root 'screen-flip.txt'
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    return ((Get-Content -LiteralPath $path -Raw).Trim() -eq '1')
}

function Set-ScreenFlip([bool]$On) {
    $path = Join-Path $Root 'screen-flip.txt'
    $text = if ($On) { '1' } else { '0' }
    [System.IO.File]::WriteAllText($path, $text)
}

function Get-OrderedMonitorIds {
    Ensure-Wall
    $mons = @()
    foreach ($line in ([DeskWall]::List() -split "`r?`n")) {
        if ($line -match '^(-?\d+),(-?\d+),(-?\d+),(-?\d+)\|(.+)$') {
            $mons += [pscustomobject]@{
                L = [int]$Matches[1]; T = [int]$Matches[2]; R = [int]$Matches[3]; B = [int]$Matches[4]; Id = $Matches[5]
            }
        }
    }
    Add-Type -AssemblyName System.Windows.Forms
    $all = @([System.Windows.Forms.Screen]::AllScreens)
    $ordered = @($all | Where-Object { $_.Primary }) + @($all | Where-Object { -not $_.Primary } | Sort-Object { $_.Bounds.X }, { $_.Bounds.Y })
    $ids = New-Object System.Collections.Generic.List[string]
    foreach ($screen in $ordered) {
        $cx = $screen.Bounds.X + [int]($screen.Bounds.Width / 2)
        $cy = $screen.Bounds.Y + [int]($screen.Bounds.Height / 2)
        $hit = $mons | Where-Object { $cx -ge $_.L -and $cx -lt $_.R -and $cy -ge $_.T -and $cy -lt $_.B } | Select-Object -First 1
        if ($hit) { $ids.Add($hit.Id) }
    }
    # screen-flip.txt swaps Desk Switch screen 1 and screen 2. Windows display numbers stay put.
    if ((Get-ScreenFlip) -and $ids.Count -ge 2) {
        $first = $ids[0]
        $ids[0] = $ids[1]
        $ids[1] = $first
    }
    return @($ids)
}

function Save-BmpIcon([System.Drawing.Bitmap]$Bitmap, [string]$Path) {
    $w = $Bitmap.Width
    $h = $Bitmap.Height
    $xorStride = $w * 4
    $xorSize = $xorStride * $h
    $maskStride = [int]([Math]::Ceiling($w / 32.0) * 4)
    $maskSize = $maskStride * $h
    $dibSize = 40 + $xorSize + $maskSize
    $rect = New-Object System.Drawing.Rectangle 0, 0, $w, $h
    $locked = $Bitmap.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $xor = New-Object byte[] $xorSize
    for ($y = 0; $y -lt $h; $y++) {
        $src = [IntPtr]($locked.Scan0.ToInt64() + ($y * $locked.Stride))
        [System.Runtime.InteropServices.Marshal]::Copy($src, $xor, (($h - 1 - $y) * $xorStride), $xorStride)
    }
    $Bitmap.UnlockBits($locked)
    $mask = New-Object byte[] $maskSize
    $fs = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Create)
    $bw = New-Object System.IO.BinaryWriter($fs)
    $bw.Write([UInt16]0)
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]1)
    $bw.Write([byte]$(if ($w -ge 256) { 0 } else { $w }))
    $bw.Write([byte]$(if ($h -ge 256) { 0 } else { $h }))
    $bw.Write([byte]0)
    $bw.Write([byte]0)
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]32)
    $bw.Write([UInt32]$dibSize)
    $bw.Write([UInt32]22)
    $bw.Write([UInt32]40)
    $bw.Write([Int32]$w)
    $bw.Write([Int32]($h * 2))
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]32)
    $bw.Write([UInt32]0)
    $bw.Write([UInt32]$xorSize)
    $bw.Write([Int32]0)
    $bw.Write([Int32]0)
    $bw.Write([UInt32]0)
    $bw.Write([UInt32]0)
    $bw.Write($xor)
    $bw.Write($mask)
    $bw.Flush()
    $bw.Dispose()
}

function New-RoundPath([int]$X, [int]$Y, [int]$W, [int]$H, [int]$R) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $R * 2
    $path.AddArc($X, $Y, $d, $d, 180, 90)
    $path.AddArc(($X + $W - $d), $Y, $d, $d, 270, 90)
    $path.AddArc(($X + $W - $d), ($Y + $H - $d), $d, $d, 0, 90)
    $path.AddArc($X, ($Y + $H - $d), $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}

function New-LetterIcon([string]$Letter, [string]$Foreground, [string]$Accent, [bool]$Active, [string]$Path) {
    $bmp = New-Object System.Drawing.Bitmap 256, 256
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.Clear([System.Drawing.Color]::Transparent)
    $bg = if ($Active) { [System.Drawing.ColorTranslator]::FromHtml($Accent) } else { [System.Drawing.ColorTranslator]::FromHtml('#171B20') }
    $fg = [System.Drawing.ColorTranslator]::FromHtml($Foreground)
    $round = New-RoundPath 12 12 232 232 52
    $fill = New-Object System.Drawing.SolidBrush $bg
    $g.FillPath($fill, $round)
    $pen = New-Object System.Drawing.Pen $fg, 6
    $g.DrawPath($pen, $round)
    $font = New-Object System.Drawing.Font('Segoe UI', 132, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $format = New-Object System.Drawing.StringFormat
    $format.Alignment = [System.Drawing.StringAlignment]::Center
    $format.LineAlignment = [System.Drawing.StringAlignment]::Center
    $textBrush = New-Object System.Drawing.SolidBrush $fg
    $g.DrawString($Letter, $font, $textBrush, (New-Object System.Drawing.RectangleF 12, 4, 232, 210), $format)
    if ($Active) {
        $barBrush = New-Object System.Drawing.SolidBrush $fg
        $g.FillRectangle($barBrush, 78, 196, 100, 14)
        $barBrush.Dispose()
    }
    Save-BmpIcon $bmp $Path
    $font.Dispose(); $textBrush.Dispose(); $pen.Dispose(); $fill.Dispose(); $round.Dispose(); $g.Dispose(); $bmp.Dispose()
}

function Ensure-Icons($Pages) {
    $dir = Join-Path $Root 'icons'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    foreach ($item in $Pages) {
        $stem = ($item.Name.ToLower() -replace '[^a-z0-9]+', '-')
        $off = Join-Path $dir ($stem + '-off.ico')
        $on = Join-Path $dir ($stem + '-on.ico')
        if (-not (Test-Path -LiteralPath $off)) { New-LetterIcon $item.Letter $item.Idle $item.Bar $false $off }
        if (-not (Test-Path -LiteralPath $on)) { New-LetterIcon $item.Letter $item.On $item.Bar $true $on }
    }
}

function Get-IconPath($Page, [bool]$Active) {
    $stem = ($Page.Name.ToLower() -replace '[^a-z0-9]+', '-')
    $suffix = if ($Active) { '-on.ico' } else { '-off.ico' }
    return (Join-Path (Join-Path $Root 'icons') ($stem + $suffix))
}

function Test-CustomIcon([string]$IconLocation) {
    if (-not $IconLocation) { return $false }
    $path = ($IconLocation -split ',')[0].Trim().Trim('"')
    if (-not $path) { return $false }
    try { $path = [System.IO.Path]::GetFullPath($path) } catch { return $false }
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    $icons = [System.IO.Path]::GetFullPath((Join-Path $Root 'icons'))
    if ($path.StartsWith($icons, [System.StringComparison]::OrdinalIgnoreCase)) { return $false }
    return $true
}

function Get-ArgPage([string]$Arguments) {
    if ($Arguments -match 'Show-Page\.vbs"\s+"([^"]+)"') { return $Matches[1] }
    if ($Arguments -match 'Show-Page\.vbs"\s+(\S+)') { return $Matches[1] }
    return $null
}

function Get-LabelPage([string]$ButtonFile) {
    $label = [System.IO.Path]::GetFileNameWithoutExtension($ButtonFile)
    if ($label -match '^\d+\s+(.+)$') { return $Matches[1].Trim() }
    return $label.Trim()
}

function Sync-ButtonEdits($Pages) {
    $shell = New-Object -ComObject WScript.Shell
    $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
    $list = @($Pages)
    $renamed = @{}
    $changed = $false
    foreach ($file in @(Get-ChildItem -LiteralPath $Screen -Filter '*.lnk' -File -Force)) {
        $sc = $shell.CreateShortcut($file.FullName)
        if ($sc.TargetPath -ne $wscript -or $sc.Arguments -notlike '*Show-Page.vbs*') { continue }
        $argPage = Get-ArgPage $sc.Arguments
        if (-not $argPage) { continue }
        $page = $list | Where-Object { $_.Name -eq $argPage } | Select-Object -First 1
        if (-not $page) { continue }
        $labelPage = Get-LabelPage $file.Name
        if (-not $labelPage) { continue }
        if ($page.Fixed -or $page.Name -eq 'Clear' -or $page.Name -eq 'Settings and Configs') {
            if ($file.Name -ne $page.Button) {
                $page.Button = $file.Name
                $changed = $true
                Write-Log "LABEL $($page.Name) -> $($file.Name)"
            }
            continue
        }
        if ($labelPage -ne $page.Name) {
            $valid = $labelPage -match '^[A-Za-z0-9][A-Za-z0-9 \-]{0,30}$'
            $taken = ($ReservedDirs -contains $labelPage) -or (@($list | Where-Object { $_.Name -eq $labelPage }).Count -gt 0)
            if (-not $valid -or $taken) {
                Rename-Item -LiteralPath $file.FullName -NewName $page.Button
                Write-Log "RENAME-SKIP $labelPage"
                continue
            }
            $src = Join-Path $Root $page.Name
            $dst = Join-Path $Root $labelPage
            if (Test-Path -LiteralPath $src) {
                Move-Item -LiteralPath $src -Destination $dst
            }
            $renamed[$page.Name] = $labelPage
            $page.Letter = $labelPage.Substring(0, 1).ToUpper()
            Write-Log "RENAME $($page.Name) -> $labelPage"
            $page.Name = $labelPage
            $changed = $true
        }
        if ($file.Name -ne $page.Button) {
            $page.Button = $file.Name
            $changed = $true
        }
    }
    if ($changed) { Save-Pages $list }
    return @{ Pages = $(if ($changed) { @(Load-Pages) } else { $list }); Renamed = $renamed }
}

function Write-Launcher([string]$Path, [string]$PageName) {
    $page = $PageName.Replace('"', '')
    $text = @"
' Opens one layout. A shortcut dropped on its button moves to this layout.
Dim page, folder, fso, shell, i, extra, arg, cmd
page = "$page"
Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("Wscript.Shell")
folder = fso.GetParentFolderName(fso.GetParentFolderName(WScript.ScriptFullName))
extra = ""
For i = 0 To WScript.Arguments.Count - 1
    arg = Replace(WScript.Arguments(i), """", """""")
    extra = extra & " """ & arg & """"
Next
cmd = "wscript.exe //B //Nologo """ & folder & "\Show-Page.vbs"" """ & page & """" & extra
shell.Run cmd, 0, False
"@
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $text = ($text -replace "`r`n", "`n") -replace "`n", "`r`n"
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($Path, $text, $utf8)
}

function Sync-Launchers($Pages) {
    $dir = Join-Path $Root 'launch'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $keep = @{}
    foreach ($item in $Pages) {
        $name = $item.Name + '.vbs'
        $keep[$name] = $true
        Write-Launcher (Join-Path $dir $name) $item.Name
    }
    Get-ChildItem -LiteralPath $dir -Filter '*.vbs' -File -Force | ForEach-Object {
        if (-not $keep.ContainsKey($_.Name)) { Remove-Exact $_.FullName }
    }
}

function Get-LauncherPath([string]$PageName) {
    return Join-Path (Join-Path $Root 'launch') ($PageName + '.vbs')
}

function Get-ButtonPage([string]$Arguments) {
    $shown = Get-ArgPage $Arguments
    if ($shown) { return $shown }
    if ($Arguments -match 'launch\\([^"\\]+)\.vbs') { return $Matches[1] }
    return ''
}

function Ensure-NavButtons($Pages, [string]$ActivePage) {
    Sync-Launchers $Pages
    $shell = New-Object -ComObject WScript.Shell
    $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
    $keep = @{}
    foreach ($item in $Pages) {
        $keep[$item.Button] = $true
        $lnkPath = Join-Path $Screen $item.Button
        $desiredArgs = "//B //Nologo `"$(Get-LauncherPath $item.Name)`""
        $exists = Test-Path -LiteralPath $lnkPath
        $customIcon = $null
        $write = -not $exists
        if ($exists) {
            $existing = $shell.CreateShortcut($lnkPath)
            if (Test-CustomIcon $existing.IconLocation) { $customIcon = $existing.IconLocation }
            $wantedIcon = if ($customIcon) { $customIcon } else { (Get-IconPath $item ($item.Name -eq $ActivePage)) + ',0' }
            if ($existing.TargetPath -ne $wscript -or $existing.Arguments -ne $desiredArgs) { $write = $true }
            elseif ($existing.IconLocation -ne $wantedIcon) { $write = $true }
        }
        if (-not $write) { continue }
        $lnk = $shell.CreateShortcut($lnkPath)
        $lnk.TargetPath = $wscript
        $lnk.Arguments = $desiredArgs
        $lnk.WorkingDirectory = $Root
        $lnk.WindowStyle = 7
        $lnk.Description = "Show the $($item.Name) layout, or drop a shortcut here to move it"
        if ($customIcon) { $lnk.IconLocation = $customIcon }
        else { $lnk.IconLocation = (Get-IconPath $item ($item.Name -eq $ActivePage)) + ',0' }
        if ($item.Hotkey) { $lnk.Hotkey = $item.Hotkey }
        $lnk.Save()
    }
    Get-ChildItem -LiteralPath $Screen -Filter '*.lnk' -File -Force | ForEach-Object {
        if ($keep.ContainsKey($_.Name)) { return }
        $sc = $shell.CreateShortcut($_.FullName)
        if ($sc.Arguments -like '*Show-Page.vbs*' -or $sc.Arguments -like '*\launch\*.vbs*') { Remove-Exact $_.FullName }
    }
}

function Repair-PinnedButtons($Pages, [string]$ActivePage) {
    $pinRoot = Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'
    if (-not (Test-Path -LiteralPath $pinRoot)) { return }
    $shell = New-Object -ComObject WScript.Shell
    $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
    foreach ($file in @(Get-ChildItem -LiteralPath $pinRoot -Filter '*.lnk' -File -Force)) {
        $existing = $shell.CreateShortcut($file.FullName)
        if ($existing.Arguments -notlike '*Show-Page.vbs*' -and $existing.Arguments -notlike '*\launch\*.vbs*') { continue }
        $argPage = Get-ButtonPage $existing.Arguments
        $item = $Pages | Where-Object { $_.Name -eq $argPage } | Select-Object -First 1
        if (-not $item) { continue }
        $desiredArgs = "//B //Nologo `"$(Get-LauncherPath $item.Name)`""
        $customIcon = $null
        if (Test-CustomIcon $existing.IconLocation) { $customIcon = $existing.IconLocation }
        $wantedIcon = if ($customIcon) { $customIcon } else { (Get-IconPath $item ($item.Name -eq $ActivePage)) + ',0' }
        if ($existing.TargetPath -eq $wscript -and $existing.Arguments -eq $desiredArgs -and $existing.IconLocation -eq $wantedIcon -and $existing.WorkingDirectory -eq $Root) { continue }
        $lnk = $shell.CreateShortcut($file.FullName)
        $lnk.TargetPath = $wscript
        $lnk.Arguments = $desiredArgs
        $lnk.WorkingDirectory = $Root
        $lnk.WindowStyle = 7
        $lnk.Description = "Show the $($item.Name) layout, or drop a shortcut here to move it"
        if ($customIcon) { $lnk.IconLocation = $customIcon }
        else { $lnk.IconLocation = (Get-IconPath $item ($item.Name -eq $ActivePage)) + ',0' }
        if ($item.Hotkey) { $lnk.Hotkey = $item.Hotkey }
        $lnk.Save()
    }
}

function Repair-VisibleTools {
    $shell = New-Object -ComObject WScript.Shell
    $dir = Join-Path $Root 'Settings and Configs'
    foreach ($name in @('Add layout.lnk', 'Remove layout.lnk', 'Flip screens.lnk', 'Make Icon.lnk', 'Icon folder.lnk', 'Start here.lnk', 'About.lnk', 'Control Panel.lnk', 'Add Page.lnk', 'Remove Page.lnk')) {
        $onScreen = Join-Path $Screen $name
        if (-not (Test-Path -LiteralPath $onScreen)) { continue }
        $sc = $shell.CreateShortcut($onScreen)
        $blob = ([string]$sc.Arguments) + ' ' + ([string]$sc.TargetPath)
        if ($blob -notmatch 'Add Page\.vbs|Remove Page\.vbs|Flip screens\.vbs|Make-Icon\.ps1|\\icons|Start here\.txt|ABOUT\.txt|Control Panel\.vbs') { continue }
        $masterName = $name
        if ($name -eq 'Add Page.lnk') { $masterName = 'Add layout.lnk' }
        if ($name -eq 'Remove Page.lnk') { $masterName = 'Remove layout.lnk' }
        $master = Join-Path $dir $masterName
        if (-not (Test-Path -LiteralPath $master)) { continue }
        $good = $shell.CreateShortcut($master)
        if ($name -eq $masterName -and $sc.TargetPath -eq $good.TargetPath -and $sc.Arguments -eq $good.Arguments) { continue }
        Copy-Item -LiteralPath $master -Destination (Join-Path $Screen $masterName) -Force
        if ($name -ne $masterName) { Remove-Exact $onScreen }
    }
}

function Ensure-SettingsTools {
    $dir = Join-Path $Root 'Settings and Configs'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $shell = New-Object -ComObject WScript.Shell
    $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $explorer = Join-Path $env:SystemRoot 'explorer.exe'
    $notepad = Join-Path $env:SystemRoot 'System32\notepad.exe'
    $tools = @(
        @{ Name = 'Add layout.lnk'; Target = $wscript; Args = "//Nologo `"$(Join-Path $Root 'Add Page.vbs')`""; Style = 7 }
        @{ Name = 'Remove layout.lnk'; Target = $wscript; Args = "//Nologo `"$(Join-Path $Root 'Remove Page.vbs')`""; Style = 7 }
        @{ Name = 'Flip screens.lnk'; Target = $wscript; Args = "//Nologo `"$(Join-Path $Root 'Flip screens.vbs')`""; Style = 7 }
        @{ Name = 'Make Icon.lnk'; Target = $powershell; Args = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $Root 'Make-Icon.ps1')`""; Style = 1 }
        @{ Name = 'Icon folder.lnk'; Target = $explorer; Args = "`"$(Join-Path $Root 'icons')`""; Style = 1 }
        @{ Name = 'Windows Settings.lnk'; Target = $explorer; Args = 'ms-settings:'; Style = 1 }
        @{ Name = 'Start here.lnk'; Target = $notepad; Args = "`"$(Join-Path $Root 'Start here.txt')`""; Style = 1 }
        @{ Name = 'About.lnk'; Target = $notepad; Args = "`"$(Join-Path $Root 'ABOUT.txt')`""; Style = 1 }
        @{ Name = 'Control Panel.lnk'; Target = $wscript; Args = "//Nologo `"$(Join-Path $Root 'Control Panel.vbs')`""; Style = 1 }
    )
    foreach ($tool in $tools) {
        $lnk = $shell.CreateShortcut((Join-Path $dir $tool.Name))
        $lnk.TargetPath = $tool.Target
        $lnk.Arguments = $tool.Args
        $lnk.WorkingDirectory = $Root
        $lnk.WindowStyle = $tool.Style
        $lnk.Save()
    }
    foreach ($stale in @('Add Page.lnk', 'Remove Page.lnk')) {
        $inFolder = Join-Path $dir $stale
        if (Test-Path -LiteralPath $inFolder) { Remove-Exact $inFolder }
        $onScreen = Join-Path $Screen $stale
        if (-not (Test-Path -LiteralPath $onScreen)) { continue }
        $sc = $shell.CreateShortcut($onScreen)
        if ($sc.Arguments -like ('*' + $Root + '*')) { Remove-Exact $onScreen }
    }
}

function Ensure-Native {
    if ([type]::GetType('DeskRefresh')) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class DeskRefresh {
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    public static extern void SHChangeNotify(uint eventId, uint flags, string item1, IntPtr item2);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool SystemParametersInfo(int action, int param, string value, int winIni);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr FindWindow(string cls, string wnd);
    [DllImport("user32.dll")]
    public static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);
}
'@
}

function Update-Screen {
    Ensure-Native
    [DeskRefresh]::SHChangeNotify(0x1000, 0x5, $Screen, [IntPtr]::Zero)
    [DeskRefresh]::SHChangeNotify(0x1000, 0x5, $Public, [IntPtr]::Zero)
    $progman = [DeskRefresh]::FindWindow('Progman', 'Program Manager')
    if ($progman -ne [IntPtr]::Zero) {
        [void][DeskRefresh]::PostMessage($progman, 0x100, [IntPtr]0x74, [IntPtr]::Zero)
        [void][DeskRefresh]::PostMessage($progman, 0x101, [IntPtr]0x74, [IntPtr]::Zero)
    }
}

function Sync-Wallpaper([string]$Page) {
    $walls = Get-WallFiles $Page
    if (-not $walls.Base -and $walls.Numbered.Count -eq 0) {
        Write-Log "WALL-SKIP $Page"
        return $false
    }
    Ensure-Wall
    [DeskWall]::SetFill()
    if ($walls.Numbered.Count -eq 0) {
        [DeskWall]::SetAll($walls.Base)
        Write-Log "WALL $Page all"
        return $true
    }
    $monitors = @(Get-OrderedMonitorIds)
    for ($i = 0; $i -lt $monitors.Count; $i++) {
        $n = $i + 1
        $path = $null
        if ($walls.Numbered.ContainsKey($n)) { $path = $walls.Numbered[$n] }
        elseif ($walls.Base) { $path = $walls.Base }
        if (-not $path) { continue }
        [DeskWall]::SetOne($monitors[$i], $path)
        Write-Log "WALL $Page screen $n"
    }
    return $true
}

function Ensure-ParkingBin {
    if (-not (Test-Path -LiteralPath $Parked)) {
        New-Item -ItemType Directory -Path $Parked | Out-Null
    }
    $link = Join-Path $Screen 'Parking Bin'
    $ok = $false
    if (Test-Path -LiteralPath $link) {
        $item = Get-Item -LiteralPath $link -Force
        if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
            if (@($item.Target) -contains $Parked) { $ok = $true }
            else { Remove-Exact $link }
        }
    }
    if (-not $ok) {
        if (Test-Path -LiteralPath $link) { return }
        New-Item -ItemType Junction -Path $link -Target $Parked | Out-Null
        Write-Log 'PARKING-BIN'
    }
}

function Ensure-PageBin($Pages, [string]$ActivePage) {
    foreach ($page in $Pages) {
        $storage = Join-Path (Join-Path $Root $page.Name) 'Bin'
        if (-not (Test-Path -LiteralPath $storage)) {
            New-Item -ItemType Directory -Path $storage | Out-Null
        }
    }
    Get-ChildItem -LiteralPath $Screen -Force | Where-Object {
        $_.Name -like '* Bin' -and $_.Name -ne 'Parking Bin' -and $_.Name -ne "$ActivePage Bin"
    } | ForEach-Object {
        if ($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { Remove-Exact $_.FullName }
    }
    $link = Join-Path $Screen "$ActivePage Bin"
    $target = Join-Path (Join-Path $Root $ActivePage) 'Bin'
    $ready = $false
    if (Test-Path -LiteralPath $link) {
        $item = Get-Item -LiteralPath $link -Force
        $points = @($item.Target) -contains $target
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -and $points) { $ready = $true }
        elseif ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { Remove-Exact $link }
    }
    if (-not $ready -and -not (Test-Path -LiteralPath $link)) {
        New-Item -ItemType Junction -Path $link -Target $target | Out-Null
        Write-Log "PAGE-BIN $ActivePage"
    }
}

function Get-OwnedPage($Pages, [string]$FileName) {
    foreach ($page in $Pages) {
        $candidate = Join-Path (Join-Path $Root $page.Name) $FileName
        if (Test-Path -LiteralPath $candidate) { return $page.Name }
    }
    return $null
}

function Adopt-ScreenChanges($Pages, [string]$Previous) {
    $script:KeptFresh = @()
    if (-not $Previous) { return }
    if (-not ($Pages.Name -contains $Previous)) { return }
    $snapshot = Read-NameList $SnapshotFile
    if ($snapshot.Count -eq 0 -and -not (Test-Path -LiteralPath $SnapshotFile)) { return }
    $nav = @($Pages | ForEach-Object { $_.Button })
    $shell = New-Object -ComObject WScript.Shell
    $screenNames = @(Get-ChildItem -LiteralPath $Screen -Force | Where-Object {
        -not (Test-ReservedFile $_.Name) -and ($nav -notcontains $_.Name) -and $_.Name -ne 'Parking Bin' -and $_.Name -notlike '* Bin'
    } | Where-Object {
        if ($_.Extension -ne '.lnk') { return $true }
        $linked = $shell.CreateShortcut($_.FullName)
        return $linked.Arguments -notlike '*Show-Page.vbs*'
    } | ForEach-Object { $_.Name })

    $ownedKnown = Test-Path -LiteralPath $OwnedFile
    $ownedAtShow = @(Read-NameList $OwnedFile)
    $fresh = New-Object System.Collections.Generic.List[string]
    foreach ($file in (Get-PageFiles $Previous)) {
        $wasShown = $snapshot -contains $file.Name
        $stillThere = Test-Path -LiteralPath (Join-Path $Screen $file.Name)
        # A file dragged into the page folder during this visit was not owned yet.
        # Missing from the screen only deletes a file the page already had.
        $wasOwned = $ownedAtShow -contains $file.Name
        if ($wasOwned -and $wasShown -and -not $stillThere) {
            Remove-Exact $file.FullName
            Write-Log "DROP $($file.Name) from $Previous"
        }
    }

    # Items dropped on Clear stay on every page. They are not filed into Clear.
    if ($Previous -eq 'Clear') { return }

    foreach ($name in $screenNames) {
        $owner = Get-OwnedPage $Pages $name
        if ($owner -and $owner -ne $Previous) { continue }
        $dest = Join-Path (Join-Path $Root $Previous) $name
        $wasThere = Test-Path -LiteralPath $dest
        try {
            Copy-Exact (Join-Path $Screen $name) $dest
            Write-Log "KEEP $name on $Previous"
            if (-not $wasThere) { [void]$fresh.Add($name) }
        }
        catch {
            Write-Log "KEEP-FAIL $name :: $($_.Exception.Message)"
        }
    }
    # A file dropped into the layout folder during this visit was not owned yet.
    # Skip this when the owned list has never been written, or the whole layout looks new.
    if ($ownedKnown) {
        foreach ($file in (Get-PageFiles $Previous)) {
            $known = $false
            foreach ($have in $fresh) {
                if ($have.Equals($file.Name, [System.StringComparison]::OrdinalIgnoreCase)) { $known = $true }
            }
            if (-not $known -and ($ownedAtShow -notcontains $file.Name)) { [void]$fresh.Add($file.Name) }
        }
    }
    $script:KeptFresh = @($fresh)
}

function Get-MoveText([string]$Layout, [string[]]$Names) {
    $labels = @($Names | ForEach-Object { Get-DesktopLabel $_ } | Where-Object { $_ })
    if ($labels.Count -eq 0) { return '' }
    if ($Layout -eq 'Clear') {
        if ($labels.Count -eq 1) { return "$($labels[0]) stays on every layout. Clear does not keep shortcuts." }
        if ($labels.Count -gt 4) { return "$($labels.Count) shortcuts stay on every layout. Clear does not keep shortcuts." }
        if ($labels.Count -eq 2) { return "$($labels[0]) and $($labels[1]) stay on every layout. Clear does not keep shortcuts." }
        $last = $labels[$labels.Count - 1]
        $lead = ($labels[0..($labels.Count - 2)] -join ', ')
        return "$lead, and $last stay on every layout. Clear does not keep shortcuts."
    }
    if ($labels.Count -eq 1) { return "Moved $($labels[0]) to $Layout." }
    if ($labels.Count -gt 4) { return "Moved $($labels.Count) shortcuts to $Layout." }
    if ($labels.Count -eq 2) { return "Moved $($labels[0]) and $($labels[1]) to $Layout." }
    $last = $labels[$labels.Count - 1]
    $lead = ($labels[0..($labels.Count - 2)] -join ', ')
    return "Moved $lead, and $last to $Layout."
}

function Test-LayoutButton([string]$Path) {
    if ([System.IO.Path]::GetExtension($Path) -ne '.lnk') { return $false }
    $shell = New-Object -ComObject WScript.Shell
    $linked = $shell.CreateShortcut($Path)
    $blob = ([string]$linked.Arguments) + ' ' + ([string]$linked.TargetPath)
    return ($blob -like '*Show-Page.vbs*' -or $blob -like '*\launch\*.vbs*')
}

function Get-LooseDesktop($Pages) {
    $nav = @($Pages | ForEach-Object { $_.Button })
    @(Get-ChildItem -LiteralPath $Screen -Force | Where-Object {
        -not (Test-ReservedFile $_.Name) -and ($nav -notcontains $_.Name) -and $_.Name -ne 'Parking Bin' -and $_.Name -notlike '* Bin'
    } | Where-Object {
        if ($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { return $false }
        if ($_.Extension -eq '.lnk' -and (Test-LayoutButton $_.FullName)) { return $false }
        return $true
    })
}

function Get-ParkText([string[]]$Names) {
    $labels = @($Names | ForEach-Object { Get-DesktopLabel $_ } | Where-Object { $_ })
    if ($labels.Count -eq 0) { return '' }
    if ($labels.Count -eq 1) { return "Clear stays empty. $($labels[0]) is in Parking. Uninstall puts it back." }
    if ($labels.Count -eq 2) { return "Clear stays empty. $($labels[0]) and $($labels[1]) are in Parking. Uninstall puts them back." }
    if ($labels.Count -gt 4) { return "Clear stays empty. $($labels.Count) shortcuts are in Parking. Uninstall puts them back." }
    $last = $labels[$labels.Count - 1]
    $lead = ($labels[0..($labels.Count - 2)] -join ', ')
    return "Clear stays empty. $lead, and $last are in Parking. Uninstall puts them back."
}

function Collect-OriginalDesktop($Pages) {
    $marker = Join-Path $Root 'original-gathered.txt'
    if (Test-Path -LiteralPath $marker) { return $Pages }
    if (Test-Path -LiteralPath (Join-Path $Root 'active-page.txt')) {
        Set-Content -LiteralPath $marker -Value 'skipped' -Encoding ASCII
        return $Pages
    }
    $loose = @(Get-LooseDesktop $Pages)
    if (-not (Test-Path -LiteralPath $Parked)) { New-Item -ItemType Directory -Path $Parked | Out-Null }
    $kept = New-Object System.Collections.Generic.List[string]
    foreach ($item in $loose) {
        Copy-Exact $item.FullName (Join-Path $Parked $item.Name)
        Remove-Exact $item.FullName
        [void]$kept.Add($item.Name)
        Write-Log "PARK-ORIGINAL $($item.Name)"
    }
    if ($kept.Count -gt 0) {
        Write-NameList (Join-Path $Root 'original-parked.txt') @($kept)
        $script:GatherNote = Get-ParkText @($kept)
    }
    Set-Content -LiteralPath $marker -Value 'done' -Encoding ASCII
    return $Pages
}

function Move-ToLayout([string]$PageName, [string]$ListPath) {
    $pages = @(Load-Pages)
    if (-not ($pages.Name -contains $PageName)) { throw "There is no layout named $PageName." }
    if (-not $ListPath -or -not (Test-Path -LiteralPath $ListPath)) { return '' }
    $paths = @(Read-NameList $ListPath)
    Remove-Exact $ListPath
    $nav = @($pages | ForEach-Object { $_.Button })
    $activeFile = Join-Path $Root 'active-page.txt'
    $active = if (Test-Path -LiteralPath $activeFile) { (Get-Content -LiteralPath $activeFile -Raw).Trim() } else { '' }
    $moved = New-Object System.Collections.Generic.List[string]
    foreach ($path in $paths) {
        if (-not (Test-Path -LiteralPath $path)) { continue }
        $item = Get-Item -LiteralPath $path -Force
        if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { continue }
        if (Test-ReservedFile $item.Name) { continue }
        if ($nav -contains $item.Name -or $item.Name -eq 'Parking Bin' -or $item.Name -like '* Bin') { continue }
        if (Test-LayoutButton $item.FullName) { continue }
        if ($PageName -eq 'Clear') {
            foreach ($other in $pages) {
                $otherFile = Join-Path (Join-Path $Root $other.Name) $item.Name
                if (Test-Path -LiteralPath $otherFile) { Remove-Exact $otherFile }
            }
        }
        else {
            $destDir = Join-Path $Root $PageName
            if (-not (Test-Path -LiteralPath $destDir)) { New-Item -ItemType Directory -Path $destDir | Out-Null }
            Copy-Exact $item.FullName (Join-Path $destDir $item.Name)
            foreach ($other in $pages) {
                if ($other.Name -eq $PageName) { continue }
                $otherFile = Join-Path (Join-Path $Root $other.Name) $item.Name
                if (Test-Path -LiteralPath $otherFile) { Remove-Exact $otherFile }
            }
            if ($active -ne $PageName) {
                $live = Join-Path $Screen $item.Name
                if (Test-Path -LiteralPath $live) { Remove-Exact $live }
            }
        }
        if (Test-Path -LiteralPath $SnapshotFile) {
            Write-NameList $SnapshotFile @(Read-NameList $SnapshotFile | Where-Object { $_ -ne $item.Name })
        }
        if (Test-Path -LiteralPath $OwnedFile) {
            $owned = @(Read-NameList $OwnedFile | Where-Object { $_ -ne $item.Name })
            if ($active -eq $PageName -and $PageName -ne 'Clear') { $owned += $item.Name }
            Write-NameList $OwnedFile $owned
        }
        [void]$moved.Add($item.Name)
        Write-Log "TAKE $($item.Name) -> $PageName"
    }
    if ($moved.Count -eq 0) { return '' }
    Update-Screen
    return (Get-MoveText $PageName @($moved))
}

function Show-Desktop($Pages, [string]$ActivePage, [string]$FromPage) {
    $Pages = @(Collect-OriginalDesktop $Pages)
    Ensure-SettingsTools
    $nav = @($Pages | ForEach-Object { $_.Button })
    $fallback = @($Pages | Where-Object { $_.Name -ne 'Clear' } | Select-Object -First 1).Name
    if (-not $fallback) { $fallback = 'Clear' }
    $skipPublic = @('desktop.ini', 'thumbs.db') + $nav
    Get-ChildItem -LiteralPath $Public -Force | Where-Object { $skipPublic -notcontains $_.Name -and $_.Name -ne 'Reset positions' } | ForEach-Object {
        $owner = Get-OwnedPage $Pages $_.Name
        $parkedHit = Join-Path $Parked $_.Name
        if (Test-Path -LiteralPath $parkedHit) {
            Copy-Exact $_.FullName $parkedHit
        }
        elseif ($owner) {
            Copy-Exact $_.FullName (Join-Path (Join-Path $Root $owner) $_.Name)
        }
        else {
            Copy-Exact $_.FullName (Join-Path (Join-Path $Root $fallback) $_.Name)
        }
        Remove-Exact $_.FullName
    }

    # Scale onto the current main display before the leaving page is saved.
    Sync-Placement
    if ($FromPage -and $FromPage -ne $ActivePage) {
        Save-PageSpots $FromPage $nav
    }

    # Only the page being left is allowed to store the files currently on screen.
    if ($FromPage -and $FromPage -ne $ActivePage) {
        foreach ($file in (Get-PageFiles $FromPage)) {
            $live = Join-Path $Screen $file.Name
            if (-not (Test-Path -LiteralPath $live)) { continue }
            Copy-Exact $live $file.FullName
            $snap = @(Read-NameList $SnapshotFile | Where-Object { $_ -ne $file.Name })
            Write-NameList $SnapshotFile $snap
            try { Remove-Exact $live }
            catch { Write-Log "BUSY $($file.Name)" }
        }
    }
    foreach ($page in $Pages) {
        if ($page.Name -eq $ActivePage -or $page.Name -eq $FromPage) { continue }
        foreach ($file in (Get-PageFiles $page.Name)) {
            $live = Join-Path $Screen $file.Name
            if (-not (Test-Path -LiteralPath $live)) { continue }
            $snap = @(Read-NameList $SnapshotFile | Where-Object { $_ -ne $file.Name })
            Write-NameList $SnapshotFile $snap
            try { Remove-Exact $live }
            catch { Write-Log "BUSY $($file.Name)" }
        }
    }

    foreach ($file in (Get-PageFiles $ActivePage)) {
        $live = Join-Path $Screen $file.Name
        if (-not (Test-Path -LiteralPath $live)) {
            Copy-Exact $file.FullName $live
            continue
        }
        if ($FromPage -eq $ActivePage) {
            Copy-Exact $live $file.FullName
            continue
        }
        $parkPath = Join-Path $Parked $file.Name
        Copy-Exact $live $parkPath
        Remove-Exact $live
        Copy-Exact $file.FullName $live
        Write-Log "PARK-REPLACE $($file.Name)"
    }

    Ensure-Icons $Pages
    Ensure-NavButtons $Pages $ActivePage
    Ensure-ParkingBin
    Ensure-PageBin $Pages $ActivePage
    $shown = @(Get-ChildItem -LiteralPath $Screen -Force | Where-Object {
        -not (Test-ReservedFile $_.Name) -and ($nav -notcontains $_.Name)
    } | ForEach-Object { $_.Name })
    Write-NameList $SnapshotFile $shown
    Write-NameList $OwnedFile @(Get-PageFiles $ActivePage | ForEach-Object { $_.Name })
    Set-Content -LiteralPath (Join-Path $Root 'active-page.txt') -Value $ActivePage -Encoding ASCII
    try { Sync-Wallpaper $ActivePage } catch { Write-Log "WALL-FAIL $($_.Exception.Message)" }
    Update-Screen
    # AXION: wait for Explorer to list every icon instead of a blind 400 ms.
    Wait-DeskIcons @(Get-PageFiles $ActivePage | ForEach-Object { Get-DesktopLabel $_.Name })
    $spotFile = Join-Path (Join-Path $Root 'positions') ($ActivePage + '.txt')
    if (Test-Path -LiteralPath $spotFile) {
        Restore-PageSpots $ActivePage $nav
    }
    else {
        $fresh = @(Get-PageFiles $ActivePage | ForEach-Object { Get-DesktopLabel $_.Name } | Sort-Object)
        # CORE v2: free placement leaves a first-time page where Windows put it.
        if (Get-FreePlacement) { Write-Log "SPOTS-FREE $ActivePage" }
        else {
            Set-DefaultGrid $fresh
            Write-Log "SPOTS-DEFAULT $ActivePage"
        }
        # AXION: save right away so this page is no longer unprocessed.
        Save-PageSpots $ActivePage $nav
    }
    Write-LivePlacement (Get-IconFrame)
    Write-Log "OK $ActivePage"
}

function Ensure-Spots {
    if ([type]::GetType('DeskSpots')) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class DeskSpots {
    const uint LVM_GETITEMCOUNT = 0x1004;
    const uint LVM_GETITEMTEXTW = 0x1073;
    const uint LVM_GETITEMPOSITION = 0x1010;
    const uint LVM_SETITEMPOSITION = 0x100F;
    const uint PROCESS_VM = 0x0438;
    const uint MEM_COMMIT = 0x1000;
    const uint MEM_RELEASE = 0x8000;
    const uint PAGE_READWRITE = 0x04;

    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
    struct LvItem {
        public uint mask; public int iItem; public int iSubItem; public uint state; public uint stateMask;
        public IntPtr pszText; public int cchTextMax; public int iImage; public IntPtr lParam;
        public int iIndent; public int iGroupId; public uint cColumns; public IntPtr puColumns; public IntPtr piColFmt;
        public int iGroup;
    }

    public static IntPtr FindList() {
        IntPtr prog = FindWindow("Progman", null);
        IntPtr list = ListFrom(prog);
        if (list != IntPtr.Zero) return list;
        IntPtr worker = IntPtr.Zero;
        while ((worker = FindWindowEx(IntPtr.Zero, worker, "WorkerW", null)) != IntPtr.Zero) {
            list = ListFrom(worker);
            if (list != IntPtr.Zero) return list;
        }
        return IntPtr.Zero;
    }

    static IntPtr ListFrom(IntPtr parent) {
        IntPtr def = FindWindowEx(parent, IntPtr.Zero, "SHELLDLL_DefView", null);
        return FindWindowEx(def, IntPtr.Zero, "SysListView32", null);
    }

    public static string ReadAll() {
        IntPtr list = FindList();
        if (list == IntPtr.Zero) return "";
        uint pid;
        GetWindowThreadProcessId(list, out pid);
        IntPtr proc = OpenProcess(PROCESS_VM, false, pid);
        if (proc == IntPtr.Zero) return "";
        int count = SendMessage(list, LVM_GETITEMCOUNT, IntPtr.Zero, IntPtr.Zero);
        IntPtr remoteText = VirtualAllocEx(proc, IntPtr.Zero, 520, MEM_COMMIT, PAGE_READWRITE);
        IntPtr remoteItem = VirtualAllocEx(proc, IntPtr.Zero, 256, MEM_COMMIT, PAGE_READWRITE);
        IntPtr remotePt = VirtualAllocEx(proc, IntPtr.Zero, 16, MEM_COMMIT, PAGE_READWRITE);
        var sb = new StringBuilder();
        for (int i = 0; i < count; i++) {
            LvItem item = new LvItem();
            item.pszText = remoteText;
            item.cchTextMax = 260;
            byte[] raw = Raw(item);
            WriteProcessMemory(proc, remoteItem, raw, raw.Length, IntPtr.Zero);
            byte[] blank = new byte[520];
            WriteProcessMemory(proc, remoteText, blank, blank.Length, IntPtr.Zero);
            SendMessage(list, LVM_GETITEMTEXTW, (IntPtr)i, remoteItem);
            byte[] text = new byte[520];
            IntPtr got;
            ReadProcessMemory(proc, remoteText, text, text.Length, out got);
            string name = Encoding.Unicode.GetString(text).TrimEnd('\0');
            SendMessage(list, LVM_GETITEMPOSITION, (IntPtr)i, remotePt);
            byte[] ptb = new byte[8];
            ReadProcessMemory(proc, remotePt, ptb, 8, out got);
            int x = BitConverter.ToInt32(ptb, 0);
            int y = BitConverter.ToInt32(ptb, 4);
            sb.AppendLine(i + "\t" + x + "\t" + y + "\t" + name);
        }
        VirtualFreeEx(proc, remoteText, 0, MEM_RELEASE);
        VirtualFreeEx(proc, remoteItem, 0, MEM_RELEASE);
        VirtualFreeEx(proc, remotePt, 0, MEM_RELEASE);
        CloseHandle(proc);
        return sb.ToString();
    }

    public static void Move(int index, int x, int y) {
        IntPtr list = FindList();
        if (list == IntPtr.Zero) return;
        int packed = (y << 16) | (x & 0xFFFF);
        SendMessage(list, LVM_SETITEMPOSITION, (IntPtr)index, (IntPtr)packed);
    }

    static byte[] Raw(LvItem item) {
        int size = Marshal.SizeOf(typeof(LvItem));
        byte[] raw = new byte[size];
        IntPtr mem = Marshal.AllocHGlobal(size);
        Marshal.StructureToPtr(item, mem, false);
        Marshal.Copy(mem, raw, 0, size);
        Marshal.FreeHGlobal(mem);
        return raw;
    }

    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr FindWindow(string c, string w);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr c, string cls, string w);
    [DllImport("user32.dll")] static extern int SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll")] static extern IntPtr VirtualAllocEx(IntPtr proc, IntPtr addr, uint size, uint type, uint protect);
    [DllImport("kernel32.dll")] static extern bool VirtualFreeEx(IntPtr proc, IntPtr addr, uint size, uint type);
    [DllImport("kernel32.dll")] static extern bool WriteProcessMemory(IntPtr proc, IntPtr addr, byte[] buf, int size, IntPtr written);
    [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr proc, IntPtr addr, byte[] buf, int size, out IntPtr read);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
}
'@
}

function Get-SpotRows {
    Ensure-Spots
    $text = [DeskSpots]::ReadAll()
    if (-not $text) { return @() }
    @($text -split "`r?`n" | Where-Object { $_ -match "`t" })
}

function Wait-DeskIcons([string[]]$Labels) {
    # AXION: poll the desktop list until all expected labels show (cap ~3 s).
    Start-Sleep -Milliseconds 150
    if (-not $Labels -or $Labels.Count -eq 0) { return }
    Ensure-Spots
    $deadline = (Get-Date).AddMilliseconds(3000)
    $pause = 100
    while ($true) {
        $seen = @{}
        foreach ($row in (Get-SpotRows)) {
            $parts = $row -split "`t", 4
            if ($parts.Count -ge 4) { $seen[$parts[3]] = $true }
        }
        $missing = @($Labels | Where-Object { -not $seen.ContainsKey($_) })
        if ($missing.Count -eq 0) { return }
        if ((Get-Date) -ge $deadline) {
            Write-Log "SPOTS-MISS $($missing -join ', ')"
            return
        }
        Start-Sleep -Milliseconds $pause
        if ($pause -lt 250) { $pause = 250 }
    }
}

# AXION 10-10d: size guard. A page's spots are only saved at the screen size in
# that page's file header. When the work area shrinks, Windows rearranges the
# icons; saving then would record the squished layout. Sort A-Z and Snap to
# grid pass -Force, which saves with a fresh header at the current size.
$SizeDirtyFile = Join-Path $Root 'size-dirty.txt'
$SaveNoteFile = Join-Path $Root 'save-note.txt'
# 10-10j: written when a restore starts, removed when it finishes. If a restore crashes,
# the file stays and that page is not saved until a clean restore, Sort A-Z or Snap.
$RestoreFailFile = Join-Path $Root 'restore-failed.txt'

function Get-SavedWork([string]$Page) {
    $path = Join-Path (Join-Path $Root 'positions') ($Page + '.txt')
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    foreach ($line in [System.IO.File]::ReadAllLines($path)) {
        if (-not $line) { continue }
        if ($line.StartsWith('# work')) {
            $p = $line -split "`t"
            if ($p.Count -ge 5) { return @{ X = [int]$p[1]; Y = [int]$p[2]; W = [int]$p[3]; H = [int]$p[4] } }
            return $null
        }
        if (-not $line.StartsWith('#')) { return $null }
    }
    return $null
}

function Get-SizeDirty {
    if (-not (Test-Path -LiteralPath $SizeDirtyFile)) { return '' }
    try { return ([System.IO.File]::ReadAllText($SizeDirtyFile)).Split("`t")[0].Trim() } catch { return '' }
}

function Set-SizeDirty([string]$Page, $Frame) {
    $size = if ($Frame) { "$($Frame.W)x$($Frame.H)" } else { '?' }
    [System.IO.File]::WriteAllText($SizeDirtyFile, "$Page`t$size`t$(Get-Date -Format s)")
    Write-Log "SIZE-DIRTY $Page now=$size"
}

function Clear-SizeDirty {
    if (Test-Path -LiteralPath $SizeDirtyFile) { Remove-Item -LiteralPath $SizeDirtyFile -Force -ErrorAction SilentlyContinue }
}

function Set-SaveNote([string]$Text) {
    try { [System.IO.File]::WriteAllText($SaveNoteFile, $Text) } catch { }
}

# 11a: a clean save or clean restore clears the panel note.
function Clear-SaveNote([string]$Page) {
    # 11a: only clears a note that names this page, so another page's real failure note stays.
    if ($Page -and (Test-Path -LiteralPath $SaveNoteFile)) { try { if (([System.IO.File]::ReadAllText($SaveNoteFile)).Contains("($Page)")) { Remove-Item -LiteralPath $SaveNoteFile -Force -ErrorAction SilentlyContinue } } catch { } }
}

function Save-PageSpots([string]$Page, $NavNames, [switch]$Force) {
    $dir = Join-Path $Root 'positions'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    if (-not $Force) {
        # Runs on every save, whatever the dirty flag says.
        $had = Get-SavedWork $Page
        if ($had) {
            $now = Get-IconFrame
            if (-not $now -or -not $now.Aligned -or -not (Test-SameWork $had $now)) {
                $nowText = if ($now) { "$($now.W)x$($now.H)" } else { '?' }
                Write-Log "SPOTS-SKIP-SIZE $Page saved=$($had.W)x$($had.H) now=$nowText"
                Set-SaveNote "Screen size changed, layout not saved ($Page)."
                return
            }
        }
        if ((Test-Path -LiteralPath $RestoreFailFile) -and ([System.IO.File]::ReadAllText($RestoreFailFile).Trim() -eq $Page)) {
            Write-Log "SPOTS-SKIP-FAIL $Page (last restore crashed)"
            Set-SaveNote "Last layout restore failed, layout not saved ($Page). Switch back to retry, or use Sort A-Z / Snap."
            return
        }
        if ((Get-SizeDirty) -eq $Page) {
            Write-Log "SPOTS-SKIP-SIZE $Page dirty"
            Set-SaveNote "Screen size changed, layout not saved ($Page)."
            return
        }
    }
    $navLabels = @($NavNames | ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_) })
    $lines = New-Object System.Collections.Generic.List[string]
    $frame = Get-IconFrame
    if ($frame -and $frame.Aligned) { $lines.Add((Format-WorkHeader $frame)) }
    foreach ($row in (Get-SpotRows)) {
        $parts = $row -split "`t", 4
        if ($parts.Count -lt 4) { continue }
        $label = $parts[3]
        if ($navLabels -contains $label) { continue }
        $lines.Add("$label`t$($parts[1])`t$($parts[2])")
    }
    $path = Join-Path $dir ($Page + '.txt')
    [System.IO.File]::WriteAllLines($path, $lines)
    $spotCount = @($lines | Where-Object { -not $_.StartsWith('#') }).Count
    Write-Log "SPOTS-SAVE $Page $spotCount"
    if ($Force -and (Test-Path -LiteralPath $RestoreFailFile)) { Remove-Item -LiteralPath $RestoreFailFile -Force -ErrorAction SilentlyContinue }
    if ($Force -and (Get-SizeDirty) -eq $Page) { Clear-SizeDirty; Write-Log "SIZE-CLEAN $Page (forced save)" }
    Clear-SaveNote $Page
}

function Sort-IconMoves($Moves) {
    # The page bin is a folder, so Windows lists it first. Placing that folder
    # first drops it onto shortcut cells, and align-to-grid leaves a gap.
    @($Moves | Sort-Object { if ($_.Label -like '* Bin') { 1 } else { 0 } }, Y, X)
}

function Restore-PageSpots([string]$Page, $NavNames) {
    $path = Join-Path (Join-Path $Root 'positions') ($Page + '.txt')
    if (-not (Test-Path -LiteralPath $path)) { return }
    $saved = Read-Placement $path
    if (-not $saved -or $saved.Spots.Count -eq 0) { return }
    [System.IO.File]::WriteAllText($RestoreFailFile, $Page)
    $frame = Get-IconFrame
    Ensure-Spots
    $navLabels = @($NavNames | ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_) })
    $moves = New-Object System.Collections.Generic.List[object]
    $unsaved = New-Object System.Collections.Generic.List[object]
    $navPts = New-Object System.Collections.Generic.List[object]
    foreach ($row in (Get-SpotRows)) {
        $parts = $row -split "`t", 4
        if ($parts.Count -lt 4) { continue }
        $label = $parts[3]
        if ($navLabels -contains $label) { $navPts.Add([pscustomobject]@{ X = [int]$parts[1]; Y = [int]$parts[2] }); continue }
        if (-not $saved.Spots.ContainsKey($label)) { $unsaved.Add([pscustomobject]@{ Label = $label; Index = [int]$parts[0] }); continue }
        $src = $saved.Spots[$label]
        $pt = $src
        if ($saved.Work -and $frame -and $frame.Aligned) {
            $pt = Convert-Spot $src.X $src.Y $saved.Work $frame
        }
        $moves.Add([pscustomobject]@{ Label = $label; Index = [int]$parts[0]; X = $pt.X; Y = $pt.Y })
    }
    # GLITCH: two passes. An icon shared across pages (Recycle Bin) can still sit
    # in another icon's saved cell; grid snap then bumps that icon a row down.
    # Pass 1 frees the cells. Then icons with no saved spot (often Recycle Bin)
    # go to free grid cells, with every saved target counted as taken, so they
    # can't sit on a saved cell. Pass 2 puts any bumped icons where they belong.
    # 10-10e: with Align to grid off, Windows no longer separates icons, so two
    # saved targets (or a target on a nav button) closer than half a spacing in
    # both x and y would overlap. The later one becomes an unsaved icon and goes
    # to the next free slot instead.
    $step = Get-IconStep
    if ($step.X -gt 0 -and $step.Y -gt 0) {
        $claimed = New-Object System.Collections.Generic.List[object]
        foreach ($p in $navPts) { $claimed.Add($p) }
        $kept = New-Object System.Collections.Generic.List[object]
        foreach ($m in (Sort-IconMoves $moves)) {
            if (Test-SpotTaken $m.X $m.Y $claimed $step) {
                Write-Log "SPOTS-NUDGE $Page $($m.Label)"
                $unsaved.Add([pscustomobject]@{ Label = $m.Label; Index = $m.Index })
                continue
            }
            $claimed.Add($m); $kept.Add($m)
        }
        $moves = $kept
    }
    $sortedMoves = Sort-IconMoves $moves
    foreach ($move in $sortedMoves) { [DeskSpots]::Move($move.Index, $move.X, $move.Y) }
    # Icons added since the page was last saved used to be skipped, so Windows
    # dropped them wherever. The next Save-PageSpots records where they land.
    # 11a: @() on a List[object] throws "Argument types do not match" in this PowerShell 5.1 build. ToArray() avoids it.
    $skipped = @()
    if ($unsaved.Count -gt 0 -and $frame) { $skipped = @(Place-InFreeCells $unsaved ($moves.ToArray() + $navPts.ToArray()) $frame) }
    foreach ($move in $sortedMoves) { [DeskSpots]::Move($move.Index, $move.X, $move.Y) }
    Write-Log "SPOTS-RESTORE $Page new=$($unsaved.Count)"
    if ($skipped.Count -gt 0) { Set-SaveNote "$($skipped.Count) icon(s) could not be placed and were left where Windows put them ($Page): $($skipped -join ', ')" } else { Clear-SaveNote $Page }
    Remove-Item -LiteralPath $RestoreFailFile -Force -ErrorAction SilentlyContinue
}

# 10-10e: a spot counts as taken when any other icon is within half an icon
# spacing in both x and y. Grid-cell keys alone miss off-grid icons.
function Test-SpotTaken([int]$X, [int]$Y, $Points, $Step) {
    $hx = $Step.X / 2.0; $hy = $Step.Y / 2.0
    foreach ($p in $Points) {
        if (([Math]::Abs([int]$p.X - $X) -lt $hx) -and ([Math]::Abs([int]$p.Y - $Y) -lt $hy)) { return $true }
    }
    return $false
}

function Place-InFreeCells($Items, $Taken, $Frame) {
    $step = Get-IconStep
    if ($step.X -le 0 -or $step.Y -le 0) { return }
    $ox = Get-GridOrigin $Frame.X $step.X @($Taken | ForEach-Object { [int]$_.X })
    $oy = Get-GridOrigin $Frame.Y $step.Y @($Taken | ForEach-Object { [int]$_.Y })
    $busy = New-Object System.Collections.Generic.List[object]
    foreach ($t in $Taken) { $busy.Add([pscustomobject]@{ X = [int]$t.X; Y = [int]$t.Y }) }
    $queue = @($Items | Sort-Object Label)
    $n = 0
    $skippedNames = New-Object System.Collections.Generic.List[string]
    # 10-10j: whole numbers only. PowerShell 5.1 throws "Argument types do not match"
    # when a for-loop counter changes number type mid-loop (seen stepping into column 2).
    [int]$sx = $step.X; [int]$sy = $step.Y
    [int]$right = $Frame.X + $Frame.W; [int]$bottom = $Frame.Y + $Frame.H
    [int]$x = $ox
    while (($x + 8) -lt $right -and $n -lt $queue.Count) {
        [int]$y = $oy
        while (($y + $sy) -le $bottom -and $n -lt $queue.Count) {
            if (-not (Test-SpotTaken $x $y $busy $step)) {
                # 11a: one bad icon is logged and skipped; the rest still get placed.
                try {
                    [DeskSpots]::Move([int]$queue[$n].Index, $x, $y)
                    $busy.Add([pscustomobject]@{ X = $x; Y = $y })
                } catch {
                    Write-Log "PLACE-FAIL $($queue[$n].Label) line $($_.InvocationInfo.ScriptLineNumber) :: $($_.Exception.Message) :: $("$($_.InvocationInfo.Line)".Trim())"
                    $skippedNames.Add([string]$queue[$n].Label)
                }
                $n++
            }
            $y += $sy
        }
        $x += $sx
    }
    if ($n -lt $queue.Count) { Write-Log "SPOTS-FULL $($queue.Count - $n) left where Windows put them" }
    return $skippedNames.ToArray()
}

function Ensure-DeskScreen {
    if ([type]::GetType('DeskScreen')) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class DeskScreen {
    delegate bool MonProc(IntPtr hMon, IntPtr hdc, ref RECT rc, IntPtr data);

    [StructLayout(LayoutKind.Sequential)]
    struct RECT { public int L, T, R, B; }

    [StructLayout(LayoutKind.Sequential)]
    struct POINT { public int X, Y; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    struct MONITORINFOEX {
        public int cbSize;
        public RECT rcMonitor;
        public RECT rcWork;
        public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string szDevice;
    }

    [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr v);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonProc proc, IntPtr data);
    [DllImport("user32.dll", CharSet = CharSet.Auto)] static extern bool GetMonitorInfo(IntPtr h, ref MONITORINFOEX mi);
    [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr h, int type, out uint dx, out uint dy);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string w);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr c, string cls, string w);

    static MonProc _keep;
    static int _x, _y, _w, _h, _dpi, _screens;
    static string _device = "";
    static StringBuilder _mons;

    public static bool EnableDpi() {
        return SetProcessDpiAwarenessContext(new IntPtr(-4));
    }

    public static string Measure() {
        _x = _y = _w = _h = _dpi = _screens = 0;
        _device = "";
        _mons = new StringBuilder();
        _keep = OnMonitor;
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, _keep, IntPtr.Zero);
        if (_w <= 0 || _h <= 0) return "";
        IntPtr list = FindList();
        RECT client = new RECT();
        POINT origin = new POINT();
        if (list != IntPtr.Zero) {
            GetClientRect(list, out client);
            ClientToScreen(list, ref origin);
        }
        int listW = client.R - client.L;
        int listH = client.B - client.T;
        int virtW = GetSystemMetrics(78);
        int virtH = GetSystemMetrics(79);
        bool aligned = list != IntPtr.Zero
            && Math.Abs(virtW - listW) <= 8
            && Math.Abs(virtH - listH) <= 8;
        int x = _x - origin.X;
        int y = _y - origin.Y;
        var mons = new StringBuilder();
        string raw = _mons.ToString();
        if (raw.Length > 0) {
            foreach (string part in raw.Split('|')) {
                if (part.Length == 0) continue;
                string[] p = part.Split(',');
                if (p.Length < 7) continue;
                int lx = int.Parse(p[0]) - origin.X;
                int ly = int.Parse(p[1]) - origin.Y;
                if (mons.Length > 0) mons.Append('|');
                mons.Append(lx).Append(',').Append(ly).Append(',')
                    .Append(p[2]).Append(',').Append(p[3]).Append(',')
                    .Append(p[4]).Append(',').Append(p[5]).Append(',').Append(p[6]);
            }
        }
        return "aligned=" + (aligned ? "1" : "0")
            + ";x=" + x + ";y=" + y + ";w=" + _w + ";h=" + _h
            + ";list=" + listW + "x" + listH
            + ";virt=" + virtW + "x" + virtH
            + ";dpi=" + _dpi
            + ";screens=" + _screens
            + ";device=" + _device
            + ";mons=" + mons.ToString();
    }

    static bool OnMonitor(IntPtr h, IntPtr hdc, ref RECT rc, IntPtr data) {
        MONITORINFOEX mi = new MONITORINFOEX();
        mi.cbSize = Marshal.SizeOf(typeof(MONITORINFOEX));
        if (!GetMonitorInfo(h, ref mi)) return true;
        _screens++;
        int mw = mi.rcWork.R - mi.rcWork.L;
        int mh = mi.rcWork.B - mi.rcWork.T;
        uint dx = 96, dy = 96;
        if (GetDpiForMonitor(h, 0, out dx, out dy) != 0) dx = 96;
        _mons.Append(mi.rcWork.L).Append(',').Append(mi.rcWork.T).Append(',')
            .Append(mw).Append(',').Append(mh).Append(',')
            .Append((int)dx).Append(',').Append(mi.dwFlags).Append(',')
            .Append(mi.szDevice).Append('|');
        if ((mi.dwFlags & 1) == 0) return true;
        _x = mi.rcWork.L;
        _y = mi.rcWork.T;
        _w = mw;
        _h = mh;
        _device = mi.szDevice;
        _dpi = (int)dx;
        return true;
    }

    static IntPtr FindList() {
        IntPtr prog = FindWindow("Progman", null);
        IntPtr list = ListFrom(prog);
        if (list != IntPtr.Zero) return list;
        IntPtr worker = IntPtr.Zero;
        while ((worker = FindWindowEx(IntPtr.Zero, worker, "WorkerW", null)) != IntPtr.Zero) {
            list = ListFrom(worker);
            if (list != IntPtr.Zero) return list;
        }
        return IntPtr.Zero;
    }

    static IntPtr ListFrom(IntPtr parent) {
        IntPtr def = FindWindowEx(parent, IntPtr.Zero, "SHELLDLL_DefView", null);
        return FindWindowEx(def, IntPtr.Zero, "SysListView32", null);
    }
}
'@
}

function Enable-DeskDpi {
    Ensure-DeskScreen
    if ($script:deskDpi) { return }
    $script:deskDpi = $true
    try {
        $ok = [DeskScreen]::EnableDpi()
        if (-not $ok) { Write-Log 'PLACE dpi already set' }
    }
    catch {
        Write-Log "PLACE dpi $($_.Exception.Message)"
    }
}

function Get-PrimaryFrame {
    Enable-DeskDpi
    $text = [DeskScreen]::Measure()
    if (-not $text) { return $null }
    $map = @{}
    foreach ($part in ($text -split ';')) {
        $kv = $part -split '=', 2
        if ($kv.Count -eq 2) { $map[$kv[0]] = $kv[1] }
    }
    if (-not $map.ContainsKey('w')) { return $null }
    return @{
        X = [int]$map['x']
        Y = [int]$map['y']
        W = [int]$map['w']
        H = [int]$map['h']
        Aligned = ($map['aligned'] -eq '1')
        Dpi = [int]$map['dpi']
        Screens = [int]$map['screens']
        List = $map['list']
        Virt = $map['virt']
        Device = $map['device']
        Mons = $map['mons']
    }
}

# icon-home.txt "desk" keeps spots on the 1080p monitor while another screen is main.
# No file, or any other word, means the main display. A one-screen PC uses that.
function Get-IconHome {
    $path = Join-Path $Root 'icon-home.txt'
    if (-not (Test-Path -LiteralPath $path)) { return 'main' }
    if ((Get-Content -LiteralPath $path -Raw).Trim().ToLower() -eq 'desk') { return 'desk' }
    return 'main'
}

function Get-IconFrame {
    $primary = Get-PrimaryFrame
    if (-not $primary -or (Get-IconHome) -ne 'desk' -or -not $primary.Mons) { return $primary }
    $desk = $null
    foreach ($part in ($primary.Mons -split '\|')) {
        $p = $part -split ','
        if ($p.Count -lt 7) { continue }
        $w = [int]$p[2]
        $dpi = [int]$p[4]
        if ($w -ge 1800 -and $w -le 2000 -and $dpi -le 120) {
            $desk = $p
            break
        }
    }
    if (-not $desk) { return $primary }
    return @{
        X = [int]$desk[0]
        Y = [int]$desk[1]
        W = [int]$desk[2]
        H = [int]$desk[3]
        Aligned = $primary.Aligned
        Dpi = [int]$desk[4]
        Screens = $primary.Screens
        List = $primary.List
        Virt = $primary.Virt
        Device = $desk[6]
        Mons = $primary.Mons
    }
}

function Format-WorkHeader($Frame) {
    return "# work`t$($Frame.X)`t$($Frame.Y)`t$($Frame.W)`t$($Frame.H)"
}

function Test-SameWork($A, $B) {
    if (-not $A -or -not $B) { return $false }
    $tol = 8
    return ([Math]::Abs($A.X - $B.X) -le $tol) -and ([Math]::Abs($A.Y - $B.Y) -le $tol) -and ([Math]::Abs($A.W - $B.W) -le $tol) -and ([Math]::Abs($A.H - $B.H) -le $tol)
}

# Spots are pixels on the desk monitor while it is connected, and on the
# main display when that monitor is gone. Win+P keeps the same fraction.
function Convert-Spot([int]$X, [int]$Y, $From, $To) {
    if (-not $From -or -not $To) { return @{ X = $X; Y = $Y } }
    if ($From.W -le 0 -or $From.H -le 0 -or $To.W -le 0 -or $To.H -le 0) { return @{ X = $X; Y = $Y } }
    if (Test-SameWork $From $To) { return @{ X = $X; Y = $Y } }
    $fx = ($X - $From.X) / [double]$From.W
    $fy = ($Y - $From.Y) / [double]$From.H
    $nx = [int][Math]::Round($To.X + ($fx * $To.W))
    $ny = [int][Math]::Round($To.Y + ($fy * $To.H))
    $pad = 8
    $minX = $To.X + $pad
    $minY = $To.Y + $pad
    $maxX = $To.X + $To.W - $pad
    $maxY = $To.Y + $To.H - $pad
    if ($maxX -lt $minX) { $maxX = $minX }
    if ($maxY -lt $minY) { $maxY = $minY }
    if ($nx -lt $minX) { $nx = $minX }
    if ($ny -lt $minY) { $ny = $minY }
    if ($nx -gt $maxX) { $nx = $maxX }
    if ($ny -gt $maxY) { $ny = $maxY }
    return @{ X = $nx; Y = $ny }
}

function Read-Placement([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $work = $null
    $spots = @{}
    $order = New-Object System.Collections.Generic.List[string]
    foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
        if (-not $line) { continue }
        if ($line.StartsWith('# work')) {
            $p = $line -split "`t"
            if ($p.Count -ge 5) {
                $work = @{ X = [int]$p[1]; Y = [int]$p[2]; W = [int]$p[3]; H = [int]$p[4] }
            }
            continue
        }
        if ($line.StartsWith('#')) { continue }
        $p = $line -split "`t", 3
        if ($p.Count -lt 3) { continue }
        $label = $p[0]
        if (-not $label) { continue }
        if (-not $spots.ContainsKey($label)) { [void]$order.Add($label) }
        $spots[$label] = @{ X = [int]$p[1]; Y = [int]$p[2] }
    }
    return @{ Work = $work; Spots = $spots; Order = $order }
}

function Write-PlacementFile($Spots, $Order, $Frame) {
    $dir = Join-Path $Root 'positions'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $path = Join-Path $dir '_placed.txt'
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add((Format-WorkHeader $Frame))
    foreach ($label in @($Order)) {
        if (-not $Spots.ContainsKey($label)) { continue }
        $s = $Spots[$label]
        $lines.Add("$label`t$($s.X)`t$($s.Y)")
    }
    $tmp = $path + '.tmp'
    [System.IO.File]::WriteAllLines($tmp, $lines)
    [System.IO.File]::Copy($tmp, $path, $true)
    Remove-Item -LiteralPath $tmp -Force
}

function Get-LiveSpotMap {
    $spots = @{}
    $order = New-Object System.Collections.Generic.List[string]
    foreach ($row in (Get-SpotRows)) {
        $parts = $row -split "`t", 4
        if ($parts.Count -lt 4) { continue }
        $label = $parts[3]
        if (-not $label) { continue }
        if (-not $spots.ContainsKey($label)) { [void]$order.Add($label) }
        $spots[$label] = @{ X = [int]$parts[1]; Y = [int]$parts[2]; Index = [int]$parts[0] }
    }
    return @{ Spots = $spots; Order = $order }
}

function Write-LivePlacement($Frame) {
    if (-not $Frame) { $Frame = Get-PrimaryFrame }
    if (-not $Frame -or -not $Frame.Aligned) { return }
    $live = Get-LiveSpotMap
    if ($live.Spots.Count -eq 0) { return }
    $spots = @{}
    foreach ($label in @($live.Order)) {
        $spots[$label] = @{ X = $live.Spots[$label].X; Y = $live.Spots[$label].Y }
    }
    Write-PlacementFile $spots $live.Order $Frame
}

function Write-MappedPlacement($Saved, $Frame) {
    $spots = @{}
    $order = New-Object System.Collections.Generic.List[string]
    foreach ($label in @($Saved.Order)) {
        $src = $Saved.Spots[$label]
        $spots[$label] = Convert-Spot $src.X $src.Y $Saved.Work $Frame
        [void]$order.Add($label)
    }
    Write-PlacementFile $spots $order $Frame
}

function Apply-Placement($Saved, $Frame) {
    $live = Get-LiveSpotMap
    $moves = New-Object System.Collections.Generic.List[object]
    foreach ($label in @($Saved.Order)) {
        if (-not $live.Spots.ContainsKey($label)) { continue }
        $src = $Saved.Spots[$label]
        $pt = Convert-Spot $src.X $src.Y $Saved.Work $Frame
        $moves.Add([pscustomobject]@{ Label = $label; Index = $live.Spots[$label].Index; X = $pt.X; Y = $pt.Y })
    }
    $n = 0
    foreach ($move in (Sort-IconMoves $moves)) {
        [DeskSpots]::Move($move.Index, $move.X, $move.Y)
        $n++
    }
    return $n
}

function Assert-Placement($Saved, $Frame) {
    $live = Get-LiveSpotMap
    $moves = New-Object System.Collections.Generic.List[object]
    foreach ($label in @($Saved.Order)) {
        if (-not $live.Spots.ContainsKey($label)) { continue }
        $src = $Saved.Spots[$label]
        $pt = Convert-Spot $src.X $src.Y $Saved.Work $Frame
        $cur = $live.Spots[$label]
        if (([Math]::Abs($cur.X - $pt.X) -le 24) -and ([Math]::Abs($cur.Y - $pt.Y) -le 24)) { continue }
        $moves.Add([pscustomobject]@{ Label = $label; Index = $cur.Index; X = $pt.X; Y = $pt.Y })
    }
    $n = 0
    foreach ($move in (Sort-IconMoves $moves)) {
        [DeskSpots]::Move($move.Index, $move.X, $move.Y)
        $n++
    }
    # 10-10e: no per-second log here; the watcher logs when a hold starts and ends.
    $script:holdMoved += $n
    return $n
}

function Add-MissingSpotHeaders {
    $frame = Get-IconFrame
    if (-not $frame -or -not $frame.Aligned) { return }
    $dir = Join-Path $Root 'positions'
    if (-not (Test-Path -LiteralPath $dir)) { return }
    $header = Format-WorkHeader $frame
    Get-ChildItem -LiteralPath $dir -Filter '*.txt' -File | Where-Object { $_.Name -notlike '_*' } | ForEach-Object {
        $lines = @([System.IO.File]::ReadAllLines($_.FullName) | Where-Object { $_ -ne '' })
        if ($lines.Count -gt 0 -and $lines[0].StartsWith('# work')) { return }
        $out = @($header) + $lines
        [System.IO.File]::WriteAllLines($_.FullName, $out)
        Write-Log "PLACE header $($_.Name)"
    }
}

function Sync-Placement([switch]$Announce) {
    $frame = Get-IconFrame
    if (-not $frame -or -not $frame.Aligned) {
        if (-not $script:alignLogged) {
            $list = if ($frame) { $frame.List } else { '?' }
            $virt = if ($frame) { $frame.Virt } else { '?' }
            Write-Log "PLACE skip list=$list virt=$virt"
            $script:alignLogged = $true
        }
        return
    }
    $path = Join-Path (Join-Path $Root 'positions') '_placed.txt'
    if (-not (Test-Path -LiteralPath $path)) {
        Write-LivePlacement $frame
        Write-Log "PLACE init $($frame.X),$($frame.Y) $($frame.W)x$($frame.H) dpi=$($frame.Dpi)"
        return
    }
    $saved = Read-Placement $path
    if (-not $saved -or -not $saved.Work -or $saved.Spots.Count -eq 0) {
        Write-LivePlacement $frame
        Write-Log "PLACE init $($frame.X),$($frame.Y) $($frame.W)x$($frame.H) dpi=$($frame.Dpi)"
        return
    }
    if (Test-SameWork $saved.Work $frame) {
        Write-LivePlacement $frame
        if ($Announce) { Write-Log "PLACE same $($frame.X),$($frame.Y) $($frame.W)x$($frame.H) dpi=$($frame.Dpi) screens=$($frame.Screens)" }
        return
    }
    $liveNow = Get-LiveSpotMap
    if ($liveNow.Spots.Count -eq 0) {
        Write-Log 'PLACE wait'
        return
    }
    $n = Apply-Placement $saved $frame
    if ($n -eq 0) {
        Write-Log 'PLACE wait'
        return
    }
    Write-MappedPlacement $saved $frame
    Write-Log "PLACE $($saved.Work.W)x$($saved.Work.H) -> $($frame.W)x$($frame.H) $n"
}

# AXION 10-10d: called with the switch lock held. Compares the live work area to
# the active page's saved header. Mismatch: mark the page size-dirty (in a file,
# so it survives a reboot or crash). Match while dirty: restore the page's saved
# spots, then clear the flag. -Restore restores on a match even when not dirty.
function Check-ActiveSize($Frame, [switch]$Restore) {
    $activeFile = Join-Path $Root 'active-page.txt'
    $active = if (Test-Path -LiteralPath $activeFile) { (Get-Content -LiteralPath $activeFile -Raw).Trim() } else { '' }
    if (-not $active) { return 'none' }
    $dirty = Get-SizeDirty
    if ($dirty -and $dirty -ne $active) { Clear-SizeDirty; $dirty = '' }   # left over from another page
    $had = Get-SavedWork $active
    if (-not $had) { return 'none' }
    if (-not $Frame -or -not $Frame.Aligned) { return 'unknown' }
    if (-not (Test-SameWork $had $Frame)) {
        if (-not $dirty) { Set-SizeDirty $active $Frame }
        return 'dirty'
    }
    if ($dirty -or $Restore) {
        $nav = @(Load-Pages | ForEach-Object { $_.Button })
        Restore-PageSpots $active $nav
        Clear-SizeDirty
        Write-Log "SIZE-RESTORE $active $($Frame.W)x$($Frame.H)"
        return 'restored'
    }
    return 'same'
}

# 10-10e: one log line when a hold starts and one when it ends.
$script:holdStart = $null
$script:holdMoved = 0
function Start-PlaceHold {
    if (-not $script:holdStart) { Write-Log 'PLACE hold start'; $script:holdMoved = 0 }
    $script:holdStart = Get-Date
    if (-not $script:holdFirst) { $script:holdFirst = $script:holdStart }
}
function End-PlaceHold {
    if (-not $script:holdStart) { return }
    $secs = [int][Math]::Round(((Get-Date) - $script:holdFirst).TotalSeconds)
    Write-Log "PLACE hold end ${secs}s moved=$($script:holdMoved)"
    $script:holdStart = $null; $script:holdFirst = $null; $script:holdMoved = 0
}

function Watch-Displays {
    $watchMutex = New-Object System.Threading.Mutex($false, 'Local\AtomicRigDeskSwitchWatch')
    $ownsWatch = $false
    try { $ownsWatch = $watchMutex.WaitOne(0) }
    catch [System.Threading.AbandonedMutexException] { $ownsWatch = $true }
    if (-not $ownsWatch) {
        Write-Log 'WATCH already running'
        $watchMutex.Dispose()
        return
    }
    $switchMutex = New-Object System.Threading.Mutex($false, 'Local\AtomicRigDeskSwitch')
    $owns = $false
    try {
        try { $owns = $switchMutex.WaitOne(8000) }
        catch [System.Threading.AbandonedMutexException] { $owns = $true }
        if ($owns) {
            Enable-DeskDpi
            Add-MissingSpotHeaders
            $frame = Get-IconFrame
            if ($frame -and $frame.Aligned) {
                Write-Log "WATCH icons $($frame.X),$($frame.Y) $($frame.W)x$($frame.H) dpi=$($frame.Dpi) screens=$($frame.Screens) list=$($frame.List) dev=$($frame.Device)"
                try { Check-ActiveSize $frame | Out-Null } catch { Write-Log "WATCH-FAIL size $($_.Exception.Message)" }
                $placed = Join-Path (Join-Path $Root 'positions') '_placed.txt'
                if (-not (Test-Path -LiteralPath $placed)) {
                    Write-LivePlacement $frame
                    Write-Log "PLACE init $($frame.X),$($frame.Y) $($frame.W)x$($frame.H) dpi=$($frame.Dpi)"
                }
            }
            else {
                Write-Log 'WATCH no-screen'
            }
        }
    }
    finally {
        if ($owns) { $switchMutex.ReleaseMutex() | Out-Null }
    }

    $pending = ''
    $pendingHits = 0
    $holdUntil = [datetime]::MinValue
    $lastRefresh = [datetime]::MinValue
    try {
        while ($true) {
            Start-Sleep -Seconds 1
            $got = $false
            try { $got = $switchMutex.WaitOne(0) }
            catch [System.Threading.AbandonedMutexException] { $got = $true }
            if (-not $got) { continue }
            try {
                $frame = Get-IconFrame
                if (-not $frame -or -not $frame.Aligned) {
                    $why = if ($frame) { "list=$($frame.List) virt=$($frame.Virt)" } else { 'no-frame' }
                    if ($script:watchAlign -ne $why) {
                        Write-Log "WATCH skip $why"
                        $script:watchAlign = $why
                    }
                    continue
                }
                $script:watchAlign = ''
                # AXION 10-10d: size-dirty bookkeeping. Mark at once; restore only
                # after the saved size has held for 2 ticks, so a blink doesn't restore twice.
                $sizeSig = '{0},{1},{2},{3}' -f $frame.X, $frame.Y, $frame.W, $frame.H
                if ($script:sizeSig -eq $sizeSig) { $script:sizeHits++ } else { $script:sizeSig = $sizeSig; $script:sizeHits = 1 }
                if (Get-SizeDirty) {
                    $hadWork = $null
                    $af = Join-Path $Root 'active-page.txt'
                    if (Test-Path -LiteralPath $af) { $hadWork = Get-SavedWork ((Get-Content -LiteralPath $af -Raw).Trim()) }
                    if ($hadWork -and (Test-SameWork $hadWork $frame) -and $script:sizeHits -lt 2) { continue }
                }
                $sizeState = Check-ActiveSize $frame
                if ($sizeState -eq 'restored') {
                    $pending = ''; $pendingHits = 0
                    Write-LivePlacement $frame
                    $holdUntil = (Get-Date).AddSeconds(10); Start-PlaceHold
                    $lastRefresh = Get-Date
                    continue
                }
                $path = Join-Path (Join-Path $Root 'positions') '_placed.txt'
                if (-not (Test-Path -LiteralPath $path)) {
                    Write-LivePlacement $frame
                    Write-Log "PLACE init $($frame.X),$($frame.Y) $($frame.W)x$($frame.H) dpi=$($frame.Dpi)"
                    continue
                }
                $saved = Read-Placement $path
                if (-not $saved -or -not $saved.Work) { continue }
                $sig = '{0},{1},{2},{3}' -f $frame.X, $frame.Y, $frame.W, $frame.H
                if (-not (Test-SameWork $saved.Work $frame)) {
                    if ($pending -eq $sig) { $pendingHits++ } else { $pending = $sig; $pendingHits = 1 }
                    # Four matching seconds. The TV link can sit on a temporary size first.
                    if ($pendingHits -ge 4) {
                        $liveNow = Get-LiveSpotMap
                        if ($liveNow.Spots.Count -eq 0) { continue }
                        $n = Apply-Placement $saved $frame
                        if ($n -eq 0) { continue }
                        Write-MappedPlacement $saved $frame
                        Write-Log "PLACE $($saved.Work.W)x$($saved.Work.H) -> $($frame.W)x$($frame.H) $n"
                        $pending = ''
                        $pendingHits = 0
                        $holdUntil = (Get-Date).AddSeconds(10); Start-PlaceHold
                        $lastRefresh = Get-Date
                    }
                    continue
                }
                if ($pendingHits -gt 0) {
                    # Back on the saved size before the new one held still.
                    # Keep the saved spots. A half-moved desktop must not become the record.
                    Assert-Placement $saved $frame | Out-Null
                    Write-Log 'PLACE blink'
                    $pending = ''
                    $pendingHits = 0
                    $holdUntil = (Get-Date).AddSeconds(10); Start-PlaceHold
                    continue
                }
                if ((Get-Date) -lt $holdUntil) {
                    Assert-Placement $saved $frame | Out-Null
                    continue
                }
                End-PlaceHold
                if (((Get-Date) - $lastRefresh).TotalSeconds -ge 2) {
                    Write-LivePlacement $frame
                    $lastRefresh = Get-Date
                }
            }
            catch {
                Write-Log "WATCH-FAIL $($_.Exception.Message)"
            }
            finally {
                if ($got) { $switchMutex.ReleaseMutex() | Out-Null }
            }
        }
    }
    finally {
        if ($ownsWatch) { $watchMutex.ReleaseMutex() | Out-Null }
        $watchMutex.Dispose()
        $switchMutex.Dispose()
    }
}

function Get-DesktopLabel([string]$FileName) {
    if ([System.IO.Path]::GetExtension($FileName) -eq '.lnk') {
        return [System.IO.Path]::GetFileNameWithoutExtension($FileName)
    }
    return $FileName
}

function Get-IconStep {
    # The system spacing is one label line (75). Wrapped names make the desktop
    # row taller (100). Sorting with 75 drops two icons onto one snapped cell.
    if (-not ([type]::GetType('DeskGrid'))) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class DeskGrid {
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll", CharSet=System.Runtime.InteropServices.CharSet.Unicode)] static extern IntPtr FindWindow(string c, string w);
    [DllImport("user32.dll", CharSet=System.Runtime.InteropServices.CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr c, string cls, string w);
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    static IntPtr ListFrom(IntPtr parent) {
        IntPtr def = FindWindowEx(parent, IntPtr.Zero, "SHELLDLL_DefView", null);
        return FindWindowEx(def, IntPtr.Zero, "SysListView32", null);
    }
    static IntPtr FindList() {
        IntPtr list = ListFrom(FindWindow("Progman", null));
        if (list != IntPtr.Zero) return list;
        IntPtr worker = IntPtr.Zero;
        while ((worker = FindWindowEx(IntPtr.Zero, worker, "WorkerW", null)) != IntPtr.Zero) {
            list = ListFrom(worker);
            if (list != IntPtr.Zero) return list;
        }
        return IntPtr.Zero;
    }
    public static string Spacing() {
        int cx = GetSystemMetrics(38);
        int cy = GetSystemMetrics(39);
        IntPtr list = FindList();
        if (list != IntPtr.Zero) {
            long packed = (long)SendMessage(list, 0x1033, IntPtr.Zero, IntPtr.Zero);
            int lx = (int)(packed & 0xFFFF);
            int ly = (int)((packed >> 16) & 0xFFFF);
            if (lx >= 48 && ly >= 48) { cx = lx; cy = ly; }
        }
        if (cx < 48) cx = 90;
        if (cy < 48) cy = 100;
        return cx + "x" + cy;
    }
}
'@
    }
    $raw = [DeskGrid]::Spacing()
    $pair = $raw -split 'x'
    $stepX = [int]$pair[0]
    $stepY = [int]$pair[1]
    # GLITCH: LVM_GETITEMSPACING reports the one-line pitch (~75), so the 100
    # fallback above almost never fires. Measure the pitch Windows is really
    # using (wrapped labels) from live icons sharing a column and keep the larger.
    $measured = Get-LiveRowPitch $stepY
    if ($measured -gt $stepY) { $stepY = $measured }
    return @{ X = $stepX; Y = $stepY }
}

# GLITCH: most common vertical gap between neighbours in the same column,
# limited to [Base, 2*Base) so stray/manual placements are ignored.
function Get-LiveRowPitch([int]$Base) {
    if ($Base -lt 1) { return 0 }
    $cols = @{}
    foreach ($s in @(Get-LiveSpotMap).Spots.Values) {
        $k = [int][Math]::Round($s.X / 8.0)
        if (-not $cols.ContainsKey($k)) { $cols[$k] = New-Object System.Collections.Generic.List[int] }
        $cols[$k].Add([int]$s.Y)
    }
    $counts = @{}
    foreach ($ys in $cols.Values) {
        $sorted = @($ys | Sort-Object)
        for ($i = 1; $i -lt $sorted.Count; $i++) {
            $d = $sorted[$i] - $sorted[$i - 1]
            if ($d -lt $Base -or $d -ge (2 * $Base)) { continue }
            if (-not $counts.ContainsKey($d)) { $counts[$d] = 0 }
            $counts[$d]++
        }
    }
    if ($counts.Count -eq 0) { return 0 }
    return [int](@($counts.GetEnumerator() | Sort-Object { -$_.Value }, { -$_.Key } | Select-Object -First 1).Key)
}

function Get-GridOrigin([int]$Origin, [int]$Step, [int[]]$Values) {
    if ($Step -le 1) { return $Origin }
    $counts = @{}
    foreach ($v in $Values) {
        $r = ($v - $Origin) % $Step
        if ($r -lt 0) { $r += $Step }
        if (-not $counts.ContainsKey($r)) { $counts[$r] = 0 }
        $counts[$r] = $counts[$r] + 1
    }
    $phase = 0
    if ($counts.Count -gt 0) {
        $phase = [int](@($counts.GetEnumerator() | Sort-Object { -$_.Value }, { $_.Key } | Select-Object -First 1).Key)
    }
    return $Origin + $phase
}

function Get-GridPoints([string[]]$Labels, $Frame, $Step, [int]$OriginX, [int]$OriginY) {
    $points = @()
    if (-not $Labels -or -not $Frame -or $Frame.W -le 0 -or $Frame.H -le 0) { return $points }
    $x = $OriginX
    $y = $OriginY
    $right = $Frame.X + $Frame.W
    $bottom = $Frame.Y + $Frame.H
    foreach ($label in $Labels) {
        if (-not $label) { continue }
        if ($y -ne $OriginY -and ($y + $Step.Y) -gt $bottom) {
            $next = $x + $Step.X
            # GLITCH: the old code reset Y without moving X when no column was
            # left, stacking icons on top of column 1. Stop instead and let
            # Windows auto-place the overflow.
            if (($next + 8) -ge $right) { break }
            $x = $next
            $y = $OriginY
        }
        $points += @{ Label = $label; X = $x; Y = $y }
        $y += $Step.Y
    }
    return $points
}

function Set-DefaultGrid([string[]]$Labels) {
    if (-not $Labels -or $Labels.Count -eq 0) { return }
    Ensure-Spots
    $index = @{}
    foreach ($row in (Get-SpotRows)) {
        $parts = $row -split "`t", 4
        if ($parts.Count -lt 4) { continue }
        $index[$parts[3]] = [int]$parts[0]
    }
    $frame = Get-IconFrame
    if (-not $frame -or $frame.W -le 0 -or $frame.H -le 0) { return }
    $step = Get-IconStep
    $live = @(Get-LiveSpotMap).Spots.Values
    $xs = @($live | Where-Object { $_.X -ge ($frame.X - 4) -and $_.X -lt ($frame.X + $frame.W) } | ForEach-Object { [int]$_.X })
    $ys = @($live | Where-Object { $_.Y -ge ($frame.Y - 4) -and $_.Y -lt ($frame.Y + $frame.H) } | ForEach-Object { [int]$_.Y })
    $originX = Get-GridOrigin $frame.X $step.X $xs
    $originY = Get-GridOrigin $frame.Y $step.Y $ys
    $present = @($Labels | Where-Object { $index.ContainsKey($_) })
    foreach ($spot in (Get-GridPoints $present $frame $step $originX $originY)) {
        [DeskSpots]::Move($index[$spot.Label], $spot.X, $spot.Y)
    }
}

function Reset-LayoutPage([string]$Name, $Pages) {
    $path = Join-Path (Join-Path $Root 'positions') ($Name + '.txt')
    Remove-Exact $path
    $activeFile = Join-Path $Root 'active-page.txt'
    $active = if (Test-Path -LiteralPath $activeFile) { (Get-Content -LiteralPath $activeFile -Raw).Trim() } else { '' }
    if ($active -eq $Name) {
        $labels = @(Get-PageFiles $Name | ForEach-Object { Get-DesktopLabel $_.Name } | Sort-Object)
        # 10-10e: "extras" are desktop icons that aren't this page's own files
        # (Recycle Bin, This PC, public-desktop shortcuts, bins). Park them out of
        # the way, sort the page's icons (twice, like the two-pass restore), then
        # put the extras in the next free slots after them, so none is stranded.
        $navLabels = @($Pages | ForEach-Object { Get-DesktopLabel $_.Button })
        Ensure-Spots
        $frame = Get-IconFrame
        $step = Get-IconStep
        $extras = New-Object System.Collections.Generic.List[object]
        foreach ($row in (Get-SpotRows)) {
            $parts = $row -split "`t", 4
            if ($parts.Count -lt 4) { continue }
            if ($labels -contains $parts[3] -or $navLabels -contains $parts[3]) { continue }
            $extras.Add([pscustomobject]@{ Label = $parts[3]; Index = [int]$parts[0] })
        }
        if ($extras.Count -gt 0 -and $frame -and $step.X -gt 0 -and $step.Y -gt 0) {
            $px = [int]($frame.X + $frame.W - $step.X)
            $py = [int]($frame.Y + $frame.H - $step.Y)
            foreach ($e in $extras) { [DeskSpots]::Move($e.Index, $px, $py) }
        }
        Set-DefaultGrid $labels
        Set-DefaultGrid $labels
        if ($extras.Count -gt 0 -and $frame) {
            $extraLabels = @($extras | ForEach-Object { $_.Label })
            $taken = @((Get-LiveSpotMap).Spots.GetEnumerator() | Where-Object { $extraLabels -notcontains $_.Key } | ForEach-Object { [pscustomobject]@{ X = $_.Value.X; Y = $_.Value.Y } })
            Place-InFreeCells $extras $taken $frame
            Write-Log "RESET-EXTRAS $Name $($extras.Count)"
        }
        # AXION 10-10d: Sort A-Z always saves, with a new header at the current size.
        Save-PageSpots $Name @($Pages | ForEach-Object { $_.Button }) -Force
    }
    Write-LivePlacement (Get-IconFrame)
    Write-Log "RESET $Name"
}

# CORE v2: Snap to grid. Keeps each icon near where it is and straightens it
# into the nearest grid cell. A taken cell sends the icon to the nearest free
# cell, so two icons never share one. Only works on the layout on screen.
function Snap-LayoutPage([string]$Name, $Pages) {
    $activeFile = Join-Path $Root 'active-page.txt'
    $active = if (Test-Path -LiteralPath $activeFile) { (Get-Content -LiteralPath $activeFile -Raw).Trim() } else { '' }
    if ($active -ne $Name) { throw "Show $Name first, then press Snap to grid." }
    Ensure-Spots
    $frame = Get-IconFrame
    if (-not $frame -or $frame.W -le 0 -or $frame.H -le 0) { return }
    $step = Get-IconStep
    if ($step.X -le 0 -or $step.Y -le 0) { return }
    $nav = @($Pages | ForEach-Object { $_.Button })
    $navLabels = @($nav | ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_) })
    $icons = @((Get-LiveSpotMap).Spots.GetEnumerator() | Where-Object { $navLabels -notcontains $_.Key } | ForEach-Object {
        [pscustomobject]@{ Label = $_.Key; Index = $_.Value.Index; X = $_.Value.X; Y = $_.Value.Y }
    })
    if ($icons.Count -eq 0) { return }
    $ox = Get-GridOrigin $frame.X $step.X @($icons | ForEach-Object { [int]$_.X })
    $oy = Get-GridOrigin $frame.Y $step.Y @($icons | ForEach-Object { [int]$_.Y })
    if ($ox - $step.X -ge $frame.X) { $ox -= $step.X * [Math]::Floor(($ox - $frame.X) / $step.X) }
    if ($oy - $step.Y -ge $frame.Y) { $oy -= $step.Y * [Math]::Floor(($oy - $frame.Y) / $step.Y) }
    $cols = [Math]::Max(1, [int][Math]::Floor(($frame.X + $frame.W - 8 - $ox) / $step.X) + 1)
    $rows = [Math]::Max(1, [int][Math]::Floor(($frame.Y + $frame.H - $oy) / $step.Y))
    # Nav buttons keep their cells; icons may not snap onto them.
    $busy = @{}
    foreach ($s in (Get-LiveSpotMap).Spots.GetEnumerator()) {
        if ($navLabels -notcontains $s.Key) { continue }
        $busy["$([int][Math]::Round(($s.Value.X - $ox) / $step.X)),$([int][Math]::Round(($s.Value.Y - $oy) / $step.Y))"] = $true
    }
    # Closest-to-a-cell icons claim first, so a neat icon is never bumped by a stray one.
    $plan = foreach ($i in $icons) {
        $fc = ($i.X - $ox) / [double]$step.X
        $fr = ($i.Y - $oy) / [double]$step.Y
        $c = [Math]::Min($cols - 1, [Math]::Max(0, [int][Math]::Round($fc)))
        $r = [Math]::Min($rows - 1, [Math]::Max(0, [int][Math]::Round($fr)))
        [pscustomobject]@{ Icon = $i; FC = $fc; FR = $fr; Off = [Math]::Abs($fc - $c) + [Math]::Abs($fr - $r) }
    }
    $moved = 0
    foreach ($p in @($plan | Sort-Object Off, FC, FR)) {
        $best = $null; $bestD = [double]::MaxValue
        for ($c = 0; $c -lt $cols; $c++) {
            for ($r = 0; $r -lt $rows; $r++) {
                if ($busy.ContainsKey("$c,$r")) { continue }
                $d = (($c - $p.FC) * ($c - $p.FC)) + (($r - $p.FR) * ($r - $p.FR))
                if ($d -lt $bestD) { $bestD = $d; $best = @($c, $r) }
            }
        }
        if (-not $best) { Write-Log "SNAP-FULL $($p.Icon.Label)"; continue }
        $busy["$($best[0]),$($best[1])"] = $true
        $nx = $ox + ($best[0] * $step.X)
        $ny = $oy + ($best[1] * $step.Y)
        if ($nx -ne $p.Icon.X -or $ny -ne $p.Icon.Y) { [DeskSpots]::Move($p.Icon.Index, $nx, $ny); $moved++ }
    }
    Save-PageSpots $Name $nav -Force
    Write-LivePlacement (Get-IconFrame)
    Write-Log "SNAP $Name moved=$moved"
}

function Reset-AllLayouts($Pages) {
    $dir = Join-Path $Root 'positions'
    if (Test-Path -LiteralPath $dir) {
        Get-ChildItem -LiteralPath $dir -Filter '*.txt' -File | ForEach-Object { Remove-Exact $_.FullName }
    }
    $nav = @($Pages | ForEach-Object { Get-DesktopLabel $_.Button })
    $others = New-Object System.Collections.Generic.List[string]
    foreach ($row in (Get-SpotRows)) {
        $parts = $row -split "`t", 4
        if ($parts.Count -lt 4) { continue }
        if ($nav -notcontains $parts[3]) { $others.Add($parts[3]) }
    }
    $ordered = @($nav) + @($others | Sort-Object)
    Set-DefaultGrid $ordered
    Write-LivePlacement (Get-IconFrame)
    Write-Log "RESET ALL"
}

function Ensure-ResetShortcuts($Pages) {
    # Kept beside the page, not in it, so these never become desktop icons.
    $dir = Join-Path $Root 'Settings and Configs\Reset positions'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $vbs = Join-Path $Root 'Reset-Layout.vbs'
    $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
    $shell = New-Object -ComObject WScript.Shell
    $wanted = @{}
    foreach ($page in $Pages) { $wanted["Reset $($page.Name).lnk"] = $page.Name }
    $wanted['Reset all layouts.lnk'] = 'ALL'
    foreach ($key in @($wanted.Keys)) {
        $path = Join-Path $dir $key
        if (Test-Path -LiteralPath $path) { continue }
        $lnk = $shell.CreateShortcut($path)
        $lnk.TargetPath = $wscript
        $lnk.Arguments = "//B //Nologo `"$vbs`" `"$($wanted[$key])`""
        $lnk.WorkingDirectory = $Root
        $lnk.WindowStyle = 7
        $lnk.Description = 'Forget saved icon positions and use a plain grid'
        $lnk.Save()
    }
    Get-ChildItem -LiteralPath $dir -Filter '*.lnk' -File | Where-Object { -not $wanted.ContainsKey($_.Name) } | ForEach-Object { Remove-Exact $_.FullName }
}

function Add-DeskPage([string]$Name, $Pages) {
    $clean = $Name.Trim()
    if ($clean -notmatch '^[A-Za-z0-9][A-Za-z0-9 \-]{0,30}$') {
        throw "Use letters, numbers, spaces, or hyphens."
    }
    if ($ReservedDirs -contains $clean) { throw "That name is reserved." }
    $existing = @($Pages | Where-Object { $_.Name -eq $clean })
    if ($existing.Count -gt 0) { return $Pages }
    $used = @($Pages | ForEach-Object {
        if ($_.Button -match '^(\d+) ') { [int]$Matches[1] }
    })
    $number = 1
    if ($used.Count -gt 0) { $number = ($used | Measure-Object -Maximum).Maximum + 1 }
    $hotkey = ''
    if ($number -le 9) { $hotkey = "CTRL+ALT+$number" }
    $palette = @(
        @{ Idle = '#E07A5F'; On = '#FFF1EC'; Bar = '#E07A5F' }
        @{ Idle = '#81B29A'; On = '#F2FFF8'; Bar = '#81B29A' }
        @{ Idle = '#C9A0DC'; On = '#FBF7FF'; Bar = '#C9A0DC' }
        @{ Idle = '#7DCFB6'; On = '#F3FFFB'; Bar = '#7DCFB6' }
        @{ Idle = '#F2A2C0'; On = '#FFF5F9'; Bar = '#F2A2C0' }
    )
    $color = $palette[($number - 1) % $palette.Count]
    $letter = $clean.Substring(0, 1).ToUpper()
    $entry = @{
        Name = $clean
        Button = "$number $clean.lnk"
        Hotkey = $hotkey
        Letter = $letter
        Idle = $color.Idle
        On = $color.On
        Bar = $color.Bar
    }
    $dir = Join-Path $Root $clean
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $updated = @($Pages) + @($entry)
    Save-Pages $updated
    Write-Log "ADD $clean"
    return @(Load-Pages)
}

function Remove-DeskPage([string]$Name, $Pages) {
    $clean = $Name.Trim()
    $protected = @($Pages | Where-Object { $_.Fixed -or $_.Name -eq 'Clear' -or $_.Name -eq 'Settings and Configs' } | ForEach-Object { $_.Name })
    if ($protected -contains $clean) { throw "$clean cannot be removed." }
    $match = @($Pages | Where-Object { $_.Name -eq $clean })
    if ($match.Count -eq 0) { throw "There is no layout named $clean." }
    $binLink = Join-Path $Screen "$clean Bin"
    if (Test-Path -LiteralPath $binLink) { Remove-Exact $binLink }
    $src = Join-Path $Root $clean
    if (Test-Path -LiteralPath $src) {
        $dest = Join-Path $Parked $clean
        if (Test-Path -LiteralPath $dest) {
            $dest = Join-Path $Parked ($clean + '-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
        }
        Move-Item -LiteralPath $src -Destination $dest
    }
    $button = Join-Path $Screen $match[0].Button
    Remove-Exact $button
    $stem = ($clean.ToLower() -replace '[^a-z0-9]+', '-')
    Remove-Exact (Join-Path $Root "icons\$stem-off.ico")
    Remove-Exact (Join-Path $Root "icons\$stem-on.ico")
    $updated = @($Pages | Where-Object { $_.Name -ne $clean })
    Save-Pages $updated
    Write-Log "REMOVE $clean"
    return @(Load-Pages)
}

if ($Seed) {
    foreach ($dirName in @('Clear', 'Parked', 'icons', 'Settings and Configs')) {
        $path = Join-Path $Root $dirName
        if (-not (Test-Path -LiteralPath $path)) { New-Item -ItemType Directory -Path $path | Out-Null }
    }
    Ensure-Icons (Load-Pages)
    Ensure-SettingsTools
    Write-Log 'SEED'
    return
}

if ($WatchDisplays) {
    try { Watch-Displays }
    catch {
        Write-Log "WATCH-FAIL $($_.Exception.Message)"
        exit 1
    }
    return
}

if ($RepairButtons) {
    try {
        $pages = Load-Pages
        Ensure-Icons $pages
        $activeFile = Join-Path $Root 'active-page.txt'
        $active = ''
        if (Test-Path -LiteralPath $activeFile) {
            $active = (Get-Content -LiteralPath $activeFile -Raw).Trim()
        }
        if ($active -and -not ($pages.Name -contains $active)) { $active = '' }
        Ensure-NavButtons $pages $active
        Repair-PinnedButtons $pages $active
        Ensure-SettingsTools
        Repair-VisibleTools
        Update-Screen
        $pinRoot = Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'
        if (Test-Path -LiteralPath $pinRoot) {
            [DeskRefresh]::SHChangeNotify(0x1000, 0x5, $pinRoot, [IntPtr]::Zero)
        }
        Write-Log 'REPAIR buttons'
    }
    catch {
        try { Write-Log "REPAIR-FAIL $($_.Exception.Message)" } catch { }
        exit 1
    }
    exit 0
}

if ($PickRemove) {
    try {
        $choice = Read-LayoutChoice (Load-Pages)
    }
    catch {
        Write-Log "FAIL pick :: $($_.Exception.Message)"
        try { Show-Note $_.Exception.Message } catch { }
        exit 1
    }
    if (-not $choice) { exit 0 }
    $RemovePage = $choice
}

$mutex = New-Object System.Threading.Mutex($false, 'Local\AtomicRigDeskSwitch')
$locked = $false
$note = ''
$explain = $false
$failed = $false
try {
    $locked = $mutex.WaitOne(8000)
    if (-not $locked) {
        Write-Log "SKIP (another switch was running)"
        exit 3   # busy: another switch holds the lock (the panel asks the user to wait and retry)
    }
    foreach ($dirName in @('Clear', 'Parked', 'icons')) {
        $path = Join-Path $Root $dirName
        if (-not (Test-Path -LiteralPath $path)) { New-Item -ItemType Directory -Path $path | Out-Null }
    }

    Enable-DeskDpi
    if ($TakePage) {
        $note = Move-ToLayout $TakePage.Trim() $TakeList
    }
    elseif ($FlipScreens) {
        $on = -not (Get-ScreenFlip)
        Set-ScreenFlip $on
        $activeFile = Join-Path $Root 'active-page.txt'
        $active = if (Test-Path -LiteralPath $activeFile) { (Get-Content -LiteralPath $activeFile -Raw).Trim() } else { '' }
        $applied = $false
        if ($active) { $applied = [bool](Sync-Wallpaper $active) }
        $bit = if ($on) { '1' } else { '0' }
        Write-Log "SCREEN flip $bit"
        if (-not $applied) {
            $note = 'This layout has no picture, so the background stayed as it is. Screen 1 and screen 2 are swapped for the next picture.'
        }
    }
    elseif ($Translate) {
        Add-MissingSpotHeaders
        Sync-Placement -Announce
    }
    else {
        $pages = Load-Pages
        $activeFile = Join-Path $Root 'active-page.txt'
        $active = if (Test-Path -LiteralPath $activeFile) { (Get-Content -LiteralPath $activeFile -Raw).Trim() } else { '' }

        if ($ResetAll -or $ResetPage) {
            Ensure-ResetShortcuts $pages
            if ($ResetAll) { Reset-AllLayouts $pages }
            else { Reset-LayoutPage $ResetPage.Trim() $pages }
        }
        elseif ($SnapPage) {
            Snap-LayoutPage $SnapPage.Trim() $pages
        }
        elseif ($RestoreActive) {
            Check-ActiveSize (Get-IconFrame) -Restore | Out-Null
        }
        else {
            $addedName = ''
            if ($AddPage) {
                $pages = Add-DeskPage $AddPage $pages
                $addedName = $AddPage.Trim()
                $target = $addedName
            }
            elseif ($RemovePage) {
                $pages = Remove-DeskPage $RemovePage $pages
                $target = if ($active -eq $RemovePage.Trim()) { 'Clear' } else { $active }
                if (-not $target -or -not ($pages.Name -contains $target)) { $target = 'Clear' }
            }
            else {
                if (-not $Profile) { throw "Name a layout." }
                $target = $Profile.Trim()
            }

            if (-not ($pages.Name -contains $target)) { throw "There is no layout named $target." }
            Adopt-ScreenChanges $pages $active
            $edited = Sync-ButtonEdits $pages
            $pages = $edited.Pages
            if ($edited.Renamed.ContainsKey($target)) { $target = $edited.Renamed[$target] }
            $from = $active
            if ($edited.Renamed.ContainsKey($from)) { $from = $edited.Renamed[$from] }
            Ensure-ResetShortcuts $pages
            Add-MissingSpotHeaders
            Show-Desktop $pages $target $from
            if ($addedName) {
                $note = "$addedName is on screen.`r`n`r`nPut shortcuts on the desktop, then click a different layout button. That click saves them."
            }
            elseif ($script:GatherNote) {
                $note = $script:GatherNote
            }
            elseif ($target -ne $active -and @($script:KeptFresh).Count -gt 0 -and -not (Test-Path -LiteralPath $ExplainedFile)) {
                $note = Get-FirstSaveText $active @($script:KeptFresh)
                $explain = $true
            }
        }
    }
}
catch {
    $failed = $true
    $explain = $false
    $note = $_.Exception.Message
    Write-Log "FAIL $Profile$AddPage$RemovePage$SnapPage$(if ($RestoreActive) { 'RestoreActive' }) :: $($_.Exception.Message)"
}
finally {
    if ($locked) { $mutex.ReleaseMutex() | Out-Null }
    $mutex.Dispose()
}
if ($note) {
    try { Show-Note $note } catch { $explain = $false }
}
if ($explain) {
    Set-Content -LiteralPath $ExplainedFile -Value 'shown' -Encoding ASCII
}
if ($failed) { exit 1 }
