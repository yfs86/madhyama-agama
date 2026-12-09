param(
  [int]$Port = 8769,
  [switch]$OpenBrowser
)

$root = $PSScriptRoot
if ([string]::IsNullOrEmpty($root)) { $root = (Get-Location).Path }

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()

$url = "http://127.0.0.1:$Port/"
Write-Host "中道・中阿含經漢巴對讀 伺服器已啟動：$url" -ForegroundColor Green
Write-Host "按 Ctrl+C 或關閉此視窗即可停止伺服器。"

if ($OpenBrowser) {
  Start-Process $url
}

$mime = @{
  ".html"        = "text/html; charset=utf-8"
  ".css"         = "text/css; charset=utf-8"
  ".js"          = "application/javascript; charset=utf-8"
  ".json"        = "application/json; charset=utf-8"
  ".webmanifest" = "application/manifest+json; charset=utf-8"
  ".xml"         = "application/xml; charset=utf-8"
  ".png"         = "image/png"
  ".jpg"         = "image/jpeg"
  ".svg"         = "image/svg+xml"
  ".ico"         = "image/x-icon"
}

while ($listener.IsListening) {
  try {
    $ctx = $listener.GetContext()
    $ctx.Response.KeepAlive = $false
    $path = $ctx.Request.Url.AbsolutePath
    $rel = $path.TrimStart('/')
    if ([string]::IsNullOrEmpty($rel) -or $rel.EndsWith('/')) {
      $rel = $rel + "index.html"
    }
    $file = Join-Path $root ($rel -replace '/', '\')
    if (Test-Path $file -PathType Container) {
      $file = Join-Path $file "index.html"
    }
    if (Test-Path $file -PathType Leaf) {
      $ext = [System.IO.Path]::GetExtension($file).ToLower()
      $ctx.Response.ContentType = if ($mime.ContainsKey($ext)) { $mime[$ext] } else { "application/octet-stream" }
      $bytes = [System.IO.File]::ReadAllBytes($file)
      $ctx.Response.ContentLength64 = $bytes.Length
      $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    } else {
      $ctx.Response.StatusCode = 404
      $notFound = [System.Text.Encoding]::UTF8.GetBytes("404 Not Found: $path")
      $ctx.Response.ContentType = "text/plain; charset=utf-8"
      $ctx.Response.ContentLength64 = $notFound.Length
      $ctx.Response.OutputStream.Write($notFound, 0, $notFound.Length)
    }
    $ctx.Response.OutputStream.Close()
  } catch {
    try { $ctx.Response.OutputStream.Close() } catch {}
  }
}
