#!/usr/bin/env bash
# CI's side of a release (.github/workflows/release.yml). A package is the
# engine (make engine, an empty port for any game) or a port (make <port>,
# without game files). The Release workflow builds one, from the commit it
# runs on, and publishes it as a GitHub release tagged <package>-<version> at
# that commit, with <tag>.zip, <tag>-sources.tar.gz (everything it is built
# from) and a changelog.
#
#   release.sh check <package> <version> [--overwrite]     before building
#   release.sh deps-key                                  cache key of the libraries' build
#   release.sh sources <file>                            the sources, as a .tar.gz
#   release.sh changelog <package> <version> [<commit>]
#   release.sh publish <package> <version> [--overwrite]   dist/<package>.zip, dist/sources.tar.gz
# shellcheck source=engine/build/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../engine/build/lib.sh"
shopt -s nullglob
if [[ -n ${GITHUB_REPOSITORY:-} ]]; then export GH_REPO="$GITHUB_REPOSITORY"; fi

# What the packages are built from. CORE is in every package: the engine and
# the files around it. A package's changelog lists the commits that changed
# its files.
CORE=(Makefile engine/build/Dockerfile engine/build/lib.sh engine/build/fetch.sh
      engine/build/deps.sh engine/build/engine.sh ports/build/package.sh engine/sources.lock
      engine/patches engine/runtime LICENSE NOTICE.md)
# Names a port folder can't have: make's own targets.
RESERVED=(build clean engine help image test tools)

git() { command git -C "$ROOT" "$@"; }

package_dir() {   # <package>: the folder it is made from
    if [[ $1 == engine ]]; then echo engine/standalone; return; fi
    [[ " ${RESERVED[*]} " != *" $1 "* ]] || die "ports/$1: the name '$1' is taken"
    [[ $1 =~ ^[a-z0-9_]+$ ]] || die "$1: port folders are named with lowercase letters, digits and _"
    [[ -f $ROOT/ports/$1/port.env ]] || die "$1 is not a package: engine, or a folder in ports/ with a port.env"
    echo "ports/$1"
}

port_env() {   # <package> <variable>: a value from its port.env
    local dir; dir=$(package_dir "$1")
    # shellcheck disable=SC1090,SC1091,SC2034   # read through ${!2}
    (PROFILES="" GAME_VERSION=""; source "$ROOT/$dir/port.env"; printf '%s' "${!2}")
}

paths_of() {   # <package>: the files it is built from
    local profile
    if [[ $1 == engine ]]; then echo "${CORE[@]}" engine/standalone engine/profiles; return; fi
    echo "${CORE[@]}" "ports/$1" ":(exclude)ports/$1/test"   # its tests are not shipped
    for profile in $(port_env "$1" PROFILES); do echo "engine/profiles/$profile"; done
}

deps_key() {
    # shellcheck disable=SC2046
    echo "deps-$(inputs_hash $(deps_inputs))"
}

sources() {   # <file>
    local out="${1:?file}"
    [[ -d $SRC ]] || die "no pinned sources in .work/engine/src: run make engine"
    mkdir -p "$(dirname "$out")"
    out="$(cd "$(dirname "$out")" && pwd)/$(basename "$out")"
    # The repository's own files, never an ignored one such as a game in
    # ports/<id>/game/, and the pinned sources.
    { git ls-files -z; printf '%s\0' .work/engine/src; } \
        | tar -C "$ROOT" --exclude-vcs --exclude='.work/engine/src/_archives' --exclude='.work/engine/src/sysroot-*' \
              -czf "$out" --null -T -
}

changelog() {   # <package> <tag> [<commit>]: its commits since its previous release
    local package="${1:?package}" tag="${2:?tag}" commit="${3:-HEAD}" previous log
    package_dir "$package" > /dev/null
    previous=$(git describe --tags --abbrev=0 --match "$package-*" --exclude "$tag" "$commit" 2> /dev/null) || true
    if [[ -z $previous ]]; then echo "First release."; return; fi
    # shellcheck disable=SC2046
    log=$(git log --no-merges --format='- %s (%h)' "$previous..$commit" -- $(paths_of "$package"))
    printf 'Since %s:\n\n%s\n' "$previous" "${log:-- Rebuilt without changes.}"
}

notes() {   # <package> <tag> <commit>
    local package="$1" tag="$2" sha="$3" port_dir game launcher
    port_dir=$(port_env "$package" PORT_DIR)
    if [[ $package == engine ]]; then
        cat <<EOF
mkxp-z for the R36S (ArkOS), built from $sha.

- \`$tag.zip\`: the engine as an empty port for any RPG Maker XP/VX/VX Ace game. Copy its \`ports/\` folder to the root of the SD card's roms partition (EASYROMS), copy the game into \`ports/$port_dir/game/\` and restart EmulationStation. The \`README.md\` next to \`ports/\` explains the rest.
- \`$tag-sources.tar.gz\`: the complete source it is built from.
EOF
    else
        game="$(port_env "$package" PORT_TITLE) $(port_env "$package" GAME_VERSION)"
        launcher=$(port_env "$package" LAUNCHER)
        cat <<EOF
${game% } for the R36S (ArkOS), built from $sha. **The game is not included.**

1. Copy the \`ports/\` folder in \`$tag.zip\` to the root of the SD card's roms partition (EASYROMS).
2. Copy your copy of the game (the folder with \`Game.ini\`) into \`ports/$port_dir/game/\`.
3. Restart EmulationStation and start **${launcher%.sh}** from Ports.

\`$tag-sources.tar.gz\` is the complete source of the engine and the port.
EOF
    fi
    printf '\n## Changes\n\n'
    changelog "$package" "$tag" "$sha"
}

exists() {   # <tag>: what GitHub has under that name: release, tag, both or nothing
    local found=()
    if gh release view "$1" > /dev/null 2>&1; then found+=(release); fi
    if gh api "repos/{owner}/{repo}/git/ref/tags/$1" > /dev/null 2>&1; then found+=(tag); fi
    echo "${found[*]}"
}

tag_of() {   # <package> <version>: the release's tag, <package>-<version>
    local package="${1:?package}" version="${2:-}"
    package_dir "$package" > /dev/null
    [[ $version != "$package"-* ]] || die "$version: give the version alone (${version#"$package"-}), the tag adds $package-"
    [[ $version =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] && git check-ref-format "refs/tags/$package-$version" \
        || die "'$version': a version is letters, digits and . _ + -, e.g. 1.0.0"
    echo "$package-$version"
}

releasable() {   # <package> <tag> [--overwrite]: what exists under the tag
    local tag="${2:?tag}" overwrite="${3:-}" found
    [[ -z $overwrite || $overwrite == --overwrite ]] || die "unknown option $overwrite"
    found=$(exists "$tag")
    [[ -z $found || -n $overwrite ]] || die "$tag exists ($found): tick overwrite to replace it"
    echo "$found"
}

check() {   # <package> <version> [--overwrite]
    local tag found
    tag=$(tag_of "${1:-}" "${2:-}")
    found=$(releasable "$1" "$tag" "${3:-}")
    note "$tag: ${found:+replaces the $found, }ready to build"
}

publish() {   # <package> <version> [--overwrite]
    local package="${1:?package}" tag found sha out title game_version version
    tag=$(tag_of "$package" "${2:-}")
    found=$(releasable "$package" "$tag" "${3:-}")
    [[ -f $ROOT/dist/$package.zip && -f $ROOT/dist/sources.tar.gz ]] \
        || die "no dist/$package.zip and dist/sources.tar.gz: build them first"
    sha=$(git rev-parse HEAD)
    out="$WORK/release"
    rm -rf "$out"; mkdir -p "$out/assets"
    cp "$ROOT/dist/$package.zip" "$out/assets/$tag.zip"
    cp "$ROOT/dist/sources.tar.gz" "$out/assets/$tag-sources.tar.gz"
    notes "$package" "$tag" "$sha" > "$out/notes.md"
    game_version=$(port_env "$package" GAME_VERSION)
    version=${tag#"$package"-}
    title="$(port_env "$package" PORT_TITLE)${game_version:+ $game_version} (v${version#v})"
    if [[ -n $found ]]; then   # only now that the new release is ready
        note "replacing the $found $tag"
        if [[ $found == release* ]]; then gh release delete "$tag" --yes --cleanup-tag; fi
        if [[ -n $(exists "$tag") ]]; then gh api -X DELETE "repos/{owner}/{repo}/git/refs/tags/$tag" > /dev/null; fi
    fi
    gh release create "$tag" "$out/assets/"* --target "$sha" --title "$title" --notes-file "$out/notes.md"
    note "released $tag at $sha"
}

case "${1:-}" in
    check)     shift; check "$@" ;;
    deps-key)  deps_key ;;
    sources)   shift; sources "$@" ;;
    changelog) shift; tag=$(tag_of "${1:-}" "${2:-}"); changelog "$1" "$tag" "${3:-HEAD}" ;;
    publish)   shift; publish "$@" ;;
    *)         sed -n '2,13s/^# \{0,1\}//p' "$0"; exit 2 ;;
esac
