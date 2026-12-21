# Jalankan SEKALI dari folder app_pelanggan:
#   cd "D:\JASA SURUH NAGI\app_pelanggan"
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1
#
# Membuat folder android/ dll (tanpa menimpa lib/), memasang paket,
# dan menambahkan izin internet + lokasi ke AndroidManifest.xml.

$ErrorActionPreference = "Stop"

Write-Host "1/4 Membuat kerangka Flutter (Android)..."
flutter create --org id.jasasuruhnagi --project-name app_pelanggan --platforms android .

# Test bawaan template merujuk MyApp yang tidak ada
if (Test-Path "test\widget_test.dart") { Remove-Item "test\widget_test.dart" }

Write-Host "2/4 Memasang paket..."
flutter pub add supabase_flutter google_sign_in flutter_map latlong2 geolocator url_launcher

Write-Host "3/4 Menambahkan izin ke AndroidManifest.xml..."
$manifest = "android\app\src\main\AndroidManifest.xml"
$isi = Get-Content $manifest -Raw
if ($isi -notmatch "ACCESS_FINE_LOCATION") {
  $izin = @"
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
    <queries>
        <intent>
            <action android:name="android.intent.action.VIEW"/>
            <data android:scheme="https"/>
        </intent>
    </queries>
    <application
"@
  $isi = $isi -replace "    <application", $izin
  $isi = $isi -replace 'android:label="app_pelanggan"', 'android:label="Jasa Suruh Nagi"'
  # Tulis UTF-8 tanpa BOM (Set-Content -Encoding UTF8 menambah BOM di PowerShell 5)
  [System.IO.File]::WriteAllText((Resolve-Path $manifest), $isi, (New-Object System.Text.UTF8Encoding $false))
}

Write-Host "4/4 Menyiapkan config.json..."
if (-not (Test-Path "config.json")) { Copy-Item "config.example.json" "config.json" }

Write-Host ""
Write-Host "Selesai. Isi config.json, lalu jalankan:"
Write-Host "  flutter run --dart-define-from-file=config.json"
