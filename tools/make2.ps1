param([string]$In, [string]$Out, [int]$BoxW = 1600, [int]$BoxH = 1400, [int]$TargetKB = 300)
# 자르지 않는다. 원본 비율 그대로 BoxW x BoxH 안에 맞춰 줄이기만 한다.
Add-Type -AssemblyName System.Drawing
if (-not (Test-Path $In)) { throw "source missing: $In" }
if ((Get-Item $In).Length -lt 10KB) { throw "source too small: $In" }
try { $src = [System.Drawing.Image]::FromFile($In) } catch { throw "will not decode: $In" }
if ($src.Width -lt 200 -or $src.Height -lt 200) { throw "too small: $($src.Width)x$($src.Height)" }

$scale = [math]::Min($BoxW / $src.Width, $BoxH / $src.Height)
if ($scale -gt 1) { $scale = 1 }                      # 원본보다 키우지 않는다
$w = [int][math]::Round($src.Width * $scale)
$h = [int][math]::Round($src.Height * $scale)
Write-Output "  $($src.Width)x$($src.Height) -> ${w}x${h} (비율 유지, 자르지 않음)"

$bmp = New-Object System.Drawing.Bitmap($w, $h)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
$g.DrawImage($src, 0, 0, $w, $h)
$g.Dispose(); $src.Dispose()

$codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
$chosen = $null; $chosenKB = [int]::MaxValue; $chosenQ = 0

function Try-Encode($b) {
    $best = $null; $bestKB = [int]::MaxValue; $bestQ = 0
    foreach ($q in 92,88,85,82,78,74,70,66,62,58) {
        $ep = New-Object System.Drawing.Imaging.EncoderParameters(1)
        $ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [int64]$q)
        $ms = New-Object System.IO.MemoryStream
        $b.Save($ms, $codec, $ep)
        $kb = [math]::Round($ms.Length / 1KB)
        if ($kb -lt $bestKB) { $best = $ms.ToArray(); $bestQ = $q; $bestKB = $kb }
        $ms.Dispose(); $ep.Dispose()
        if ($bestKB -le $TargetKB) { break }
    }
    ,@($best, $bestKB, $bestQ)
}

# 벚꽃·단풍처럼 잔디테일이 많으면 최저 품질로도 목표 용량에 못 닿는다.
# 그럴 때는 화질을 더 뭉개는 대신 치수를 조금 줄여 다시 시도한다.
$r = Try-Encode $bmp
$chosen = $r[0]; $chosenKB = $r[1]; $chosenQ = $r[2]
$shrink = 0
while ($chosenKB -gt $TargetKB -and $shrink -lt 3) {
    $shrink++
    $w = [int]($w * 0.85); $h = [int]($h * 0.85)
    $b2 = New-Object System.Drawing.Bitmap($w, $h)
    $g2 = [System.Drawing.Graphics]::FromImage($b2)
    $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g2.DrawImage($bmp, 0, 0, $w, $h); $g2.Dispose()
    $r = Try-Encode $b2
    $chosen = $r[0]; $chosenKB = $r[1]; $chosenQ = $r[2]
    $b2.Dispose()
}
$bmp.Dispose()
[System.IO.File]::WriteAllBytes($Out, $chosen)
$note = if ($shrink) { " (용량 맞추려 ${shrink}단계 축소)" } else { "" }
Write-Output "  saved ${w}x${h} q=$chosenQ ${chosenKB}KB$note -> $(Split-Path $Out -Leaf)"
