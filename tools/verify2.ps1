param([string[]]$Codes, [string]$Out,
      [string]$Dest = (Split-Path $PSScriptRoot -Parent),
      [int]$CW = 210, [int]$CH = 170, [int]$Cols = 6)
# 지정한 나라들의 현재 사진을 한 장에 모아 눈으로 검수한다. 비율은 건드리지 않는다.
Add-Type -AssemblyName System.Drawing
$files = @()
foreach ($c in $Codes) { $files += @(Get-ChildItem $Dest -Filter "$c-*.jpg" | Sort-Object Name) }
if (-not $files) { throw "no files for $($Codes -join ',')" }
if (-not $Out) { $Out = Join-Path $PSScriptRoot ("work\v_" + ($Codes -join '_') + ".png") }

$rows = [math]::Ceiling($files.Count / $Cols)
$bw = $Cols * ($CW + 6) + 6
$bh = $rows * ($CH + 28) + 6
$bmp = New-Object -TypeName System.Drawing.Bitmap -ArgumentList @($bw, $bh)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.Clear([System.Drawing.Color]::White)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$font = New-Object -TypeName System.Drawing.Font -ArgumentList @("Arial", 8, [System.Drawing.FontStyle]::Bold)
$i = 0
foreach ($f in $files) {
    $im = [System.Drawing.Image]::FromFile($f.FullName)
    $sc = [math]::Min($CW / $im.Width, $CH / $im.Height)
    $iw = [int]($im.Width * $sc); $ih = [int]($im.Height * $sc)
    $x = 6 + ($i % $Cols) * ($CW + 6)
    $y = 6 + [math]::Floor($i / $Cols) * ($CH + 28)
    $g.DrawImage($im, ($x + ($CW - $iw) / 2), ($y + 22 + ($CH - $ih) / 2), $iw, $ih)
    $g.DrawString("$($f.BaseName.Split('_')[0]) $($im.Width)x$($im.Height)", $font, [System.Drawing.Brushes]::Black, $x, ($y + 4))
    $im.Dispose(); $i++
}
$g.Dispose(); $bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
Write-Output "verify -> $Out ($($files.Count)장)"
