#!/bin/sh
# Every app icon from brand/icon.svg: iPhone (square, no alpha), Mac and Dock (rounded, with the usual margin), web, Godot.
# Run: sh tools/icon.sh  (needs rsvg-convert, ImageMagick and iconutil)
set -eu
R=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); A="$R/apps/apple/Assets.xcassets/AppIcon.appiconset"
rsvg-convert -w 1024 "$R/brand/icon.svg" -o "$T/full.png"
magick "$T/full.png" -alpha off "$A/ios1024.png"
magick "$T/full.png" -resize 824x824 \( -size 824x824 xc:black -fill white -draw "roundrectangle 0,0,823,823,185,185" \) -alpha off -compose CopyOpacity -composite \
  -compose Over -background none -gravity center -extent 1024x1024 "$T/mac.png"
for f in brand/app-icon docs/img/icon godot/icon site/icon; do cp "$T/mac.png" "$R/$f.png"; done
mkdir "$T/i.iconset"
for n in 16 32 128 256 512; do
  magick "$T/mac.png" -resize ${n}x$n "$A/mac$n@1x.png"; magick "$T/mac.png" -resize $((n * 2))x$((n * 2)) "$A/mac$n@2x.png"
  cp "$A/mac$n@1x.png" "$T/i.iconset/icon_${n}x$n.png"; cp "$A/mac$n@2x.png" "$T/i.iconset/icon_${n}x$n@2x.png"
done
iconutil -c icns "$T/i.iconset" -o "$R/godot/icon.icns"
magick "$T/mac.png" -define icon:auto-resize=256,128,64,48,32,16 "$R/apps/windows/icon.ico"
[ "$(magick identify -format '%A' "$A/ios1024.png")" != Blend ] || { echo "iPhone icon still has alpha"; exit 1; }
rm -rf "$T"; echo wrote every icon
