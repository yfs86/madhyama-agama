<#
.SYNOPSIS
  Helper for daily scheduled translation:
  1. Validates all existing data/vernacular/*.json against data/sutras.json.
  2. Finds the next N untranslated sutras in MA001..MA222 order.
  3. Exports their full original blocks to data/next-batch.txt for easy reading.
#>
param(
  [int]$Count = 5
)

$ErrorActionPreference = "Stop"
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

$rootDir = Split-Path -Parent $PSScriptRoot
$sutrasPath = Join-Path $rootDir "data\sutras.json"
$vernDir    = Join-Path $rootDir "data\vernacular"
$outTxt     = Join-Path $rootDir "data\next-batch.txt"

$data = ([System.IO.File]::ReadAllText($sutrasPath, $utf8NoBom)) | ConvertFrom-Json

# Validate existing vernacular JSONs
$existingIds = @{}
if (Test-Path $vernDir) {
  foreach ($vf in (Get-ChildItem -Path $vernDir -Filter "MA*.json" | Sort-Object Name)) {
    $v = ([System.IO.File]::ReadAllText($vf.FullName, $utf8NoBom)) | ConvertFrom-Json
    $s = $data.sutras | Where-Object { $_.id -eq $v.id }
    if (-not $s) { throw "Unknown sutra ID in $($vf.Name)" }
    if ($s.blocks.Count -ne $v.paragraphs.Count) {
      throw "Paragraph count mismatch in $($vf.Name): expected $($s.blocks.Count), got $($v.paragraphs.Count)"
    }
    $existingIds[$v.id] = $true
  }
}

$remaining = @($data.sutras | Where-Object { -not $existingIds.ContainsKey($_.id) })
$batch = @($remaining | Select-Object -First $Count)

Write-Host ("Translated: {0} / {1} | Remaining: {2}" -f $existingIds.Count, $data.sutras.Count, $remaining.Count) -ForegroundColor Cyan

if ($batch.Count -eq 0) {
  [System.IO.File]::WriteAllText($outTxt, "ALL_COMPLETED", $utf8NoBom)
  Write-Host "All 222 sutras are already translated!" -ForegroundColor Green
  exit 0
}

$sb = [System.Text.StringBuilder]::new()
[void]$sb.AppendLine("# Next $($batch.Count) untranslated sutras (Completed so far: $($existingIds.Count) / $($data.sutras.Count))")
foreach ($s in $batch) {
  $pali = ($s.parallels.pali | ForEach-Object { $_.label }) -join ", "
  $chi  = ($s.parallels.chinese | ForEach-Object { $_.label }) -join ", "
  [void]$sb.AppendLine("=== $($s.id) $($s.title) (J$($s.juan)-$($s.juanEnd), $($s.pinName), blocks=$($s.blocks.Count)) ===")
  [void]$sb.AppendLine("Pali: $pali | Chinese: $chi")
  for ($i = 0; $i -lt $s.blocks.Count; $i++) {
    $b = $s.blocks[$i]
    if ($b.type -eq "p") {
      [void]$sb.AppendLine("[$i] (p) $($b.text)")
    } else {
      [void]$sb.AppendLine("[$i] (verse) $($b.lines -join ' / ')")
    }
  }
  [void]$sb.AppendLine("")
}

[System.IO.File]::WriteAllText($outTxt, $sb.ToString(), $utf8NoBom)
$batchIds = ($batch | ForEach-Object { $_.id }) -join ", "
Write-Host "Exported next batch ($batchIds) to $outTxt" -ForegroundColor Green
