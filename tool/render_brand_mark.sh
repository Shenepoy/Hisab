#!/usr/bin/env bash
# Render the public vector into the inputs used by flutter_launcher_icons.
set -euo pipefail
app_root="$(cd "${1:-$(dirname "$0")/..}" && pwd)"
cd "$app_root"

mark=assets/brand/hisab.svg
rsvg-convert -w 1024 -h 1024 "$mark" -o assets/Hisab.png
magick assets/Hisab.png -channel RGB -evaluate set 100% +channel \
  -strip -define png:exclude-chunk=date,time PNG32:assets/brand/monochrome.png
rsvg-convert -w 800 -h 800 "$mark" | \
  magick png:- -background '#F8F1DF' -gravity center -extent 1024x1024 \
    -alpha remove -alpha off -strip -define png:exclude-chunk=date,time PNG24:assets/brand/launcher.png

for size in 32 48; do
  magick assets/Hisab.png -resize "${size}x${size}" -strip \
    -define png:exclude-chunk=date,time "web/icons/favicon-${size}.png"
done
