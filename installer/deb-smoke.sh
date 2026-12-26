#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8
cd /packages
sha256sum -c *.deb.sha256
if grep -q 'VERSION_CODENAME=buster' /etc/os-release; then
  sed -i 's|deb.debian.org/debian|archive.debian.org/debian|g; s|security.debian.org|archive.debian.org|g; /buster-updates/d' /etc/apt/sources.list
fi
apt-get update -qq
# Simulate a classroom user with an older 2.0.2 user-dir migration before installing the new .deb
useradd -m viewer
mkdir -p /home/viewer/.local/share/zuoyetie/app /home/viewer/.local/share/zuoyetie/data /home/viewer/.local/bin /home/viewer/.local/share/applications /home/viewer/Desktop /home/viewer/.config/autostart
printf '2.0.2' > /home/viewer/.local/share/zuoyetie/app/.version
printf '#!/bin/sh\nexit 0\n' > /home/viewer/.local/share/zuoyetie/app/zuoyetie
chmod +x /home/viewer/.local/share/zuoyetie/app/zuoyetie
printf '{"version":2}' > /home/viewer/.local/share/zuoyetie/data/data.json
ln -s /home/viewer/.local/share/zuoyetie/app/zuoyetie /home/viewer/.local/bin/zuoyetie
printf '[Desktop Entry]\nType=Application\nName=作业帖\nExec="/home/viewer/.local/share/zuoyetie/app/zuoyetie" %%U\n' > /home/viewer/.local/share/applications/zuoyetie.desktop
cp /home/viewer/.local/share/applications/zuoyetie.desktop /home/viewer/Desktop/作业帖.desktop
cp /home/viewer/.local/share/applications/zuoyetie.desktop /home/viewer/.config/autostart/zuoyetie.desktop
sed -i 's/%U/--background/' /home/viewer/.config/autostart/zuoyetie.desktop
chown -R viewer:viewer /home/viewer
useradd -m future
mkdir -p /home/future/.local/share/zuoyetie/app
printf '99.0.0' > /home/future/.local/share/zuoyetie/app/.version
touch /home/future/.local/share/zuoyetie/app/zuoyetie
chown -R future:future /home/future
apt-get install -y --no-install-recommends ./*.deb
# Verify postinst cleared the stale 2.0.2 user-dir app while preserving user data!
test ! -d /home/viewer/.local/share/zuoyetie/app
test -s /home/viewer/.local/share/zuoyetie/data/data.json
test ! -L /home/viewer/.local/bin/zuoyetie
test -s /home/viewer/.local/share/zuoyetie/app.prev/.version
test -s /home/future/.local/share/zuoyetie/app/.version
grep -Fq -- '--background' /home/viewer/.config/autostart/zuoyetie.desktop
test ! -e /home/viewer/.local/share/applications/zuoyetie.desktop
grep -Fq '/opt/zuoyetie/zuoyetie' /home/viewer/Desktop/作业帖.desktop
grep -Fq '/opt/zuoyetie/zuoyetie' /home/viewer/.config/autostart/zuoyetie.desktop
test -s /opt/zuoyetie/.version
echo 'PASS deb postinst cleared stale 2.0.2 user-dir copy and preserved data'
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

# Run the shipped updater from /opt as a normal user with this build's actual tarball.
# A disposable parent stands in for the already-tested old GUI's exit handshake.
runuser -u viewer -- env LIBGL_ALWAYS_SOFTWARE=1 GDK_BACKEND=x11 \
  xvfb-run -a -s "-screen 0 1440x900x24" dbus-run-session -- bash -eu -s <<'UPGRADE'
pkg=(/packages/*.tar.gz)
[[ ${#pkg[@]} == 1 ]]
export ZUOYETIE_PACKAGE="${pkg[0]}" ZUOYETIE_APP_DIR=/opt/zuoyetie
export ZUOYETIE_TARGET="$(dpkg-query -W -f='${Version}' zuoyetie)"
export ZUOYETIE_CURRENT="$ZUOYETIE_TARGET"
export ZUOYETIE_SHA256="$(cut -d' ' -f1 < "$ZUOYETIE_PACKAGE.sha256")"
export XDG_CONFIG_HOME="$HOME/.config"
mkdir -p "$HOME/Desktop" "$XDG_CONFIG_HOME/autostart"
cp /usr/share/applications/zuoyetie.desktop "$XDG_CONFIG_HOME/autostart/zuoyetie.desktop"
sleep 180 &
export ZUOYETIE_PARENT=$!
helper=/opt/zuoyetie/data/flutter_assets/assets/update/wait.sh
coproc UPDATE { sh "$helper"; }
updater=$UPDATE_PID
read -r -t 120 ready <&"${UPDATE[0]}"
echo "$ready"
[[ $ready == READY ]]
kill "$ZUOYETIE_PARENT"
wait "$ZUOYETIE_PARENT" || true
wait "$updater"
app="$HOME/.local/share/zuoyetie/app"
test -x "$app.prev/zuoyetie.bin"
test -x "$app/zuoyetie.bin"
test "$(readlink -f "$HOME/.local/bin/zuoyetie")" = "$app/zuoyetie"
grep -F "$app/zuoyetie" "$XDG_CONFIG_HOME/autostart/zuoyetie.desktop"
grep -F "$app/zuoyetie" "$HOME/Desktop/作业帖.desktop"
grep -F "更新成功" "$XDG_CONFIG_HOME/zuoyetie/update-status"
xwininfo -root -tree | grep -Ei '作业帖|zuoyetie'
echo 'PASS unprivileged deb migration, packaged GUI version and health marker'
UPGRADE
