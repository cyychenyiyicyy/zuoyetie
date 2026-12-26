#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Zero-CDN local CJK font build:
# - Shadows BOTH 'Noto Sans CJK SC' and 'Roboto' with tiny core.otf (~350KB Brotli)
# - Places lazy rare-character shards under build/web/fonts/shards/
# - Guarantees ZERO requests to fonts.gstatic.com or unpkg.com
font_url="https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans"
mkdir -p web-font

if [ ! -f web-font/full.otf ]; then
  curl -fsSL --retry 3 "$font_url/OTF/SimplifiedChinese/NotoSansCJKsc-Regular.otf" -o web-font/full.otf
fi
if [ ! -f web-font/OFL.txt ]; then
  curl -fsSL --retry 3 "$font_url/LICENSE" -o web-font/OFL.txt
fi

python3 tool/web_font.py --source web-font/full.otf --out web-font --shards 16

cp assets/icons/brand.svg web/favicon.svg
cp assets/icons/icon256.png web/logo.png

cp pubspec.yaml web-font/original.yaml
trap 'cp web-font/original.yaml pubspec.yaml' EXIT
cat >> pubspec.yaml <<'EOF'
  fonts:
    - family: Noto Sans CJK SC
      fonts:
        - asset: web-font/core.otf
    - family: Roboto
      fonts:
        - asset: web-font/core.otf
EOF

flutter pub get
flutter build web --release \
  --dart-define="BOARD_COMMON=$(cat web-font/common.txt)" \
  -t lib/web_main.dart \
  --no-web-resources-cdn \
  --no-tree-shake-icons \
  --pwa-strategy=none

mkdir -p build/web/fonts/shards
cp web-font/core.otf build/web/fonts/core.otf
cp web-font/shards/* build/web/fonts/shards/
cp web-font/OFL.txt build/web/NotoSansCJK-LICENSE.txt
echo "Unified Zero-CDN Flutter Web build complete: build/web/"
