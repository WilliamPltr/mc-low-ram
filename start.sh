#!/bin/bash
# Starts the server (called by systemd). Override with env vars: JAVA, XMS, XMX.
# Low starting heap + periodic GC + free-ratio limits = the JVM hands memory back to the OS when idle.
cd "$(dirname "$0")/server" || exit 1
exec "${JAVA:-java}" -Xms"${XMS:-512M}" -Xmx"${XMX:-3G}" \
  -XX:G1PeriodicGCInterval=60000 -XX:MinHeapFreeRatio=10 -XX:MaxHeapFreeRatio=30 \
  -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+UnlockExperimentalVMOptions \
  -XX:+DisableExplicitGC -XX:G1NewSizePercent=30 -XX:G1MaxNewSizePercent=40 -XX:G1HeapRegionSize=8M \
  -XX:G1ReservePercent=20 -XX:G1HeapWastePercent=5 -XX:G1MixedGCCountTarget=4 \
  -XX:InitiatingHeapOccupancyPercent=15 -XX:G1MixedGCLiveThresholdPercent=90 \
  -XX:SurvivorRatio=32 -XX:+PerfDisableSharedMem \
  -XX:MaxTenuringThreshold=1 -XX:+UseStringDeduplication \
  -jar server.jar nogui
