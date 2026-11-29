#!/bin/bash
# Installs the server in this folder: downloads the pinned jars (sha512 checked), writes the
# config on first run, installs systemd user units and links the mc command.
# Usage: ./install.sh [--accept-eula] [--bin-dir DIR] [--no-systemd]
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
BIN="$HOME/.local/bin"; EULA=no; SYSTEMD=yes
while [ $# -gt 0 ]; do
  case "$1" in
    --accept-eula) EULA=yes ;;
    --bin-dir) BIN="$2"; shift ;;
    --no-systemd) SYSTEMD=no ;;
    *) echo "Unknown option: $1"; exit 2 ;;
  esac; shift
done
for c in curl sha512sum python3 tar zstd; do command -v "$c" >/dev/null || { echo "Missing: $c"; exit 1; }; done
JAVA="${JAVA:-$(command -v java || true)}"
[ -n "$JAVA" ] || { echo "Java 25 or newer is required (e.g. openjdk-25-jre-headless)."; exit 1; }
jv=$("$JAVA" -version 2>&1 | awk -F'"' '/version/{split($2,v,"."); print v[1]; exit}')
[ "${jv:-0}" -ge 25 ] || { echo "Java $jv found, 25 or newer required."; exit 1; }

mkdir -p "$DIR/server/mods"
grep -vE '^\s*(#|$)' "$DIR/mods.lock" | while read -r name sum url; do
  f="$DIR/server/$name"
  if [ -f "$f" ] && echo "$sum  $f" | sha512sum -c --quiet - 2>/dev/null; then echo "ok   $name"; continue; fi
  echo "get  $name"
  curl -fsSL --retry 3 -o "$f.part" "$url"
  echo "$sum  $f.part" | sha512sum -c --quiet - || { rm -f "$f.part"; echo "sha512 mismatch: $name"; exit 1; }
  mv "$f.part" "$f"
done
# Remove jars no longer listed (after an update of mods.lock)
for f in "$DIR"/server/mods/*.jar; do
  [ -e "$f" ] || continue
  grep -q "^mods/$(basename "$f") " "$DIR/mods.lock" || { echo "drop mods/$(basename "$f")"; rm -f "$f"; }
done

if [ ! -f "$DIR/server/eula.txt" ] || ! grep -q '^eula=true' "$DIR/server/eula.txt"; then
  if [ "$EULA" != yes ]; then
    echo "Read the Minecraft EULA: https://aka.ms/MinecraftEULA"
    read -r -p "Do you accept it? [y/N] " r; [[ "$r" =~ ^[yY] ]] || { echo "EULA not accepted, stopping."; exit 1; }
  fi
  echo "eula=true" > "$DIR/server/eula.txt"
fi

if [ ! -f "$DIR/server/server.properties" ]; then
  pw=$(python3 -c 'import secrets; print(secrets.token_urlsafe(24))')
  umask 077; sed "s|@RCON_PASSWORD@|$pw|" "$DIR/config/server.properties" > "$DIR/server/server.properties"; umask 022
  echo "wrote server/server.properties (random RCON password, file mode 600)"
fi

mkdir -p "$BIN"; ln -sfn "$DIR/mc" "$BIN/mc"; echo "linked $BIN/mc"

if [ "$SYSTEMD" = yes ]; then
  U="$HOME/.config/systemd/user"; mkdir -p "$U"
  for f in minecraft.service minecraft-backup.service minecraft-backup.timer; do
    sed "s|@DIR@|$DIR|g" "$DIR/systemd/$f" > "$U/$f"
  done
  [ "$JAVA" != "$(command -v java)" ] && sed -i "/^ExecStart=/i Environment=JAVA=$JAVA" "$U/minecraft.service"
  systemctl --user daemon-reload
  systemctl --user enable --now minecraft.service minecraft-backup.timer
  echo "Started. Keep it running after logout: sudo loginctl enable-linger $USER"
fi
cat <<MSG

Next steps:
  mc status                        wait for the server to be up (first start ~30 s)
  mc cmd whitelist add <Player>    allow a player (exact Java Edition name)
  mc cmd op <Player>               give admin rights
  mc pregen 2000                   optional: pre-generate the map (see README)
Open TCP 25565 in your firewall. Never open 25575 (RCON).
MSG
