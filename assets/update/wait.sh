set -eu
test -f "$ZUOYETIE_PACKAGE"
kill -0 "$ZUOYETIE_PARENT"
# Check prerequisites before signalling READY
case "$ZUOYETIE_PACKAGE" in
  *.tar.gz|*.tgz)
    if [ -n "${ZUOYETIE_APP_DIR:-}" ] && [ -w "$ZUOYETIE_APP_DIR" ] && command -v tar >/dev/null; then
      MODE=user_tar
    else
      command -v xdg-open >/dev/null
      MODE=open
    fi
    ;;
  *)
    command -v xdg-open >/dev/null
    MODE=open
    ;;
esac
echo READY
n=0
while kill -0 "$ZUOYETIE_PARENT" 2>/dev/null; do
  n=$((n+1))
  [ "$n" -le 900 ] || exit 2
  sleep 0.1
done
if [ "$MODE" = "user_tar" ]; then
  APP_DIR="${ZUOYETIE_APP_DIR%/}"
  PARENT_DIR="$(dirname "$APP_DIR")"
  STAGE="$PARENT_DIR/.zuoyetie-next-$$"
  PREV="$PARENT_DIR/zuoyetie.prev"
  rm -rf "$STAGE"
  mkdir -p "$STAGE"
  tar -xzf "$ZUOYETIE_PACKAGE" -C "$STAGE" --strip-components=1
  rm -rf "$PREV"
  mv "$APP_DIR" "$PREV"
  if ! mv "$STAGE" "$APP_DIR"; then
    mv "$PREV" "$APP_DIR" 2>/dev/null || true
    exit 3
  fi
  chmod +x "$APP_DIR/zuoyetie" "$APP_DIR/zuoyetie.bin" 2>/dev/null || true
  exec "$APP_DIR/zuoyetie" >/dev/null 2>&1 &
else
  exec xdg-open "$ZUOYETIE_PACKAGE" >/dev/null 2>&1
fi
