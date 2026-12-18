# Notices

This repository's own files (build scripts, engine patches, launchers, Ruby
scripts, `exitwatch.c`) are licensed under the GPL, version 2 or later; see
`LICENSE`.

## The engine package

`engine/` in every port package is a combined work of mkxp-z and the
components below, each under its own licence. Their licence texts are
copied into `engine/licenses/` at build time.

mkxp-z is GPLv2 or later. This build enables HTTPS, which links OpenSSL
(Apache-2.0), so the combined binary is distributed under the **GPLv3**, as
mkxp-z's own `LICENSE.mkxp-z-with-https.txt` explains.

| Component | Licence |
|---|---|
| mkxp-z, theoraplay (part of it) | GPLv2+ (GPLv3 combined), zlib |
| Ruby 3.1 (`libruby`, shipped next to the engine) | Ruby licence or BSD-2-Clause |
| SDL2, SDL2_image, SDL2_ttf, SDL_sound, PhysicsFS | zlib |
| OpenAL Soft | LGPLv2+ |
| FluidSynth | LGPLv2.1+ (gcem: Apache-2.0) |
| OpenSSL 3.0 | Apache-2.0 |
| FreeType (its debug logger, dlg, is compiled out: BSL-1.0) | FreeType Licence |
| libogg, libvorbis, libtheora | BSD-3-Clause |
| libpng, zlib, bzip2, pixman | permissive (own licences) |
| libjpeg | IJG licence |
| uchardet | MPL-1.1 / GPLv2+ / LGPLv2.1+ |
| Liberation Sans (fallback font embedded in mkxp-z) | SIL Open Font Licence 1.1 |
| GCC runtime libraries (`libgomp` ships as a file) | GPLv3 with the GCC Runtime Library Exception |

This software is based in part on the work of the Independent JPEG Group.

Portions of this software are copyright © The FreeType Project
(www.freetype.org). All rights reserved.

OpenAL Soft and FluidSynth are linked statically. To relink against modified
versions, change their sources in `.work/engine/src/`, delete
`.work/engine/deps/` and `.work/engine/out/`, and run `make engine`.

## Source

Every release carries `<tag>-sources.tar.gz`: this repository and every
pinned upstream source the engine is built from. If you distribute packages
you built yourself, distribute the same source with them
(`.github/release.sh sources <file>` makes it).

## Games

No game files are included, and packages built without `DEV=1` contain
none. Fan games and their assets belong to their authors and to the owners of
the intellectual property they use. Port fixes are new code that wraps the
game's methods, or edits its data as it loads. Port patches change a game's scripts in memory, when it
starts, and carry only the few lines of them needed to place each change. A
game's files are never modified.

## Reverse-engineering tools

`make tools` downloads Node.js (MIT), Eclipse Temurin (GPLv2 with the
Classpath Exception), Ghidra (Apache-2.0) and REA (MIT) from their publishers
into `.tools/`, each with its licence. They are for your own use while
porting: no package contains them.
