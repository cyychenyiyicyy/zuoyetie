#!/bin/bash
# Keep the same entry point for desktop shortcuts, older XDG autostart files,
# the portable bundle and the /usr/bin symlink.
set -u
root=$(dirname -- "$(readlink -f -- "$0")")
user_app="$HOME/.local/share/zuoyetie/app"
if [[ "$root" != "$user_app" && -x "$user_app/zuoyetie" && -f "$user_app/.version" ]]; then
  exec "$user_app/zuoyetie" "$@"
fi
app="$root/zuoyetie.bin"
mode=default
# H15: Broad UOS 20 / 20e / 1060 / 1070 / UnionTech detection (handles all os-release variants)
if [[ -r /etc/os-release ]] &&
   (grep -Eiq '^ID="?(uos|uniontech|deepin)"?$' /etc/os-release ||
    grep -Eiq '^(NAME|PRETTY_NAME)=.*(UOS|UnionTech)' /etc/os-release) &&
   (grep -Eiq '^VERSION_ID="?(20[a-z0-9._-]*|10[567][0-9])"?$' /etc/os-release ||
    grep -Eiq '^PRETTY_NAME=.*(UOS|UnionTech).*20' /etc/os-release) &&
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
    grep -E '^(ID|VERSION_ID|PRETTY_NAME)=' /etc/os-release 2>/dev/null || true
    if command -v dpkg-query >/dev/null; then
      dpkg-query -W zuoyetie libc6 libgtk-3-0 libgtk-3-0t64 libegl1 libegl-mesa0 libgl1-mesa-dri 2>/dev/null || true
    fi
    LC_ALL=C ldd "$app" 2>&1 | grep 'not found' || true
  } > "$file"
  mv -f -- "$file" "$dir/startup.log"
)

# M20: Mid-session crash watchdog (bounded: max 5 restarts per 10-minute window)
crash_times=()
MAX_CRASH_RESTARTS=5
CRASH_WINDOW_SEC=600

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
  if (( elapsed >= 20 )); then
    now=$SECONDS
    kept=()
    for ts in "${crash_times[@]+"${crash_times[@]}"}"; do
      if (( now - ts < CRASH_WINDOW_SEC )); then
        kept+=("$ts")
      fi
    done
    kept+=("$now")
    crash_times=("${kept[@]}")
    if (( ${#crash_times[@]} > MAX_CRASH_RESTARTS )); then
      message="作业帖在 10 分钟内异常退出超过 ${MAX_CRASH_RESTARTS} 次（退出码 $rc），已停止自动拉起。"
      echo "$message" >&2
      if command -v notify-send >/dev/null; then notify-send -u critical '作业帖' "$message"; fi
      exit "$rc"
    fi
    sleep 2
    continue
  fi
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
