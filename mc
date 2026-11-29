#!/usr/bin/env python3
"""mc: control the Minecraft server (systemd user service + local RCON).
  mc status | start | stop | restart | logs
  mc cmd <minecraft command...>      e.g. mc cmd whitelist add PlayerName
  mc backup                          compressed world backup (keeps the last 7)
  mc pregen [radius]                 pre-generate the overworld with Chunky (default 2000 blocks)
  mc mem [seconds]                   log players + memory every 20 s (default 4 h) to measurements/
"""
import glob, os, socket, struct, subprocess, sys, time
ROOT = os.path.dirname(os.path.realpath(__file__))
SRV = os.path.join(ROOT, "server"); BK = os.path.join(ROOT, "backups")

def props():
    d = {}
    for line in open(os.path.join(SRV, "server.properties"), encoding="utf-8"):
        if "=" in line and not line.startswith("#"):
            k, v = line.rstrip("\n").split("=", 1); d[k] = v
    return d

def rcon(cmd):
    p = props()
    s = socket.create_connection(("127.0.0.1", int(p["rcon.port"])), timeout=10)
    def send(i, t, body):
        b = body.encode() + b"\x00\x00"
        s.sendall(struct.pack("<iii", len(b) + 8, i, t) + b)
    def recv():
        n = struct.unpack("<i", s.recv(4))[0]; data = b""
        while len(data) < n: data += s.recv(n - len(data))
        i, _ = struct.unpack("<ii", data[:8]); return i, data[8:-2].decode(errors="replace")
    send(1, 3, p["rcon.password"])
    if recv()[0] == -1: sys.exit("RCON: password refused")
    send(2, 2, cmd); out = recv()[1]; s.close(); return out

def sc(*a): return subprocess.call(["systemctl", "--user", *a])
def active(): return subprocess.call(["systemctl", "--user", "-q", "is-active", "minecraft"]) == 0

def backup():
    os.makedirs(BK, exist_ok=True)
    on = active()
    if on: rcon("save-off"); rcon("save-all flush"); time.sleep(3)
    try:
        f = os.path.join(BK, time.strftime("world-%Y%m%d-%H%M%S.tar.zst"))
        subprocess.check_call(["tar", "--zstd", "-cf", f, "-C", SRV, "world"])
    finally:
        if on: rcon("save-on")
    for old in sorted(glob.glob(os.path.join(BK, "world-*.tar.zst")))[:-7]: os.remove(old)
    print("Backup:", f, f"({os.path.getsize(f)/1e6:.1f} MB)")

def show(prop):
    out = subprocess.run(["systemctl", "--user", "show", "minecraft", "-p", prop, "--value"],
                         capture_output=True, text=True).stdout.strip()
    return int(out) if out.isdigit() else 0

def mem(seconds):
    d = os.path.join(ROOT, "measurements"); os.makedirs(d, exist_ok=True)
    f = os.path.join(d, time.strftime("ram-%Y%m%d-%H%M.csv"))
    with open(f, "w") as o: o.write("time,players,service_MB\n")
    print("Writing", f, "(Ctrl+C to stop)")
    end = time.time() + seconds
    while time.time() < end:
        try: players = rcon("list").split()[2]
        except (OSError, IndexError): players = "?"
        with open(f, "a") as o:
            o.write(f"{time.strftime('%H:%M:%S')},{players},{show('MemoryCurrent') // 1048576}\n")
        time.sleep(20)

a = sys.argv[1:] or ["status"]
if a[0] == "status":
    sc("status", "--no-pager", "-n", "0", "minecraft")
    try: print(rcon("list"))
    except OSError: print("(RCON unreachable: server stopped or still starting)")
elif a[0] in ("start", "stop", "restart"): sys.exit(sc(a[0], "minecraft"))
elif a[0] == "logs": os.execvp("tail", ["tail", "-n", "60", "-f", os.path.join(SRV, "logs/latest.log")])
elif a[0] == "cmd" and len(a) > 1: print(rcon(" ".join(a[1:])))
elif a[0] == "backup": backup()
elif a[0] == "pregen":
    r = a[1] if len(a) > 1 else "2000"
    for c in ("chunky world minecraft:overworld", "chunky center 0 0", f"chunky radius {r}", "chunky start"):
        print(rcon(c))
    print("Progress: mc cmd chunky progress   (pause: mc cmd chunky pause)")
elif a[0] == "mem":
    try: mem(int(a[1]) if len(a) > 1 else 4 * 3600)
    except KeyboardInterrupt: pass
else: print(__doc__)
