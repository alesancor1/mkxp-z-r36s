# shellcheck shell=bash
# Runs mkxp-z on ArkOS, for a port's launcher: the script in /roms/ports that
# EmulationStation starts, ports/<id>/launcher.sh in the repository. The
# launcher sources this file from its port's engine/ folder, which moves into
# the port folder and starts logs/mkxp-z.log, then calls:
#
#   performance    CPU and GPU at full speed until the game quits
#   zram <MB>      that much compressed swap until the game quits
#   menu_image <file>  the game's <file> (in game/) as its picture in Ports
#   play           the game in game/; SELECT+START quits
#
# controls.txt in the port folder sets what each button does: the first start
# copies the port's defaults there from r36s/, and updates leave it alone.
# Optional empty files there:
#   debug             verbose SDL log + CPU/temperature/memory samples in logs/
#   profile           per-second frame timings in logs/ (timing slows it a little)
#   fps               only the engine's frame stats in logs/mkxp-z.log, which
#                     cost next to nothing: the frame rate as players get it
#   no-zram           no compressed swap
#   no-text-batching  text drawn one call at a time, as before (slower menus)
#   no-sprite-batching  sprites drawn one call each, as before (slower maps)

PORT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PORT" || exit 1
mkdir -p logs
LOG="$PORT/logs/mkxp-z.log"
[ -f "$LOG" ] && mv -f "$LOG" "$PORT/logs/mkxp-z.prev.log"
echo "=== $(date '+%F %T') $(basename "$0" .sh) ===" > "$LOG"

# Ports do not run as root on ArkOS; system tweaks go through passwordless
# sudo when available and are skipped otherwise.
if [ "$(id -u)" = 0 ]; then SU=""; elif sudo -n true 2>/dev/null; then SU="sudo -n"; else SU="none"; fi
as_root() { [ "$SU" != none ] && $SU sh -c "$1" 2>/dev/null; }
put() { { echo "$1" > "$2"; } 2>/dev/null || as_root "echo '$1' > '$2'"; }

# What performance and zram changed, put back when the launcher exits.
SAVED_GOV=""
ZRAM_MINE=0
cleanup() {
    while IFS='|' read -r f old; do [ -n "$f" ] && put "$old" "$f"; done <<< "$SAVED_GOV"
    [ "$ZRAM_MINE" = 1 ] && as_root "swapoff /dev/zram0"
    sync
}
trap cleanup EXIT

performance() {
    local f old
    for f in /sys/devices/system/cpu/cpufreq/policy*/scaling_governor /sys/class/devfreq/*/governor; do
        [ -f "$f" ] || continue
        old=$(cat "$f" 2>/dev/null)
        [ "$old" = performance ] && continue
        put performance "$f" && SAVED_GOV="$SAVED_GOV$f|$old"$'\n'
    done
}

zram() {   # <MB>: the console has 1 GB of memory and no swap
    local mb=$1
    if [ ! -f no-zram ] && [ "$SU" != none ] \
       && [ "$(awk '/^SwapTotal:/{print $2}' /proc/meminfo)" = 0 ]; then
        [ -e /sys/block/zram0 ] || { as_root "modprobe zram num_devices=1"; sleep 1; }
        if [ -e /sys/block/zram0 ]; then
            as_root "swapoff /dev/zram0; echo 1 > /sys/block/zram0/reset; echo lz4 > /sys/block/zram0/comp_algorithm"
            as_root "echo $((mb * 1024 * 1024)) > /sys/block/zram0/disksize && mkswap /dev/zram0 >/dev/null && swapon /dev/zram0"
            if grep -q zram0 /proc/swaps; then
                ZRAM_MINE=1
                as_root "echo 100 > /proc/sys/vm/swappiness; echo 0 > /proc/sys/vm/page-cluster"
            fi
        fi
    fi
    echo "zram: $([ $ZRAM_MINE = 1 ] && echo "$mb MB" || echo off)" >> "$LOG"
}

# --- Engine environment -------------------------------------------------------
export LD_LIBRARY_PATH="$PORT/engine/lib32${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export SDL_VIDEODRIVER=kmsdrm
# Ruby GC: start with a bigger heap and keep more free slots, so the
# allocation-heavy game scripts trigger fewer collections.
export RUBY_GC_HEAP_INIT_SLOTS=${RUBY_GC_HEAP_INIT_SLOTS:-600000}
export RUBY_GC_HEAP_FREE_SLOTS=${RUBY_GC_HEAP_FREE_SLOTS:-100000}
export RUBY_GC_MALLOC_LIMIT=${RUBY_GC_MALLOC_LIMIT:-33554432}
[ -f debug ] && export MKXPZ_SDL_DEBUG=1
[ -f profile ] && export MKXPZ_FRAME_STATS=1 R36S_PROFILE=1
[ -f fps ] && export MKXPZ_FRAME_STATS=1
[ -f controls.txt ] || cp r36s/controls.txt controls.txt 2>/dev/null
[ -f controls.txt ] && export MKXPZ_CONTROLS="$PORT/controls.txt"
[ -f no-text-batching ] && export MKXPZ_TEXT_BATCH=0
[ -f no-sprite-batching ] && export MKXPZ_SPRITE_BATCH=0

sample() {   # every 5 s: temperature, CPU MHz, CPU % of the game, free memory, swap used
    local pid=$1 s=0 prev now hz zone
    hz=$(getconf CLK_TCK); zone=$(ls /sys/class/thermal/thermal_zone*/temp | head -1)
    prev=$(awk '{print $14+$15}' "/proc/$pid/stat")
    echo "# s temp_C cpu_MHz cpu_% mem_avail_MB swap_used_MB" > logs/perf.log
    while [ -d "/proc/$pid" ]; do
        sleep 5; s=$((s + 5))
        now=$(awk '{print $14+$15}' "/proc/$pid/stat" 2>/dev/null) || break
        echo "$s $(( $(cat "$zone") / 1000 )) $(( $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq) / 1000 ))" \
             "$(( (now - prev) * 100 / (5 * hz) ))" \
             "$(awk '/^MemAvailable:/{a=$2} /^SwapTotal:/{t=$2} /^SwapFree:/{f=$2} END{print int(a/1024), int((t-f)/1024)}' /proc/meminfo)" >> logs/perf.log
        prev=$now
    done
}

run_engine() {   # [<VAR=value>...]: extra environment, e.g. ALSOFT_DRIVERS=null
    env "$@" ./engine/mkxp-z >> "$LOG" 2>&1 &
    GAME=$!
    [ -f debug ] && { sample "$GAME" & }
    wait "$GAME"
}

menu_image() {   # <file in game/>: EmulationStation shows images/<launcher>-image.png
    # ArkOS's EmulationStation shows /roms/ports/images/<launcher name>-image.png
    # (or .jpg) for a port with no image of its own in gamelist.xml. The
    # picture comes from the player's game, so no zip carries it, and one
    # already there, the player's own, stays.
    local images name
    images="$(dirname "$(readlink -f "$0")")/images" name=$(basename "$0" .sh)
    [ -f "game/$1" ] || return 0
    [ -f "$images/$name-image.png" ] || [ -f "$images/$name-image.jpg" ] && return 0
    mkdir -p "$images" && cp "game/$1" "$images/$name-image.png" \
        && echo "menu image: $images/$name-image.png, from game/$1" >> "$LOG"
}

play() {
    if [ -z "$(find game/ -maxdepth 1 -iname game.ini 2>/dev/null)" ]; then
        echo "No game in $PORT/game/: copy the game's files there (Game.ini, Data/, ...)" >> "$LOG"
        return 1
    fi
    run_engine
    # No usable sound card: retry once with silent audio rather than not starting.
    if grep -qF "Could not detect an available audio device" "$LOG"; then
        echo "=== retrying without audio ===" >> "$LOG"
        run_engine ALSOFT_DRIVERS=null
    fi
}
