#!/usr/bin/env bash
# make tools: the reverse-engineering tools agents use to study a game before
# porting it (AGENTS.md), pinned and installed into .tools/, for Linux x64:
#   node     Node.js, REA's runtime
#   jdk      Temurin JDK, Ghidra's runtime
#   ghidra   Ghidra, REA's engine for native code (Game.exe, DLLs)
#   rea      REA (rea-agents): its CLI, MCP server and skill; the package locks
#            its own dependencies (npm-shrinkwrap.json)
# and the Docker image of the emulator, which plays a port's game on this
# machine (engine/test/emulator/README.md).
# REA's skill is copied into .claude/skills/, and its MCP server registered
# with Claude Code for this folder only (local scope, as REA's installation
# guide says for one project). Changing a pin here reinstalls that tool.
# shellcheck source=engine/build/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../engine/build/lib.sh"
cd "$ROOT"
TOOLS="$ROOT/.tools"

NODE=(https://nodejs.org/dist/v24.24.0/node-v24.24.0-linux-x64.tar.xz
      e18f625c59096773a08eabc889e41a9b44a265478ca3ad36441b66f8216dde17)
JDK=(https://github.com/adoptium/temurin25-binaries/releases/download/jdk-25.0.5.1%2B2/OpenJDK25U-jdk_x64_linux_hotspot_25.0.5.1_2.tar.gz
     760f91b22c3efc9bd1b64ff950598231be82928cc807e30691a0e7a2995a62c0)
GHIDRA=(https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.2_build/ghidra_12.2_PUBLIC_20261016.zip
        2c2cd776db3c1f6a097ba418922378ac3649cadd5e844a6f5f088ae628a7be67)
REA=(7.2.0 "sha512-cI5q3PhNHIhvpKtY3tqkIDcdfo79S2gcM3xtzzkkz1YYqEyfk7uvu20niLCqvMqyS4Eel03cEfxzg3xj8Ku4pg==")

[[ $(uname -sm) == "Linux x86_64" ]] || die "make tools installs Linux x64 builds; this is $(uname -sm)"
for cmd in curl unzip tar xz sha256sum; do command -v "$cmd" > /dev/null || die "make tools needs $cmd"; done
mkdir -p "$TOOLS"
trap 'rm -rf "$TOOLS"/.download.*' EXIT

install_archive() {   # <name> <url> <sha256>: its one top folder becomes .tools/<name>
    local name="$1" url="$2" sha="$3" dir="$TOOLS/$1" tmp
    [[ -f $dir/.installed && $(cat "$dir/.installed") == "$sha" ]] && return
    note "$name (${url##*/})"
    tmp="$(mktemp -d "$TOOLS/.download.XXXXXX")"
    curl -fsSL --retry 3 -o "$tmp/archive" "$url" || die "download failed: $url"
    echo "$sha  $tmp/archive" | sha256sum -c --status - || die "checksum mismatch: $url"
    mkdir "$tmp/x"
    case $url in
        *.zip) unzip -q "$tmp/archive" -d "$tmp/x" ;;
        *)     tar -xf "$tmp/archive" -C "$tmp/x" ;;
    esac
    rm -rf "$dir"
    mv "$tmp/x/"* "$dir"
    echo "$sha" > "$dir/.installed"
    rm -rf "$tmp"
}

log "The emulator's image"
command -v docker > /dev/null || die "make tools needs docker"
EMULATOR="mkxp-z-r36s-emulator:$(sha256sum engine/test/emulator/Dockerfile | cut -c1-12)"
if docker image inspect "$EMULATOR" > /dev/null 2>&1; then
    note "$EMULATOR, built"
else
    docker build -q -t "$EMULATOR" engine/test/emulator > /dev/null || die "the emulator's image did not build"
    note "$EMULATOR, from engine/test/emulator/Dockerfile"
fi

log "Reverse-engineering tools in .tools/"
install_archive node "${NODE[@]}"
install_archive jdk "${JDK[@]}"
install_archive ghidra "${GHIDRA[@]}"
export PATH="$TOOLS/node/bin:$PATH"
rea_integrity() {
    node -p "require('$TOOLS/rea/package-lock.json').packages['node_modules/rea-agents'].integrity" 2> /dev/null
}
if [[ $(rea_integrity) != "${REA[1]}" ]]; then
    note "rea ${REA[0]}"
    rm -rf "$TOOLS/rea"
    npm install --prefix "$TOOLS/rea" --save-exact --no-fund --no-audit --loglevel=error \
        "rea-agents@${REA[0]}" > /dev/null
    [[ $(rea_integrity) == "${REA[1]}" ]] || die "checksum mismatch: rea-agents@${REA[0]}"
fi
REA_DIR="$TOOLS/rea/node_modules/rea-agents"
ENV=("GHIDRA_INSTALL_DIR=$TOOLS/ghidra" "JAVA_HOME=$TOOLS/jdk")
report=$(env "${ENV[@]}" node "$REA_DIR/scripts/rea.mjs" doctor --provider ghidra --json 2> /dev/null) || true
node -e 'const g = JSON.parse(process.argv[1]).providerInspections.find(p => p.id === "ghidra");
         process.exit(g && g.available ? 0 : 1)' "$report" \
    || die "REA does not find Ghidra; see: ${ENV[*]} $REA_DIR/scripts/rea.mjs doctor --provider ghidra"
note "REA ${REA[0]}, with Ghidra $(sed -n 's/^application.version=//p' "$TOOLS/ghidra/Ghidra/application.properties")"

SKILL="$ROOT/.claude/skills/reverse-engineer-anything"
rm -rf "$SKILL"; mkdir -p "$(dirname "$SKILL")"
cp -a "$REA_DIR/skills/reverse-engineer-anything" "$SKILL"
note "skill: ${SKILL#"$ROOT"/}"
if command -v claude > /dev/null; then
    claude mcp remove --scope local rea > /dev/null 2>&1 || true
    claude mcp add --scope local rea -e "${ENV[@]}" -- "$TOOLS/node/bin/node" "$REA_DIR/scripts/rea.mjs" mcp > /dev/null
    note "MCP server registered with Claude Code for this folder: restart Claude Code to load it"
else
    note "no Claude Code: register \"$TOOLS/node/bin/node $REA_DIR/scripts/rea.mjs mcp\" with your agent, with ${ENV[*]}"
fi
