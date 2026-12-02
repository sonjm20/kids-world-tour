param([string]$Credits = (Join-Path (Split-Path $PSScriptRoot -Parent) "사진 출처.md"),
      [string]$Out     = (Join-Path $PSScriptRoot "work\audit.json"))
# 현재 168장의 원본이 위키미디어 심사(Quality/Featured/Valued)를 통과한 사진인지 확인한다.
$ua = @{ "User-Agent" = "ClaudeCode-EduPhotoFetch/1.0 (classroom material)" }
$marks = "Category:Quality images","Category:Featured pictures on Wikimedia Commons","Category:Valued images"

# 출처표에서 파일명 -> 원본 Commons 제목 추출
$rows = @()
foreach ($line in (Get-Content $Credits -Encoding UTF8)) {
    if ($line -notmatch '^\|\s*\S+\s*\|\s*`([^`]+)`.*?/wiki/File:([^)]+)\)') { continue }
    $local = $matches[1]
    $title = [uri]::UnescapeDataString($matches[2]) -replace '_',' '
    $rows += [PSCustomObject]@{ local = $local; title = $title; ok = $false; marks = "" }
}
Write-Output "출처표에서 읽은 행: $($rows.Count)"

for ($i = 0; $i -lt $rows.Count; $i += 40) {
    $chunk = $rows[$i..([math]::Min($i + 39, $rows.Count - 1))]
    $titles = ($chunk | ForEach-Object { "File:" + $_.title }) -join "|"
    $u = "https://commons.wikimedia.org/w/api.php?action=query&titles=$([uri]::EscapeDataString($titles))" +
         "&prop=categories&cllimit=max&clcategories=$([uri]::EscapeDataString(($marks -join '|')))&format=json&formatversion=2"
    Start-Sleep -Seconds 2
    try { $r = Invoke-RestMethod -Uri $u -Headers $ua -ErrorAction Stop } catch { Write-Output "  조회 실패 $i"; continue }
    foreach ($p in $r.query.pages) {
        $t = ($p.title -replace '^File:','')
        $row = $rows | Where-Object { $_.title -eq $t } | Select-Object -First 1
        if (-not $row) { continue }
        if ($p.categories) {
            $row.ok = $true
            $row.marks = (($p.categories | ForEach-Object { $_.title -replace '^Category:','' -replace ' on Wikimedia Commons','' }) -join ",")
        }
    }
    Write-Output "  $([math]::Min($i+40,$rows.Count)) / $($rows.Count)"
}

$rows | ConvertTo-Json -Depth 3 | Set-Content $Out -Encoding UTF8
$pass = @($rows | Where-Object ok)
Write-Output "-----"
Write-Output "심사 통과: $($pass.Count)장 / $($rows.Count)장"
Write-Output "재작업 대상: $($rows.Count - $pass.Count)장"
