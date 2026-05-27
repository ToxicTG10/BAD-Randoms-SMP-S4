#!/bin/bash

# ─────────────────────────────────────────
#   Minecraft Fabric Server Start Script
#   Platform: Ubuntu / GitHub Codespaces
#   Tunnel:   playit.gg
# ─────────────────────────────────────────

JAR="fabric-server-mc.1.21.1-loader.0.19.2-launcher.1.1.1.jar"
RAM_MIN="2G"
RAM_MAX="5632M"  # 5.5GB

# JVM flags (optimized for Fabric + modded)
JVM_FLAGS=(
  "-Xms${RAM_MIN}"
  "-Xmx${RAM_MAX}"
  "-XX:+UseG1GC"
  "-XX:+ParallelRefProcEnabled"
  "-XX:MaxGCPauseMillis=200"
  "-XX:+UnlockExperimentalVMOptions"
  "-XX:+DisableExplicitGC"
  "-XX:+AlwaysPreTouch"
  "-XX:G1NewSizePercent=30"
  "-XX:G1MaxNewSizePercent=40"
  "-XX:G1HeapRegionSize=8M"
  "-XX:G1ReservePercent=20"
  "-XX:G1HeapWastePercent=5"
  "-XX:G1MixedGCCountTarget=4"
  "-XX:InitiatingHeapOccupancyPercent=15"
  "-XX:G1MixedGCLiveThresholdPercent=90"
  "-XX:G1RSetUpdatingPauseTimePercent=5"
  "-XX:SurvivorRatio=32"
  "-XX:+PerfDisableSharedMem"
  "-XX:MaxTenuringThreshold=1"
  "-Dusing.aikars.flags=https://mcflags.emc.gs"
  "-Daikars.new.flags=true"
)

# ── Checks ────────────────────────────────

if ! command -v java &> /dev/null; then
  echo "[ERROR] Java is not installed or not in PATH."
  echo "  Run: sudo apt install openjdk-21-jre-headless"
  exit 1
fi

if [ ! -f "$JAR" ]; then
  echo "[ERROR] Server jar not found: $JAR"
  echo "  Make sure '$JAR' is in the same directory as this script."
  exit 1
fi

# Accept EULA automatically if not already accepted
if [ ! -f "eula.txt" ] || ! grep -q "eula=true" eula.txt; then
  echo "eula=true" > eula.txt
  echo "[INFO] EULA accepted."
fi

# ── Start playit tunnel in background ────

if command -v playit &> /dev/null; then
  echo "[INFO] Starting playit tunnel..."
  playit &
  PLAYIT_PID=$!
  echo "[INFO] playit PID: $PLAYIT_PID"
else
  echo "[WARN] playit not found in PATH — skipping tunnel."
  echo "  Download from: https://playit.gg/download"
fi

# ── Start server ──────────────────────────

echo ""
echo "========================================"
echo "  Starting Minecraft Fabric Server"
echo "  RAM: ${RAM_MIN} - ${RAM_MAX}"
echo "========================================"
echo ""

java "${JVM_FLAGS[@]}" -jar "$JAR" nogui --universe /workspaces/BAD-Randoms-SMP-S4

# ── Cleanup on exit ───────────────────────

if [ -n "$PLAYIT_PID" ]; then
  echo "[INFO] Stopping playit tunnel..."
  kill "$PLAYIT_PID" 2>/dev/null
fi

echo "[INFO] Server stopped."
