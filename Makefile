# mkxp-z for the R36S. Builds run in Docker (engine/build/Dockerfile) and leave
# zips in dist/, to extract to the root of the SD card's roms partition.
#
#   make engine          dist/engine.zip: the engine, an empty port for any game
#   make <port>          make engine, then dist/<port>.zip: ports/<port>/ without the game
#   make <port> DEV=1    the same with your copy of the game, from ports/<port>/game/
#   make test            lint, then the tests of the engine, the ports and CI
#   make tools           the reverse-engineering tools agents use, in .tools/
#   make clean           delete dist/ and .work/

BUILD_IMAGE ?= mkxp-z-r36s-build:$(shell sha256sum engine/build/Dockerfile | cut -c1-12)
PORTS := $(patsubst ports/%/port.env,%,$(wildcard ports/*/port.env))

# The engine folder every zip contains. It is rebuilt when one of these files
# changes; the libraries it links are rebuilt only when their own inputs do
# (engine/build/deps.sh).
ENGINE := .work/engine/out/BUILDINFO.txt
ENGINE_INPUTS := $(shell find engine/build/Dockerfile engine/build/lib.sh engine/build/fetch.sh \
	engine/build/deps.sh engine/build/engine.sh engine/sources.lock \
	engine/patches engine/runtime/exitwatch.c LICENSE NOTICE.md -type f)

IN_DOCKER = docker run --rm $$(test -t 0 && test -t 1 && echo -it) --user "$$(id -u):$$(id -g)" \
	-e HOME=/tmp -v "$(CURDIR):/work" -w /work $(BUILD_IMAGE)

.PHONY: help engine $(PORTS) test tools clean image
.DELETE_ON_ERROR:

help:
	@sed -n 's/^#   //p' Makefile

engine: $(ENGINE) | image
	@$(IN_DOCKER) ports/build/package.sh engine/standalone dist/engine.zip

$(PORTS): engine
	@$(IN_DOCKER) ports/build/package.sh ports/$@ dist/$@$(if $(DEV),-dev).zip $(if $(DEV),ports/$@/game)

$(ENGINE): $(ENGINE_INPUTS) | image
	@$(IN_DOCKER) sh -c 'engine/build/fetch.sh && engine/build/deps.sh && engine/build/engine.sh'

test: | image
	@$(IN_DOCKER) engine/build/test.sh engine ports .github

tools:
	@ports/build/tools.sh

image:
	@docker image inspect $(BUILD_IMAGE) > /dev/null 2>&1 || docker build -t $(BUILD_IMAGE) engine/build

clean:
	rm -rf dist .work
