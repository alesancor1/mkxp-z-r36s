# AGENTS.md

Read `CONTRIBUTING.md` first: its layout, commands and rules apply. Notes for
agents:

## Game files

- `ports/<id>/game/` holds the original game, exactly as its authors ship it,
  and git ignores it: never change, add or delete anything there. The game on
  the console stays original too. Every change to a game is a fix or a patch
  in `ports/<id>/`. Scripts and searches that walk `ports/` must skip it.
- Never commit game files, or code extracted or decompiled from a game.
  `make <id> DEV=1` decompiles the game's scripts into
  `.work/ports/<id>/scripts/`. Keep anything else you extract or write while
  investigating (REA evidence, test harnesses that load game code) outside
  the repository.

## Reverse engineering

Reverse-engineer a game before changing how it runs, with REA, and base every
fix and patch on what you found:

1. `make tools` installs REA, its skill and the engines it uses into
   `.tools/`, and registers REA's MCP server with Claude Code for this folder.
   Restart the session afterwards. Other agents: register the command it
   prints.
2. Read the skill, `.claude/skills/reverse-engineer-anything/SKILL.md`, and
   follow it.
3. Inspect the game folder: what runs it (is `Game.exe` a stock mkxp-z, or
   one with bindings of its own?), its native libraries, its data and its
   scripts. Decompile what you need to understand the behaviour you are
   changing.
4. If the game needs a tool `make tools` doesn't install, add it to
   `ports/build/tools.sh`, pinned with its checksum, and run `make tools`.
   Everything in `.tools/` must be reproducible that way.

## Fixes and patches

- Fixes and patches change the game in memory, when it starts. A fix is a
  module that wraps the game's method, calls `super` where it can, and is
  prepended only if the methods it expects exist (otherwise it logs that it
  was skipped).
- Before trusting a fix, run the game's real code without and with it over
  the same input (in the emulator, with the port's scenarios, or with stub
  RGSS classes) and compare the state every frame.
- `engine/runtime/preload.rb` runs before the game's scripts. Prepending to a
  method there recurses forever if the game later aliases it
  (`alias old update`): `Graphics.update` is alias-chained for that reason.
  Fixes load after the game's scripts, so they can prepend.
- mkxp-z's `src/meson.build` uses CRLF line endings, and so do some game
  scripts: patches must keep them (`.gitattributes` stops git converting).
  Check engine patches with `git apply --check` on a fresh copy of the pinned
  commit.

## Build

- When the build starts reading a new file, add it to `CORE` or `paths_of`
  in `.github/release.sh`, with a case in `.github/test/release_test.rb`, or
  changes to it won't be in the release changelogs. If the engine folder is built from it,
  add it to `ENGINE_INPUTS` in the `Makefile` too.
- The console is the only test platform, and agents can't reach it. Check
  what you can (`make test`, the emulator, `needs:` in
  `.work/engine/out/BUILDINFO.txt`), then ask the user to install the
  `DEV=1` zip and send back the port's `logs/`.
