set -eu
command -v xdg-open >/dev/null
test -f "$ZUOYETIE_PACKAGE"
kill -0 "$ZUOYETIE_PARENT"
echo READY
n=0
while kill -0 "$ZUOYETIE_PARENT" 2>/dev/null; do
  n=$((n+1))
  [ "$n" -le 900 ] || exit 2
  sleep 0.1
done
exec xdg-open "$ZUOYETIE_PACKAGE" >/dev/null 2>&1
