param(
    [string]$Gradle = 'gradle',
    [switch]$PrebuiltWhisper
)

$ErrorActionPreference = 'Stop'
$workspace = Split-Path $PSScriptRoot -Parent
$reader = Join-Path $workspace 'reader'
$apk = Join-Path $workspace 'build/Alessandria-debug.apk'

& (Join-Path $PSScriptRoot 'prepare-whisper.ps1')

& npm.cmd --prefix $reader run build
if ($LASTEXITCODE -ne 0) { throw 'Reader build failed.' }

$arguments = @('-p', $PSScriptRoot, 'assembleDebug')
if ($PrebuiltWhisper) { $arguments += '-PprebuiltWhisper' }
& $Gradle @arguments
if ($LASTEXITCODE -ne 0) { throw 'Android build failed.' }

Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'app/build/outputs/apk/debug/app-debug.apk') -Destination $apk -Force
Write-Output $apk

