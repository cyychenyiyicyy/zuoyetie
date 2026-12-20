#!/bin/sh
set -eu
umask 077
base="$HOME/.local/share/zuoyetie"
app="$base/app"
prev="$base/app.prev"
old="$ZUOYETIE_APP_DIR"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}/zuoyetie"
mkdir -p "$base" "$cfg"
status="$cfg/update-status"
fail() { printf '%s\n' "失败 · $*" > "$status"; printf 'ERROR %s\n' "$*"; exit 1; }
kill -0 "$ZUOYETIE_PARENT" || fail '原进程已退出'
exec 9>"$base/.update-lock"
flock -n 9 || fail '已有更新正在进行'
stage=$(mktemp -d "$base/.new.XXXXXXXX")
health="$stage.healthy"
trap 'rm -f "$health" "$stage.list"; rm -rf "$stage"' EXIT
valid() {
  for f in zuoyetie zuoyetie.bin lib/libflutter_linux_gtk.so lib/libapp.so data/icudtl.dat data/flutter_assets/AssetManifest.bin; do
    [ -s "$1/$f" ] && [ -f "$1/$f" ] || return 1
  done
  [ -x "$1/zuoyetie" ] && [ -x "$1/zuoyetie.bin" ]
}
if [ "${ZUOYETIE_ROLLBACK:-}" = 1 ] && [ -f "$prev/.version" ] && [ "$(cat "$prev/.version")" = "$ZUOYETIE_TARGET" ] && valid "$prev"; then
  cp -a "$prev/." "$stage/" || fail '无法准备本地回退版本'
else
  pkg="$ZUOYETIE_PACKAGE"
  case "$pkg" in *.tar.gz) ;; *) fail '仅支持 Linux 用户版 tar.gz' ;; esac
  [ -s "$pkg" ] || fail '安装包不存在'
  [ "$(sha256sum < "$pkg" | cut -d' ' -f1)" = "$ZUOYETIE_SHA256" ] || fail '安装包摘要已变化'
  tar -tzf "$pkg" > "$stage.list" || fail '压缩包不完整'
  if grep -Eq '(^/|(^|/)\.\.(/|$))' "$stage.list"; then fail '压缩包路径无效'; fi
  rm -f "$stage.list"
  tar -xzf "$pkg" --no-same-owner --no-same-permissions --strip-components=1 -C "$stage" || fail '解压失败，请检查剩余空间'
fi
valid "$stage" || fail '缺少启动文件或 Flutter 运行库，原版本未变'
printf '%s' "$ZUOYETIE_TARGET" > "$stage/.version"
# Desktop files and PATH point at a stable, user-owned entry point.
mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications"
desktop="$HOME/Desktop"
[ ! -d "$HOME/桌面" ] || desktop="$HOME/桌面"
if [ "$old" != "$app" ] && { [ ! -d "$app" ] || ! valid "$app"; }; then
  mkdir "$stage.old"
  if [ "$old" = "$base" ]; then
    for f in zuoyetie zuoyetie.bin data lib zuoyetie.png; do
      [ ! -e "$old/$f" ] || cp -a "$old/$f" "$stage.old/"
    done
  else
    cp -a "$old/." "$stage.old/" || fail '无法备份旧版'
  fi
  chmod -R u+w "$stage.old" || fail '无法调整旧版备份权限'
  valid "$stage.old" || fail '原版本备份不完整'
  [ ! -d "$app" ] || rm -rf "$app" || fail '无法清理残缺旧目录'
  mv "$stage.old" "$app"
fi
valid "$app" || fail '当前用户目录残缺，无法安全备份，请重新执行一行安装脚本或安装完整安装包'
printf '%s' "$ZUOYETIE_CURRENT" > "$app/.version"
echo READY
n=0
while kill -0 "$ZUOYETIE_PARENT" 2>/dev/null; do
  n=$((n+1))
  [ "$n" -le 900 ] || exit 2
  sleep 0.1
done
launch() {
  ZUOYETIE_HEALTH="$1" ZUOYETIE_EXPECTED_VERSION="$2" "$app/zuoyetie" 9>&- </dev/null >/dev/null 2>&1 &
  child=$!
}
rollback() {
  [ ! -d "$app" ] || mv "$app" "$stage.failed"
  mv "$prev" "$app"
  [ ! -d "$stage.failed" ] || rm -rf "$stage.failed" || true
  printf '%s\n' "已回滚 · $ZUOYETIE_TARGET · $1" > "$status"
  export ZUOYETIE_RECOVERED="$ZUOYETIE_TARGET"
  launch '' ''
  exit 3
}
if [ -d "$prev" ] && ! mv "$prev" "$stage.obsolete"; then
  launch '' ''
  fail '无法保留上一版，已重新启动当前版本'
fi
if ! mv "$app" "$prev"; then
  [ ! -d "$stage.obsolete" ] || mv "$stage.obsolete" "$prev" || true
  launch '' ''
  fail '无法切换应用目录，已重新启动当前版本'
fi
mv "$stage" "$app" || rollback '切换目录失败'
[ ! -d "$stage.obsolete" ] || rm -rf "$stage.obsolete" || true
write_entries() {
  ln -sfn "$app/zuoyetie" "$HOME/.local/bin/zuoyetie" || return 1
  entry="$HOME/.local/share/applications/zuoyetie.desktop"
  printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=作业帖' "Exec=\"$app/zuoyetie\" %U" "Icon=$app/zuoyetie.png" 'Terminal=false' 'Categories=Education;' > "$entry" || return 1
  if [ -d "$desktop" ]; then
    cp "$entry" "$desktop/作业帖.desktop" && chmod +x "$desktop/作业帖.desktop" || return 1
    if [ -f "$desktop/zuoyetie.desktop" ]; then cp "$entry" "$desktop/zuoyetie.desktop" && chmod +x "$desktop/zuoyetie.desktop" || return 1; fi
  fi
  auto="${XDG_CONFIG_HOME:-$HOME/.config}/autostart/zuoyetie.desktop"
  if [ -f "$auto" ]; then cp "$entry" "$auto" || return 1; fi
  return 0
}
write_entries || rollback '无法更新桌面入口'
launch "$health" "$ZUOYETIE_TARGET"
n=0
while [ "$n" -lt 90 ]; do
  kill -0 "$child" 2>/dev/null || rollback '新版提前退出'
  if [ -f "$health" ]; then
    printf '%s\n' "更新成功 · $ZUOYETIE_TARGET" > "$status"
    exit 0
  fi
  sleep 1
  n=$((n+1))
done
kill -TERM "$child" 2>/dev/null || true
wait "$child" || true
rollback '90 秒内未收到应用健康信号'
