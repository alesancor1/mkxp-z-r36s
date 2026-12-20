#!/usr/bin/env bash
# engine/test/emulator/bed.sh <port> <run> [BED_...=value...]: plays the
# port's game in the emulator, with the port as dist/<port>.zip packages it
# (README.md here). Results go to .work/emulator/runs/<run>/.
# shellcheck source=engine/build/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../build/lib.sh"
[[ $# -ge 2 ]] || die "usage: engine/test/emulator/bed.sh <port> <run> [BED_...=value...]"
PORT=$1 RUN=$2
shift 2
IMAGE="mkxp-z-r36s-emulator:$(sha256sum "$ROOT/engine/test/emulator/Dockerfile" | cut -c1-12)"
docker image inspect "$IMAGE" > /dev/null 2>&1 || die "no emulator image: run make tools"
[[ -f $ROOT/ports/$PORT/port.env ]] || die "no port ports/$PORT/"
[[ -f $ROOT/dist/$PORT.zip ]] || die "no dist/$PORT.zip: run make $PORT"
[[ -f $ROOT/ports/$PORT/game/Game.ini ]] || die "no game in ports/$PORT/game/"
[[ $RUN =~ ^[A-Za-z0-9._-]+$ ]] || die "run names are letters, digits, dots, dashes and underscores: $RUN"
envs=(-e "BED_PORT=$PORT")
for option in "$@"; do
    [[ $option =~ ^(BED|R36S)_[A-Z0-9_]+= ]] || die "not a BED_ or R36S_ setting: $option"
    envs+=(-e "$option")
done
OUT="$WORK/emulator/runs/$RUN"
mkdir -p "$OUT"
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp --shm-size=1500m "${envs[@]}" \
    -v "$ROOT:/repo:ro" -v "$OUT:/out" "$IMAGE" bash /repo/engine/test/emulator/run.sh
echo "${OUT#"$ROOT"/}: $(tail -1 "$OUT/mkxp-z.log" 2> /dev/null)"
