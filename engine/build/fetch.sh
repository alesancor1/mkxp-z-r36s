#!/usr/bin/env bash
# Download every source pinned in engine/sources.lock into .work/engine/src, verifying
# commits and checksums. Already-correct sources are left alone.
# shellcheck source=engine/build/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

ARCHIVES="$SRC/_archives"
mkdir -p "$ARCHIVES"

download() {   # url sha256 -> path of the verified file
    local url="$1" sha="$2" file="$ARCHIVES/${1##*/}"
    if [[ ! -f $file ]] || ! echo "$sha  $file" | sha256sum -c --status -; then
        curl -fsSL --retry 3 -o "$file.part" "$url" || die "download failed: $url"
        echo "$sha  $file.part" | sha256sum -c --status - || die "checksum mismatch: $url"
        mv "$file.part" "$file"
    fi
    printf '%s' "$file"
}

fetch_git() {
    local name="$1" url="$2" commit="$3" submodules="${4:-}"
    local dir="$SRC/$name"
    if [[ -f $dir/.fetched ]] && [[ $(cat "$dir/.fetched") == "$commit $submodules" ]]; then
        return
    fi
    note "$name @ ${commit:0:12}"
    rm -rf "$dir"
    git init -q "$dir"
    git -C "$dir" remote add origin "$url"
    git -C "$dir" -c advice.detachedHead=false fetch -q --depth 1 origin "$commit"
    git -C "$dir" -c advice.detachedHead=false checkout -q --detach FETCH_HEAD
    [[ $(git -C "$dir" rev-parse HEAD) == "$commit" ]] || die "$name: fetched the wrong commit"
    if [[ -n $submodules ]]; then
        # shellcheck disable=SC2086
        git -C "$dir" submodule -q update --init --depth 1 -- ${submodules//,/ }
    fi
    echo "$commit $submodules" > "$dir/.fetched"
}

fetch_tar() {
    local name="$1" url="$2" sha="$3"
    local dir="$SRC/$name"
    [[ -f $dir/.fetched && $(cat "$dir/.fetched") == "$sha" ]] && return
    note "$name (${url##*/})"
    local file; file=$(download "$url" "$sha")
    rm -rf "$dir"; mkdir -p "$dir"
    tar -xf "$file" -C "$dir" --strip-components=1
    echo "$sha" > "$dir/.fetched"
}

fetch_debs() {   # every deb line sharing one name is extracted into one tree
    local name="$1" dir="$SRC/$1" want
    want=$(lock_entries deb | awk -v n="$name" '$2 == n {print $4}' | sort | xargs)
    [[ -f $dir/.fetched && $(cat "$dir/.fetched") == "$want" ]] && return
    note "$name"
    rm -rf "$dir"; mkdir -p "$dir"
    local url sha file
    while read -r _ _ url sha; do
        file=$(download "$url" "$sha")
        dpkg-deb -x "$file" "$dir"
    done < <(lock_entries deb | awk -v n="$name" '$2 == n')
    echo "$want" > "$dir/.fetched"
}

log "Fetching pinned sources into ${SRC#"$ROOT"/}"
while read -r _ name url commit submodules; do
    fetch_git "$name" "$url" "$commit" "$submodules"
done < <(lock_entries git)
while read -r _ name url sha; do
    fetch_tar "$name" "$url" "$sha"
done < <(lock_entries tar)
for name in $(lock_entries deb | awk '{print $2}' | sort -u); do
    fetch_debs "$name"
done
note "all sources present and verified"
