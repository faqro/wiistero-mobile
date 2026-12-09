#!/usr/bin/env bash
# Assembles Wiistero.xcframework from the staged iOS packs (the output of the `wiistero_pack` target of each iOS build). Needs macOS
# with Xcode (libtool, lipo, xcodebuild).
#
#   scripts/make_xcframework.sh <out dir> <stage ios-arm64> <stage ios-arm64-sim> <stage ios-x64-sim>
#
# An xcframework carries one library per platform variant, so each stage's static libraries (libwiistero.a, libdatachannel, libjuice,
# libusrsctp, mbedTLS) are merged into one libwiistero.a, and the two simulator slices (Apple silicon and Intel) become one fat library.
# The result is <out dir>/Wiistero.xcframework (headers: the pack's include/, so `#include <wiistero/wiistero.hpp>` works once the
# xcframework is in an Xcode target) and <out dir>/Wiistero.xcframework.zip.
set -euo pipefail

if [ "$#" -ne 4 ]; then
  sed -n '2,11p' "$0"
  exit 2
fi
out="$1"; device="$2"; sim_arm64="$3"; sim_x64="$4"

for stage in "$device" "$sim_arm64" "$sim_x64"; do
  test -d "$stage/lib" -a -d "$stage/include" || { echo "$stage is not a staged pack (no lib/ and include/)"; exit 1; }
done

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

merge() { # <stage> <output archive>
  libtool -static -o "$2" "$1"/lib/*.a 2> "$work/libtool.log" || { cat "$work/libtool.log"; exit 1; }
}

merge "$device" "$work/device.a"
merge "$sim_arm64" "$work/sim-arm64.a"
merge "$sim_x64" "$work/sim-x64.a"
lipo -create "$work/sim-arm64.a" "$work/sim-x64.a" -output "$work/sim.a"

mkdir -p "$out"
rm -rf "$out/Wiistero.xcframework" "$out/Wiistero.xcframework.zip"
xcodebuild -create-xcframework \
  -library "$work/device.a" -headers "$device/include" \
  -library "$work/sim.a" -headers "$sim_arm64/include" \
  -output "$out/Wiistero.xcframework"
(cd "$out" && ditto -c -k --sequesterRsrc --keepParent Wiistero.xcframework Wiistero.xcframework.zip)
echo "wrote $out/Wiistero.xcframework and $out/Wiistero.xcframework.zip"
