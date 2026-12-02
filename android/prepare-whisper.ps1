$ErrorActionPreference = 'Stop'
$cache = Join-Path $PSScriptRoot '.whisper'
$assets = Join-Path $cache 'assets/whisper'
New-Item -ItemType Directory -Force $cache, $assets | Out-Null

function Receive-VerifiedFile([string]$url, [string]$path, [string]$sha256) {
    if ((Test-Path -LiteralPath $path) -and (Get-FileHash -LiteralPath $path).Hash -eq $sha256) { return }
    $temporary = "$path.download"
    & curl.exe --fail --silent --show-error --location --retry 2 --output $temporary $url
    if ($LASTEXITCODE -ne 0) { throw "Could not download $url" }
    if ((Get-FileHash -LiteralPath $temporary).Hash -ne $sha256) { throw "Checksum mismatch for $url" }
    Move-Item -LiteralPath $temporary -Destination $path -Force
}

$source = Join-Path $cache 'source.tar.gz'
Receive-VerifiedFile 'https://codeload.github.com/ggml-org/whisper.cpp/tar.gz/refs/tags/v1.8.3' $source `
    '870BA21409CDF66697DC4DB15EBDB13BC67037D76C7CC63756C81471D8F1731A'
$sourceTree = Join-Path $cache 'whisper.cpp-1.8.3'
if (-not (Test-Path -LiteralPath (Join-Path $sourceTree 'include/whisper.h'))) {
    & tar.exe -xf $source -C $cache
    if ($LASTEXITCODE -ne 0) { throw 'Could not extract whisper.cpp.' }
}

$name = 'ggml-tiny-q5_1.bin'
Receive-VerifiedFile 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny-q5_1.bin?download=true' `
    (Join-Path $assets $name) '818710568DA3CA15689E31A743197B520007872FF9576237BDA97BD1B469C3D7'
Copy-Item -LiteralPath (Join-Path $sourceTree 'LICENSE') -Destination (Join-Path $assets 'whisper-cpp-LICENSE.txt') -Force

$vulkanHeaders = Join-Path $cache 'vulkan-headers.tar.gz'
Receive-VerifiedFile 'https://codeload.github.com/KhronosGroup/Vulkan-Headers/tar.gz/refs/tags/v1.4.335' $vulkanHeaders `
    '8EE39BEE575BDCCC1ECACD0BDB26F181841DE35D7409A3ECA468C6B622DAA2F1'
if (-not (Test-Path -LiteralPath (Join-Path $cache 'Vulkan-Headers-1.4.335/include/vulkan/vulkan.hpp'))) {
    & tar.exe -xf $vulkanHeaders -C $cache
    if ($LASTEXITCODE -ne 0) { throw 'Could not extract Vulkan headers.' }
}

$vulkanSource = Join-Path $cache 'Vulkan-Headers-1.4.335'
$vulkanLicenses = Join-Path $assets 'vulkan-licenses'
New-Item -ItemType Directory -Force $vulkanLicenses | Out-Null
Copy-Item -LiteralPath (Join-Path $vulkanSource 'LICENSE.md') -Destination $vulkanLicenses -Force
Copy-Item -LiteralPath (Join-Path $vulkanSource 'LICENSES') -Destination $vulkanLicenses -Recurse -Force
