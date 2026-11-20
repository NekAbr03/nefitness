param(
  [int]$Port = 8080,
  [switch]$Split,
  [switch]$NoBuild
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not $NoBuild) {
  if ($Split) {
    Write-Host "Собираю release APK по ABI (arm64 будет заметно меньше)..."
    flutter build apk --release --split-per-abi
  } else {
    Write-Host "Собираю универсальный release APK..."
    flutter build apk --release
  }
}

$apk = if ($Split) {
  Join-Path $root "build\app\outputs\flutter-apk\app-arm64-v8a-release.apk"
} else {
  Join-Path $root "build\app\outputs\flutter-apk\app-release.apk"
}

if (-not (Test-Path $apk)) {
  throw "APK не найден: $apk. Соберите его без -NoBuild."
}

$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$target = Join-Path $dist "nefitness-latest.apk"
Copy-Item $apk $target -Force

$file = Get-Item $target
$hash = (Get-FileHash $target -Algorithm SHA256).Hash
$sizeMb = [math]::Round($file.Length / 1MB, 1)

Write-Host ""
Write-Host "APK:    $target"
Write-Host "Размер: $sizeMb МБ"
Write-Host "SHA256: $hash"
Write-Host ""

$addresses = @()
$addresses += Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
  Where-Object {
    $_.IPAddress -notlike "127.*" -and
    $_.IPAddress -notlike "169.254.*" -and
    $_.PrefixOrigin -ne "WellKnown"
  } |
  Select-Object -ExpandProperty IPAddress

$tailscale = $null
try {
  $tailscale = & tailscale ip -4 2>$null
} catch {
  $tailscale = $null
}
if ($tailscale) {
  $addresses = @($tailscale) + $addresses
}

$addresses = $addresses | Select-Object -Unique
Write-Host "Откройте на телефоне одну из ссылок:"
foreach ($ip in $addresses) {
  Write-Host "  http://${ip}:$Port/nefitness-latest.apk"
}
Write-Host ""
Write-Host "Сервер работает в отдельном окне. Закройте его, когда APK скачан."
Write-Host "Если Windows спросит про сеть — разрешите доступ для Python."

$python = Get-Command python -ErrorAction SilentlyContinue
if ($null -eq $python) {
  $python = Get-Command py -ErrorAction SilentlyContinue
}
if ($null -eq $python) {
  throw "Python не найден. Запустите любой файловый сервер в папке dist вручную."
}

Start-Process -FilePath $python.Source `
  -ArgumentList @("-m", "http.server", "$Port", "--bind", "0.0.0.0") `
  -WorkingDirectory $dist
