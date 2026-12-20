#!/usr/bin/env bash
# Runs in the emulator's container, for bed.sh: installs dist/<port>.zip in
# /dev/shm (32-bit readdir under qemu fails on other file systems), with the
# port's game, the bed for its framework and the probes asked for, then runs
# the engine and keeps its log and the port's logs in /out.
#   /repo  the repository, read-only        /out  the run's results
# shellcheck source=engine/build/lib.sh
source /repo/engine/build/lib.sh
PROFILES="" PORT_DIR=""
# shellcheck disable=SC1090
source "/repo/ports/$BED_PORT/port.env"
bed=""
for profile in $PROFILES; do
    [[ -f /repo/engine/test/emulator/$profile.rb ]] && { bed=/repo/engine/test/emulator/$profile.rb; break; }
done
[[ -n $bed ]] || die "no bed in engine/test/emulator/ for the port's profiles: ${PROFILES:-none}"
find /out -mindepth 1 -delete
STAGE=/dev/shm/bed
rm -rf "$STAGE"
mkdir -p "$STAGE"
unzip -q "/repo/dist/$BED_PORT.zip" -d "$STAGE"
P="$STAGE/ports/$PORT_DIR"
rm -rf "$P/game"
cp -a "/repo/ports/$BED_PORT/game" "$P/game"
mkdir -p "$P/logs"
fixes="$P/r36s/fixes"
[[ ${BED_FIXES:-1} == 1 ]] || find "$fixes" -name '*.rb' -delete
for fix in ${BED_SKIP:-}; do
    [[ -f $fixes/$fix ]] || die "BED_SKIP: the port has no fixes/$fix"
    rm "$fixes/$fix"
done
# The probes load after the bed, which they may time
cp "$bed" "$fixes/99_bed.rb"
for probe in ${BED_EXTRA:-}; do cp "/repo/$probe" "$fixes/99_probe_$(basename "$probe")"; done
cd "$P"
export SDL_VIDEODRIVER=offscreen LIBGL_ALWAYS_SOFTWARE=1 ALSOFT_DRIVERS=null MKXPZ_FRAME_STATS=1 BED_OUT=/out
start=$(date +%s)
# The system's libraries first: Mesa needs a newer libstdc++ than the
# engine's. The engine finds the rest in engine/lib32 (its RUNPATH).
timeout "${BED_TIMEOUT:-1800}" qemu-arm -L / -E LD_LIBRARY_PATH=/usr/lib/arm-linux-gnueabihf engine/mkxp-z \
    > /out/mkxp-z.log 2>&1 || echo "engine exit $?" >> /out/mkxp-z.log
echo "wall $(($(date +%s) - start)) s" >> /out/mkxp-z.log
cp -f logs/* /out/ 2> /dev/null || true
