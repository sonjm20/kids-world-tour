param([switch]$OnlyPassing,
      [string[]]$Only,        # 예: -Only ICN-5,ICN-6  (사진은 그대로 두고 비율만 원본으로)
      [string]$Scratch = (Join-Path $PSScriptRoot "work"),
      [string]$Dest    = (Split-Path $PSScriptRoot -Parent))
# 이미 심사를 통과한 사진들을 '자르지 않은 원본 비율'로 다시 받아 덮어쓴다. 파일명은 그대로 -> HTML 수정 불필요.
$ua = @{ "User-Agent" = "ClaudeCode-EduPhotoFetch/1.0 (classroom material)" }
$rows = Get-Content (Join-Path $Scratch "audit.json") -Raw -Encoding UTF8 | ConvertFrom-Json
if ($OnlyPassing) { $rows = @($rows | Where-Object ok) }
if ($Only) { $rows = @($rows | Where-Object { $k = ($_.local -split '_')[0]; $Only -contains $k }) }
Write-Output "대상 $($rows.Count)장"
$done = 0; $fail = @()
foreach ($r in $rows) {
    $raw = Join-Path $Scratch "rw_tmp.jpg"
    $url = "https://commons.wikimedia.org/wiki/Special:FilePath/$([uri]::EscapeDataString($r.title))?width=1800"
    $ok = $false
    foreach ($w in 2,15,60,150) {
        Start-Sleep -Seconds $w
        try { Invoke-WebRequest -Uri $url -OutFile $raw -Headers $ua -ErrorAction Stop; $ok = $true; break } catch { }
    }
    if (-not $ok) { $fail += $r.local; Write-Output "  실패 $($r.local)"; continue }
    try {
        & (Join-Path $PSScriptRoot "make2.ps1") -In $raw -Out (Join-Path $Dest $r.local) -BoxW 1600 -BoxH 1400 -TargetKB 300 |
            Where-Object { $_ -match 'saved' } | ForEach-Object { Write-Output "  $($_)" }
        $done++
    } catch { $fail += $r.local; Write-Output "  변환 실패 $($r.local): $_" }
}
Write-Output "-----"
Write-Output "완료 $done / $($rows.Count)"
if ($fail) { Write-Output "실패: $($fail -join ', ')" }
