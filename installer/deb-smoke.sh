#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8
cd /packages
sha256sum -c *.deb.sha256
if grep -q 'VERSION_CODENAME=buster' /etc/os-release; then
  sed -i 's|deb.debian.org/debian|archive.debian.org/debian|g; s|security.debian.org|archive.debian.org|g; /buster-updates/d' /etc/apt/sources.list
fi
apt-get update -qq
apt-get install -y --no-install-recommends ./*.deb
dpkg-query -W zuoyetie libegl1 libgles2 libgl1 libegl-mesa0 pulseaudio-utils
for tool in parecord pactl xdg-open; do command -v "$tool"; done
# Check the package alone before installing any graphical test fixtures.
find /opt/zuoyetie -type f \( -name zuoyetie.bin -o -name '*.so*' \) -print0 |
  while IFS= read -r -d '' file; do
    echo "$file"
    if ! ldd "$file" > /tmp/libs 2>&1; then
      cat /tmp/libs
      # AOT snapshots may contain no DT_NEEDED entries at all.
      if [[ "$file" != */libapp.so ]] || ! grep -Eq 'statically linked|not a dynamic executable' /tmp/libs; then exit 1; fi
    fi
    if grep 'not found' /tmp/libs; then exit 1; fi
  done
echo 'PASS all ELF dependencies resolved'
apt-get install -y --no-install-recommends xvfb xauth x11-utils dbus-x11
useradd -m viewer
cd /home/viewer
for mode in default software safe recovery; do
  extra=()
  screen="-screen 0 1440x900x24"
  if [[ $mode != default ]]; then screen+=" -extension GLX"; fi
  flags=()
  if [[ $mode == software ]]; then
    extra+=("FLUTTER_LINUX_RENDERER=software")
  elif [[ $mode == safe ]]; then
    flags+=(--safe-mode --background)
  fi
  runuser -u viewer -- env LIBGL_ALWAYS_SOFTWARE=1 GDK_BACKEND=x11 "${extra[@]}" \
    xvfb-run -a -s "$screen" dbus-run-session -- bash -eu -s -- "$mode" "${flags[@]}" <<'CHECK'
mode=$1
shift
launch=zuoyetie
expected=1
if [[ $mode == recovery ]]; then
  # Simulate the UOS release file and a native abort, then run the real
  # packaged executable in the retry path without changing host libraries.
  dir=$(mktemp -d)
  printf 'ID=uos\nVERSION_ID="20"\n' > "$dir/os-release"
  sed "s|/etc/os-release|$dir/os-release|g" /opt/zuoyetie/zuoyetie > "$dir/zuoyetie"
  cat > "$dir/zuoyetie.bin" <<'STUB'
#!/bin/bash
if [[ ${ZUOYETIE_SAFE_MODE:-} != 1 ]]; then kill -ABRT "$$"; fi
exec /opt/zuoyetie/zuoyetie.bin "$@"
STUB
  chmod +x "$dir"/zuoyetie*
  launch="$dir/zuoyetie"
  expected=2
fi
"$launch" "$@" > /tmp/zyt.log 2>&1 &
app=$!
trap 'cat /tmp/zyt.log; kill "$app" 2>/dev/null || true' EXIT
for i in $(seq 1 50); do
  kill -0 "$app"
  xwininfo -root -tree > /tmp/windows
  win=$(awk '/作业帖|[Zz]uoyetie/ && /[0-9][0-9][0-9]+x[0-9][0-9][0-9]+/ {print $1; exit}' /tmp/windows)
  if [[ -n $win ]] && grep -q 'zuoyetie: first frame' /tmp/zyt.log && xwininfo -id "$win" | grep -q 'Map State: IsViewable'; then
    grep "$win " /tmp/windows
    sleep 4
    kill -0 "$app"
    xwininfo -id "$win" | grep 'Map State: IsViewable'
    [[ $(grep -c '^zuoyetie: mode=' /tmp/zyt.log) == "$expected" ]]
    if [[ $mode != default ]]; then grep -i 'using the software renderer' /tmp/zyt.log; fi
    if [[ $mode == safe ]]; then grep -q 'mode=safe' /tmp/zyt.log; fi
    if [[ $mode == recovery ]]; then
      grep 'mode=software exit=134' "$HOME/.local/state/zuoyetie/startup.log"
      grep '^zuoyetie: mode=safe' /tmp/zyt.log
    fi
    echo "PASS $mode first frame and visible desktop window stayed open"
    exit 0
  fi
  sleep .5
done
cat /tmp/windows
exit 1
CHECK
done
