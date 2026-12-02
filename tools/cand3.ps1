param([string]$Code, [int[]]$Pages, [hashtable]$Override = @{}, [int]$PerPage = 5, [int]$Cell = 260,
      [string]$Scratch = (Join-Path $PSScriptRoot "work"))
# 경로 기본값은 이 스크립트 옆의 work 폴더. PC가 바뀌어도 그대로 돈다.

$ua = @{ "User-Agent" = "ClaudeCode-EduPhotoFetch/1.0 (classroom material)" }
$okLic = '^(CC0|CC BY|CC BY-SA|Public domain|PD|KOGL|OGL|No restrictions|Attribution)'

$rows = @()
foreach ($line in (Get-Content (Join-Path $Scratch "sheet3.tsv") -Encoding UTF8)) {
    $f = $line -split "`t"
    if ($f.Count -ge 9 -and $f[4] -eq $Code -and $Pages -contains [int]$f[5]) { $rows += ,$f }
}
if ($rows.Count -eq 0) { throw "no rows for $Code pages $($Pages -join ',')" }

function Search($query, $limit) {
    Start-Sleep -Seconds 2
    $u = "https://commons.wikimedia.org/w/api.php?action=query&generator=search" +
         "&gsrsearch=$([uri]::EscapeDataString($query))&gsrnamespace=6&gsrlimit=$limit" +
         "&prop=imageinfo&iiprop=url%7Csize%7Cmime%7Cextmetadata" +
         "&iiextmetadatafilter=LicenseShortName%7CArtist%7CRestrictions&format=json&formatversion=2"
    try { $r = Invoke-RestMethod -Uri $u -Headers $ua -ErrorAction Stop }
    catch { Start-Sleep -Seconds 8; try { $r = Invoke-RestMethod -Uri $u -Headers $ua -ErrorAction Stop } catch { return @() } }
    if (-not $r.query) { return @() }
    $out = @()
    foreach ($p in $r.query.pages) {
        if (-not $p.imageinfo) { continue }
        $ii = $p.imageinfo[0]
        if ($ii.mime -ne 'image/jpeg') { continue }
        if ([math]::Min($ii.width, $ii.height) -lt 800) { continue }
        $lic = $ii.extmetadata.LicenseShortName.value
        if (-not $lic -or $lic -notmatch $okLic) { continue }
        if ($ii.extmetadata.Restrictions.value) { continue }
        $out += [PSCustomObject]@{
            index = [int]$p.index; title = ($p.title -replace '^File:','')
            w = $ii.width; h = $ii.height
            ratio = [math]::Round($ii.width / $ii.height, 2)
            mp = [math]::Round($ii.width * $ii.height / 1e6, 1)
            lic = $lic; artist = ($ii.extmetadata.Artist.value -replace '<[^>]+>','').Trim()
        }
    }
    $out | Sort-Object index
}

Add-Type -AssemblyName System.Drawing
$pad = 26
$bmp = New-Object System.Drawing.Bitmap(($PerPage * $Cell), ($rows.Count * ($Cell + $pad)))
$g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::White)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$fontB = New-Object System.Drawing.Font("Arial", 12, [System.Drawing.FontStyle]::Bold)
$fontS = New-Object System.Drawing.Font("Arial", 9, [System.Drawing.FontStyle]::Bold)

$tmp = Join-Path $Scratch "t3_$Code"; if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
New-Item -ItemType Directory -Force $tmp | Out-Null

$manifest = @(); $r = 0
foreach ($f in $rows) {
    $page = [int]$f[5]; $topic = $f[7]
    $term = if ($Override.ContainsKey($page)) { $Override[$page] } else { $f[8] }

    # 1순위: 사진가 커뮤니티 심사를 통과한 것
    $qi = @(Search "$term incategory:`"Quality images`"" 8)
    $fp = @(Search "$term incategory:`"Featured pictures on Wikimedia Commons`"" 5)
    $reviewed = @($qi + $fp) | Group-Object title | ForEach-Object { $_.Group[0] }
    # 2순위: 일반 검색 중 해상도 큰 것
    $plain = @(Search $term 20) | Sort-Object { -$_.mp }
    $seen = @{}; $c = @()
    foreach ($x in @($reviewed) + @($plain)) {
        if ($seen[$x.title]) { continue }
        $seen[$x.title] = $true
        $x | Add-Member -NotePropertyName star -NotePropertyValue ($reviewed.title -contains $x.title) -Force
        $c += $x
        if ($c.Count -ge $PerPage) { break }
    }
    Write-Output ("P{0} [{1}건, 심사통과 {2}] {3}  <- `"{4}`"" -f $page, $c.Count, @($c | Where-Object star).Count, $topic, $term)

    $y0 = $r * ($Cell + $pad)
    $g.DrawString("P$page  $topic", $fontB, [System.Drawing.Brushes]::Black, 2, ($y0 + 2))
    for ($i = 0; $i -lt $c.Count; $i++) {
        $x0 = $i * $Cell
        $file = Join-Path $tmp "$page`_$i.jpg"
        $url = "https://commons.wikimedia.org/wiki/Special:FilePath/$([uri]::EscapeDataString($c[$i].title))?width=520"
        $got = $false
        foreach ($w in 2,10,40) { Start-Sleep -Seconds $w; try { Invoke-WebRequest -Uri $url -OutFile $file -Headers $ua -ErrorAction Stop; $got = $true; break } catch { } }
        if (-not $got) { continue }
        try {
            $im = [System.Drawing.Image]::FromFile($file)
            $sc = [math]::Min(($Cell - 8) / $im.Width, ($Cell - 8) / $im.Height)
            $w2 = [int]($im.Width * $sc); $h2 = [int]($im.Height * $sc)
            $g.DrawImage($im, ($x0 + ($Cell - $w2) / 2), ($y0 + $pad + ($Cell - 8 - $h2) / 2), $w2, $h2)
            $im.Dispose()
        } catch { }
        $lbl = "[$i]" + $(if ($c[$i].star) { " STAR" } else { "" })
        $g.DrawString($lbl, $fontS, $(if ($c[$i].star) { [System.Drawing.Brushes]::Red } else { [System.Drawing.Brushes]::Gray }), ($x0 + 3), ($y0 + $pad - 3))
        $manifest += [PSCustomObject]@{ page = $page; idx = $i; title = $c[$i].title; w = $c[$i].w; h = $c[$i].h; ratio = $c[$i].ratio; lic = $c[$i].lic; artist = $c[$i].artist; term = $term; star = $c[$i].star }
    }
    $r++
}
$g.Dispose()
$bmp.Save((Join-Path $Scratch "c3_$Code.png"), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
Remove-Item -Recurse -Force $tmp
$manifest | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $Scratch "c3_$Code.json") -Encoding UTF8
Write-Output "sheet -> c3_$Code.png   manifest -> c3_$Code.json"
