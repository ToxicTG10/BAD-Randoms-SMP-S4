#!/bin/bash
# ================================================================
#  Bad Randoms SMP — Fabric 1.21.11
# ================================================================

GRN='\033[0;32m'; CYN='\033[0;36m'; YLW='\033[1;33m'
WHT='\033[1;37m'; DIM='\033[2m'; RST='\033[0m'
RED='\033[0;31m'; BLD='\033[1m'; MAG='\033[0;35m'
BLU='\033[0;34m'

# Dynamically locate the 'mc' directory relative to where the script lives
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="$SCRIPT_DIR/$(basename "${BASH_SOURCE[0]}")"
MC_DIR="$SCRIPT_DIR/mc"
PIPE="$MC_DIR/server.stdin"
LOG="$MC_DIR/server.log"
SERVER_PID=""
MONITOR_PID=""
INTENTIONAL_STOP=0
SERVER_START_TIME=""

# ── Send command to server ───────────────────────────────────────
send_cmd() { echo "$1" > "$PIPE"; }

# ── Uptime ───────────────────────────────────────────────────────
get_uptime() {
    local now elapsed
    now=$(date +%s)
    elapsed=$((now - SERVER_START_TIME))
    printf '%02dh %02dm %02ds' $((elapsed/3600)) $(((elapsed%3600)/60)) $((elapsed%60))
}

# ── Online players (parse join/leave from log) ───────────────────
get_online_players() {
    declare -A players
    while IFS= read -r line; do
        local name
        if echo "$line" | grep -q "joined the game"; then
            name=$(echo "$line" | grep -oP '(?<=: )\S+(?= joined the game)')
            [[ -n "$name" ]] && players["$name"]=1
        elif echo "$line" | grep -qE "left the game|lost connection"; then
            name=$(echo "$line" | grep -oP '(?<=: )\S+(?= (left the game|lost connection))')
            [[ -n "$name" ]] && unset players["$name"]
        fi
    done < "$LOG"
    echo "${!players[@]}"
}

# ── Status bar ───────────────────────────────────────────────────
show_status() {
    local uptime online names count player_str
    uptime=$(get_uptime)
    online=$(get_online_players)
    read -ra names <<< "$online"
    count=${#names[@]}
    [[ $count -eq 0 ]] && player_str="${DIM}none${RST}" || player_str="${WHT}${names[*]}${RST}"
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
    echo -e "  ${CYN}⬡ Uptime: ${WHT}${uptime}${RST}  ${DIM}|${RST}  ${GRN}Online (${count}): ${player_str}"
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
}

# ── Menu ─────────────────────────────────────────────────────────
show_menu() {
    echo ""
    show_status
    echo -e "  ${WHT}  Server Controls${RST}"
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
    echo -e "  ${GRN}[1]${RST} Console       ${YLW}[2]${RST} Restart      ${RED}[3]${RST} Stop"
    echo -e "  ${MAG}[4]${RST} Announcement  ${BLU}[5]${RST} Live Log     ${CYN}[6]${RST} Performance"
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
    echo -ne "  ${WHT}Choice: ${RST}"
}

# ── Colorize a log line ───────────────────────────────────────────
colorize_line() {
    local line="$1"
    if echo "$line" | grep -qiE '\[ERROR\]|Exception|FATAL'; then
        echo -e "  ${RED}${line}${RST}"
    elif echo "$line" | grep -qiE '\[WARN\]|warning'; then
        echo -e "  ${YLW}${line}${RST}"
    elif echo "$line" | grep -qE 'joined the game'; then
        echo -e "  ${GRN}${line}${RST}"
    elif echo "$line" | grep -qE 'left the game|lost connection'; then
        echo -e "  ${RED}${line}${RST}"
    elif echo "$line" | grep -qiE 'Done \(|Server started'; then
        echo -e "  ${GRN}${BLD}${line}${RST}"
    else
        echo -e "  ${DIM}${line}${RST}"
    fi
}

# ── Console mode (shows only output from typed commands) ─────────
console_mode() {
    echo -e "\n  ${GRN}Console — type commands, 'exit' to return to menu${RST}"
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
    while true; do
        echo -ne "  ${CYN}> ${RST}"
        read -r cmd
        [[ "$cmd" == "exit" || "$cmd" == "quit" ]] && break
        [[ -z "$cmd" ]] && continue
        local before
        before=$(wc -l < "$LOG")
        send_cmd "$cmd"
        sleep 0.6
        local after
        after=$(wc -l < "$LOG")
        if [[ $after -gt $before ]]; then
            while IFS= read -r line; do
                colorize_line "$line"
            done < <(tail -n +$((before + 1)) "$LOG")
        fi
    done
    echo -e "  ${DIM}Returned to menu.${RST}"
}

# ── Announcement Mode (Broadcasts large text onto players' screens) ─
announcement_mode() {
    echo -e "\n  ${MAG}Announcement Mode — text typed here will cover players' screens.${RST}"
    echo -e "  ${DIM}Type 'exit' to return to menu.${RST}"
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
    while true; do
        echo -ne "  ${MAG}Broadcast Text > ${RST}"
        read -r msg
        [[ "$msg" == "exit" || "$msg" == "quit" ]] && break
        [[ -z "$msg" ]] && continue
        
        local before
        before=$(wc -l < "$LOG")
        
        # We clear old titles, set a red subtitle notice, and push the main text as a big bold yellow title
        send_cmd "title @a clear"
        send_cmd "title @a subtitle {\"text\":\"SERVER ANNOUNCEMENT\",\"color\":\"red\",\"italic\":true}"
        send_cmd "title @a title {\"text\":\"$msg\",\"color\":\"yellow\",\"bold\":true}"
        # Also mirror it to the regular chat box so it's logged in history
        send_cmd "say §6§l[Announcement] §f$msg"
        
        sleep 0.6
        local after
        after=$(wc -l < "$LOG")
        if [[ $after -gt $before ]]; then
            while IFS= read -r line; do
                colorize_line "$line"
            done < <(tail -n +$((before + 1)) "$LOG")
        fi
    done
    echo -e "  ${DIM}Returned to menu.${RST}"
}

# ── Log viewer (live color stream + command input) ────────────────
log_mode() {
    echo -e "\n  ${CYN}Live log — commands work here too. Type 'exit' to return to menu.${RST}"
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
    # Colorized live tail in background
    tail -n 20 -f "$LOG" | while IFS= read -r line; do
        colorize_line "$line"
    done &
    TAIL_PID=$!
    while true; do
        read -r input
        [[ "$input" == "exit" || "$input" == "quit" ]] && break
        [[ -z "$input" ]] && continue
        send_cmd "$input"
    done
    kill "$TAIL_PID" 2>/dev/null
    wait "$TAIL_PID" 2>/dev/null
    echo -e "  ${DIM}Returned to menu.${RST}"
}

# ── Crash monitor ─────────────────────────────────────────────────
crash_monitor() {
    while kill -0 "$SERVER_PID" 2>/dev/null; do
        sleep 3
    done
    [[ $INTENTIONAL_STOP -eq 1 ]] && return
    local online names count player_str
    online=$(get_online_players)
    read -ra names <<< "$online"
    count=${#names[@]}
    [[ $count -eq 0 ]] && player_str="none" || player_str="${names[*]}"
    echo ""
    echo -e "  ${RED}${BLD}⚠  Server crashed or stopped unexpectedly!${RST}"
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
    echo -e "  ${YLW}Players online at time of crash: ${WHT}${player_str}${RST}"
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
    echo -e "  ${YLW}Last 100 lines of log:${RST}"
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
    tail -n 100 "$LOG" | while IFS= read -r line; do
        colorize_line "$line"
    done
    echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
    echo -e "  ${WHT}Press Enter to exit.${RST}"
    read -r
    exit 1
}

# ── Main menu loop ────────────────────────────────────────────────
menu_loop() {
    while true; do
        show_menu
        read -r choice
        case "$choice" in
            1) console_mode ;;
            2)
                echo -e "\n  ${YLW}Restarting server...${RST}"
                send_cmd "say §cServer restarting in 5 seconds..."
                sleep 5
                INTENTIONAL_STOP=1
                send_cmd "stop"
                echo -e "  ${DIM}Waiting for server to stop...${RST}"
                wait "$SERVER_PID" 2>/dev/null
                kill "$MONITOR_PID" 2>/dev/null
                exec bash "$SCRIPT_PATH"
                ;;
            3)
                echo -e "\n  ${RED}Stopping server...${RST}"
                send_cmd "say §cServer shutting down..."
                sleep 2
                INTENTIONAL_STOP=1
                send_cmd "stop"
                kill "$MONITOR_PID" 2>/dev/null
                echo -e "  ${DIM}Server stopped.${RST}"
                exit 0
                ;;
            4) announcement_mode ;;
            5) log_mode ;;
            6)
                echo -e "\n  ${MAG}Opening Glances — press 'q' to return to menu${RST}"
                sleep 1
                glances
                ;;
            *) echo -e "  ${RED}Invalid choice${RST}" ;;
        esac
    done
}

# ════════════════════════════════════════════════════════════════
#  MAIN
# ════════════════════════════════════════════════════════════════
clear

echo -e "${YLW}"
cat << 'EOF'
  ██████╗  █████╗ ██████╗      ██████╗  █████╗ ███╗   ██╗██████╗  ██████╗ ███╗   ███╗███████╗
  ██╔══██╗██╔══██╗██╔══██╗     ██╔══██╗██╔══██╗████╗  ██║██╔══██╗██╔═══██╗████╗ ████║██╔════╝
  ██████╔╝███████║██║  ██║     ██████╔╝███████║██╔██╗ ██║██║  ██║██║   ██║██╔████╔██║███████╗
  ██╔══██╗██╔══██║██║  ██║     ██╔══██╗██╔══██║██║╚██╗██║██║  ██║██║   ██║██║╚██╔╝██║╚════██║
  ██████╔╝██║  ██║██████╔╝     ██║  ██║██║  ██║██║ ╚████║██████╔╝╚██████╔╝██║ ╚═╝ ██║███████║
  ╚═════╝ ╚═╝  ╚═╝╚═════╝      ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═══╝╚═════╝  ╚═════╝ ╚═╝     ╚═╝╚══════╝
EOF
echo -e "${RST}"
echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
echo -e "  ${CYN}⬡  Fabric 1.21.11${RST}  ${DIM}|${RST}  ${MAG}SMP Edition${RST}  ${DIM}|${RST}  RAM: ${GRN}5800MB${RST}  ${DIM}|${RST}  ${DIM}Detach: Ctrl+A then D${RST}"
echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
echo ""

# Navigate to the local mc directory safely
cd "$MC_DIR" || { echo -e "  ${RED}✗ ERROR:${RST} Could not cd to $MC_DIR"; exit 1; }
[[ ! -f "server.jar" ]] && { echo -e "  ${RED}✗ ERROR:${RST} server.jar not found in $MC_DIR"; exit 1; }

# ── Create named pipe for stdin ──────────────────────────────────
rm -f "$PIPE"
mkfifo "$PIPE"
> "$LOG"

# Starting server immediately in background
java -Xms2G -Xmx5800M \
  -XX:+UseG1GC \
  -XX:+ParallelRefProcEnabled \
  -XX:MaxGCPauseMillis=200 \
  -XX:+UnlockExperimentalVMOptions \
  -XX:+DisableExplicitGC \
  -XX:+AlwaysPreTouch \
  -XX:G1NewSizePercent=30 \
  -XX:G1MaxNewSizePercent=40 \
  -XX:G1HeapRegionSize=8M \
  -XX:G1ReservePercent=20 \
  -XX:G1HeapWastePercent=5 \
  -XX:G1MixedGCCountTarget=4 \
  -XX:InitiatingHeapOccupancyPercent=15 \
  -XX:G1MixedGCLiveThresholdPercent=90 \
  -XX:G1RSetUpdatingPauseTimePercent=5 \
  -XX:SurvivorRatio=32 \
  -XX:+PerfDisableSharedMem \
  -XX:MaxTenuringThreshold=1 \
  -jar server.jar nogui < "$PIPE" >> "$LOG" 2>&1 &
SERVER_PID=$!
SERVER_START_TIME=$(date +%s)

# Keep pipe open so server doesn't get EOF
exec 3>"$PIPE"

# ── Start crash monitor in background ────────────────────────────
crash_monitor &
MONITOR_PID=$!

echo ""
echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
echo -e "  ${CYN}Server starting — live log:${RST}"
echo -e "  ${DIM}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
echo ""

tail -f "$LOG" | while IFS= read -r line; do
    colorize_line "$line"
    if echo "$line" | grep -q "Done"; then
        break
    fi
done

echo ""
echo -e "  ${GRN}✓ Server ready!${RST}"
echo -e "  ${YLW}⚡ Server running  ${DIM}RAM: 5800MB  |  Port: 25565${RST}"
menu_loop