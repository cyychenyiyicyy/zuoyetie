#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8
cd /packages
sha256sum -c *.deb.sha256
apt-get update -qq
apt-get install -y --no-install-recommends ./*.deb
dpkg-query -W zuoyetie libegl1 libgles2 libgl1 libegl-mesa0 pulseaudio-utils
command -v parecord pactl xdg-open
# Check the package alone before installing any graphical test fixtures.
find /opt/zuoyetie -type f \( -name zuoyetie -o -name '*.so*' \) -print0 |
  while IFS= read -r -d '' file; do
    echo "$file"
    ldd "$file" > /tmp/libs || { cat /tmp/libs; exit 1; }
    if grep 'not found' /tmp/libs; then exit 1; fi
  done
echo 'PASS all ELF dependencies resolved'
apt-get install -y --no-install-recommends xvfb xauth x11-utils dbus-x11
useradd -m viewer
cd /home/viewer
runuser -u viewer -- env LIBGL_ALWAYS_SOFTWARE=1 GDK_BACKEND=x11 xvfb-run -a -s '-screen 0 1440x900x24' dbus-run-session -- bash -eu <<'CHECK'
zuoyetie > /tmp/zyt.log 2>&1 &
app=$!
trap 'cat /tmp/zyt.log; kill "$app" 2>/dev/null || true' EXIT
for i in $(seq 1 40); do
  kill -0 "$app"
  xwininfo -root -tree > /tmp/windows
  if grep -Ei '作业帖|zuoyetie' /tmp/windows | grep -E '[[:space:]][0-9]{3,}x[0-9]{3,}'; then
    sleep 3
    kill -0 "$app"
    echo 'PASS visible desktop window stayed open'
    exit 0
  fi
  sleep .5
done
cat /tmp/windows
exit 1
CHECK
