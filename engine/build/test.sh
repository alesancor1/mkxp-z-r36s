#!/usr/bin/env bash
# make test: for each component folder given (engine, ports, .github), lint
# its shell and Ruby files, then run its tests, every *_test.rb in it. Each
# test file runs in its own Ruby process, since fixes patch classes for good;
# engine/test/helper.rb is on the load path. Games, in ports/<id>/game/, are
# not ours: they are skipped.
#
# Usage: engine/build/test.sh <folder>...
# shellcheck source=engine/build/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cd "$ROOT"
files() {   # <folder> <name pattern>
    find "$1" -path 'ports/*/game' -prune -o -type f -name "$2" -print | sort
}
failed=0
for component in "$@"; do
    mapfile -t shell < <(files "$component" '*.sh')
    mapfile -t ruby < <(files "$component" '*.rb')
    mapfile -t tests < <(files "$component" '*_test.rb')
    log "$component"
    for f in "${shell[@]}"; do bash -n "$f" || die "syntax error in $f"; done
    [[ ${#shell[@]} -eq 0 ]] || shellcheck -x -S warning "${shell[@]}"
    for f in "${ruby[@]}"; do ruby -wc "$f" > /dev/null || die "syntax error in $f"; done
    note "lint: ${#shell[@]} shell and ${#ruby[@]} Ruby files"
    for t in "${tests[@]}"; do
        if output=$(ruby -I engine/test "$t" 2>&1); then
            note "$t: $(grep -E '^[0-9]+ runs' <<< "$output")"
        else
            echo "$output"; failed=1
        fi
    done
done
[[ $failed = 0 ]] || die "tests failed"
