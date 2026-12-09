<#
.SYNOPSIS
  Batch-translate remaining Madhyama Agama sutras into vernacular Chinese JSON files
  under data/vernacular/MAxxx.json using Gemini or OpenAI API.

.EXAMPLE
  $env:GEMINI_API_KEY = "your-key"
  .\scripts\translate-batch.ps1 -Start 6 -End 15 -Provider gemini -Rebuild
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][int]$Start,
  [Parameter(Mandatory=$true)][int]$End,
  [ValidateSet("gemini","openai")][string]$Provider = "gemini",
  [string]$Model = "",
  [switch]$Overwrite,
  [switch]$Rebuild
)

$ErrorActionPreference = "Stop"
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

$rootDir = Split-Path -Parent $PSScriptRoot
$sutrasPath = Join-Path $rootDir "data\sutras.json"
$vernDir    = Join-Path $rootDir "data\vernacular"
New-Item -ItemType Directory -Force -Path $vernDir | Out-Null

if (-not (Test-Path $sutrasPath)) {
  throw "Missing $sutrasPath. Run scripts\fetch-and-parse.ps1 first."
}

if ([string]::IsNullOrWhiteSpace($Model)) {
  $Model = if ($Provider -eq "gemini") { "gemini-2.5-flash" } else { "gpt-4o-mini" }
}

$apiKey = if ($Provider -eq "gemini") { $env:GEMINI_API_KEY } else { $env:OPENAI_API_KEY }
if ([string]::IsNullOrWhiteSpace($apiKey)) {
  $varName = if ($Provider -eq "gemini") { "GEMINI_API_KEY" } else { "OPENAI_API_KEY" }
  throw "Environment variable $varName is not set. Please set it before running this script."
}

$data = ([System.IO.File]::ReadAllText($sutrasPath, $utf8NoBom)) | ConvertFrom-Json
$targets = $data.sutras | Where-Object { $_.num -ge $Start -and $_.num -le $End }

function Invoke-TranslationApi([string]$promptText) {
  if ($Provider -eq "gemini") {
    $uri = "https://generativelanguage.googleapis.com/v1beta/models/${Model}:generateContent?key=$apiKey"
    $bodyObj = @{
      contents = @(@{ parts = @(@{ text = $promptText }) })
      generationConfig = @{
        responseMimeType = "application/json"
        temperature = 0.2
      }
    }
    $jsonBody = $bodyObj | ConvertTo-Json -Depth 6
    $resp = Invoke-RestMethod -Uri $uri -Method Post -ContentType "application/json; charset=utf-8" -Body ([System.Text.Encoding]::UTF8.GetBytes($jsonBody))
    return $resp.candidates[0].content.parts[0].text
  } else {
    $uri = "https://api.openai.com/v1/chat/completions"
    $headers = @{ Authorization = "Bearer $apiKey" }
    $bodyObj = @{
      model = $Model
      temperature = 0.2
      response_format = @{ type = "json_object" }
      messages = @(
        @{ role = "system"; content = "你是精通漢譯《中阿含經》與巴利三藏的佛學白話編譯專家，只輸出合法 JSON。" },
        @{ role = "user"; content = $promptText }
      )
    }
    $jsonBody = $bodyObj | ConvertTo-Json -Depth 6
    $resp = Invoke-RestMethod -Uri $uri -Method Post -Headers $headers -ContentType "application/json; charset=utf-8" -Body ([System.Text.Encoding]::UTF8.GetBytes($jsonBody))
    return $resp.choices[0].message.content
  }
}

foreach ($s in $targets) {
  $outFile = Join-Path $vernDir "$($s.id).json"
  if ((Test-Path $outFile) -and (-not $Overwrite)) {
    Write-Host "Skip $($s.id) ($($s.title)): already exists." -ForegroundColor DarkGray
    continue
  }

  $indexedBlocks = [System.Text.StringBuilder]::new()
  for ($i = 0; $i -lt $s.blocks.Count; $i++) {
    $b = $s.blocks[$i]
    $txt = if ($b.type -eq "p") { $b.text } else { $b.lines -join " / " }
    [void]$indexedBlocks.AppendLine("[$i] $txt")
  }
  $paliList = ($s.parallels.pali | ForEach-Object { $_.label }) -join ", "

  $prompt = @"
請將以下東晉瞿曇僧伽提婆譯《中阿含經》第 $($s.num) 經《$($s.title)》（$($s.id)，南傳平行經：$paliList）逐段編譯為流暢精準的繁體中文白話對照。

要求：
1. 嚴格忠於漢譯原文，不可自行增刪教義；首次出現重要古譯名相（如五盛陰、覺觀、更樂、梵志、阿羅訶）請以括號淺白補充說明。
2. 回傳單一合法 JSON 物件，欄位如下：
   - "id": "$($s.id)"
   - "title": "$($s.title)"
   - "summary": "2-3 句全經大意提要"
   - "comparativeNote": "簡述本經與南傳巴利對應經（若有）之對讀要點"
   - "paragraphs": 字串陣列，長度必須嚴格等於 $($s.blocks.Count)，依序對應原文 [0] 到 [$($s.blocks.Count - 1)]。

原文段落如下：
$($indexedBlocks.ToString())
"@

  Write-Host "Translating $($s.id)《$($s.title)》($($s.blocks.Count) blocks)..." -ForegroundColor Cyan
  $rawReply = Invoke-TranslationApi $prompt
  $parsed = $rawReply | ConvertFrom-Json

  if (-not $parsed.paragraphs -or $parsed.paragraphs.Count -ne $s.blocks.Count) {
    Write-Warning "$($s.id) returned $($parsed.paragraphs.Count) paragraphs (expected $($s.blocks.Count)). Saved anyway for manual check."
  }

  $cleanOut = [ordered]@{
    id              = $s.id
    title           = $s.title
    summary         = $parsed.summary
    comparativeNote = $parsed.comparativeNote
    paragraphs      = @($parsed.paragraphs)
  } | ConvertTo-Json -Depth 6

  [System.IO.File]::WriteAllText($outFile, $cleanOut, $utf8NoBom)
  Write-Host "  Saved $outFile" -ForegroundColor Green
  Start-Sleep -Milliseconds 400
}

if ($Rebuild) {
  Write-Host "Rebuilding static site..." -ForegroundColor Cyan
  & (Join-Path $PSScriptRoot "build.ps1")
}
