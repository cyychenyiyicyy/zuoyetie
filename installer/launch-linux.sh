#!/bin/bash
# Keep the same entry point for desktop shortcuts, older XDG autostart files,
# the portable bundle and the /usr/bin symlink.
set -u
root=$(dirname -- "$(readlink -f -- "$0")")
app="$root/zuoyetie.bin"
mode=default
if grep -Eiq '^ID="?(uos|uniontech)"?$' /etc/os-release &&
   grep -Eq '^VERSION_ID="?20([.][0-9]+)?"?$' /etc/os-release &&
   [[ -z ${FLUTTER_LINUX_RENDERER:-} ]]; then
  mode=software
fi
for arg in "$@"; do
  if [[ $arg == --safe-mode ]]; then mode=safe; fi
done

run_app() {
  if [[ $mode != default ]]; then
    export ZUOYETIE_IMPELLER=0 FLUTTER_LINUX_RENDERER=software
  fi
  if [[ $mode == safe || $mode == mesa ]]; then
    export ZUOYETIE_SAFE_MODE=1
    if [[ -n ${DISPLAY:-} ]]; then export GDK_BACKEND=x11; fi
    if [[ $mode == mesa ]]; then
      export FLUTTER_LINUX_RENDERER=opengl LIBGL_ALWAYS_SOFTWARE=1
    fi
  fi
  echo "zuoyetie: mode=$mode" >&2
  exec "$app" "$@"
}

# Only retain diagnostic metadata. Never write arguments or raw Flutter output.
report() (
  umask 077
  dir="${XDG_STATE_HOME:-$HOME/.local/state}/zuoyetie"
  mkdir -p -- "$dir" || return
  file=$(mktemp "$dir/.startup.XXXXXXXX") || return
  {
    printf '%s mode=%s exit=%d elapsed=%ds arch=%s\n' "$(date -Is)" "$mode" "$rc" "$elapsed" "$(uname -m)"
    grep -E '^(ID|VERSION_ID)=' /etc/os-release
    if command -v dpkg-query >/dev/null; then
      dpkg-query -W zuoyetie libc6 libgtk-3-0 libgtk-3-0t64 libegl1 libegl-mesa0 libgl1-mesa-dri 2>/dev/null
    fi
    LC_ALL=C ldd "$app" 2>&1 | grep 'not found'
  } > "$file"
  mv -f -- "$file" "$dir/startup.log"
)

while :; do
  start=$SECONDS
  run_app "$@" &
  child=$!
  trap 'kill -TERM "$child" 2>/dev/null; exit 143' TERM INT HUP
  wait "$child"
  rc=$?
  trap - TERM INT HUP
  elapsed=$((SECONDS - start))
  # Normal close, second-instance activation, user termination and OOM kills
  # must never start a replacement process.
  case $rc in 0|129|130|137|143) exit "$rc";; esac
  report
  if (( elapsed >= 20 )); then exit "$rc"; fi
  if [[ $mode == default || $mode == software ]]; then
    mode=safe
  elif [[ $mode == safe ]]; then
    mode=mesa
  else
    message="启动失败（退出码 $rc）。请查看 ${XDG_STATE_HOME:-$HOME/.local/state}/zuoyetie/startup.log"
    echo "$message" >&2
    if command -v notify-send >/dev/null; then notify-send -u critical '作业帖' "$message"; fi
    exit "$rc"
  fi
done
