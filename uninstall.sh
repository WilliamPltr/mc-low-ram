#!/bin/bash
# Stops and removes the systemd units and the mc link. Asks before deleting the world and backups.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"; BIN="${1:-$HOME/.local/bin}"
systemctl --user disable --now minecraft-backup.timer minecraft.service 2>/dev/null
for u in minecraft.service minecraft-backup.service minecraft-backup.timer; do rm -f "$HOME/.config/systemd/user/$u"; done
systemctl --user daemon-reload
[ -L "$BIN/mc" ] && rm -f "$BIN/mc"
echo "Service and mc command removed."
read -r -p "Also delete $DIR/server and $DIR/backups (world included)? Type 'delete' to confirm: " r
[ "$r" = delete ] && rm -rf "$DIR/server" "$DIR/backups" && echo "Deleted."
echo "Left as is: Java, firewall rules."
