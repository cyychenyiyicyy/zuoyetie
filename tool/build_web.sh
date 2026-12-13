#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Keep the CJK font local, including on classroom networks without Google Fonts.
font_url=https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans
mkdir -p web-font
curl -fsSL --retry 3 "$font_url/OTF/SimplifiedChinese/NotoSansCJKsc-Regular.otf" -o web-font/font.otf
curl -fsSL --retry 3 "$font_url/LICENSE" -o web-font/OFL.txt
cp pubspec.yaml web-font/original.yaml
trap 'cp web-font/original.yaml pubspec.yaml' EXIT
cat >> pubspec.yaml <<'EOF'
  fonts:
    - family: Noto Sans CJK SC
      fonts:
        - asset: web-font/font.otf
EOF
flutter pub get
flutter build web --release -t lib/web_main.dart --no-web-resources-cdn --no-tree-shake-icons --pwa-strategy=none
cp web-font/OFL.txt build/web/NotoSansCJK-LICENSE.txt
