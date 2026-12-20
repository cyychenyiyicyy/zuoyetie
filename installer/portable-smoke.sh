#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
mkdir -p "$root/.tmp"
base=$(mktemp -d "$root/.tmp/portable.XXXXXX")
export HOME="$base/home" XDG_CONFIG_HOME="$base/home/.config"
export ZYT_INVITE=TEST1234
mkdir -p "$HOME" "$base/pkg/lib" "$base/pkg/data/flutter_assets"
# Git for Windows has no flock. Native CI uses the real lock.
if ! command -v flock >/dev/null && [[ "$OSTYPE" == msys* ]]; then
  printf '#!/bin/sh\nexit 0\n' > "$base/flock"
  chmod +x "$base/flock"
  export PATH="$base:$PATH"
fi
for f in lib/libflutter_linux_gtk.so lib/libapp.so data/icudtl.dat data/flutter_assets/AssetManifest.bin zuoyetie.png zuoyetie.bin; do
  echo ok > "$base/pkg/$f"
done
cat > "$base/pkg/zuoyetie" <<'SH'
#!/bin/sh
v=$(cat "$(dirname "$0")/version")
echo "$v" >> "$HOME/runs"
[ "$v" != broken ] || exit 1
if [ -n "$ZUOYETIE_HEALTH" ]; then echo "$v" > "$ZUOYETIE_HEALTH"; fi
sleep 4
SH
printf '#!/bin/sh\nexit 0\n' > "$base/pkg/zuoyetie.bin"
chmod +x "$base/pkg/zuoyetie" "$base/pkg/zuoyetie.bin"
pack() {
  echo "$1" > "$base/pkg/version"
  export ZUOYETIE_PACKAGE="$base/$1.tar.gz"
  tar -czf "$ZUOYETIE_PACKAGE" -C "$base" pkg
  export ZUOYETIE_SHA256="$(sha256sum < "$ZUOYETIE_PACKAGE" | cut -d' ' -f1)"
}
pack old
node --input-type=module -e 'import {buildLinuxInstallScript} from "./companions/server/src/installers.mjs";
import {pathToFileURL} from "node:url";
console.log(buildLinuxInstallScript({origin:"http://127.0.0.1",publicKey:"pk",assetUrl:pathToFileURL(process.argv[1]).href,assetSha256:process.argv[2]}))' "$ZUOYETIE_PACKAGE" "$ZUOYETIE_SHA256" > "$base/first.sh"
bash "$base/first.sh"
node -e 'const fs=require("fs");const cfg=JSON.parse(fs.readFileSync(process.argv[1])); if(cfg.inviteCode!=="TEST1234") process.exit(1)' "$XDG_CONFIG_HOME/zuoyetie/enrollment.json"
export ZUOYETIE_APP_DIR="$HOME/.local/share/zuoyetie/app"
export ZUOYETIE_CURRENT=old
grep -q 'app/zuoyetie.png' "$XDG_CONFIG_HOME/autostart/zuoyetie.desktop"
check() {
  pack "$1"
  export ZUOYETIE_TARGET="$1"
  sleep 2 &
  export ZUOYETIE_PARENT=$!
  rc=0
  sh "$root/assets/update/wait.sh" > "$base/$1.log" || rc=$?
  cat "$base/$1.log"
  [[ "$rc" = "$2" && "$(cat "$ZUOYETIE_APP_DIR/version")" = "$3" ]] || exit 1
}
mv "$base/pkg/lib/libapp.so" "$base/held"
check bad 1 old
mv "$base/held" "$base/pkg/lib/libapp.so"
check broken 3 old
sleep 5
check new 0 new
sleep 5
export ZUOYETIE_ROLLBACK=1 ZUOYETIE_CURRENT=new
check old 0 old
[[ "$(cat "$HOME/runs")" = $'old\nbroken\nold\nnew\nold' ]]
echo 'PASS tar.gz install, checksum, health rollback and relaunch'
