#!/usr/bin/env bash
set -euo pipefail
sdk="${1:-${ANDROID_HOME:-}}"
if [[ -z "$sdk" ]]; then
    echo "Pass the Android SDK path as it appears in WSL." >&2
    exit 1
fi
android="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cmake="$sdk/cmake/3.22.1/bin"
ndk="$sdk/ndk/28.2.13676358"
strip="$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-strip"
for abi in arm64-v8a x86_64; do
    vulkan=(-DGGML_VULKAN=OFF)
    if [[ "$abi" == arm64-v8a && "${ALESSANDRIA_VULKAN:-1}" == 1 ]]; then
        vulkan=(-DGGML_VULKAN=ON
            "-DVulkan_INCLUDE_DIR=$android/.whisper/Vulkan-Headers-1.4.335/include"
            "-DVulkan_GLSLC_EXECUTABLE=$ndk/shader-tools/linux-x86_64/glslc"
            "-DVulkan_LIBRARY=$ndk/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android/29/libvulkan.so")
    fi
    output="$android/.whisper/linux-$abi"
    "$cmake/cmake" -S "$android/app/src/main/cpp" -B "$output" -G Ninja \
        -DCMAKE_MAKE_PROGRAM="$cmake/ninja" \
        -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
        -DANDROID_ABI="$abi" -DANDROID_PLATFORM=android-29 -DANDROID_STL=c++_static "${vulkan[@]}"
    "$cmake/cmake" --build "$output" --target alessandria_whisper --parallel 4
    destination="$android/.whisper/jniLibs/$abi"
    mkdir -p "$destination"
    cp "$output/libalessandria_whisper.so" "$destination/"
    "$strip" --strip-unneeded "$destination/libalessandria_whisper.so"
done
