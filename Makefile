# Kubb: Throwing Wood. Full SDK paths; PLAYDATE_SDK_PATH is not needed on a Mac.
# On Linux (the cloud environment) the SDK is $(PLAYDATE_SDK_PATH), else /opt/playdate-sdk,
# Lua and Node come from PATH, and the Simulator runs headless under xvfb-run.

ifeq ($(shell uname -s),Linux)
SDK      := $(or $(PLAYDATE_SDK_PATH),/opt/playdate-sdk)
SIM      := $(SDK)/bin/PlaydateSimulator
SIMRUN   := xvfb-run -a
LUA      := lua5.4
NODE     := node
else
SDK      := $(HOME)/Developer/PlaydateSDK
SIM      := $(SDK)/bin/Playdate Simulator.app/Contents/MacOS/Playdate Simulator
SIMRUN   := /usr/bin/sandbox-exec -f "$(CURDIR)/tools/selftest.sb"
LUA      := /opt/homebrew/opt/lua@5.4/bin/lua5.4
NODE     := /opt/homebrew/bin/node
endif
PDC      := $(SDK)/bin/pdc
# only for `make lint`
LUA_LS   ?= lua-language-server
GAMEDATA := $(SDK)/Disk/Data/com.throwingwood.playdate
SIMDATA  := $(GAMEDATA)/selftest
# pk-kubb-score: the sibling checkout, else its home in the throwingwood folder (for worktrees elsewhere).
PKSCORE  := $(or $(PK_KUBB_SCORE),$(firstword $(wildcard $(CURDIR)/../pk-kubb-score) $(HOME)/Projects/throwingwood/pk-kubb-score))

PDX      := build/ThrowingWood.pdx
OUT      := $(CURDIR)/build/selftest
# Whole-match scenarios (cards, match-whole) play at the Simulator's pace: cards took
# 163 s on 2026-11-16, so 60 s timed out runs that were only slow.
SIM_TIMEOUT := 300

# Every source/selftest/*.lua is a scenario except the runner and helpers named _*.
SCENARIOS := $(filter-out runner _%,$(basename $(notdir $(wildcard source/selftest/*.lua))))
SOURCES   := $(shell find source -type f)

.PHONY: FORCE lint lint-tools lint-sdk sync-notation vendor-sync vendor-check vendor-check-tag build test test-lua test-node games realgames physfuzz mjref selftest selftest-check scenarios bench clean release

build: $(PDX)

# The world's step in C (native/kubbc.c, docs/notes/native.md): a library for the Simulator
# and, when the Arm compiler is there, the device's binary. Without it the pdx still runs on a
# Playdate, on the engine's Lua; `make release` refuses to build that. PHYSICS=lua leaves the C out.
# pdc takes both from the source folder, so it reads a copy of source/ with them added.
PHYSICS  ?= c
CAPI     := $(SDK)/C_API
ARMGCC   ?= $(firstword $(wildcard $(HOME)/Developer/arm-gnu-toolchain/bin/arm-none-eabi-gcc) $(shell command -v arm-none-eabi-gcc))
# the SDK's own Arm compiler (GCC 9) has an ld without this switch, and stops at one it does not know
ARMLDRWX  = $(if $(findstring --no-warn-rwx-segments,$(shell "$(ARMGCC)" -Wl,--help 2>/dev/null)),$(comma)--no-warn-rwx-segments)
comma    := ,
NATIVE   := build/native
# room for a match (10 kubbs, the king, 6 batons, 4 corner stakes) and more; past it the Lua runs
CAPS     := -DCAP_bodies=32 -DCAP_contacts=128 -DCAP_slots=16 -DCAP_lines=64 -DCAP_cand=512
# strict maths: the C must do the operations the Lua does, in the Lua's order
CMATHS   := -O2 -ffp-contract=off -fno-builtin -fno-strict-aliasing -fwrapv
CWARN    := -Wall -Wextra -Wdouble-promotion -Wno-unused-function -Wno-unused-parameter -Wno-unused-variable \
	-Wno-unused-but-set-variable -Wno-unknown-pragmas -Wno-parentheses-equality
CPU      := -mthumb -mcpu=cortex-m7 -mfloat-abi=hard -mfpu=fpv5-sp-d16 -D__FPU_USED=1
CSOURCES := native/kubbc.c $(CAPI)/buildsupport/setup.c
CFLAGS_  := $(CMATHS) $(CWARN) $(CAPS) -DTARGET_EXTENSION=1 -I$(NATIVE) -I"$(CAPI)"
ifeq ($(PHYSICS),c)
ifeq ($(shell uname -s),Linux)
SIMLIB   := $(NATIVE)/pdex.so
SIMCC    := gcc -shared -fPIC
else
SIMLIB   := $(NATIVE)/pdex.dylib
SIMCC    := clang -dynamiclib -rdynamic
endif
BINARIES := $(SIMLIB) $(if $(ARMGCC),$(NATIVE)/pdex.elf)
endif

$(NATIVE)/phys_gen.h: tools/physics32.mjs $(wildcard native/engine/*.h)
	"$(NODE)" tools/physics32.mjs native/engine $(NATIVE)

$(NATIVE)/pdex.dylib $(NATIVE)/pdex.so: native/kubbc.c $(NATIVE)/phys_gen.h Makefile
	$(SIMCC) $(CFLAGS_) -DTARGET_SIMULATOR=1 -o $@ $(CSOURCES) -lm

$(NATIVE)/pdex.elf: native/kubbc.c $(NATIVE)/phys_gen.h Makefile
	"$(ARMGCC)" $(CPU) $(CFLAGS_) -DTARGET_PLAYDATE=1 -falign-functions=16 -fomit-frame-pointer -mword-relocations \
	  -fno-common -ffunction-sections -fdata-sections -Wstack-usage=2048 -nostartfiles \
	  -T"$(CAPI)/buildsupport/link_map.ld" -Wl,--gc-sections,--no-warn-mismatch$(ARMLDRWX),--emit-relocs \
	  -o $@ $(CSOURCES) -lm

# what goes into the pdx beside the source: rewritten only when it changes (PHYSICS=lua, or the
# Arm compiler installed since), so the pdx is packed again then and not on every make
BUILDCFG := build/physics.txt
$(BUILDCFG): FORCE
	@mkdir -p build; echo '$(BINARIES)' | cmp -s - $@ || echo '$(BINARIES)' > $@
FORCE:

$(PDX): $(SOURCES) $(BINARIES) $(BUILDCFG)
	@rm -rf build/source "$(PDX)" && mkdir -p build && cp -R source build/source
	$(if $(BINARIES),@cp $(BINARIES) build/source/)
	"$(PDC)" -sdkpath "$(SDK)" -q build/source $(PDX)

test: vendor-check test-lua test-node

# source/core is kubb-engine's core/ at the tag in engine-core.json, byte for
# byte (tools/vendor-engine.mjs). Never edit it: fix the engine, tag, then
# `make vendor-sync TAG=vX.Y.Z`. The engine is read from $(KUBB_ENGINE) or
# ../kubb-engine through git, at the tag.
TAG ?=
vendor-sync:
	"$(NODE)" tools/vendor-engine.mjs sync $(TAG)
	git --no-pager diff --stat -- source/core source/modes native/engine engine-core.json

vendor-check:
	"$(NODE)" tools/vendor-engine.mjs check

# CI: the same, and fails unless the tag's own files can be read (KUBB_ENGINE: a
# checkout holding the tag engine-core.json names; validate.yml fetches it).
vendor-check-tag:
	KUBB_ENGINE="$(KUBB_ENGINE)" "$(NODE)" tools/vendor-engine.mjs check --tag

test-lua:
	"$(LUA)" tests/lua/run.lua

test-node:
	"$(NODE)" tests/node/notation-gate.mjs tests/fixtures/games
	"$(NODE)" tests/node/gate-rejects.mjs
	"$(NODE)" --test tests/node/*.test.mjs
	"$(NODE)" tools/check-selftest-imports.mjs $(SCENARIOS)

# The linter and type checker (tools/lint.mjs; a step of CI's `validate`): misspelled locals,
# module functions, settings, methods and console functions, and calls with too many arguments.
# Needs lua-language-server, so it is not part of `make test` (docs/AGENT-REFERENCE.md "The
# linter"). `make lint-sdk` first asks the SDK's documentation about the console names the game uses.
lint:
	LUA="$(LUA)" LUA_LS="$(LUA_LS)" "$(NODE)" tools/lint.mjs

# The linters for the JavaScript, Python and shell tools (a step of CI's `validate`).
lint-tools:
	tools/lint-tools.sh

lint-sdk:
	LUA="$(LUA)" LUA_LS="$(LUA_LS)" "$(NODE)" tools/lint.mjs --sdk "$(SDK)"
	git --no-pager diff --stat -- tools/sdk-names.json

# The core's tests and measuring tools moved to kubb-engine with the core.
games realgames physfuzz mjref:
	@echo "make $@ lives in kubb-engine now (with the core's tests and tools): run it there"; exit 2

# Each scenario is its own Simulator launch, killed after SIM_TIMEOUT seconds.
# The runner writes its marker in the game's Data folder (the only place Lua
# can write a text file); this copies it into build/selftest and fails unless
# it says DONE and every frame it counted exists at 400x240 and 800x480.
# A marker that names a game file (file=games/...: match-whole, match-vs,
# match-kid, players, auto-raise, set-save, togo) has that file
# copied into build/selftest/games, and the notation gate runs over them.
# The build 31 saves (tests/fixtures/saves/build-31) are in the pdx as fixtures-31/ for
# the run only, for the saves-31 scenario; a release builds from clean without them.
selftest: build
	@rm -rf build/selftest
	@mkdir -p build/selftest
	@rm -rf "$(PDX)/fixtures-31" && mkdir -p "$(PDX)/fixtures-31" && cp tests/fixtures/saves/build-31/*.json "$(PDX)/fixtures-31/"
	@# (the folder keeps its build's time, or make would take a source changed since as built)
	@touch -r "$(PDX)/pdxinfo" "$(PDX)"
	@rev=$$(git rev-parse HEAD) || exit 1; \
	if [ -n "$$(git status --porcelain -- source tools Makefile tests)" ]; then rev=; fi; \
	began=$$(date +%s); \
	fail=0; for s in $(SCENARIOS); do \
	  rm -f "$(SIMDATA)/$$s.done"; \
	  start=$$(date +%s); \
	  timeout -k 5 $(SIM_TIMEOUT) $(SIMRUN) "$(SIM)" "$(CURDIR)/$(PDX)" selftest=$$s out="$(OUT)" > "$(OUT)/$$s.log" 2>&1; \
	  rc=$$?; secs=$$(( $$(date +%s) - start )); \
	  "$(NODE)" tools/selftest-result.mjs "$$s" "$(GAMEDATA)" "$(OUT)" "$$rc" "$$secs" "$(SIM_TIMEOUT)" || fail=1; \
	done; \
	rm -rf "$(PDX)/fixtures-31"; \
	touch -r "$(PDX)/pdxinfo" "$(PDX)"; \
	if [ -d "$(OUT)/games" ]; then "$(NODE)" tests/node/notation-gate.mjs "$(OUT)/games" || fail=1; fi; \
	if [ "$$rev" != "$$(git rev-parse HEAD)" ] || [ -n "$$(git status --porcelain -- source tools Makefile tests)" ]; then rev=; fi; \
	if [ "$$fail" = 0 ] && [ -n "$$rev" ]; then \
	  echo "$$rev" > "$(OUT)/commit" && printf '%s\n' $(SCENARIOS) > "$(OUT)/scenarios" || fail=1; \
	fi; \
	result=pass; [ "$$fail" = 0 ] || result=fail; \
	"$(NODE)" tools/selftest-proof.mjs record "$(OUT)" "$$rev" $$result $$(( $$(date +%s) - began )) $(SCENARIOS) || fail=1; \
	exit $$fail

# The proof a pull request needs: fails unless the last `make selftest` here passed on
# HEAD, with no uncommitted change in source/, tools/, tests/ or the Makefile, and ran
# every scenario there is today. CI's `selftest` check runs it over the shards' merged
# proof (.github/workflows/selftest.yml); there is no line to paste into a pull request.
selftest-check:
	@"$(NODE)" tools/selftest-proof.mjs check "$(OUT)" $(SCENARIOS)

# Today's scenarios, space separated (CI splits them into shards: tools/selftest-shard.mjs).
scenarios:
	@echo $(SCENARIOS)

# The physics benchmark on the desktop (the device runs the same scenario from
# the practice pitch's System Menu "Pitch: bench", shown with the debug file).
bench:
	"$(LUA)" tools/bench.lua

clean:
	rm -rf build

# A build for friends to sideload (play.date/account/sideload takes a zipped
# .pdx): from a clean build/, so nothing stale rides along, zipped as
# build/ThrowingWood-<version>.pdx.zip. source/pdxinfo is the version's one source
# (device/version reads it through playdate.metadata). It refuses first unless
# buildNumber is above the last release tag's and v<version> is not tagged yet (a
# Playdate that has the last build will not take an equal one), and ends by printing
# the ZIP's size and SHA-256 and the tag to create once it is published
# (tools/release-check.mjs; it creates no tag).
VERSION := $(shell sed -n 's/^version=//p' source/pdxinfo)
release:
	@test -n "$(ARMGCC)" && test "$(PHYSICS)" = c || { echo "make release: the device's C physics needs arm-none-eabi-gcc (docs/notes/native.md)"; exit 1; }
	"$(NODE)" tools/release-check.mjs before
	"$(LUA)" tests/lua/run.lua tests/lua/test_version.lua
	$(MAKE) clean
	$(MAKE) build
	cd build && zip -qr -X ThrowingWood-$(VERSION).pdx.zip ThrowingWood.pdx -x '*.DS_Store'
	"$(NODE)" tools/release-check.mjs after build/ThrowingWood-$(VERSION).pdx.zip

# Refresh the vendored notation parser and scorer (the gate over the game files
# the self-tests write) from a pk-kubb-score checkout, then show what changed.
# Review, run `make test`, commit.
# The files as they are at pk-kubb-score's release tag PKTAG (default: the
# checkout's latest), read through git, never its working tree (as kubb-engine's).
PKTAG ?= $(shell git -C "$(PKSCORE)" describe --tags --abbrev=0 2>/dev/null)
PKVENDOR := tests/vendor/pk-kubb-score
sync-notation:
	@test -n "$(PKTAG)" || { echo "sync-notation: no release tag in $(PKSCORE) (set PKTAG)"; exit 1; }
	"$(NODE)" tools/sync-notation.mjs "$(PKSCORE)" "$(PKTAG)" "$(PKVENDOR)"
	git --no-pager diff --stat -- $(PKVENDOR)
