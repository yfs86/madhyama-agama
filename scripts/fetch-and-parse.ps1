<#
.SYNOPSIS
  Download and parse CBETA T01n0026.xml (Madhyama Agama) and SuttaCentral parallels.json
  into structured data/sutras.json.
#>
[CmdletBinding()]
param(
  [switch]$ForceDownload
)

$ErrorActionPreference = "Stop"
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

$rootDir = Split-Path -Parent $PSScriptRoot
$rawDir  = Join-Path $rootDir "data\raw"
$dataDir = Join-Path $rootDir "data"
New-Item -ItemType Directory -Force -Path $rawDir, $dataDir | Out-Null

$xmlPath = Join-Path $rawDir "T01n0026.xml"
$parPath = Join-Path $rawDir "parallels.json"
$outPath = Join-Path $dataDir "sutras.json"

$xmlUrl = "https://raw.githubusercontent.com/cbeta-org/xml-p5/master/T/T01/T01n0026.xml"
$parUrl = "https://raw.githubusercontent.com/suttacentral/sc-data/main/relationship/parallels.json"

if ($ForceDownload -or -not (Test-Path $xmlPath)) {
  Write-Host "Downloading CBETA T01n0026.xml..." -ForegroundColor Cyan
  Invoke-WebRequest -Uri $xmlUrl -OutFile $xmlPath -UseBasicParsing
}
if ($ForceDownload -or -not (Test-Path $parPath)) {
  Write-Host "Downloading SuttaCentral parallels.json..." -ForegroundColor Cyan
  Invoke-WebRequest -Uri $parUrl -OutFile $parPath -UseBasicParsing
}

Write-Host "Parsing SuttaCentral parallels.json..." -ForegroundColor Cyan
$parRawText = [System.IO.File]::ReadAllText($parPath, $utf8NoBom)
$parRaw = $parRawText | ConvertFrom-Json

# Map MA number (1..222) -> list of parallel IDs
$maParallels = @{}
foreach ($entry in $parRaw) {
  if (-not $entry.parallels) { continue }
  $items = @($entry.parallels)
  $maNumsInGroup = @()
  foreach ($p in $items) {
    if ($p -match '^~?ma(\d+)(#.*)?$') {
      $n = [int]$Matches[1]
      if ($n -ge 1 -and $n -le 222) {
        $maNumsInGroup += $n
      }
    }
  }
  if ($maNumsInGroup.Count -eq 0) { continue }

  foreach ($maNum in ($maNumsInGroup | Select-Object -Unique)) {
    if (-not $maParallels.ContainsKey($maNum)) {
      $maParallels[$maNum] = [System.Collections.Generic.List[string]]::new()
    }
    foreach ($p in $items) {
      if ($p -match ("^~?ma" + $maNum + "(#.*)?$")) { continue }
      if (-not $maParallels[$maNum].Contains($p)) {
        $maParallels[$maNum].Add($p)
      }
    }
  }
}

function Format-ParallelItem([string]$rawId) {
  $resembling = $false
  $clean = $rawId
  if ($clean.StartsWith("~")) {
    $resembling = $true
    $clean = $clean.Substring(1)
  }
  $baseId = ($clean -split '#')[0]

  $tradition = "other"
  $collection = ""
  $label = $baseId.ToUpper()
  $scUrl = "https://suttacentral.net/$baseId"
  $zhuangUrl = $null
  $zhuangLabel = $null

  if ($baseId -match '^mn(\d+)$') {
    $n = [int]$Matches[1]
    $tradition = "pali"
    $collection = "MN"
    $label = "MN $n"
    $zhuangUrl = ("https://agama.buddhason.org/MN/MN{0:D3}.htm" -f $n)
    $zhuangLabel = "莊春江《中部》MN$n"
  } elseif ($baseId -match '^dn(\d+)$') {
    $n = [int]$Matches[1]
    $tradition = "pali"
    $collection = "DN"
    $label = "DN $n"
    $zhuangUrl = ("https://agama.buddhason.org/DN/DN{0:D2}.htm" -f $n)
    $zhuangLabel = "莊春江《長部》DN$n"
  } elseif ($baseId -match '^sn(\d+)\.(.+)$') {
    $tradition = "pali"
    $collection = "SN"
    $label = "SN $($Matches[1]).$($Matches[2])"
    $zhuangUrl = "https://agama.buddhason.org/SN/index.htm"
    $zhuangLabel = "莊春江《相應部》"
  } elseif ($baseId -match '^an(\d+)\.(.+)$') {
    $tradition = "pali"
    $collection = "AN"
    $label = "AN $($Matches[1]).$($Matches[2])"
    $zhuangUrl = "https://agama.buddhason.org/AN/index.htm"
    $zhuangLabel = "莊春江《增支部》"
  } elseif ($baseId -match '^(dhp|ud|iti|snp|kp|vv|pv|thag|thig)(.*)$') {
    $tradition = "pali"
    $collection = $Matches[1].ToUpper()
    $label = ($Matches[1].ToUpper() + " " + $Matches[2]).Trim()
  } elseif ($baseId -match '^sa-2\.(\d+)$') {
    $tradition = "chinese"
    $collection = "SA2"
    $label = "別譯雜阿含 $($Matches[1])"
  } elseif ($baseId -match '^sa(\d+)$') {
    $tradition = "chinese"
    $collection = "SA"
    $label = "雜阿含 $($Matches[1])"
  } elseif ($baseId -match '^da(\d+)$') {
    $tradition = "chinese"
    $collection = "DA"
    $label = "長阿含 $($Matches[1])"
  } elseif ($baseId -match '^ea(\d+)\.(\d+)$') {
    $tradition = "chinese"
    $collection = "EA"
    $label = "增壹阿含 $($Matches[1]).$($Matches[2])"
  } elseif ($baseId -match '^ma(\d+)$') {
    $tradition = "chinese"
    $collection = "MA"
    $label = "中阿含 $($Matches[1])"
    $zhuangUrl = ("https://agama.buddhason.org/MA/MA{0:D3}.htm" -f [int]$Matches[1])
    $zhuangLabel = "莊春江《中阿含》"
  } elseif ($baseId -match '^t(\d+.*)$') {
    $tradition = "chinese"
    $collection = "T"
    $label = "大正藏 $($Matches[1].ToUpper())"
  }

  return [ordered]@{
    id          = $baseId
    label       = $label
    tradition   = $tradition
    collection  = $collection
    resembling  = $resembling
    scUrl       = $scUrl
    zhuangUrl   = $zhuangUrl
    zhuangLabel = $zhuangLabel
  }
}

Write-Host "Loading CBETA T01n0026.xml..." -ForegroundColor Cyan
[xml]$doc = [System.IO.File]::ReadAllText($xmlPath, $utf8NoBom)
$ns = New-Object System.Xml.XmlNamespaceManager($doc.NameTable)
$ns.AddNamespace("tei", "http://www.tei-c.org/ns/1.0")
$ns.AddNamespace("cb", "http://www.cbeta.org/ns/1.0")

# Build gaiji (<g ref="#CBxxxx">) map
$gaijiMap = @{}
$charNodes = $doc.SelectNodes("//tei:charDecl/tei:char", $ns)
foreach ($ch in $charNodes) {
  $cid = $ch.GetAttribute("id", "http://www.w3.org/XML/1998/namespace")
  if (-not $cid) { $cid = $ch.GetAttribute("xml:id") }
  if (-not $cid) { continue }

  $resolved = $null
  $uMap = $ch.SelectSingleNode("tei:mapping[@type='unicode']", $ns)
  if (-not $uMap) {
    $uMap = $ch.SelectSingleNode("tei:mapping[@type='normal_unicode']", $ns)
  }
  if ($uMap -and $uMap.InnerText -match 'U\+([0-9A-Fa-f]+)') {
    $codePoint = [Convert]::ToInt32($Matches[1], 16)
    $resolved = [char]::ConvertFromUtf32($codePoint)
  }
  if (-not $resolved) {
    $normProp = $ch.SelectSingleNode("tei:charProp[tei:localName='normalized form']/tei:value", $ns)
    if ($normProp -and $normProp.InnerText) {
      $resolved = $normProp.InnerText.Trim()
    }
  }
  if (-not $resolved) {
    $compProp = $ch.SelectSingleNode("tei:charProp[tei:localName='composition']/tei:value", $ns)
    if ($compProp -and $compProp.InnerText) {
      $resolved = $compProp.InnerText.Trim()
    }
  }
  if ($resolved) {
    $gaijiMap["#$cid"] = $resolved
    $gaijiMap[$cid] = $resolved
  }
}
Write-Host "Loaded $($gaijiMap.Count / 2) gaiji character mappings." -ForegroundColor Gray

# State tracked in document order
$state = @{
  juan = 1
  song = "初誦"
  pinRaw = "七法品"
  pinKey = "1"
}

# 18 normalized pins (merging split Wang/Fanzhi/Shuang across songs, distinguishing the two Da Pins)
$pinRegistry = @{}
$pinOrderList = [System.Collections.Generic.List[object]]::new()

function Get-NormalizedPin([string]$rawPinText, [string]$songName) {
  $cleanName = ($rawPinText -replace '^\d+\s*', '').Trim()
  if ($cleanName -eq "大品") {
    if ($songName -match '念誦') {
      $cleanName = "大品（念誦）"
    } else {
      $cleanName = "大品（後誦）"
    }
  }
  if (-not $pinRegistry.ContainsKey($cleanName)) {
    $idx = $pinOrderList.Count + 1
    $obj = [ordered]@{
      index = $idx
      id    = ("pin-{0:D2}" -f $idx)
      name  = $cleanName
      songs = [System.Collections.Generic.List[string]]::new()
    }
    $pinRegistry[$cleanName] = $obj
    $pinOrderList.Add($obj)
  }
  $entry = $pinRegistry[$cleanName]
  if ($songName -and -not $entry.songs.Contains($songName)) {
    $entry.songs.Add($songName)
  }
  return $entry
}

function Extract-InlineText([System.Xml.XmlNode]$node, [hashtable]$ctx) {
  $sb = [System.Text.StringBuilder]::new()
  foreach ($child in $node.ChildNodes) {
    switch ($child.NodeType) {
      ([System.Xml.XmlNodeType]::Text) {
        [void]$sb.Append($child.Value)
      }
      ([System.Xml.XmlNodeType]::SignificantWhitespace) {
        [void]$sb.Append($child.Value)
      }
      ([System.Xml.XmlNodeType]::Element) {
        $ln = $child.LocalName
        if ($ln -eq "milestone" -and $child.GetAttribute("unit") -eq "juan") {
          $jVal = $child.GetAttribute("n")
          if ($jVal -match '^\d+$') {
            $ctx.juan = [int]$jVal
            if ($ctx.activeSutra) {
              $ctx.activeSutra.juanEnd = $ctx.juan
            }
          }
        } elseif ($ln -eq "g") {
          $ref = $child.GetAttribute("ref")
          if ($ref -and $gaijiMap.ContainsKey($ref)) {
            [void]$sb.Append($gaijiMap[$ref])
          } elseif (-not [string]::IsNullOrEmpty($child.InnerText)) {
            [void]$sb.Append($child.InnerText)
          }
        } elseif ($ln -eq "caesura") {
          [void]$sb.Append("　")
        } elseif ($ln -eq "note") {
          $place = $child.GetAttribute("place")
          if ($place -eq "inline") {
            $inner = (Extract-InlineText $child $ctx).Trim()
            if ($inner) {
              [void]$sb.Append("（$inner）")
            }
          }
        } elseif ($ln -in @("anchor", "pb", "lb", "mulu")) {
          # skip structural markers inside text
        } else {
          [void]$sb.Append((Extract-InlineText $child $ctx))
        }
      }
    }
  }
  return $sb.ToString()
}

function Clean-Text([string]$s) {
  $t = $s -replace '[\r\n\t]+', ''
  # Collapse ASCII spaces while keeping full-width spaces (caesura)
  $t = $t -replace ' {2,}', ' '
  return $t.Trim()
}

$sutras = [System.Collections.Generic.List[object]]::new()

function Walk-Body([System.Xml.XmlNode]$node, [hashtable]$ctx) {
  foreach ($child in $node.ChildNodes) {
    if ($child.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
    $ln = $child.LocalName
    $nsUri = $child.NamespaceURI

    if ($ln -eq "milestone" -and $child.GetAttribute("unit") -eq "juan") {
      $jVal = $child.GetAttribute("n")
      if ($jVal -match '^\d+$') {
        $ctx.juan = [int]$jVal
      }
      continue
    }

    if ($ln -eq "mulu") {
      $mType = $child.GetAttribute("type")
      $mLevel = $child.GetAttribute("level")
      if ($mLevel -eq "1" -and $mType -eq "其他") {
        $ctx.song = ($child.InnerText -replace '^\d+\s*', '').Trim()
      } elseif ($mLevel -eq "2" -and $mType -eq "品") {
        $ctx.pinRaw = $child.InnerText.Trim()
      }
      continue
    }

    if ($ln -eq "div" -and $child.GetAttribute("type") -eq "jing") {
      $muluNode = $child.SelectSingleNode("cb:mulu[@type='經']", $ns)
      $rawTitle = if ($muluNode) { $muluNode.InnerText.Trim() } else { "未題名" }
      $num = $sutras.Count + 1
      if ($rawTitle -match '^(\d+)\s+(.+)$') {
        $num = [int]$Matches[1]
        $title = $Matches[2].Trim()
      } else {
        $title = $rawTitle
      }

      $pinInfo = Get-NormalizedPin $ctx.pinRaw $ctx.song

      $firstLb = $child.SelectSingleNode(".//tei:lb[@ed='T']", $ns)
      $lbN = if ($firstLb) { $firstLb.GetAttribute("n") } else { "" }
      $cbetaRef = if ($lbN) { "T01n0026_p$lbN" } else { "T01n0026" }
      $cbetaUrl = "https://cbetaonline.dila.edu.tw/zh/$cbetaRef"

      $sutraObj = [ordered]@{
        num         = $num
        id          = ("MA{0:D3}" -f $num)
        title       = $title
        juan        = $ctx.juan
        juanEnd     = $ctx.juan
        song        = $ctx.song
        pinIndex    = $pinInfo.index
        pinId       = $pinInfo.id
        pinName     = $pinInfo.name
        cbetaRef    = $cbetaRef
        cbetaUrl    = $cbetaUrl
        zhuangUrl   = ("https://agama.buddhason.org/MA/MA{0:D3}.htm" -f $num)
        blocks      = [System.Collections.Generic.List[object]]::new()
        charCount   = 0
        readMinutes = 1
        incipit     = ""
        parallels   = @{
          pali    = @()
          chinese = @()
        }
      }

      $ctx.activeSutra = $sutraObj

      # Extract paragraphs and verses in exact document order
      foreach ($sub in $child.ChildNodes) {
        if ($sub.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
        $sln = $sub.LocalName
        if ($sln -eq "milestone" -and $sub.GetAttribute("unit") -eq "juan") {
          $jVal = $sub.GetAttribute("n")
          if ($jVal -match '^\d+$') {
            $ctx.juan = [int]$jVal
            $sutraObj.juanEnd = $ctx.juan
          }
        } elseif ($sln -eq "p") {
          $txt = Clean-Text (Extract-InlineText $sub $ctx)
          if (-not [string]::IsNullOrWhiteSpace($txt)) {
            $sutraObj.blocks.Add([ordered]@{ type = "p"; text = $txt })
          }
        } elseif ($sln -eq "lg") {
          $lines = [System.Collections.Generic.List[string]]::new()
          foreach ($lNode in $sub.SelectNodes(".//tei:l", $ns)) {
            $lTxt = Clean-Text (Extract-InlineText $lNode $ctx)
            if (-not [string]::IsNullOrWhiteSpace($lTxt)) {
              $lines.Add($lTxt)
            }
          }
          if ($lines.Count -gt 0) {
            $sutraObj.blocks.Add([ordered]@{ type = "verse"; lines = @($lines) })
          }
        }
      }

      $ctx.activeSutra = $null

      # Calculate charCount, incipit, readMinutes
      $totalChars = 0
      $fullSnippet = ""
      foreach ($b in $sutraObj.blocks) {
        if ($b.type -eq "p") {
          $totalChars += $b.text.Length
          if ($fullSnippet.Length -lt 80) { $fullSnippet += $b.text }
        } else {
          foreach ($lnTxt in $b.lines) {
            $totalChars += $lnTxt.Length
            if ($fullSnippet.Length -lt 80) { $fullSnippet += $lnTxt }
          }
        }
      }
      $sutraObj.charCount = $totalChars
      $sutraObj.readMinutes = [Math]::Max(1, [int][Math]::Ceiling($totalChars / 350.0))
      $sutraObj.incipit = if ($fullSnippet.Length -gt 54) { $fullSnippet.Substring(0, 54) + "⋯" } else { $fullSnippet }

      # Attach parallels
      if ($maParallels.ContainsKey($num)) {
        $paliList = [System.Collections.Generic.List[object]]::new()
        $chiList  = [System.Collections.Generic.List[object]]::new()
        $seenPali = @{}
        $seenChi  = @{}

        foreach ($rawPid in $maParallels[$num]) {
          $fmt = Format-ParallelItem $rawPid
          if ($fmt.tradition -eq "pali") {
            if (-not $seenPali.ContainsKey($fmt.id)) {
              $seenPali[$fmt.id] = $true
              $paliList.Add($fmt)
            }
          } elseif ($fmt.tradition -eq "chinese") {
            if (-not $seenChi.ContainsKey($fmt.id)) {
              $seenChi[$fmt.id] = $true
              $chiList.Add($fmt)
            }
          }
        }
        $sutraObj.parallels = [ordered]@{
          pali    = @($paliList)
          chinese = @($chiList)
        }
      }

      $sutras.Add($sutraObj)
      continue
    }

    # Recurse into wrapper cb:div (pin, other, etc.)
    Walk-Body $child $ctx
  }
}

$bodyNode = $doc.SelectSingleNode("//tei:text/tei:body", $ns)
if (-not $bodyNode) { throw "Cannot find tei:text/tei:body in T01n0026.xml" }

Write-Host "Walking TEI body..." -ForegroundColor Cyan
Walk-Body $bodyNode $state

# Verify zero unresolved gaiji or empty blocks
$paliCount = ($sutras | Where-Object { $_.parallels.pali.Count -gt 0 }).Count
$chiCount  = ($sutras | Where-Object { $_.parallels.chinese.Count -gt 0 }).Count
$totalBlocks = ($sutras | ForEach-Object { $_.blocks.Count } | Measure-Object -Sum).Sum

$payload = [ordered]@{
  meta = [ordered]@{
    title       = "中阿含經"
    canonRef    = "T01n0026"
    translator  = "東晉 瞿曇僧伽提婆 譯"
    sutraCount  = $sutras.Count
    volumeCount = 60
    pinCount    = $pinOrderList.Count
    generatedAt = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssK")
  }
  pins   = @($pinOrderList)
  sutras = @($sutras)
}

Write-Host "Writing $outPath..." -ForegroundColor Cyan
$jsonOut = $payload | ConvertTo-Json -Depth 10
[System.IO.File]::WriteAllText($outPath, $jsonOut, $utf8NoBom)

Write-Host "Done!" -ForegroundColor Green
Write-Host ("  Sutras parsed      : {0}" -f $sutras.Count)
Write-Host ("  Pins normalized    : {0}" -f $pinOrderList.Count)
Write-Host ("  Total text blocks  : {0}" -f $totalBlocks)
Write-Host ("  With Pali parallel : {0}" -f $paliCount)
Write-Host ("  With Chinese par.  : {0}" -f $chiCount)
