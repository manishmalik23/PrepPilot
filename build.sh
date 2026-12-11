#!/bin/zsh
set -euo pipefail
cd -- "$(dirname -- "$0")"
build_dir="${PREPPILOT_BUILD_DIR:-$PWD/.build}"
app_dir="${1:-$PWD/dist/PrepPilot.app}"
mkdir -p "$build_dir/module-cache" "$build_dir/cache"
export CLANG_MODULE_CACHE_PATH="$build_dir/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$build_dir/module-cache"
swift build --disable-sandbox --cache-path "$build_dir/cache" --scratch-path "$build_dir" -c release -debug-info-format none
binary_dir="$(swift build --disable-sandbox --cache-path "$build_dir/cache" --scratch-path "$build_dir" -c release -debug-info-format none --show-bin-path)"
"$binary_dir/PrepPilot" --self-test
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp "$binary_dir/PrepPilot" "$app_dir/Contents/MacOS/PrepPilot"
cp Info.plist "$app_dir/Contents/Info.plist"
if [[ -f LICENSE ]]; then cp LICENSE "$app_dir/Contents/Resources/LICENSE"; fi
if [[ -f AppIcon.icns ]]; then cp AppIcon.icns "$app_dir/Contents/Resources/AppIcon.icns"; fi
codesign --force --sign - --identifier local.preppilot.desktop "$app_dir"
print "Built $app_dir"
