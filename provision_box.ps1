param(
    [string]$BoxIp = "",
    [switch]$IncludeOptional
)

$ErrorActionPreference = "Stop"

if ($BoxIp -ne "") {
    Write-Host "Connecting to Tanix W2 Pro at $($BoxIp):5555..." -ForegroundColor Cyan
    adb connect "$($BoxIp):5555"
}

Write-Host "Verifying ADB device connection..." -ForegroundColor Cyan
adb wait-for-device
adb root
Start-Sleep -Seconds 2

# 1. Install custom Gryffon TV boot animation
if (Test-Path ".\bootanimation.zip") {
    Write-Host "Installing bootanimation.zip..." -ForegroundColor Yellow
    adb push ".\bootanimation.zip" /sdcard/bootanimation.zip
    adb shell "su -c 'mount -o rw,remount /system 2>/dev/null || mount -o rw,remount /product 2>/dev/null; cp /sdcard/bootanimation.zip /system/media/bootanimation.zip && chmod 644 /system/media/bootanimation.zip && rm /sdcard/bootanimation.zip'"
}

# 2. Install Gryffon TV Launcher v1.1.0 with all runtime permissions granted (-g)
Write-Host "Installing GryffonTV-Launcher.apk..." -ForegroundColor Yellow
adb install -r -g ".\GryffonTV-Launcher.apk"

# 3. Install all 12 Core Apps (v1.1.0)
$CoreApks = @(
    "GryffonSports.apk",
    "YouTube.apk",
    "Chrome.apk",
    "Firefox.apk",
    "ClipBox.apk",
    "FalconCast.apk",
    "Spotify.apk",
    "TVBro.apk",
    "NordVPN.apk",
    "Downloader.apk",
    "VLC.apk",
    "NextPlayer.apk"
)

foreach ($apk in $CoreApks) {
    if (Test-Path ".\$apk") {
        Write-Host "Installing $apk..." -ForegroundColor Green
        adb install -r -g ".\$apk"
    } else {
        Write-Warning "Missing $apk in staging folder — skipped."
    }
}

# Optional: Install opt-in sideload apps only if -IncludeOptional is explicitly passed
if ($IncludeOptional) {
    $OptionalApks = @("AK47Sports.apk")
    foreach ($apk in $OptionalApks) {
        if (Test-Path ".\$apk") {
            Write-Host "Installing optional app $apk..." -ForegroundColor Magenta
            adb install -r -g ".\$apk"
        }
    }
}

# 4. Grant background/overlay/unknown-sources permissions and lock default Home Launcher
Write-Host "Locking Gryffon TV as default system launcher..." -ForegroundColor Cyan
adb shell "cmd package set-home-activity com.gryffontv.launcher/.MainActivity"
adb shell "appops set com.gryffontv.launcher REQUEST_INSTALL_PACKAGES allow"
adb shell "appops set com.gryffontv.launcher SYSTEM_ALERT_WINDOW allow"

Write-Host "Provisioning complete! Rebooting box into Gryffon TV First-Boot Setup..." -ForegroundColor Green
adb reboot