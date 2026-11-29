# mc-low-ram

[![ci](https://github.com/WilliamPltr/mc-low-ram/actions/workflows/ci.yml/badge.svg)](https://github.com/WilliamPltr/mc-low-ram/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Minecraft 26.3](https://img.shields.io/badge/Minecraft-26.3-62B47A)
![Java 25+](https://img.shields.io/badge/Java-25%2B-orange)
![Fabric](https://img.shields.io/badge/loader-Fabric-DBD0B4)
![Idle RAM ~650 MB](https://img.shields.io/badge/idle%20RAM-~650%20MB-brightgreen)

A small Minecraft: Java Edition server for a few friends that **idles at about 650 MB of RAM** instead of the
usual 2 to 6 GB, while keeping **vanilla gameplay**.

It's Fabric with performance mods, JVM flags that give memory back to the system, and a few settings that keep
the loaded area small. It also comes with an install script, systemd user units, daily backups and a small `mc`
command.

Not an official Minecraft product. Not approved by or associated with Mojang or Microsoft.

## Measured results

Measured on an Oracle Cloud Ampere A1 VM (2 ARM cores, 12 GB RAM, slow network disk), Minecraft 26.3, Java 25:

| Situation | Memory used by the server |
|---|---|
| Before the tuning (`-Xms2G -Xmx3G`), no player | ~2.5 GB |
| After the tuning, no player | 640 to 675 MB |
| 1 player, just after joining | 840 MB |

Pre-generating a 2,000-block radius (63,001 chunks) took 39 min 42 s on that VM and gave a 628 MB world.

The table only shows a short test with one player. With two players spread far apart, expect roughly 1.5 to
2 GB at peak (an estimate, not a measurement). Measure your own server with `mc mem` (see below).

## Why it uses so little memory

1. **No up-front reservation.** Many hosts start Java with `-Xms` equal to `-Xmx` (for example `-Xms6G -Xmx6G`),
   so the JVM holds all of it even when nobody plays. Here the heap starts at 512 MB and grows only when needed
   (the max stays at 3 GB).
2. **The JVM gives memory back.** `-XX:G1PeriodicGCInterval=60000` runs a collection after a minute without one,
   and `-XX:MinHeapFreeRatio=10 -XX:MaxHeapFreeRatio=30` let G1 shrink the heap and return the free part to the OS.
   By default the JVM keeps whatever it once took.
3. **Optimisation mods**, server-side only, no gameplay change:
   [FerriteCore](https://modrinth.com/mod/ferritecore) (much less memory for block states and models),
   [Lithium](https://modrinth.com/mod/lithium) (faster game logic),
   [Krypton](https://modrinth.com/mod/krypton) (lighter networking).
4. **A pre-generated map.** Generating new terrain is what costs the most memory and CPU. With
   [Chunky](https://modrinth.com/mod/chunky) the world is generated once, in advance. While you play, the server
   mostly reads existing chunks.
5. **Less to load.** `view-distance=8` and `simulation-distance=8`, a handful of players, no heavy plugins, and
   `pause-when-empty-seconds=60` (the world stops ticking a minute after the last player leaves).

Other settings: `sync-chunk-writes=false` (better on slow disks), the G1 flags from Aikar's well-known set, and
systemd `MemoryMax=4G` as a hard ceiling.

## Requirements

- Linux with systemd (tested on Ubuntu 26.04, arm64; x86_64 works the same).
- Java 25 or newer (`sudo apt-get install openjdk-25-jre-headless`), plus `curl`, `python3`, `tar`, `zstd`.
- TCP port 25565 open in your firewall.
- Every player needs a Microsoft account that owns Minecraft: Java Edition (`online-mode=true`).

## Install

```bash
git clone https://github.com/WilliamPltr/mc-low-ram.git
cd mc-low-ram
./install.sh                         # asks you to accept the Minecraft EULA
sudo loginctl enable-linger "$USER"  # keep the server running after you log out
mc cmd whitelist add <PlayerName>
mc pregen 2000                       # optional, recommended
```

`install.sh` downloads the Fabric server launcher and the mods listed in [`mods.lock`](mods.lock) from their
official sources (meta.fabricmc.net and Modrinth) and checks each file's SHA-512. On the first run it writes
`server/server.properties` from [`config/server.properties`](config/server.properties) with a random RCON
password (file mode 600). It never overwrites an existing config. It then installs the systemd user units and
links `mc` into `~/.local/bin` (`--bin-dir DIR` to change it, `--no-systemd` to skip the units).

The Minecraft server jar and the mods are not stored in this repository: Mojang's EULA forbids redistributing the
server, so it is downloaded on your machine.

## Usage

| Command | What it does |
|---|---|
| `mc status` | service state and players online |
| `mc start` / `stop` / `restart` | control the service |
| `mc logs` | follow the server log |
| `mc cmd <command>` | run a console command, e.g. `mc cmd whitelist add Steve`, `mc cmd op Steve` |
| `mc backup` | compressed world backup in `backups/` (the last 7 are kept; also runs daily at 05:00) |
| `mc pregen [radius]` | pre-generate the overworld around 0,0 (default 2000 blocks) |
| `mc mem [seconds]` | log players and memory every 20 s to `measurements/` (default 4 h) |

Change the memory ceiling without editing files: `systemctl --user edit minecraft`, then add
`[Service]` and `Environment=XMX=2G` (or `XMS=`, `JAVA=`).

## Joining the server

Players use the exact same Minecraft version as the server (26.3 here). No client mod is needed.

- **The official Minecraft Launcher** works as usual: Multiplayer > Add Server > your server's address.
- **[Sunrise Launcher](https://playsunrise.net/download)** also works: we tested it on macOS, and it also works on
  Windows. Sunrise is a community project (a Rust rewrite of Minecraft: Java Edition, not affiliated with Mojang).
  It still needs a Microsoft account that owns Java Edition. Download it only from
  [playsunrise.net](https://playsunrise.net) or [github.com/sunrise-org](https://github.com/sunrise-org):
  copies of the project exist under other GitHub accounts.

## Security

- `online-mode=true` + whitelist: only accounts you add can join.
- RCON (port 25575) is used locally by `mc`. Minecraft has no option to bind it to localhost only, so it relies
  on your firewall: **never open 25575**. The password is random and stays in `server/server.properties`.
- Everything runs as your user, not root.

## Updating Minecraft

Wait until Fabric API, Lithium, FerriteCore, Krypton and Chunky are released for the new version. Then update
`mods.lock` (file names, SHA-512 and URLs from Modrinth, and the Fabric meta URL for the server launcher), and run
`mc backup && ./install.sh && mc restart`. Players must switch to the same version.

## Uninstall

`./uninstall.sh` stops and removes the systemd units and the `mc` link. It deletes the world and the backups only
if you type `delete`. Java and firewall rules are left as they are.

## Licence

MIT for the scripts and configs in this repository ([LICENSE](LICENSE)). The mods keep their own licences:
Fabric API (Apache 2.0), Lithium (LGPL 3.0), FerriteCore (MIT), Krypton (LGPL 3.0), Chunky (MIT).
Minecraft is a trademark of Mojang/Microsoft.
