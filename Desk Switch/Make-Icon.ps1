# Turns a png, jpg, or bmp into a 256x256 .ico in the icons folder.
param([string[]]$ImagePath)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

$Icons = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'icons'
if (-not (Test-Path -LiteralPath $Icons)) {
    New-Item -ItemType Directory -Path $Icons | Out-Null
}

function Save-BmpIcon([System.Drawing.Bitmap]$Bitmap, [string]$Path) {
    $w = $Bitmap.Width
    $h = $Bitmap.Height
    $xorStride = $w * 4
    $xorSize = $xorStride * $h
    $maskStride = [int]([Math]::Ceiling($w / 32.0) * 4)
    $maskSize = $maskStride * $h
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
    $bw.Write([byte]0)
    $bw.Write([byte]0)
    $bw.Write([byte]0)
    $bw.Write([byte]0)
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]32)
    $bw.Write([UInt32](40 + $xorSize + $maskSize))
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

if (-not $ImagePath -or $ImagePath.Count -eq 0) {
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = 'Choose an image to turn into an icon'
    $dialog.Filter = 'Images|*.png;*.jpg;*.jpeg;*.bmp'
    $dialog.Multiselect = $true
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { exit 0 }
    $ImagePath = @($dialog.FileNames)
}

$made = New-Object System.Collections.Generic.List[string]
foreach ($source in $ImagePath) {
    if (-not (Test-Path -LiteralPath $source)) { continue }
    $image = [System.Drawing.Image]::FromFile($source)
    $bmp = New-Object System.Drawing.Bitmap 256, 256
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $scale = [Math]::Min(256 / $image.Width, 256 / $image.Height)
    $dw = [int]($image.Width * $scale)
    $dh = [int]($image.Height * $scale)
    $g.DrawImage($image, [int]((256 - $dw) / 2), [int]((256 - $dh) / 2), $dw, $dh)
    $g.Dispose()
    $image.Dispose()
    $base = [System.IO.Path]::GetFileNameWithoutExtension($source)
    $dest = Join-Path $Icons ($base + '.ico')
    $n = 2
    while (Test-Path -LiteralPath $dest) {
        $dest = Join-Path $Icons ($base + '-' + $n + '.ico')
        $n++
    }
    Save-BmpIcon $bmp $dest
    $bmp.Dispose()
    $made.Add($dest)
}

if ($made.Count -gt 0) {
    [System.Windows.Forms.MessageBox]::Show(($made -join "`r`n"), 'Icon saved') | Out-Null
}
