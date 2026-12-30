#!/bin/sh
# Makes assets/Bloodline.icns from assets/logo.svg: the drop on a dark tile. Run it when the logo changes.
set -e
cd "$(dirname "$0")/.."
tmp=$(mktemp -d "${TMPDIR:-/tmp}/bloodline-icon.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
# A Mac icon is a tile of 824 in a picture of 1024. The drop is 256 wide and high in its own file.
{
    echo '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">'
    echo '<rect x="100" y="100" width="824" height="824" rx="185" fill="#1a0d0d"/>'
    echo '<rect x="103" y="103" width="818" height="818" rx="182" fill="none" stroke="#4a2526" stroke-width="6"/>'
    echo '<g transform="translate(185 178) scale(2.555)">'
    sed -e '1d' -e '$d' assets/logo.svg
    echo '</g></svg>'
} > "$tmp/icon.svg"
mkdir "$tmp/Bloodline.iconset"
for size in 16 32 128 256 512; do
    sips -s format png -z $size $size "$tmp/icon.svg" --out "$tmp/Bloodline.iconset/icon_${size}x$size.png" > /dev/null
    sips -s format png -z $((size * 2)) $((size * 2)) "$tmp/icon.svg" --out "$tmp/Bloodline.iconset/icon_${size}x$size@2x.png" > /dev/null
done
iconutil -c icns "$tmp/Bloodline.iconset" -o assets/Bloodline.icns
echo assets/Bloodline.icns
