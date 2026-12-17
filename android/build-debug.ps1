param(
    [string]$Gradle = (Join-Path $PSScriptRoot 'gradlew.bat'),
    [switch]$PrebuiltWhisper
)

$ErrorActionPreference = 'Stop'
$workspace = Split-Path $PSScriptRoot -Parent
$reader = Join-Path $workspace 'reader'
$apk = Join-Path $workspace 'build/Alessandria-debug.apk'
if (!$env:FLUTTER_ROOT) { $env:FLUTTER_ROOT = Split-Path (Split-Path (Get-Command flutter.bat).Source -Parent) -Parent }
Push-Location $workspace
try {
    & (Join-Path $env:FLUTTER_ROOT 'bin/flutter.bat') pub get
    if ($LASTEXITCODE) { throw 'Flutter dependency resolution failed.' }
} finally { Pop-Location }

& (Join-Path $PSScriptRoot 'prepare-whisper.ps1')

& npm.cmd --prefix $reader run build
if ($LASTEXITCODE -ne 0) { throw 'Reader build failed.' }

$arguments = @('-p', $PSScriptRoot, 'assembleDebug', '-Ptarget-platform=android-arm64,android-x64')
if ($env:ANDROID_HOME -and (Test-Path "$env:ANDROID_HOME/ndk/28.2.13676358")) {
    $arguments += @("-Pflutter.androidSdkRoot=$env:ANDROID_HOME", '-Pflutter.installedNdkVersions=28.2.13676358')
}
if ($PrebuiltWhisper) {
    $arguments += '-PprebuiltWhisper'
    if (Test-Path "$env:ANDROID_HOME/ndk/28.2.13676358/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-strip") {
        $arguments += '-PwslStrip'
    }
}
& $Gradle @arguments
if ($LASTEXITCODE -ne 0) { throw 'Android build failed.' }

New-Item -ItemType Directory -Force (Split-Path $apk -Parent) | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'app/build/outputs/apk/debug/app-debug.apk') -Destination $apk -Force
Write-Output $apk

