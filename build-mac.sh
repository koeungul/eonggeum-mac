#!/bin/zsh
set -euo pipefail

project_dir="$(cd "$(dirname "$0")" && pwd)"
build_dir="$project_dir/.build"
media_dir="$project_dir/Sources/Eonggeum/Media"
distribution_dir="${EONGGEUM_DISTRIBUTION_DIR:-$project_dir/Distribution}"
app="$distribution_dir/엉금엉금.app"

mkdir -p "$build_dir/module-cache"

export CLANG_MODULE_CACHE_PATH="$build_dir/module-cache"

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Media"
architecture="$(uname -m)"
swiftc -O -parse-as-library -target "${architecture}-apple-macos14.0" -module-cache-path "$build_dir/module-cache" -module-name Eonggeum "$project_dir"/Sources/Eonggeum/*.swift -o "$build_dir/Eonggeum"
install -m 755 "$build_dir/Eonggeum" "$app/Contents/MacOS/Eonggeum"
cp "$media_dir"/*.png "$app/Contents/Resources/Media"
cp "$project_dir/Info.plist" "$app/Contents/Info.plist"

iconset="$build_dir/AppIcon.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
  sips -z $size $size "$project_dir/AppIcon.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) "$project_dir/AppIcon.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"

codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/Eonggeum" --verify
ditto -c -k --sequesterRsrc --keepParent "$app" "$distribution_dir/Eonggeum-macOS.zip"
printf 'App ready: %s\n' "$app"
