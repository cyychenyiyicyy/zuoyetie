#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Zero-CDN local CJK font build:
# - Replaces redundant desktop Board Sans TTFs with content-hashed OTF core fonts
#   shared by 'Board Sans' (400/500), 'Noto Sans CJK SC', and 'Roboto'
# - Enables icon tree-shaking (matching Linux/Windows release builds)
# - Places lazy rare-character shards under build/web/fonts/shards/
# - Pre-compresses static assets at Brotli q11 / Gzip 9 for instant server delivery
# - Guarantees ZERO requests to fonts.gstatic.com or unpkg.com
font_url="https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans"
mkdir -p web-font

if [ ! -f web-font/full.otf ]; then
  curl -fsSL --retry 3 "$font_url/OTF/SimplifiedChinese/NotoSansCJKsc-Regular.otf" -o web-font/full.otf
fi
if [ ! -f web-font/full-medium.otf ]; then
  curl -fsSL --retry 3 "$font_url/OTF/SimplifiedChinese/NotoSansCJKsc-Medium.otf" -o web-font/full-medium.otf
fi
if [ ! -f web-font/OFL.txt ]; then
  curl -fsSL --retry 3 "$font_url/LICENSE" -o web-font/OFL.txt
fi

python3 tool/web_font.py --source web-font/full.otf --medium web-font/full-medium.otf --out web-font --shards 16

rm -f web-font/core.*.otf web-font/core-medium.*.otf
core_hash=$(sha256sum web-font/core.otf | cut -c1-8)
med_hash=$(sha256sum web-font/core-medium.otf | cut -c1-8)
core_asset="web-font/core.${core_hash}.otf"
med_asset="web-font/core-medium.${med_hash}.otf"
cp web-font/core.otf "$core_asset"
cp web-font/core-medium.otf "$med_asset"

cp assets/icons/brand.svg web/favicon.svg
cp assets/icons/icon256.png web/logo.png

cp pubspec.yaml web-font/original.yaml
trap 'cp web-font/original.yaml pubspec.yaml' EXIT
# Rewrite web-only pubspec fonts so Board Sans 400 reuses core.<hash>.otf (zero duplicate CJK font)
# and Board Sans 500 uses core-medium.<hash>.otf (compact CFF OTF instead of 1.17 MB TTF).
python3 - "$core_asset" "$med_asset" <<'PY'
import sys
from pathlib import Path
core_asset, med_asset = sys.argv[1], sys.argv[2]
p = Path("pubspec.yaml")
text = p.read_text(encoding="utf-8")
marker = "\n  fonts:\n"
if marker in text:
    text = text.split(marker, 1)[0]
text = text.rstrip() + f"""
  fonts:
    - family: Board Sans
      fonts:
        - asset: {core_asset}
          weight: 400
        - asset: {med_asset}
          weight: 500
    - family: Noto Sans CJK SC
      fonts:
        - asset: {core_asset}
    - family: Roboto
      fonts:
        - asset: {core_asset}
"""
p.write_text(text, encoding="utf-8")
PY

flutter pub get
flutter build web --release \
  --dart-define="BOARD_COMMON=$(cat web-font/common.txt)" \
  -t lib/web_main.dart \
  --no-web-resources-cdn \
  --pwa-strategy=none

mkdir -p build/web/fonts/shards
cp web-font/core.otf build/web/fonts/core.otf
cp web-font/shards/* build/web/fonts/shards/
cp web-font/OFL.txt build/web/NotoSansCJK-LICENSE.txt

# Pre-compress heavy static web assets at Brotli q11 and Gzip 9 (exclude index.html which server rewrites for subpath)
compress_targets=(
  build/web/main.dart.js
  build/web/flutter_bootstrap.js
  build/web/canvaskit/chromium/canvaskit.wasm
  build/web/canvaskit/chromium/canvaskit.js
  build/web/canvaskit/canvaskit.wasm
  build/web/canvaskit/canvaskit.js
  build/web/fonts/core.otf
  build/web/assets/web-font/*.otf
  build/web/assets/fonts/*.otf
  build/web/assets/assets/themes/*.zytheme
  build/web/fonts/shards/*.otf
)
existing_targets=()
shopt -s nullglob
for f in "${compress_targets[@]}"; do
  [ -f "$f" ] && existing_targets+=("$f")
done
shopt -u nullglob

if [ "${#existing_targets[@]}" -gt 0 ]; then
  if command -v brotli >/dev/null 2>&1; then
    printf '%s\0' "${existing_targets[@]}" | xargs -0 -n 1 -P 4 brotli -q 11 -f -k
  elif python3 -c "import brotli" >/dev/null 2>&1; then
    python3 - "${existing_targets[@]}" <<'PY'
import brotli, sys
from pathlib import Path
for arg in sys.argv[1:]:
    p = Path(arg)
    raw = p.read_bytes()
    p.with_name(p.name + ".br").write_bytes(brotli.compress(raw, quality=11))
PY
  fi
  if command -v gzip >/dev/null 2>&1; then
    printf '%s\0' "${existing_targets[@]}" | xargs -0 -n 1 -P 4 gzip -9 -f -k
  fi
fi

echo "Unified Zero-CDN Flutter Web build complete: build/web/"
