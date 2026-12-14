<#
.SYNOPSIS
  Build all static HTML pages, search-index.json, glossary asset, and sitemap.xml
  for the Madhyama Agama (中阿含經) website.
#>
$ErrorActionPreference = "Stop"
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

$rootDir = Split-Path -Parent $PSScriptRoot
$dataDir = Join-Path $rootDir "data"
$vernDir = Join-Path $dataDir "vernacular"
$assetsDir = Join-Path $rootDir "assets"

$sutrasJsonPath = Join-Path $dataDir "sutras.json"
$glossaryJsonPath = Join-Path $dataDir "glossary.json"

if (-not (Test-Path $sutrasJsonPath)) { throw "Missing $sutrasJsonPath. Run fetch-and-parse.ps1 first." }
if (-not (Test-Path $glossaryJsonPath)) { throw "Missing $glossaryJsonPath." }

Write-Host "Loading data/sutras.json and data/glossary.json..." -ForegroundColor Cyan
$data = ([System.IO.File]::ReadAllText($sutrasJsonPath, $utf8NoBom)) | ConvertFrom-Json
$glossary = ([System.IO.File]::ReadAllText($glossaryJsonPath, $utf8NoBom)) | ConvertFrom-Json

# Copy glossary to assets/glossary.json for client-side popover lookup
[System.IO.File]::WriteAllText((Join-Path $assetsDir "glossary.json"), ([System.IO.File]::ReadAllText($glossaryJsonPath, $utf8NoBom)), $utf8NoBom)

# Compute cache-busting hashes for style.css and app.js
$cssVer = (Get-FileHash -Path (Join-Path $assetsDir "style.css") -Algorithm SHA256).Hash.Substring(0, 8).ToLower()
$jsVer  = (Get-FileHash -Path (Join-Path $assetsDir "app.js") -Algorithm SHA256).Hash.Substring(0, 8).ToLower()

# Load vernacular translations
$vernacularMap = @{}
if (Test-Path $vernDir) {
  foreach ($vf in (Get-ChildItem -Path $vernDir -Filter "*.json")) {
    $vObj = ([System.IO.File]::ReadAllText($vf.FullName, $utf8NoBom)) | ConvertFrom-Json
    if ($vObj.id) {
      $vernacularMap[$vObj.id] = $vObj
    }
  }
}
Write-Host ("Loaded {0} vernacular translations." -f $vernacularMap.Count) -ForegroundColor Gray

# Build glossary matcher list (length >= 2, sorted longest first to avoid partial shadowing)
$glossMatchItems = [System.Collections.Generic.List[object]]::new()
foreach ($gt in $glossary.terms) {
  $candidates = [System.Collections.Generic.List[string]]::new()
  # Split slash or parenthesis aliases carefully if helpful, plus exact term
  if ($gt.term -match '^([^（/]+)') {
    $primary = $Matches[1].Trim()
    if ($primary.Length -ge 2 -and $primary -ne "中阿含經") {
      $candidates.Add($primary)
    }
  }
  if ($gt.term -eq "覺、觀") { $candidates.Add("覺觀") }
  if ($gt.term -eq "慚 / 愧") { $candidates.Add("慚愧") }
  if ($gt.term -eq "無所有處 / 非有想非無想處") {
    $candidates.Add("無所有處")
    $candidates.Add("非有想非無想處")
  }
  if ($gt.term -eq "波羅㮈 / 鹿野苑") {
    $candidates.Add("波羅㮈")
    $candidates.Add("鹿野苑")
  }
  if ($gt.term -eq "阿羅羅迦羅摩 / 鬱陀羅羅摩子") {
    $candidates.Add("阿羅羅迦羅摩")
    $candidates.Add("鬱陀羅羅摩子")
  }
  if ($gt.term -eq "心解脫、慧解脫") {
    $candidates.Add("心解脫")
    $candidates.Add("慧解脫")
  }
  if ($gt.term -eq "舍梨子（舍利弗）") {
    $candidates.Add("舍梨子")
    $candidates.Add("舍利弗")
  }
  if ($gt.term -eq "阿羅漢（阿羅訶）") {
    $candidates.Add("阿羅漢")
    $candidates.Add("阿羅訶")
  }
  if ($gt.term -eq "波旬（魔波旬）") {
    $candidates.Add("魔波旬")
  }
  if ($gt.term -eq "三十三天（忉利天）") {
    $candidates.Add("三十三天")
    $candidates.Add("忉利天")
  }

  foreach ($c in ($candidates | Select-Object -Unique)) {
    $glossMatchItems.Add([PSCustomObject]@{ match = $c; term = $gt.term })
  }
}
$glossMatchItems = @($glossMatchItems | Sort-Object { $_.match.Length } -Descending)

function Html-Esc([string]$s) {
  if ($null -eq $s) { return "" }
  return [System.Net.WebUtility]::HtmlEncode($s)
}

function Highlight-GlossaryFirst([string]$htmlSafeText, [hashtable]$usedTerms) {
  if ([string]::IsNullOrEmpty($htmlSafeText)) { return $htmlSafeText }
  $out = $htmlSafeText
  $tokens = [System.Collections.Generic.List[string]]::new()

  $tokStart = [string][char]0xE100
  $tokEnd   = [string][char]0xE101

  foreach ($gm in $glossMatchItems) {
    if ($usedTerms.ContainsKey($gm.term)) { continue }
    $needle = $gm.match
    $idx = $out.IndexOf($needle)
    if ($idx -ge 0) {
      $usedTerms[$gm.term] = $true
      $tok = $tokStart + $tokens.Count + $tokEnd
      $replacement = '<span class="gloss-term" data-term="' + (Html-Esc $gm.term) + '" tabindex="0" role="button">' + $needle + '</span>'
      $tokens.Add($replacement)
      $out = $out.Substring(0, $idx) + $tok + $out.Substring($idx + $needle.Length)
    }
  }
  for ($i = 0; $i -lt $tokens.Count; $i++) {
    $out = $out.Replace(($tokStart + $i + $tokEnd), $tokens[$i])
  }
  return $out
}

function Render-Header([string]$root, [string]$activeNav) {
  $navItems = @(
    @{ key = "home";      href = "${root}index.html";           label = "首頁" },
    @{ key = "volumes";   href = "${root}volumes/index.html";   label = "六十卷" },
    @{ key = "pins";      href = "${root}pins/index.html";      label = "十八品" },
    @{ key = "parallels"; href = "${root}parallels/index.html"; label = "對照表" },
    @{ key = "glossary";  href = "${root}glossary/index.html";  label = "詞彙表" },
    @{ key = "intro";     href = "${root}intro/index.html";     label = "導讀" },
    @{ key = "guide";     href = "${root}guide/index.html";     label = "說明" },
    @{ key = "about";     href = "${root}about/index.html";     label = "關於" }
  )
  $navHtml = ($navItems | ForEach-Object {
    $cls = if ($_.key -eq $activeNav) { ' class="active"' } else { '' }
    "<a href=`"$($_.href)`"$cls>$($_.label)</a>"
  }) -join ""

  $mobileHtml = ($navItems | ForEach-Object {
    "<a href=`"$($_.href)`">$($_.label)</a>"
  }) -join ""

  return @"
<header class="site-header">
  <div class="header-inner">
    <a class="brand" href="${root}index.html">
      <span class="brand-seal">中道</span>
      <span class="brand-text">
        <span class="brand-title">中阿含經漢巴對讀</span>
        <span class="brand-sub">六十卷・十八品・二百二十二經</span>
      </span>
    </a>
    <nav class="nav-links" aria-label="主導覽">$navHtml</nav>
    <div class="header-tools">
      <button type="button" id="search-btn" class="icon-btn" title="全文檢索 (快捷鍵 /)" aria-label="全文檢索">🔍</button>
      <button type="button" id="font-dec-btn" class="icon-btn" title="縮小字體" aria-label="縮小字體">小</button>
      <button type="button" id="font-inc-btn" class="icon-btn" title="放大字體" aria-label="放大字體">大</button>
      <button type="button" id="theme-toggle-btn" class="icon-btn" title="深淺色主題" aria-label="切換深色模式">☾</button>
      <button type="button" id="menu-toggle" class="icon-btn menu-toggle" aria-label="開啟選單">☰</button>
    </div>
  </div>
  <nav id="mobile-drawer" class="mobile-drawer" aria-label="行動裝置導覽">$mobileHtml</nav>
</header>
"@
}

function Render-Footer([string]$root) {
  return @"
<footer class="site-footer">
  <div class="footer-inner">
    <div class="footer-links">
      <a href="${root}index.html">首頁</a>
      <a href="${root}volumes/index.html">六十卷目錄</a>
      <a href="${root}pins/index.html">十八品目錄</a>
      <a href="${root}parallels/index.html">南北傳對照總表</a>
      <a href="${root}glossary/index.html">詞彙表</a>
      <a href="${root}intro/index.html">中阿含經導讀</a>
      <a href="${root}guide/index.html">使用說明</a>
      <a href="${root}about/index.html">關於與授權</a>
    </div>
    <div>
      經文底本採用 <a href="https://cbetaonline.dila.edu.tw/zh/T01n0026" target="_blank" rel="noopener">CBETA 中華電子佛典協會</a>（大正藏第一冊 <span class="mono">T01n0026</span>，東晉 瞿曇僧伽提婆譯），依 <span class="mono">CC BY-NC-SA 3.0 TW</span> 授權；南北傳平行經號採用 <a href="https://suttacentral.net/" target="_blank" rel="noopener">SuttaCentral</a>（CC0）並連結 <a href="https://agama.buddhason.org/" target="_blank" rel="noopener">莊春江工作站</a> 漢巴譯本。
    </div>
    <div>
      白話對照經由 AI 輔助編譯並搭配詞彙注釋，僅供閱讀輔助，義理請以原典與師長教導為準。本站為純靜態公益網站，無廣告、無追蹤 Cookie。
    </div>
  </div>
</footer>
<div id="search-overlay" class="overlay" role="dialog" aria-modal="true" aria-label="全站檢索">
  <div class="modal">
    <div class="modal-header">
      <span>🔍</span>
      <input type="search" id="search-input" placeholder="搜尋經名、經文、經號（如 98）或巴利編號（如 MN10、MN 63）…" autocomplete="off" />
      <button type="button" id="search-close-btn" class="icon-btn" aria-label="關閉搜尋">✕</button>
    </div>
    <div id="search-results" class="modal-body">
      <div class="search-hint">可輸入經號（如 <span class="mono">98</span>、<span class="mono">MA221</span>）、巴利對應經號（如 <span class="mono">MN10</span>、<span class="mono">MN 63</span>、<span class="mono">AN 7.68</span>），或繁體中文關鍵字（如「四念處」「毒箭」）。</div>
    </div>
  </div>
</div>
<button type="button" id="back-top-btn" class="back-top-btn" title="回到頂部" aria-label="回到頂部">↑</button>
"@
}

function Wrap-HtmlPage(
  [string]$title,
  [string]$description,
  [string]$root,
  [string]$activeNav,
  [string]$bodyContent,
  [string]$extraHead = "",
  [string]$mainClass = "",
  [string]$extraBodyEnd = ""
) {
  $header = Render-Header $root $activeNav
  $footer = Render-Footer $root
  $mCls = if ($mainClass) { " class=`"$mainClass`"" } else { "" }
  return @"
<!DOCTYPE html>
<html lang="zh-Hant" data-root="$root">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <meta name="theme-color" content="#faf7f0" media="(prefers-color-scheme: light)" />
  <meta name="theme-color" content="#181612" media="(prefers-color-scheme: dark)" />
  <title>$(Html-Esc $title)</title>
  <meta name="description" content="$(Html-Esc $description)" />
  <meta property="og:title" content="$(Html-Esc $title)" />
  <meta property="og:description" content="$(Html-Esc $description)" />
  <meta property="og:type" content="website" />
  <link rel="manifest" href="${root}manifest.webmanifest" />
  <link rel="stylesheet" href="${root}assets/style.css?v=$cssVer" />
  $extraHead
</head>
<body>
  <div id="reading-progress" aria-hidden="true"></div>
  $header
  <main$mCls>
    $bodyContent
  </main>
  $footer
  $extraBodyEnd
  <script src="${root}assets/app.js?v=$jsVer"></script>
</body>
</html>
"@
}

function Render-ParallelChips($sutra, [bool]$includeZhuangLink = $true) {
  $pChips = [System.Collections.Generic.List[string]]::new()
  foreach ($p in $sutra.parallels.pali) {
    $prefix = if ($p.resembling) { "≈ " } else { "" }
    $pChips.Add("<a class=`"par-chip pali`" href=`"$($p.scUrl)`" target=`"_blank`" rel=`"noopener`" title=`"在 SuttaCentral 查看 $($p.label)`">$prefix$(Html-Esc $p.label)</a>")
    if ($includeZhuangLink -and $p.zhuangUrl -and ($p.collection -in @("MN","DN"))) {
      $pChips.Add("<a class=`"par-chip pali`" href=`"$($p.zhuangUrl)`" target=`"_blank`" rel=`"noopener`">$(Html-Esc $p.zhuangLabel)</a>")
    }
  }
  $cChips = [System.Collections.Generic.List[string]]::new()
  foreach ($c in $sutra.parallels.chinese) {
    $prefix = if ($c.resembling) { "≈ " } else { "" }
    $cChips.Add("<a class=`"par-chip chinese`" href=`"$($c.scUrl)`" target=`"_blank`" rel=`"noopener`">$prefix$(Html-Esc $c.label)</a>")
  }
  return @{
    paliHtml = ($pChips -join " ")
    chiHtml  = ($cChips -join " ")
  }
}

# Create output directories
New-Item -ItemType Directory -Force -Path `
  (Join-Path $rootDir "volumes"), `
  (Join-Path $rootDir "pins"), `
  (Join-Path $rootDir "parallels"), `
  (Join-Path $rootDir "sutras"), `
  (Join-Path $rootDir "glossary"), `
  (Join-Path $rootDir "intro"), `
  (Join-Path $rootDir "guide"), `
  (Join-Path $rootDir "about") | Out-Null

$sitemapUrls = [System.Collections.Generic.List[string]]::new()
$sitemapUrls.Add("index.html")
$sitemapUrls.Add("volumes/index.html")
$sitemapUrls.Add("pins/index.html")
$sitemapUrls.Add("parallels/index.html")
$sitemapUrls.Add("glossary/index.html")
$sitemapUrls.Add("intro/index.html")
$sitemapUrls.Add("guide/index.html")
$sitemapUrls.Add("about/index.html")

# Group sutras by volume (1..60) and pin (1..18)
$byVolume = @{}
for ($v = 1; $v -le 60; $v++) { $byVolume[$v] = [System.Collections.Generic.List[object]]::new() }
$byPin = @{}
foreach ($pin in $data.pins) { $byPin[$pin.index] = [System.Collections.Generic.List[object]]::new() }

foreach ($s in $data.sutras) {
  $byVolume[[int]$s.juan].Add($s)
  $byPin[[int]$s.pinIndex].Add($s)
}

# =========================================================================
# 1. Build 222 Sutra Pages (sutras/MA001.html .. MA222.html)
# =========================================================================
Write-Host "Generating 222 sutra reading pages..." -ForegroundColor Cyan
$searchIndex = [System.Collections.Generic.List[object]]::new()

for ($i = 0; $i -lt $data.sutras.Count; $i++) {
  $s = $data.sutras[$i]
  $hasV = $vernacularMap.ContainsKey($s.id)
  $vObj = if ($hasV) { $vernacularMap[$s.id] } else { $null }

  $prevSutra = if ($i -gt 0) { $data.sutras[$i - 1] } else { $null }
  $nextSutra = if ($i -lt ($data.sutras.Count - 1)) { $data.sutras[$i + 1] } else { $null }
  $prevHref = if ($prevSutra) { "$($prevSutra.id).html" } else { "" }
  $nextHref = if ($nextSutra) { "$($nextSutra.id).html" } else { "" }

  $juanLabel = if ($s.juanEnd -gt $s.juan) { "卷第 $($s.juan)–$($s.juanEnd)" } else { "卷第 $($s.juan)" }
  $volFile = "volume-{0:D2}.html" -f [int]$s.juan
  $pinFile = "{0}.html" -f $s.pinId

  # Original paragraphs
  $origUsedTerms = @{}
  $origSb = [System.Text.StringBuilder]::new()
  for ($bIdx = 0; $bIdx -lt $s.blocks.Count; $bIdx++) {
    $blk = $s.blocks[$bIdx]
    if ($blk.type -eq "p") {
      $cls = if ($bIdx -eq 0) { ' class="drop-cap"' } else { '' }
      $txtHtml = Highlight-GlossaryFirst (Html-Esc $blk.text) $origUsedTerms
      [void]$origSb.AppendLine("<p$cls>$txtHtml</p>")
    } else {
      $linesHtml = ($blk.lines | ForEach-Object { Highlight-GlossaryFirst (Html-Esc $_) $origUsedTerms }) -join "<br />"
      [void]$origSb.AppendLine("<p class=`"verse`">$linesHtml</p>")
    }
  }

  # Vernacular paragraphs
  $vernHtml = ""
  $vPlainForSearch = ""
  if ($hasV) {
    $vernUsedTerms = @{}
    $vernSb = [System.Text.StringBuilder]::new()
    if ($vObj.summary) {
      [void]$vernSb.AppendLine("<div class=`"sutra-summary-box`"><strong>經義提要：</strong>$(Html-Esc $vObj.summary)</div>")
    }
    [void]$vernSb.AppendLine("<div class=`"ai-disclaimer`">⚠ 此白話對照由 AI 輔助編譯、並附詞彙解說，僅供閱讀理解參考，重要教義請以 CBETA 原文與師長講解為準。</div>")
    for ($pIdx = 0; $pIdx -lt $vObj.paragraphs.Count; $pIdx++) {
      $pTxt = $vObj.paragraphs[$pIdx]
      $vPlainForSearch += " " + $pTxt
      $isVerse = ($pIdx -lt $s.blocks.Count -and $s.blocks[$pIdx].type -eq "verse")
      $cls = if ($isVerse) { ' class="verse"' } elseif ($pIdx -eq 0) { ' class="drop-cap"' } else { '' }
      $pHtml = Highlight-GlossaryFirst (Html-Esc $pTxt) $vernUsedTerms
      [void]$vernSb.AppendLine("<p$cls>$pHtml</p>")
    }
    $vernHtml = $vernSb.ToString()
  } else {
    $vernHtml = @"
<div class="pending-vernacular">
  <p style="margin-top:0;"><strong>本經（$($s.id)《$(Html-Esc $s.title)》）白話對照尚待編譯</strong></p>
  <p>全站已收錄《中阿含經》全部 222 經之 CBETA 精校原文與南北傳平行經對照。您目前可參考以下資源進行跨版本對讀：</p>
  <div style="display:flex;flex-wrap:wrap;gap:0.5rem;margin-top:0.65rem;">
    <a class="btn btn-primary" href="$($s.zhuangUrl)" target="_blank" rel="noopener">前往莊春江《中阿含》白話譯本 ↗</a>
    <a class="btn" href="$($s.cbetaUrl)" target="_blank" rel="noopener">在 CBETA Online 閱讀 ↗</a>
  </div>
  <p style="margin-bottom:0;margin-top:0.85rem;font-size:0.84rem;color:var(--ink-muted);">本站正依序持續增補其餘經文之白話對照，敬請期待。</p>
</div>
"@
  }

  # Parallels Card
  $parRendered = Render-ParallelChips $s $true
  $paliRowHtml = if ($parRendered.paliHtml) {
    "<div class=`"parallels-row`"><span class=`"parallels-label`">南傳巴利對應</span><div class=`"par-links`">$($parRendered.paliHtml)</div></div>"
  } else {
    "<div class=`"parallels-row`"><span class=`"parallels-label`">南傳巴利對應</span><span style=`"color:var(--ink-muted)`">無直接對應經（此經為北傳《中阿含》獨存或屬散見片段）</span></div>"
  }
  $chiRowHtml = if ($parRendered.chiHtml) {
    "<div class=`"parallels-row`"><span class=`"parallels-label`">漢傳平行經</span><div class=`"par-links`">$($parRendered.chiHtml)</div></div>"
  } else { "" }
  $compNoteHtml = if ($hasV -and $vObj.comparativeNote) {
    "<div class=`"comp-note`"><strong>南北傳對讀要點：</strong>$(Html-Esc $vObj.comparativeNote)</div>"
  } else { "" }

  $parallelsCard = @"
<section class="parallels-card" aria-label="南北傳交叉對照">
  <div class="parallels-title">
    <span>南北傳交叉對照（莊春江工作站 / SuttaCentral）</span>
    <a class="par-chip chinese" href="$($s.zhuangUrl)" target="_blank" rel="noopener">莊春江《中阿含》$($s.id) ↗</a>
  </div>
  <div class="parallels-rows">
    $paliRowHtml
    $chiRowHtml
  </div>
  $compNoteHtml
</section>
"@

  # Prev/Next Buttons
  $prevBtn = if ($prevSutra) {
    "<a class=`"btn`" href=`"$prevHref`">← 上一經：第 $($prevSutra.num) 經《$(Html-Esc $prevSutra.title)》</a>"
  } else {
    "<span class=`"btn`" style=`"opacity:0.45;pointer-events:none;`">已是第一經</span>"
  }
  $nextBtn = if ($nextSutra) {
    "<a class=`"btn`" href=`"$nextHref`">下一經：第 $($nextSutra.num) 經《$(Html-Esc $nextSutra.title)》 →</a>"
  } else {
    "<span class=`"btn`" style=`"opacity:0.45;pointer-events:none;`">已是最終經</span>"
  }

  $body = @"
<div id="sutra-meta-data" hidden
  data-id="$($s.id)"
  data-num="$($s.num)"
  data-title="$(Html-Esc $s.title)"
  data-juan="$($s.juan)"
  data-cbeta="$($s.cbetaRef)"
  data-prev="$prevHref"
  data-next="$nextHref"></div>

<nav class="breadcrumb" aria-label="麵包屑導覽">
  <a href="../index.html">首頁</a> ›
  <a href="../volumes/index.html">六十卷</a> ›
  <a href="../volumes/$volFile">$juanLabel</a> ›
  <a href="../pins/$pinFile">$(Html-Esc $s.pinName)</a> ›
  <span>第 $($s.num) 經</span>
</nav>

<header class="sutra-header">
  <div class="page-eyebrow">$juanLabel ・ $(Html-Esc $s.song) ・ $(Html-Esc $s.pinName)</div>
  <h1 style="margin:0 0 0.4rem;font-size:clamp(1.6rem,3.2vw,2.2rem);">第 $($s.num) 經《$(Html-Esc $s.title)》</h1>
  <div class="page-meta">
    大正藏 <span class="mono">$($s.cbetaRef)</span> ・ 東晉 瞿曇僧伽提婆 譯 ・ 原文 $($s.charCount) 字（閱讀約 $($s.readMinutes) 分鐘）
  </div>
  <details class="sutra-cite">
    <summary>引用與來源資訊（CBETA / 莊春江 / SuttaCentral）</summary>
    <div class="sutra-cite-body">
      <div>內部編號：<span class="mono">$($s.id)</span>（第 $($s.num) 經 / 共 222 經）</div>
      <div>CBETA 引用碼：<a href="$($s.cbetaUrl)" target="_blank" rel="noopener" class="mono">$($s.cbetaRef) ↗</a></div>
      <div>莊春江工作站：<a href="$($s.zhuangUrl)" target="_blank" rel="noopener" class="mono">$($s.zhuangUrl) ↗</a></div>
      <div>授權資訊：原文依 <a href="https://www.cbeta.org/" target="_blank" rel="noopener">CBETA</a> <span class="mono">CC BY-NC-SA 3.0 TW</span>；平行經號依 SuttaCentral <span class="mono">CC0</span>。</div>
      <div><button type="button" id="copy-cite-btn" class="pill-btn" style="margin-top:0.25rem;">📋 複製學術引用格式</button></div>
    </div>
  </details>
</header>

$parallelsCard

<div class="sutra-toolbar">
  <div class="toolbar-group">
    <button type="button" id="tts-btn" class="pill-btn">🔊 朗讀本經</button>
    <div class="tts-speed" role="group" aria-label="朗讀語速">
      <button type="button" data-rate="0.8">慢</button>
      <button type="button" data-rate="1.0">中</button>
      <button type="button" data-rate="1.25">快</button>
    </div>
  </div>
  <div class="toolbar-group">
    <button type="button" id="layout-toggle-btn" class="pill-btn layout-toggle-btn" aria-pressed="true">上下排版</button>
    <a href="#vernacular-pane" class="pill-btn jump-vernacular-btn">跳到白話 ↓</a>
    <button type="button" id="fav-btn" class="pill-btn" aria-pressed="false">☆ 收藏</button>
    <button type="button" id="share-btn" class="pill-btn">分享</button>
  </div>
</div>

<div class="reading-columns">
  <section id="original-pane" class="reading-pane" lang="lzh" aria-label="CBETA 原文">
    <div class="pane-head">
      <span>CBETA 經文原文</span>
      <span class="mono">$($s.id)</span>
    </div>
    <div class="pane-body">
      $($origSb.ToString())
    </div>
  </section>

  <section id="vernacular-pane" class="reading-pane" lang="zh-Hant" aria-label="白話對照">
    <div class="pane-head">
      <span>白話對照與讀法提示</span>
      <span>$(if ($hasV) { "AI 輔助編譯" } else { "原文先導版" })</span>
    </div>
    <div class="pane-body">
      $vernHtml
    </div>
    <a href="#original-pane" class="back-to-orig">↑ 回到原文開頭</a>
  </section>
</div>

<nav class="sutra-nav-footer" aria-label="經文前後切換">
  $prevBtn
  <button type="button" class="btn" data-random-sutra>🎲 隨機抽一經</button>
  $nextBtn
</nav>
<div class="sutra-sub-links">
  <a href="../volumes/$volFile">回到$juanLabel目錄</a>
  <a href="../pins/$pinFile">回到「$(Html-Esc $s.pinName)」</a>
  <a href="../parallels/index.html">南北傳對照總表</a>
  <a href="../index.html">回到首頁</a>
</div>
"@

  $jsonLd = @"
  <script type="application/ld+json">
  {"@context":"https://schema.org","@type":"Article","headline":"中阿含第 $($s.num) 經《$(Html-Esc $s.title)》","inLanguage":"zh-Hant","isPartOf":{"@type":"Book","name":"中阿含經"}}
  </script>
"@

  $extraBody = @"
<div id="glossary-popover" class="glossary-popover" role="dialog" aria-label="佛學名相釋義"></div>
<div id="floating-tts" class="floating-tts" aria-label="語音朗讀控制">
  <span>正在朗讀</span>
  <button type="button" id="tts-pause-btn" class="pill-btn">暫停</button>
  <button type="button" id="tts-stop-btn" class="pill-btn">停止</button>
</div>
<div id="share-overlay" class="overlay" role="dialog" aria-modal="true" aria-label="分享本經">
  <div class="modal" style="max-width:440px;">
    <div class="modal-header">
      <strong>分享《$(Html-Esc $s.title)》</strong>
      <button type="button" id="share-close-btn" class="icon-btn" style="margin-left:auto;">✕</button>
    </div>
    <div class="modal-body">
      <div class="share-grid">
        <button type="button" id="share-copy-link" class="btn">📋 複製連結</button>
        <button type="button" id="share-copy-cite" class="btn">📖 複製引用</button>
      </div>
    </div>
  </div>
</div>
"@

  $html = Wrap-HtmlPage `
    -title ("第 $($s.num) 經《$($s.title)》— 中道・中阿含經漢巴對讀") `
    -description ("《中阿含經》$juanLabel（$($s.pinName)）第 $($s.num) 經《$($s.title)》CBETA 原文、白話對照與南北傳巴利經交叉對讀。") `
    -root "../" `
    -activeNav "volumes" `
    -bodyContent $body `
    -extraHead $jsonLd `
    -mainClass "sutra-main" `
    -extraBodyEnd $extraBody

  $sutraOutPath = Join-Path $rootDir ("sutras\$($s.id).html")
  [System.IO.File]::WriteAllText($sutraOutPath, $html, $utf8NoBom)
  $sitemapUrls.Add("sutras/$($s.id).html")

  # Add to search index
  $plainOrig = (($s.blocks | ForEach-Object { if ($_.type -eq "p") { $_.text } else { $_.lines -join "" } }) -join " ")
  $paliLabels = @($s.parallels.pali | ForEach-Object { $_.label })
  $searchIndex.Add([ordered]@{
    num           = [int]$s.num
    id            = $s.id
    title         = $s.title
    juan          = [int]$s.juan
    pinName       = $s.pinName
    incipit       = $s.incipit
    hasVernacular = $hasV
    pali          = $paliLabels
    text          = $plainOrig
    vText         = $vPlainForSearch.Trim()
  })
}

Write-Host "Writing assets/search-index.json..." -ForegroundColor Cyan
[System.IO.File]::WriteAllText((Join-Path $assetsDir "search-index.json"), ($searchIndex | ConvertTo-Json -Depth 5 -Compress), $utf8NoBom)

# =========================================================================
# 2. Build 60 Volume Pages + Volumes Index
# =========================================================================
Write-Host "Generating 60 volume pages..." -ForegroundColor Cyan
$volCardsSb = [System.Text.StringBuilder]::new()

for ($v = 1; $v -le 60; $v++) {
  $vList = $byVolume[$v]
  $vPad = "{0:D2}" -f $v
  $vUrl = "volume-$vPad.html"
  $firstN = if ($vList.Count -gt 0) { $vList[0].num } else { 0 }
  $lastN  = if ($vList.Count -gt 0) { $vList[$vList.Count - 1].num } else { 0 }
  $vHasCount = @($vList | Where-Object { $vernacularMap.ContainsKey($_.id) }).Count
  $vBadge = if ($vHasCount -gt 0) { " ・ 含 $vHasCount 經白話" } else { "" }

  [void]$volCardsSb.AppendLine("<a class=`"vol-card`" href=`"$vUrl`"><span class=`"vol-num`">VOL $vPad</span><span class=`"vol-name`">卷第 $v</span><span class=`"vol-meta`">第 $firstN–$lastN 經（$($vList.Count) 經）$vBadge</span></a>")

  $rowsSb = [System.Text.StringBuilder]::new()
  foreach ($s in $vList) {
    $hasV = $vernacularMap.ContainsKey($s.id)
    $vTag = if ($hasV) { '<span class="badge badge-vernacular">已有白話</span>' } else { '' }
    $pTag = if ($s.parallels.pali.Count -gt 0) { '<span class="badge badge-pali">' + (Html-Esc (($s.parallels.pali | Select-Object -First 2 | ForEach-Object { $_.label }) -join ', ')) + '</span>' } else { '' }
    [void]$rowsSb.AppendLine(@"
<a class="sutra-row" href="../sutras/$($s.id).html" data-has-vernacular="$(if ($hasV) { '1' } else { '0' })">
  <div class="sutra-row-top">
    <span class="mono" style="color:var(--accent);font-weight:700;">$($s.id)</span>
    <span class="sutra-row-title">第 $($s.num) 經《$(Html-Esc $s.title)》</span>
    <span class="badge">$(Html-Esc $s.pinName)</span>
    $vTag $pTag
  </div>
  <p class="sutra-row-incipit">$(Html-Esc $s.incipit)</p>
</a>
"@)
  }

  $prevVol = if ($v -gt 1) { "<a class=`"btn`" href=`"volume-$("{0:D2}" -f ($v-1)).html`">← 卷第 $($v-1)</a>" } else { "<span></span>" }
  $nextVol = if ($v -lt 60) { "<a class=`"btn`" href=`"volume-$("{0:D2}" -f ($v+1)).html`">卷第 $($v+1) →</a>" } else { "<span></span>" }

  $volBody = @"
<nav class="breadcrumb"><a href="../index.html">首頁</a> › <a href="index.html">六十卷</a> › <span>卷第 $v</span></nav>
<header class="page-header">
  <div class="page-eyebrow">《中阿含經》卷第 $v</div>
  <h1>卷第 $v ｜共 $($vList.Count) 經</h1>
  <div class="page-meta">收錄第 $firstN 經至第 $lastN 經（大正藏 <span class="mono">T01n0026</span>）</div>
</header>
<div class="filter-bar">
  <button type="button" class="pill-btn active" data-filter-vernacular="all">顯示全部（$($vList.Count)）</button>
  <button type="button" class="pill-btn" data-filter-vernacular="only">僅看已有白話對照（$vHasCount）</button>
</div>
<div class="sutra-list">$($rowsSb.ToString())</div>
<nav class="sutra-nav-footer">$prevVol <a class="btn" href="index.html">返回六十卷總覽</a> $nextVol</nav>
"@
  [System.IO.File]::WriteAllText((Join-Path $rootDir "volumes\$vUrl"), (Wrap-HtmlPage -title "卷第 $v — 中阿含經" -description "《中阿含經》卷第 $v 目錄，共 $($vList.Count) 經。" -root "../" -activeNav "volumes" -bodyContent $volBody), $utf8NoBom)
  $sitemapUrls.Add("volumes/$vUrl")
}

$volIndexBody = @"
<nav class="breadcrumb"><a href="../index.html">首頁</a> › <span>六十卷總覽</span></nav>
<header class="page-header">
  <div class="page-eyebrow">依大正藏原典卷次瀏覽</div>
  <h1>《中阿含經》六十卷總覽</h1>
  <div class="page-meta">全經共 60 卷、222 經，依東晉瞿曇僧伽提婆原譯卷次編排。</div>
</header>
<div class="vol-grid">$($volCardsSb.ToString())</div>
"@
[System.IO.File]::WriteAllText((Join-Path $rootDir "volumes\index.html"), (Wrap-HtmlPage -title "六十卷總覽 — 中道・中阿含經漢巴對讀" -description "《中阿含經》六十卷完整目錄。" -root "../" -activeNav "volumes" -bodyContent $volIndexBody), $utf8NoBom)

# =========================================================================
# 3. Build 18 Pin Pages + Pins Index
# =========================================================================
Write-Host "Generating 18 pin pages..." -ForegroundColor Cyan
$pinCardsSb = [System.Text.StringBuilder]::new()

foreach ($pin in $data.pins) {
  $pList = $byPin[$pin.index]
  $pUrl = "$($pin.id).html"
  $songStr = ($pin.songs -join "、")
  $pHasCount = @($pList | Where-Object { $vernacularMap.ContainsKey($_.id) }).Count
  $pFirst = $pList[0].num
  $pLast  = $pList[$pList.Count - 1].num

  [void]$pinCardsSb.AppendLine(@"
<a class="vol-card" href="$pUrl" style="padding:0.95rem 1.05rem;">
  <span class="vol-num">第 $($pin.index) 品 ・ $(Html-Esc $songStr)</span>
  <span class="vol-name" style="font-size:1.05rem;margin:0.15rem 0;">$(Html-Esc $pin.name)</span>
  <span class="vol-meta">第 $pFirst–$pLast 經（共 $($pList.Count) 經$(if ($pHasCount -gt 0) { "・含 $pHasCount 經白話" })）</span>
</a>
"@)

  $rowsSb = [System.Text.StringBuilder]::new()
  foreach ($s in $pList) {
    $hasV = $vernacularMap.ContainsKey($s.id)
    $vTag = if ($hasV) { '<span class="badge badge-vernacular">已有白話</span>' } else { '' }
    $pTag = if ($s.parallels.pali.Count -gt 0) { '<span class="badge badge-pali">' + (Html-Esc (($s.parallels.pali | Select-Object -First 2 | ForEach-Object { $_.label }) -join ', ')) + '</span>' } else { '' }
    [void]$rowsSb.AppendLine(@"
<a class="sutra-row" href="../sutras/$($s.id).html" data-has-vernacular="$(if ($hasV) { '1' } else { '0' })">
  <div class="sutra-row-top">
    <span class="mono" style="color:var(--accent);font-weight:700;">$($s.id)</span>
    <span class="sutra-row-title">第 $($s.num) 經《$(Html-Esc $s.title)》</span>
    <span class="badge">卷第 $($s.juan)</span>
    $vTag $pTag
  </div>
  <p class="sutra-row-incipit">$(Html-Esc $s.incipit)</p>
</a>
"@)
  }

  $prevPin = if ($pin.index -gt 1) { "<a class=`"btn`" href=`"pin-$("{0:D2}" -f ($pin.index-1)).html`">← 上一品</a>" } else { "<span></span>" }
  $nextPin = if ($pin.index -lt $data.pins.Count) { "<a class=`"btn`" href=`"pin-$("{0:D2}" -f ($pin.index+1)).html`">下一品 →</a>" } else { "<span></span>" }

  $pinBody = @"
<nav class="breadcrumb"><a href="../index.html">首頁</a> › <a href="index.html">十八品</a> › <span>$(Html-Esc $pin.name)</span></nav>
<header class="page-header">
  <div class="page-eyebrow">五誦十八品・$(Html-Esc $songStr)</div>
  <h1>$(Html-Esc $pin.name)｜共 $($pList.Count) 經</h1>
  <div class="page-meta">收錄第 $pFirst 經至第 $pLast 經</div>
</header>
<div class="filter-bar">
  <button type="button" class="pill-btn active" data-filter-vernacular="all">顯示全部（$($pList.Count)）</button>
  <button type="button" class="pill-btn" data-filter-vernacular="only">僅看已有白話對照（$pHasCount）</button>
</div>
<div class="sutra-list">$($rowsSb.ToString())</div>
<nav class="sutra-nav-footer">$prevPin <a class="btn" href="index.html">返回十八品總覽</a> $nextPin</nav>
"@
  [System.IO.File]::WriteAllText((Join-Path $rootDir "pins\$pUrl"), (Wrap-HtmlPage -title "$($pin.name) — 中阿含經" -description "《中阿含經》$($pin.name)，收錄 $($pList.Count) 經。" -root "../" -activeNav "pins" -bodyContent $pinBody), $utf8NoBom)
  $sitemapUrls.Add("pins/$pUrl")
}

$pinIndexBody = @"
<nav class="breadcrumb"><a href="../index.html">首頁</a> › <span>十八品總覽</span></nav>
<header class="page-header">
  <div class="page-eyebrow">依五誦十八品主題架構瀏覽</div>
  <h1>《中阿含經》五誦十八品總覽</h1>
  <div class="page-meta">全經分初誦、小土城頌、念誦、分別誦、後誦等五誦，共計十八品（部分跨誦品目已整併標註）。</div>
</header>
<div class="pin-grid">$($pinCardsSb.ToString())</div>
"@
[System.IO.File]::WriteAllText((Join-Path $rootDir "pins\index.html"), (Wrap-HtmlPage -title "十八品總覽 — 中道・中阿含經漢巴對讀" -description "《中阿含經》五誦十八品分類目錄。" -root "../" -activeNav "pins" -bodyContent $pinIndexBody), $utf8NoBom)

# =========================================================================
# 4. Build Parallels Master Table (parallels/index.html)
# =========================================================================
Write-Host "Generating parallels master table..." -ForegroundColor Cyan
$parRowsSb = [System.Text.StringBuilder]::new()
foreach ($s in $data.sutras) {
  $par = Render-ParallelChips $s $true
  $pText = ($s.parallels.pali | ForEach-Object { $_.label }) -join " "
  $cText = ($s.parallels.chinese | ForEach-Object { $_.label }) -join " "
  $searchKey = "$($s.id) 第$($s.num)經 $($s.title) $($s.pinName) $pText $cText"
  $vBadge = if ($vernacularMap.ContainsKey($s.id)) { '<span class="badge badge-vernacular">白話</span>' } else { '' }
  $paliCell = if ($par.paliHtml) { "<div class=`"par-links`">$($par.paliHtml)</div>" } else { "<span style=`"color:var(--ink-muted)`">—</span>" }
  $chiCell  = if ($par.chiHtml) { "<div class=`"par-links`">$($par.chiHtml)</div>" } else { "<span style=`"color:var(--ink-muted)`">—</span>" }

  [void]$parRowsSb.AppendLine(@"
<tr data-search="$(Html-Esc $searchKey)">
  <td class="mono" style="white-space:nowrap;"><a href="../sutras/$($s.id).html"><strong>$($s.id)</strong></a></td>
  <td><a href="../sutras/$($s.id).html">$(Html-Esc $s.title)</a> $vBadge<div style="font-size:0.78rem;color:var(--ink-muted);">卷$($s.juan)・$(Html-Esc $s.pinName)</div></td>
  <td>$paliCell</td>
  <td>$chiCell</td>
  <td style="white-space:nowrap;"><a class="par-chip chinese" href="$($s.zhuangUrl)" target="_blank" rel="noopener">莊春江 ↗</a></td>
</tr>
"@)
}

$parallelsBody = @"
<nav class="breadcrumb"><a href="../index.html">首頁</a> › <span>南北傳交叉對照總表</span></nav>
<header class="page-header">
  <div class="page-eyebrow">漢巴交叉對讀索引（SuttaCentral × 莊春江工作站）</div>
  <h1>《中阿含經》南北傳平行經對照總表</h1>
  <div class="page-meta">收錄全部 222 經之南傳巴利對應（《中部》MN、《長部》DN、《相應部》SN、《增支部》AN）與漢傳平行經對照。</div>
</header>
<div class="filter-bar">
  <input type="search" id="parallels-filter-input" class="filter-input" placeholder="即時篩選經名、MA 號（如 MA098）、或巴利經號（如 MN10、MN 63、AN 7）…" />
  <span id="parallels-count" class="badge">顯示 222 / 222 經</span>
</div>
<div class="table-wrap">
  <table class="data-table">
    <thead>
      <tr>
        <th>編號</th>
        <th>中阿含經名 / 卷品</th>
        <th>南傳巴利對應（SuttaCentral / 莊春江）</th>
        <th>漢傳平行經</th>
        <th>莊春江譯本</th>
      </tr>
    </thead>
    <tbody id="parallels-tbody">
      $($parRowsSb.ToString())
    </tbody>
  </table>
</div>
"@
[System.IO.File]::WriteAllText((Join-Path $rootDir "parallels\index.html"), (Wrap-HtmlPage -title "南北傳對照總表 — 中道・中阿含經漢巴對讀" -description "《中阿含經》222 經對應南傳巴利經與漢傳平行經完整索引。" -root "../" -activeNav "parallels" -bodyContent $parallelsBody), $utf8NoBom)

# =========================================================================
# 5. Build Glossary Page (glossary/index.html)
# =========================================================================
Write-Host "Generating glossary page..." -ForegroundColor Cyan
$catPillsSb = [System.Text.StringBuilder]::new()
$glossSectionsSb = [System.Text.StringBuilder]::new()

foreach ($cat in $glossary.categories) {
  $catId = "cat-" + ($glossary.categories.IndexOf($cat) + 1)
  [void]$catPillsSb.AppendLine("<a class=`"pill-btn`" href=`"#$catId`">$(Html-Esc $cat)</a>")

  $catTerms = $glossary.terms | Where-Object { $_.category -eq $cat }
  [void]$glossSectionsSb.AppendLine("<section id=`"$catId`" class=`"section-block`"><h2 style=`"font-size:1.28rem;border-left:4px solid var(--accent);padding-left:0.65rem;margin-bottom:0.9rem;`">$(Html-Esc $cat)</h2>")
  foreach ($t in $catTerms) {
    $refLinks = ($t.refs | ForEach-Object { "<a class=`"badge`" href=`"../sutras/$_.html`">$_</a>" }) -join " "
    [void]$glossSectionsSb.AppendLine(@"
<article class="glossary-card" id="$(Html-Esc $t.term)">
  <div class="glossary-card-head">
    <h3>$(Html-Esc $t.term)</h3>
    <span class="glossary-pali">$(Html-Esc $t.pali)</span>
  </div>
  <p class="glossary-short">$(Html-Esc $t.short)</p>
  <p class="glossary-detail">$(Html-Esc $t.detail)</p>
  <div style="display:flex;flex-wrap:wrap;gap:0.35rem;align-items:center;"><span style="font-size:0.78rem;color:var(--ink-muted);font-family:var(--font-sans);">相關經文：</span>$refLinks</div>
</article>
"@)
  }
  [void]$glossSectionsSb.AppendLine("</section>")
}

$glossaryBody = @"
<nav class="breadcrumb"><a href="../index.html">首頁</a> › <span>中阿含經詞彙表</span></nav>
<header class="page-header">
  <div class="page-eyebrow">《中阿含經》核心名相與古譯術語解析</div>
  <h1>佛學詞彙表（共 $($glossary.terms.Count) 條）</h1>
  <div class="page-meta">特別標註瞿曇僧伽提婆古譯與巴利／通行漢譯對照（如「五盛陰＝五取蘊」「覺＝受」「更樂＝觸」「梵志＝婆羅門」）。</div>
</header>
<div class="filter-bar">
  <input type="search" id="glossary-filter-input" class="filter-input" placeholder="搜尋詞彙、巴利文或說明…" />
</div>
<div class="filter-bar">$($catPillsSb.ToString())</div>
$($glossSectionsSb.ToString())
"@
[System.IO.File]::WriteAllText((Join-Path $rootDir "glossary\index.html"), (Wrap-HtmlPage -title "詞彙表 — 中道・中阿含經漢巴對讀" -description "《中阿含經》核心名相與古譯術語詞彙表。" -root "../" -activeNav "glossary" -bodyContent $glossaryBody), $utf8NoBom)

# =========================================================================
# 6. Build Intro, Guide, About Pages
# =========================================================================
$introBody = @"
<nav class="breadcrumb"><a href="../index.html">首頁</a> › <span>導讀</span></nav>
<article class="prose">
  <header class="page-header">
    <div class="page-eyebrow">《中阿含經》入門指南</div>
    <h1>為什麼要讀《中阿含經》？</h1>
  </header>
  <h2>一、早期佛教的中篇思想總集</h2>
  <p>《中阿含經》（Madhyama-āgama）是漢譯四阿含之一，於東晉隆安元年（西元 397 年）由罽賓三藏<strong>瞿曇僧伽提婆</strong>（Gautama Saṅghadeva）在建康東亭寺主譯，一般認為屬於說一切有部（Sarvāstivāda）的誦本。全經共 <strong>60 卷、五誦 18 品、222 經</strong>，收錄篇幅適中卻義理極為完整的經典——既不像《長阿含》偏重破邪與歷史大敘事，也不像《雜阿含》採短篇格言體，而是深入剖析<strong>四聖諦、緣起、四念處、禪定次第、業報法則與聖者修證故事</strong>。</p>
  <h2>二、與南傳巴利聖典的交叉對讀</h2>
  <p>在南傳上座部巴利三藏中，與《中阿含經》最直接對應的是《中部》（Majjhima Nikāya，簡稱 <strong>MN</strong>，共 152 經）；此外《中阿含》也收錄了不少在巴利藏中編入《增支部》（AN）、《長部》（DN）與《相應部》（SN）的經典（例如第一品〈七法品〉大多對應巴利《增支部》七集）。</p>
  <p>透過本站每經頁面的「南北傳交叉對照」卡片與全站<a href="../parallels/index.html">南北傳對照總表</a>，讀者可以一鍵前往<strong>莊春江工作站</strong>閱讀流暢的巴利漢譯與《中阿含》逐經白話對讀，或前往 <strong>SuttaCentral</strong> 查閱巴利原文與多國譯本，體驗早期佛教跨部派對讀的樂趣。</p>
  <h2>三、閱讀《中阿含》的古譯小貼士</h2>
  <p>東晉瞿曇僧伽提婆所譯《中阿含經》用詞古雅謹嚴，許多名相與後世玄奘或《雜阿含經》通行譯語不同；閱讀原文時可先掌握以下四大類常見對照：</p>
  <div class="table-wrap" style="margin:0.85rem 0 1.1rem;">
    <table class="data-table">
      <thead>
        <tr>
          <th style="width:7.5rem;">類別</th>
          <th style="width:11rem;">《中阿含》古譯</th>
          <th>通行譯語 / 現代白話意涵</th>
        </tr>
      </thead>
      <tbody>
        <tr>
          <td rowspan="4"><strong>身心與五蘊</strong></td>
          <td><strong>五盛陰</strong></td>
          <td>即「五取蘊」（色、受、想、行、識五蘊之苦聚）。</td>
        </tr>
        <tr>
          <td><strong>覺</strong></td>
          <td>在「色覺想行識」與「四念處」中指<strong>「受（感受）」</strong>；而在初禪「有覺有觀」中則指<strong>「尋」</strong>，勿與覺悟混淆。</td>
        </tr>
        <tr>
          <td><strong>更樂</strong></td>
          <td>即「觸」（根、塵、識三者和合，如「苦更樂」「樂更樂」）。</td>
        </tr>
        <tr>
          <td><strong>神 / 命</strong></td>
          <td>外道執著的永恆靈魂主宰（如〈漏盡經〉「真有神」、〈箭喻經〉「命即是身」）。</td>
        </tr>
        <tr>
          <td rowspan="4"><strong>教理與道品</strong></td>
          <td><strong>苦、習、滅、道</strong></td>
          <td>即四聖諦（以「習」譯「集」）。</td>
        </tr>
        <tr>
          <td><strong>正志</strong></td>
          <td>八正道第二支「正思惟」（而〈漏盡經〉所說「正思惟」多指「如理作意」）。</td>
        </tr>
        <tr>
          <td><strong>法次法向</strong></td>
          <td>依循法義次第修行、隨順於法而實踐（「隨法行」）。</td>
        </tr>
        <tr>
          <td><strong>婬、怒、癡</strong></td>
          <td>即「貪、瞋、癡」三毒根本煩惱。</td>
        </tr>
        <tr>
          <td rowspan="6"><strong>禪修與煩惱</strong></td>
          <td><strong>增上心</strong></td>
          <td>指禪定修持，如〈城喻經〉稱四禪為「四增上心」。</td>
        </tr>
        <tr>
          <td><strong>覺、觀</strong></td>
          <td>即初禪中的「尋、伺」（粗細思惟作用），入二禪則「覺觀已息」。</td>
        </tr>
        <tr>
          <td><strong>息</strong></td>
          <td>七覺支中的「輕安覺支」（身心粗重止息後的輕快安穩）。</td>
        </tr>
        <tr>
          <td><strong>調悔</strong></td>
          <td>五蓋中的「掉舉與惡作（躁動與追悔）」。</td>
        </tr>
        <tr>
          <td><strong>四梵室</strong></td>
          <td>即「四梵住／四無量心」（慈、悲、喜、捨）。</td>
        </tr>
        <tr>
          <td><strong>燕坐 / 宴坐</strong></td>
          <td>獨處寂靜安穩地盤坐禪修。</td>
        </tr>
        <tr>
          <td rowspan="4"><strong>稱謂與地名</strong></td>
          <td><strong>梵志 / 阿羅訶</strong></td>
          <td>分別對應「婆羅門」與「阿羅漢」（佛亦自稱無所著）。</td>
        </tr>
        <tr>
          <td><strong>舍梨子 / 羅云</strong></td>
          <td>分別為尊者「舍利弗」與「羅睺羅」的早期音譯。</td>
        </tr>
        <tr>
          <td><strong>剎利 / 工師</strong></td>
          <td>古印度四姓中的「剎帝利（王族武士）」與「首陀羅（工匠勞役）」。</td>
        </tr>
        <tr>
          <td><strong>勝林給孤獨園</strong></td>
          <td>即「祇樹給孤獨園」（童子勝＝祇陀太子；勝林＝祇陀林）。</td>
        </tr>
      </tbody>
    </table>
  </div>
  <p>更多完整解析請查閱本站 <a href="../glossary/index.html">佛學詞彙表（目前收錄 $($glossary.terms.Count) 條）</a>，閱讀經文時亦可直接點擊虛線底線詞彙原地查看釋義。</p>
  <p>本站目前已累計完成 <strong>$($vernacularMap.Count) / $($data.sutras.Count) 經</strong>白話對照（並持續每日擴充），建議新手可從 <a href="../sutras/MA001.html">第 1 經〈善法經〉</a>、<a href="../sutras/MA009.html">第 9 經〈七車經〉</a>、<a href="../sutras/MA011.html">第 11 經〈鹽喻經〉</a>、<a href="../sutras/MA098.html">第 98 經〈念處經〉</a>、<a href="../sutras/MA204.html">第 204 經〈羅摩經〉</a> 或 <a href="../sutras/MA221.html">第 221 經〈箭喻經〉</a> 開始讀起。</p>
</article>
"@
[System.IO.File]::WriteAllText((Join-Path $rootDir "intro\index.html"), (Wrap-HtmlPage -title "導讀 — 中道・中阿含經漢巴對讀" -description "《中阿含經》導讀、譯者源流與南北傳對讀入門。" -root "../" -activeNav "intro" -bodyContent $introBody), $utf8NoBom)

$guideBody = @"
<nav class="breadcrumb"><a href="../index.html">首頁</a> › <span>使用說明</span></nav>
<article class="prose">
  <header class="page-header">
    <div class="page-eyebrow">閱讀器功能說明</div>
    <h1>網站功能與操作指南</h1>
  </header>
  <h2>雙欄對照與行動裝置閱讀</h2>
  <ul>
    <li><strong>左右對照 / 上下排版</strong>：寬螢幕桌機（1100px 以上）預設左欄顯示 CBETA 原文、右欄顯示白話對照，可於工具列隨時切換為上下排版並再次切回。</li>
    <li><strong>詞彙原地釋義</strong>：經文與白話內文出現虛線底線的名相（如「<span class="gloss-term">四念處</span>」、「<span class="gloss-term">五盛陰</span>」）時，點擊即可原地彈出釋義小窗，不必離開閱讀頁。</li>
  </ul>
  <h2>智慧搜尋與全能檢索</h2>
  <ul>
    <li><strong>全能檢索（快捷鍵 <span class="mono">/</span>）</strong>：同時支援輸入經號（如 <span class="mono">98</span>、<span class="mono">MA221</span>）、巴利對應經號（如 <span class="mono">MN10</span>、<span class="mono">AN 7.68</span>），以及經名、原文或白話關鍵字（如「四念處」「毒箭」）。</li>
  </ul>
  <h2>朗讀、收藏與閱讀進度</h2>
  <ul>
    <li><strong>語音朗讀（TTS）</strong>：點擊「🔊 朗讀本經」將依序朗讀原文與白話並自動高亮捲動段落，支援慢／中／快三段語速與浮動暫停列。</li>
    <li><strong>零帳號個人化</strong>：您的收藏經文、上次閱讀進度（含捲動百分比）、字體大小與深淺色主題皆僅儲存於本機瀏覽器 <span class="mono">localStorage</span>，不經由任何伺服器收集。</li>
  </ul>
  <h2>鍵盤快捷鍵</h2>
  <ul>
    <li><span class="mono">/</span> ：開啟全站檢索視窗</li>
    <li><span class="mono">←</span> / <span class="mono">→</span> ：在單經閱讀頁切換上一經 / 下一經</li>
    <li><span class="mono">Esc</span> ：關閉搜尋框、詞彙彈窗或停止語音朗讀</li>
  </ul>
</article>
"@
[System.IO.File]::WriteAllText((Join-Path $rootDir "guide\index.html"), (Wrap-HtmlPage -title "使用說明 — 中道・中阿含經漢巴對讀" -description "中道・中阿含經漢巴對讀網站功能與快捷鍵說明。" -root "../" -activeNav "guide" -bodyContent $guideBody), $utf8NoBom)

$aboutBody = @"
<nav class="breadcrumb"><a href="../index.html">首頁</a> › <span>關於本站</span></nav>
<article class="prose">
  <header class="page-header">
    <div class="page-eyebrow">資料來源、授權聲明與擴充說明</div>
    <h1>關於「中道・中阿含經漢巴對讀」</h1>
  </header>
  <h2>建站緣起與架構</h2>
  <p>本站設計靈感致敬公益網站「<a href="https://samyukta-agama.org/" target="_blank" rel="noopener">如是．白話讀雜阿含經</a>」，希望為同樣極為珍貴的《中阿含經》提供清爽、護眼、零廣告且支援<strong>南北傳交叉對讀</strong>的現代靜態閱讀體驗。</p>
  <h2>資料來源與授權（感恩致謝）</h2>
  <ul>
    <li><strong>經文原文</strong>：取自 <a href="https://github.com/cbeta-org/xml-p5" target="_blank" rel="noopener">CBETA 中華電子佛典協會 XML P5</a>（<span class="mono">T01n0026</span>），含完整缺字還原與標點符號，依 <span class="mono">CC BY-NC-SA 3.0 TW</span> 授權條款使用。</li>
    <li><strong>南北傳平行對照</strong>：取自 <a href="https://github.com/suttacentral/sc-data" target="_blank" rel="noopener">SuttaCentral</a> 開源平行資料集（<span class="mono">CC0</span> 公眾領域），共標註 197 經巴利對應與 111 經漢傳平行經。</li>
    <li><strong>跨譯本外部對讀</strong>：每經皆提供直連 <a href="https://agama.buddhason.org/" target="_blank" rel="noopener">莊春江工作站</a>（臺灣法鼓山與阿含研究者極推崇之白話與巴漢對讀寶庫）與 <a href="https://cbetaonline.dila.edu.tw/" target="_blank" rel="noopener">CBETA Online</a> 之快速連結，敬謝莊春江老師與 CBETA 團隊長年公益奉獻。</li>
  </ul>
  <h2>AI 白話對照聲明與更新進度</h2>
  <p>本站收錄之白話對照由 AI 輔助逐段對譯，並經詞彙校對與標註；所有白話僅作初學輔助之用，凡涉深層教義或文字義理，請務必回歸原典、巴利對照及善知識開示。</p>
  <p>本站為純靜態公益閱讀網站，無廣告、無追蹤 Cookie，全帙 $($data.sutras.Count) 經之白話對照與名相詞彙正持續逐經增補校訂中。</p>
</article>
"@
[System.IO.File]::WriteAllText((Join-Path $rootDir "about\index.html"), (Wrap-HtmlPage -title "關於與授權 — 中道・中阿含經漢巴對讀" -description "CBETA 授權聲明、SuttaCentral 與莊春江工作站致謝。" -root "../" -activeNav "about" -bodyContent $aboutBody), $utf8NoBom)

# =========================================================================
# 7. Build Homepage (index.html)
# =========================================================================
Write-Host "Generating index.html..." -ForegroundColor Cyan

# Featured 12 vernacular sutras cards
$featuredSb = [System.Text.StringBuilder]::new()
$featuredOrder = @("MA001","MA002","MA003","MA004","MA005","MA010","MA028","MA030","MA098","MA102","MA204","MA221")
foreach ($fid in $featuredOrder) {
  $fs = $data.sutras | Where-Object { $_.id -eq $fid }
  if (-not $fs) { continue }
  $fv = $vernacularMap[$fid]
  $paliTag = if ($fs.parallels.pali.Count -gt 0) { "<span class=`"badge badge-pali`">$($fs.parallels.pali[0].label)</span>" } else { "" }
  $sumTxt = if ($fv -and $fv.summary) {
    if ($fv.summary.Length -gt 68) { $fv.summary.Substring(0, 68) + "⋯" } else { $fv.summary }
  } else { $fs.incipit }

  [void]$featuredSb.AppendLine(@"
<a class="sutra-mini-card" href="sutras/$($fs.id).html">
  <div>
    <div class="sutra-mini-top">
      <span class="mono" style="color:var(--accent);font-weight:700;">$($fs.id) ・ 卷$($fs.juan)</span>
      $paliTag
    </div>
    <h3>第 $($fs.num) 經《$(Html-Esc $fs.title)》</h3>
  </div>
  <p>$(Html-Esc $sumTxt)</p>
</a>
"@)
}

# Compact 60-volume grid on homepage
$homeVolSb = [System.Text.StringBuilder]::new()
for ($v = 1; $v -le 60; $v++) {
  $vList = $byVolume[$v]
  $vPad = "{0:D2}" -f $v
  [void]$homeVolSb.AppendLine("<a class=`"vol-card`" href=`"volumes/volume-$vPad.html`"><span class=`"vol-num`">$vPad</span><span class=`"vol-name`">卷第 $v</span><span class=`"vol-meta`">$($vList.Count) 經</span></a>")
}

# Compact 18-pin grid on homepage
$homePinSb = [System.Text.StringBuilder]::new()
foreach ($pin in $data.pins) {
  $pList = $byPin[$pin.index]
  [void]$homePinSb.AppendLine("<a class=`"vol-card`" href=`"pins/$($pin.id).html`"><span class=`"vol-num`">第 $($pin.index) 品</span><span class=`"vol-name`">$(Html-Esc $pin.name)</span><span class=`"vol-meta`">$($pList.Count) 經</span></a>")
}

$paliTotal = @($data.sutras | Where-Object { $_.parallels.pali.Count -gt 0 }).Count
$isAllDone = ($vernacularMap.Count -ge $data.sutras.Count)
$vernPillText = if ($isAllDone) {
  "✨ 全帙 $($data.sutras.Count) 經白話對照已完成"
} else {
  "✨ $($vernacularMap.Count) / $($data.sutras.Count) 經已完成白話對照"
}
$featuredTitle = if ($isAllDone) {
  "入門推薦經典（全帙 $($data.sutras.Count) 經白話已全數完成）"
} else {
  "入門推薦經典（白話進度 $($vernacularMap.Count) / $($data.sutras.Count) 經）"
}

$homeBody = @"
<section class="hero">
  <div class="hero-eyebrow">Madhyama Āgama ・ 東晉 瞿曇僧伽提婆 譯</div>
  <h1>中道 — 《中阿含經》漢巴對讀</h1>
  <p class="hero-subtitle">全帙 60 卷、五誦 18 品、222 經完整呈現。結合 CBETA 精校原典、白話對照，以及南傳巴利《中部／增支部》與莊春江工作站交叉對讀。</p>
  <div class="hero-stats">
    <a class="stat-pill" href="volumes/index.html">📜 CBETA <span class="mono">T01n0026</span> 全 $($data.sutras.Count) 經</a>
    <a class="stat-pill" href="#featured-vernacular">$vernPillText</a>
    <a class="stat-pill" href="parallels/index.html">🌏 $paliTotal 經南北傳巴利平行索引</a>
    <a class="stat-pill" href="glossary/index.html">📖 $($glossary.terms.Count) 條名相詞彙原地釋義</a>
  </div>
</section>

<section class="section-block">
  <div id="daily-sutra-card" class="card daily-card">
    <div>
      <span class="daily-badge">今日的一經</span>
      <h3 class="daily-title">正在載入今日精選經文⋯</h3>
      <p class="daily-incipit">全站每日同步輪換一經，陪您每天讀一點早期佛典。</p>
    </div>
    <div><a class="btn btn-primary" href="sutras/MA001.html">從第一經開始 →</a></div>
  </div>
</section>

<section id="home-personal" class="section-block" hidden></section>

<section class="section-block">
  <div class="section-head">
    <h2>開始閱讀</h2>
    <a class="section-link" href="parallels/index.html">查看南北傳對照總表 →</a>
  </div>
  <div class="grid-3">
    <div class="card action-card">
      <h3>從第一經開始</h3>
      <p>從卷第一〈善法經〉循序閱讀，第一卷全卷五經皆附完整白話對照。</p>
      <a class="btn btn-primary" href="sutras/MA001.html">讀《善法經》→</a>
    </div>
    <div class="card action-card">
      <h3>隨機抽一經</h3>
      <p>不知道從哪一篇讀起？隨緣抽取二百二十二經之一展開對讀。</p>
      <button type="button" class="btn" data-random-sutra>🎲 隨機抽一經</button>
    </div>
    <div class="card action-card">
      <h3>跳到指定經</h3>
      <p>輸入大正藏《中阿含經》經號（1–222），直接前往該經閱讀頁。</p>
      <form id="jump-sutra-form" class="jump-form">
        <input type="number" id="jump-sutra-num" min="1" max="222" placeholder="1–222" aria-label="輸入經號 1 到 222" />
        <button type="submit" class="btn btn-primary">前往</button>
      </form>
    </div>
  </div>
</section>

<section id="featured-vernacular" class="section-block">
  <div class="section-head">
    <h2>$featuredTitle</h2>
    <a class="section-link" href="intro/index.html">先讀《中阿含經》導讀 →</a>
  </div>
  <div class="featured-grid">
    $($featuredSb.ToString())
  </div>
</section>

<section class="section-block">
  <div class="section-head">
    <h2>依「五誦十八品」瀏覽</h2>
    <a class="section-link" href="pins/index.html">展開十八品總覽 →</a>
  </div>
  <div class="vol-grid" style="grid-template-columns:repeat(auto-fill,minmax(175px,1fr));">
    $($homePinSb.ToString())
  </div>
</section>

<section class="section-block">
  <div class="section-head">
    <h2>依「六十卷」逐卷瀏覽</h2>
    <a class="section-link" href="volumes/index.html">展開六十卷總覽 →</a>
  </div>
  <div class="vol-grid">
    $($homeVolSb.ToString())
  </div>
</section>
"@

[System.IO.File]::WriteAllText((Join-Path $rootDir "index.html"), (Wrap-HtmlPage -title "中道・中阿含經漢巴對讀 — 六十卷二百二十二經" -description "《中阿含經》全帙 60 卷、18 品、222 經：CBETA 原文、白話對照、詞彙原地釋義與莊春江工作站／SuttaCentral 南北傳交叉對讀。" -root "./" -activeNav "home" -bodyContent $homeBody), $utf8NoBom)

# =========================================================================
# 8. Build sitemap.xml
# =========================================================================
$smSb = [System.Text.StringBuilder]::new()
[void]$smSb.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
[void]$smSb.AppendLine('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">')
foreach ($u in $sitemapUrls) {
  [void]$smSb.AppendLine("  <url><loc>https://example.org/$u</loc></url>")
}
[void]$smSb.AppendLine('</urlset>')
[System.IO.File]::WriteAllText((Join-Path $rootDir "sitemap.xml"), $smSb.ToString(), $utf8NoBom)

Write-Host "Build completed successfully!" -ForegroundColor Green
Write-Host ("  HTML pages generated : {0}" -f $sitemapUrls.Count)
Write-Host ("  Vernacular sutras    : {0}" -f $vernacularMap.Count)
Write-Host ("  Glossary terms       : {0}" -f $glossary.terms.Count)
