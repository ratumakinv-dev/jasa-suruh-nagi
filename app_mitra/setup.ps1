# Jalankan SEKALI dari folder app_mitra:
#   cd "D:\JASA SURUH NAGI\app_mitra"
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1

$ErrorActionPreference = "Stop"
$utf8 = New-Object System.Text.UTF8Encoding $false

Write-Host "1/5 Membuat kerangka Flutter (Android)..."
flutter create --org id.jasasuruhnagi --project-name app_mitra --platforms android .
if (Test-Path "test\widget_test.dart") { Remove-Item "test\widget_test.dart" }

Write-Host "2/5 Memasang paket..."
flutter pub add supabase_flutter google_sign_in geolocator url_launcher audioplayers

Write-Host "3/5 Izin Android (internet, lokasi, layanan latar depan, notifikasi)..."
$manifest = "android\app\src\main\AndroidManifest.xml"
$isi = [System.IO.File]::ReadAllText((Resolve-Path $manifest))
if ($isi -notmatch "ACCESS_FINE_LOCATION") {
  $izin = @"
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
    <uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <queries>
        <intent>
            <action android:name="android.intent.action.VIEW"/>
            <data android:scheme="https"/>
        </intent>
        <intent>
            <action android:name="android.intent.action.DIAL"/>
            <data android:scheme="tel"/>
        </intent>
    </queries>
    <application
"@
  $isi = $isi -replace "    <application", $izin
  $isi = $isi -replace 'android:label="app_mitra"', 'android:label="JSN Mitra"'
  [System.IO.File]::WriteAllText((Resolve-Path $manifest), $isi, $utf8)
}

Write-Host "4/5 Pengaturan Gradle untuk laptop RAM 8 GB + proyek di drive D..."
$gp = "android\gradle.properties"
$g = [System.IO.File]::ReadAllText((Resolve-Path $gp))
$g = $g -replace "org\.gradle\.jvmargs=.*", "org.gradle.jvmargs=-Xmx2g -XX:MaxMetaspaceSize=512m -XX:ReservedCodeCacheSize=256m -XX:+HeapDumpOnOutOfMemoryError -Dfile.encoding=UTF-8"
if ($g -notmatch "kotlin.incremental") {
  $g = $g + "`r`nkotlin.daemon.jvmargs=-Xmx1g`r`nkotlin.incremental=false`r`norg.gradle.workers.max=4`r`norg.gradle.parallel=false`r`n"
}
[System.IO.File]::WriteAllText((Resolve-Path $gp), $g, $utf8)

Write-Host "5/5 config.json..."
if (-not (Test-Path "config.json")) {
  if (Test-Path "..\app_pelanggan\config.json") {
    Copy-Item "..\app_pelanggan\config.json" "config.json"
    Write-Host "   disalin dari app_pelanggan\config.json"
  } else {
    Copy-Item "config.example.json" "config.json"
    Write-Host "   isi config.json dulu"
  }
}

Write-Host ""
Write-Host "Selesai. Jalankan:"
Write-Host "  flutter run --dart-define-from-file=config.json"
