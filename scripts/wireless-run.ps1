# Auto-connects your wirelessly paired Android phone (or launches QR pairing if needed)
# and immediately runs the CareSaath Flutter app on it.

$ErrorActionPreference = "Stop"

function Get-WirelessTarget {
  $lines = adb mdns services 2>$null
  foreach ($line in $lines) {
    if ($line -match "_adb-tls-connect\._tcp\s+([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:[0-9]+)") {
      return $Matches[1]
    }
  }
  return $null
}

$target = Get-WirelessTarget

if (-not $target) {
  Write-Host "No wireless Android device found. Launching QR pairing..." -ForegroundColor Yellow
  npx adb-qr
  Start-Sleep -Seconds 2
  $target = Get-WirelessTarget
}

if (-not $target) {
  Write-Host "Still no device found. Make sure Wireless debugging is ON and phone is on the same Wi-Fi." -ForegroundColor Red
  exit 1
}

Write-Host "Connecting to $target ..." -ForegroundColor Cyan
adb connect $target | Out-Null

Write-Host "Launching CareSaath Flutter app on $target ..." -ForegroundColor Green
flutter run -d $target --dart-define-from-file=config/env.json
