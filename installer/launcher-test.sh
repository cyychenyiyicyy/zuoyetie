#!/bin/bash
set -euo pipefail
dir=$(mktemp -d "${RUNNER_TEMP:-/tmp}/launcher test.XXXXXX")
export XDG_STATE_HOME="$dir/state" DISPLAY=:88
unset FLUTTER_LINUX_RENDERER ZUOYETIE_SAFE_MODE LIBGL_ALWAYS_SOFTWARE GDK_BACKEND
sed "s|/etc/os-release|os-release|g" "$(dirname "$0")/launch-linux.sh" > "$dir/zuoyetie"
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
[[ $(stat -c %a state/zuoyetie/startup.log) == 600 ]]
printf 'ID=debian\nVERSION_ID="12"\n' > os-release
./zuoyetie --background
grep -Fx 'auto 0 auto 0 --background' attempts
./zuoyetie --safe-mode
grep -Fx 'software 1 x11 0 --safe-mode' attempts
./zuoyetie stop && exit 1 || [[ $? == 143 ]]
./zuoyetie fail && exit 1 || [[ $? == 134 ]]
grep -Fx 'opengl 1 x11 1 fail' attempts
[[ $(wc -l < attempts) == 10 && $(wc -l < notified) == 1 ]]
echo 'PASS UOS detection, fallback limits, clean close, signals, log permissions and notification'
