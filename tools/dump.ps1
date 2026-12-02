param([string]$Root, [string]$Sheet, [string]$Out)
[xml]$ss = Get-Content "$Root\xl\sharedStrings.xml" -Raw -Encoding UTF8
$strings = @()
foreach ($si in $ss.DocumentElement.ChildNodes) {
    $sb = New-Object System.Text.StringBuilder
    foreach ($t in $si.SelectNodes(".//*[local-name()='t']")) { [void]$sb.Append($t.InnerText) }
    $strings += $sb.ToString()
}
[xml]$sh = Get-Content "$Root\xl\worksheets\$Sheet" -Raw -Encoding UTF8
$lines = New-Object System.Collections.Generic.List[string]
foreach ($row in $sh.SelectNodes("//*[local-name()='row']")) {
    $cells = @{}; $maxCol = 0
    foreach ($c in $row.SelectNodes("./*[local-name()='c']")) {
        $col = ($c.GetAttribute("r") -replace '\d','')
        $n = 0; foreach ($ch in $col.ToCharArray()) { $n = $n * 26 + ([int][char]$ch - 64) }
        $v = ""; $tAttr = $c.GetAttribute("t")
        if ($tAttr -eq "s") { $vn = $c.SelectSingleNode("./*[local-name()='v']"); if ($vn) { $v = $strings[[int]$vn.InnerText] } }
        elseif ($tAttr -eq "inlineStr") { $v = ($c.SelectNodes(".//*[local-name()='t']") | ForEach-Object { $_.InnerText }) -join "" }
        else { $vn = $c.SelectSingleNode("./*[local-name()='v']"); if ($vn) { $v = $vn.InnerText } }
        $v = $v -replace "`r`n", " | " -replace "`n", " | " -replace "`t", " "
        $cells[$n] = $v; if ($n -gt $maxCol) { $maxCol = $n }
    }
    $arr = @("R" + $row.GetAttribute("r"))
    for ($i = 1; $i -le $maxCol; $i++) { $arr += $(if ($cells.ContainsKey($i)) { $cells[$i] } else { "" }) }
    $lines.Add(($arr -join "`t"))
}
[System.IO.File]::WriteAllLines($Out, $lines, (New-Object System.Text.UTF8Encoding($false)))
Write-Output "rows: $($lines.Count)"
