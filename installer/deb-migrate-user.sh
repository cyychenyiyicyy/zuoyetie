#!/bin/bash
# Called by postinst under the account that owns the shortcuts, never as root.
set -eu
[[ $EUID != 0 ]] || exit 1
sys=/opt/zuoyetie
base="$HOME/.local/share/zuoyetie"
app="$base/app"
for path in "$HOME/.local" "$HOME/.local/share" "$base" "$app" "$app/.version"; do
  [[ ! -L "$path" ]] || exit 0
done
[[ -f "$app/.version" && -f "$app/zuoyetie" ]] || exit 0
old=$(head -c 64 "$app/.version")
[[ "$old" =~ ^[0-9]+(\.[0-9]+){2}$ ]] || exit 0
dpkg --compare-versions "$old" lt "$(cat "$sys/.version")" || exit 0
link="$HOME/.local/bin/zuoyetie"
if [[ -L "$link" && "$(readlink -f -- "$link")" == "$app/zuoyetie" ]]; then
  rm -f -- "$link"
fi
entry="$HOME/.local/share/applications/zuoyetie.desktop"
if [[ -f "$entry" && ! -L "$entry" ]] && grep -Fq "$app/zuoyetie" "$entry"; then
  rm -f -- "$entry"
fi
# Preserve arguments, autostart flags and any other local customizations.
for df in "$HOME"/{Desktop,桌面}/{作业帖,zuoyetie}.desktop "$HOME/.config/autostart/zuoyetie.desktop"; do
  [[ -f "$df" && ! -L "$df" ]] || continue
  grep -Fq "$app/zuoyetie" "$df" || continue
  temp=$(mktemp "$df.XXXXXX")
  while IFS= read -r line || [[ -n "$line" ]]; do
    line=${line//"$app/zuoyetie"/"$sys/zuoyetie"}
    [[ "$line" != "Icon=$sys/zuoyetie.png" ]] || line=Icon=zuoyetie
    printf '%s\n' "$line"
  done < "$df" > "$temp"
  chmod --reference="$df" "$temp"
  mv -fT -- "$temp" "$df"
done
# Retain the previous installation for recovery without touching adjacent data.
backup="$base/app.prev"
if [[ -e "$backup" || -L "$backup" ]]; then
  backup=$(mktemp -d "$base/.pre-deb.XXXXXX")
fi
mv -T -- "$app" "$backup"
