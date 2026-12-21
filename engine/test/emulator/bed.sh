#!/usr/bin/env bash
# engine/test/emulator/bed.sh <port> <run> [<scenario>] [BED_...=value...]:
# plays the port's game in the emulator, with the port as dist/<port>.zip
# packages it (README.md here), in one of the port's scenarios,
# ports/<port>/test/emulator/<scenario>.env, if named. Settings given after
# it take the place of the scenario's. Results go to .work/emulator/runs/<run>/.
# shellcheck source=engine/build/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../build/lib.sh"
[[ $# -ge 2 ]] || die "usage: engine/test/emulator/bed.sh <port> <run> [<scenario>] [BED_...=value...]"
PORT=$1 RUN=$2
shift 2
IMAGE="mkxp-z-r36s-emulator:$(sha256sum "$ROOT/engine/test/emulator/Dockerfile" | cut -c1-12)"
docker image inspect "$IMAGE" > /dev/null 2>&1 || die "no emulator image: run make tools"
[[ -f $ROOT/ports/$PORT/port.env ]] || die "no port ports/$PORT/"
[[ -f $ROOT/ports/$PORT/game/Game.ini ]] || die "no game in ports/$PORT/game/"
[[ $RUN =~ ^[A-Za-z0-9._-]+$ ]] || die "run names are letters, digits, dots, dashes and underscores: $RUN"
settings=()
if [[ $# -gt 0 && $1 != *=* ]]; then
    scenario="ports/$PORT/test/emulator/$1.env"
    [[ -f $ROOT/$scenario ]] || die "no scenario $scenario"
    # One setting a line, as on the command line; # starts a comment
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        [[ $line =~ ^[[:space:]]*(#.*)?$ ]] || settings+=("$line")
    done < "$ROOT/$scenario"
    shift
fi
# The last value given for a setting is the one the run gets
declare -A value=()
names=()
for setting in "${settings[@]}" "$@"; do
    [[ $setting =~ ^((BED|R36S)_[A-Z0-9_]+)= ]] || die "not a BED_ or R36S_ setting: $setting"
    name=${BASH_REMATCH[1]}
    [[ -v "value[$name]" ]] || names+=("$name")
    value[$name]=${setting#*=}
done
zip=${value[BED_ZIP]:-dist/$PORT.zip}
[[ -f $ROOT/$zip ]] || die "no $zip: run make $PORT, or give BED_ZIP a zip in the repository"
envs=(-e "BED_PORT=$PORT")
for name in "${names[@]}"; do envs+=(-e "$name=${value[$name]}"); done
OUT="$WORK/emulator/runs/$RUN"
mkdir -p "$OUT"
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp --shm-size=1500m "${envs[@]}" \
    -v "$ROOT:/repo:ro" -v "$OUT:/out" "$IMAGE" bash /repo/engine/test/emulator/run.sh
echo "${OUT#"$ROOT"/}: $(tail -1 "$OUT/mkxp-z.log" 2> /dev/null)"
