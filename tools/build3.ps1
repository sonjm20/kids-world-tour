param([string]$Code, [hashtable]$Picks, [hashtable]$Slug = @{},
      [string]$Scratch = (Join-Path $PSScriptRoot "work"),
      [string]$Dest    = (Split-Path $PSScriptRoot -Parent))
# 기본값: 스크립트 옆 work 폴더에서 읽고, 한 단계 위(사진이 있는 폴더)에 쓴다.
# 자르지 않고 원본 비율 그대로 저장한다. 파일명은 기존 것을 그대로 이어받아 HTML을 건드리지 않는다.
$ua = @{ "User-Agent" = "ClaudeCode-EduPhotoFetch/1.0 (classroom material)" }
$man = Get-Content (Join-Path $Scratch "c3_$Code.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$credits = Join-Path $Dest "사진 출처.md"
$num = @{}
foreach ($line in (Get-Content (Join-Path $Scratch "sheet3.tsv") -Encoding UTF8)) {
    $f = $line -split "`t"
    if ($f.Count -ge 6 -and $f[4] -eq $Code) { $num[[int]$f[5]] = $f[1] }
}
$lines = @()
foreach ($page in ($Picks.Keys | Sort-Object)) {
    $m = $man | Where-Object { $_.page -eq $page -and $_.idx -eq $Picks[$page] }
    if (-not $m) { Write-Output "P$page idx $($Picks[$page]) 없음"; continue }

    $existing = Get-ChildItem $Dest -Filter "$Code-$page`_*.jpg" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($Slug.ContainsKey($page)) {
        $sl = ($Slug[$page] -replace "[^\w\s-]", "" -replace "\s+", "-").Trim("-")
        $out = "$Code-$page`_$sl.jpg"
    } elseif ($existing) { $out = $existing.Name }
    else { $sl = ($m.term -replace "[^\w\s-]", "" -replace "\s+", "-").Trim("-"); $out = "$Code-$page`_$sl.jpg" }

    $raw = Join-Path $Scratch "r3_$Code-$page.jpg"
    $url = "https://commons.wikimedia.org/wiki/Special:FilePath/$([uri]::EscapeDataString($m.title))?width=1800"
    $ok = $false
    foreach ($w in 2,15,60,150,300) { Start-Sleep -Seconds $w; try { Invoke-WebRequest -Uri $url -OutFile $raw -Headers $ua -ErrorAction Stop; $ok = $true; break } catch { Write-Output "P$page 재시도" } }
    if (-not $ok) { Write-Output "P$page 다운로드 실패 - 건너뜀"; continue }

    Get-ChildItem $Dest -Filter "$Code-$page`_*.jpg" -ErrorAction SilentlyContinue | Remove-Item -Force
    & (Join-Path $PSScriptRoot "make2.ps1") -In $raw -Out (Join-Path $Dest $out) -BoxW 1600 -BoxH 1400 -TargetKB 300 |
        Where-Object { $_ -match 'saved' } | ForEach-Object { Write-Output "P$page $_" }

    $wiki = "https://commons.wikimedia.org/wiki/File:" + (($m.title -replace ' ','_') -replace '\(','%28' -replace '\)','%29')
    $note = if ($m.lic -match '^CC0|Public domain') { " (출처 표시 의무 없음)" } else { "" }
    $star = if ($m.star) { " ★심사통과" } else { "" }
    $lines += "| $($num[[int]$page]) | ``$out`` | [Wikimedia Commons]($wiki) | $($m.artist) | $($m.lic)$note$star |"
}
if (Test-Path $credits) {
    $pat = ($Picks.Keys | ForEach-Object { [regex]::Escape("``$Code-$_" + "_") }) -join '|'
    Set-Content -Path $credits -Value (Get-Content $credits -Encoding UTF8 | Where-Object { $_ -notmatch $pat }) -Encoding UTF8
}
Add-Content -Path $credits -Value $lines -Encoding UTF8
Write-Output "--- 출처 $($lines.Count)행 갱신 ---"
