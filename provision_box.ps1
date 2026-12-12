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

# Attempt adb root safely without halting on userdebug/production SlimBOXtv builds
$prevErrorAction = $ErrorActionPreference
$ErrorActionPreference = "Continue"
try {
    $rootOutput = adb root 2>&1
    if ($LASTEXITCODE -eq 0 -and $rootOutput -notmatch "cannot run as root") {
        Write-Host "ADB root session active." -ForegroundColor DarkGreen
        Start-Sleep -Seconds 2
    } else {
        Write-Host "ADB daemon running unprivileged ($rootOutput) — continuing via su..." -ForegroundColor DarkYellow
    }
} catch {
    Write-Host "ADB root skipped — continuing via su..." -ForegroundColor DarkYellow
} finally {
    $ErrorActionPreference = $prevErrorAction
}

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

# 5. Configure HDMI-CEC, Digital Audio Format, Display Sleep, & Media Permissions
Write-Host "Configuring HDMI-CEC, Audio Passthrough, and Media App Permissions..." -ForegroundColor Cyan

# Enable Android HDMI-CEC global controls (One-Touch Play, Auto-Wake, & System Audio Control)
adb shell "settings put global hdmi_control_enabled 1"
adb shell "settings put global hdmi_control_auto_wakeup_enabled 1"
adb shell "settings put global hdmi_control_auto_device_off_enabled 1"
adb shell "settings put global hdmi_system_audio_control_enabled 1"

# Set Digital Surround Sound / Audio Passthrough to Auto (matches TV/AVR EDID capabilities)
adb shell "settings put global encoded_surround_output 0"

# Prevent Android system sleep from interrupting Gryffon TV's custom screensaver
adb shell "settings put system screen_off_timeout 2147483647"
adb shell "settings put secure sleep_timeout -1"

# Grant external storage & media access to VLC, Next Player, ClipBox, and Downloader
$MediaPackages = @(
    "org.videolan.vlc",
    "dev.anilbeesetti.nextplayer",
    "org.clipbox.player",
    "com.esaba.downloader"
)

foreach ($pkg in $MediaPackages) {
    adb shell "appops set $pkg MANAGE_EXTERNAL_STORAGE allow 2>/dev/null || true"
    adb shell "pm grant $pkg android.permission.READ_EXTERNAL_STORAGE 2>/dev/null || true"
    adb shell "pm grant $pkg android.permission.WRITE_EXTERNAL_STORAGE 2>/dev/null || true"
    adb shell "pm grant $pkg android.permission.READ_MEDIA_VIDEO 2>/dev/null || true"
    adb shell "pm grant $pkg android.permission.READ_MEDIA_AUDIO 2>/dev/null || true"
}

Write-Host "Provisioning complete! Rebooting box into Gryffon TV First-Boot Setup..." -ForegroundColor Green
adb reboot