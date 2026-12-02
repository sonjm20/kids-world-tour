param([string]$Code, [int]$Page, [string]$Title, [int]$Idx = 98, [string]$Term,
      [string]$Scratch = (Join-Path $PSScriptRoot "work"))
# 검색으로 못 찾은 사진을 손으로 후보에 넣는다. 그 뒤 build3.ps1 -Picks @{<쪽>=<Idx>} 로 저장.
$ua = @{ "User-Agent" = "ClaudeCode-EduPhotoFetch/1.0 (classroom material)" }
$p = Join-Path $Scratch "c3_$Code.json"
$man = @(Get-Content $p -Raw -Encoding UTF8 | ConvertFrom-Json)
$u = "https://commons.wikimedia.org/w/api.php?action=query&titles=$([uri]::EscapeDataString('File:'+$Title))&prop=imageinfo&iiprop=url%7Csize%7Cextmetadata&iiextmetadatafilter=LicenseShortName%7CArtist&format=json&formatversion=2"
Start-Sleep -Seconds 2
$ii = (Invoke-RestMethod -Uri $u -Headers $ua).query.pages[0].imageinfo[0]
if (-not $ii) { throw "찾을 수 없음: $Title" }
if (-not $Term) { $Term = ($man | Where-Object { $_.page -eq $Page } | Select-Object -First 1).term }
$man += [PSCustomObject]@{
    page = $Page; idx = $Idx; title = $Title
    w = $ii.width; h = $ii.height; ratio = [math]::Round($ii.width / $ii.height, 2)
    lic = $ii.extmetadata.LicenseShortName.value
    artist = ($ii.extmetadata.Artist.value -replace '<[^>]+>','').Trim()
    term = $Term; star = $false
}
$man | ConvertTo-Json -Depth 4 | Set-Content $p -Encoding UTF8
"추가 P$Page [$Idx] $Title ($($ii.width)x$($ii.height), $($ii.extmetadata.LicenseShortName.value))"
