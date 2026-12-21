#!/usr/bin/env bash
# engine/test/emulator/compare.sh <port> <scenario> <fix.rb>... [BED_...=value...]
# engine/test/emulator/compare.sh <port> <scenario> <older zip> [BED_...=value...]
# Plays one of the port's scenarios, ports/<port>/test/emulator/<scenario>.env,
# twice at once: without the fixes named, or from an older zip of the port
# kept in the repository (in .work/), and as dist/<port>.zip has it. Both
# record every sprite shown and every event each frame, and the objects the
# game makes, timing nothing; then compare.rb says what differs (README.md
# here). The runs are .work/emulator/runs/<scenario>-without and -with.
# shellcheck source=engine/build/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../build/lib.sh"
usage="usage: engine/test/emulator/compare.sh <port> <scenario> <fix.rb>... | <older zip> [BED_...=value...]"
[[ $# -ge 3 ]] || die "$usage"
PORT=$1 SCENARIO=$2
shift 2
BUILD_IMAGE="mkxp-z-r36s-build:$(sha256sum "$ROOT/engine/build/Dockerfile" | cut -c1-12)"
docker image inspect "$BUILD_IMAGE" > /dev/null 2>&1 || die "no build image: run make $PORT"
skip=() zip="" settings=()
for arg in "$@"; do
    case $arg in
        *=*) settings+=("$arg") ;;
        *.zip)
            zip=$(realpath -m "$arg")
            zip=${zip#"$ROOT"/}
            [[ $zip != /* ]] || die "the older zip must be in the repository, such as in .work/: $arg"
            ;;
        *) skip+=("$arg") ;;
    esac
done
[[ -n $zip || ${#skip[@]} -gt 0 ]] || die "$usage"
[[ -z $zip || ${#skip[@]} -eq 0 ]] || die "name fixes to leave out or an older zip, not both"
if [[ -n $zip ]]; then before=("BED_ZIP=$zip"); else before=("BED_SKIP=${skip[*]}"); fi
# What compare.rb reads
record=("BED_STATE=3" "BED_EVENTS=1" "BED_ALLOCS=1")
here="$ROOT/engine/test/emulator"
runs="$WORK/emulator/runs"
mkdir -p "$runs"
log "$SCENARIO without and with, a few minutes"
"$here/bed.sh" "$PORT" "$SCENARIO-without" "$SCENARIO" "${record[@]}" "${settings[@]}" "${before[@]}" \
    > "$runs/$SCENARIO-without.out" 2>&1 &
without=$!
"$here/bed.sh" "$PORT" "$SCENARIO-with" "$SCENARIO" "${record[@]}" "${settings[@]}" \
    > "$runs/$SCENARIO-with.out" 2>&1 &
with=$!
wait "$without" || die "the run without didn't start: $(tail -1 "$runs/$SCENARIO-without.out")"
wait "$with" || die "the run with didn't start: $(tail -1 "$runs/$SCENARIO-with.out")"
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$ROOT:/repo:ro" -w /repo "$BUILD_IMAGE" \
    ruby engine/test/emulator/compare.rb ".work/emulator/runs/$SCENARIO-without" ".work/emulator/runs/$SCENARIO-with"
