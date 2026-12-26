#!/bin/bash
set -euo pipefail
dir=$(mktemp -d "${RUNNER_TEMP:-/tmp}/launcher test.XXXXXX")
export HOME="$dir/home"
export XDG_STATE_HOME="$dir/state" DISPLAY=:88
unset FLUTTER_LINUX_RENDERER ZUOYETIE_SAFE_MODE LIBGL_ALWAYS_SOFTWARE GDK_BACKEND
sed "s|/etc/os-release|os-release|g;s|^sys_app=.*|sys_app=\"$dir\"|" "$(dirname "$0")/launch-linux.sh" > "$dir/zuoyetie"
cd "$dir"
cat > zuoyetie.bin <<'STUB'
#!/bin/bash
echo "${FLUTTER_LINUX_RENDERER:-auto} ${ZUOYETIE_SAFE_MODE:-0} ${GDK_BACKEND:-auto} ${LIBGL_ALWAYS_SOFTWARE:-0} $1" >> attempts
case $1 in
  retry) [[ ${ZUOYETIE_SAFE_MODE:-} == 1 ]] || exit 139;;
  fail) exit 134;;
  stop) exit 143;;
esac
exit 0
STUB
printf '#!/bin/bash\necho notified >> notified\n' > notify-send
export PATH="$dir:$PATH"
chmod +x zuoyetie zuoyetie.bin notify-send
printf 'ID=uos\nVERSION_ID="20"\n' > os-release
./zuoyetie "two words"
grep -Fx 'software 0 auto 0 two words' attempts
printf 'ID=uos\nVERSION_ID="20e"\nPRETTY_NAME="UnionTech OS 20 Education"\n' > os-release
./zuoyetie uos20e
grep -Fx 'software 0 auto 0 uos20e' attempts
./zuoyetie retry
grep -Fx 'software 1 x11 0 retry' attempts
grep -F 'mode=software exit=139' state/zuoyetie/startup.log
# MSYS does not implement POSIX mode bits. Linux CI checks the real permissions.
if [[ "$OSTYPE" != msys* ]]; then
  [[ $(stat -c %a state/zuoyetie/startup.log) == 600 ]]
fi
printf 'ID=debian\nVERSION_ID="12"\n' > os-release
./zuoyetie --background
grep -Fx 'auto 0 auto 0 --background' attempts
./zuoyetie --safe-mode
grep -Fx 'software 1 x11 0 --safe-mode' attempts
./zuoyetie stop && exit 1 || [[ $? == 143 ]]
./zuoyetie fail && exit 1 || [[ $? == 134 ]]
grep -Fx 'opengl 1 x11 1 fail' attempts
[[ $(wc -l < attempts) == 10 && $(wc -l < notified) == 1 ]]

# Verify version-aware handoff between system /opt (.deb) and user directory
export HOME="$dir/home"
user_app="$HOME/.local/share/zuoyetie/app"
mkdir -p "$user_app" "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/Desktop"
printf '2.0.3' > "$dir/.version"
printf '2.0.2' > "$user_app/.version"
cat > "$user_app/zuoyetie" <<'USTUB'
#!/bin/bash
echo "USER_APP_CALLED $*" >> "$HOME/handoff.log"
USTUB
cp "$user_app/zuoyetie" "$user_app/zuoyetie.bin"
chmod +x "$user_app/zuoyetie" "$user_app/zuoyetie.bin"
./zuoyetie sys-newer
[[ ! -e "$HOME/handoff.log" ]]
grep -Fx 'auto 0 auto 0 sys-newer' attempts
cp ./zuoyetie "$user_app/zuoyetie"
"$user_app/zuoyetie" direct-old
grep -Fx 'auto 0 auto 0 direct-old' attempts
ZUOYETIE_EXPECTED_VERSION=2.0.2 "$user_app/zuoyetie" rollback
grep -Fx 'USER_APP_CALLED rollback' "$HOME/handoff.log"
# Case 2: User app is newer (2.0.4 > 2.0.3) -> forward to user_app
printf '2.0.4' > "$user_app/.version"
./zuoyetie user-newer
printf 'invalid' > "$user_app/.version"
./zuoyetie invalid-marker
grep -Fx 'auto 0 auto 0 invalid-marker' attempts
grep -Fx 'USER_APP_CALLED user-newer' "$HOME/handoff.log"

echo 'PASS UOS detection, fallback limits, clean close, signals, log permissions, version-aware deb handoff and notification'
