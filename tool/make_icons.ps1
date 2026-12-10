Add-Type -AssemblyName System.Drawing

# Draws a clock at the given pixel size.
#  active  = solid yellow face, black hands  (app icon + tray "tracking")
#  !active = gray ring, gray hands           (tray "not tracking")
function New-ClockBitmap([int]$size, [bool]$active) {
  $bmp = New-Object System.Drawing.Bitmap $size, $size
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'AntiAlias'
  $g.Clear([System.Drawing.Color]::Transparent)
  $yellow = [System.Drawing.Color]::FromArgb(255, 255, 214, 10)
  $gray = [System.Drawing.Color]::FromArgb(255, 150, 150, 150)
  $s = $size / 64.0
  $c = 32 * $s

  if ($active) {
    $g.FillEllipse((New-Object System.Drawing.SolidBrush $yellow), 2 * $s, 2 * $s, 60 * $s, 60 * $s)
    $hand = [System.Drawing.Color]::Black
  } else {
    $ring = New-Object System.Drawing.Pen $gray, (6 * $s)
    $g.DrawEllipse($ring, 5 * $s, 5 * $s, 54 * $s, 54 * $s)
    $hand = $gray
  }

  # Hour ticks (12, 3, 6, 9) only when large enough to be legible.
  if ($size -ge 32) {
    $tick = New-Object System.Drawing.Pen $hand, (3 * $s)
    $tick.StartCap = 'Round'; $tick.EndCap = 'Round'
    $g.DrawLine($tick, $c, 9 * $s, $c, 14 * $s)
    $g.DrawLine($tick, $c, 50 * $s, $c, 55 * $s)
    $g.DrawLine($tick, 9 * $s, $c, 14 * $s, $c)
    $g.DrawLine($tick, 50 * $s, $c, 55 * $s, $c)
  }

  # Hands: minute pointing to 12, hour pointing to ~4.
  $pen = New-Object System.Drawing.Pen $hand, (5 * $s)
  $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
  $g.DrawLine($pen, $c, $c, $c, 15 * $s)
  $g.DrawLine($pen, $c, $c, 44 * $s, 40 * $s)
  $g.FillEllipse((New-Object System.Drawing.SolidBrush $hand), $c - 3.5 * $s, $c - 3.5 * $s, 7 * $s, 7 * $s)
  $g.Dispose()
  return $bmp
}

function Write-Ico($path, [int[]]$sizes, [bool]$active) {
  $pngs = @()
  foreach ($sz in $sizes) {
    $bmp = New-ClockBitmap $sz $active
    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $pngs += , $ms.ToArray()
    $bmp.Dispose()
  }
  $fs = [System.IO.File]::Create($path)
  $w = New-Object System.IO.BinaryWriter $fs
  $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
  $offset = 6 + 16 * $sizes.Count
  for ($i = 0; $i -lt $sizes.Count; $i++) {
    $sz = $sizes[$i]
    $dim = if ($sz -ge 256) { 0 } else { $sz }
    $w.Write([byte]$dim); $w.Write([byte]$dim); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$pngs[$i].Length); $w.Write([uint32]$offset)
    $offset += $pngs[$i].Length
  }
  foreach ($p in $pngs) { $w.Write($p) }
  $w.Close(); $fs.Close()
}

$sizes = @(16, 24, 32, 48, 64, 128, 256)
$assets = Join-Path $PSScriptRoot '..\assets'
New-Item -ItemType Directory -Force $assets | Out-Null
Write-Ico (Join-Path $assets 'tray_idle.ico') $sizes $false
Write-Ico (Join-Path $assets 'tray_active.ico') $sizes $true
Write-Ico (Join-Path $PSScriptRoot '..\windows\runner\resources\app_icon.ico') $sizes $true
