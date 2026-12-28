# Kubb: Throwing Wood

A Kubb game for the Playdate (Lua, SDK 3.1.2). The design is `docs/DESIGN.md`; read it first.
`CLAUDE.md` is a symlink to this file.
Selling it in the Playdate Catalog: `docs/CATALOG.md` (what Panic asks for, where the game
stands, the listing assets and the accessibility disclosure).

Reference behind these rules (every command and the release steps, modules and `import`,
the Playdate's own modules, the notation gate, errors, the notes map):
[docs/AGENT-REFERENCE.md](docs/AGENT-REFERENCE.md).

## Repo and pull requests

- GitHub: `jthingelstad/throwingwood-playdate` is public. Keep account ids, email addresses, device serial numbers,
  home-directory paths and personal details out of files, commit messages and pull requests.
- `main` takes changes only through a pull request with a green `validate` check on a
  branch that is up to date with `main` (ruleset "main: pull requests on a green
  validate"). Validation runs on the PR and on manual dispatch. Merges are rebase merges; auto-merge is on; branches are deleted on merge.
- `validate` (`.github/workflows/validate.yml`) runs the vendor check, the Lua tests,
  the notation gate and the linters (`make lint`, and `make lint-tools` for the JavaScript, Python and shell). `selftest` (`.github/workflows/selftest.yml`) runs every Simulator
  scenario on GitHub's Linux runners in ten shards (about 3 minutes) and `make
  selftest-check` over their merged proof; a change only to docs passes it without a run.
  Run `make test`, `make lint` and `make lint-tools` locally before a PR, and `make selftest` for game, build or test changes
  while you work; the `selftest` check on the pull request is the proof that every
  scenario passed on the commit pushed (no line to paste). `selftest-mac` runs the same on
  macOS on main: its frames match a local Mac run, the Linux job's do not.
- Codex reviews every pull request. Read its inline findings and fix or answer each one
  before calling the work done. Jamie's standing approval: merge your own pull request once
  `validate` and `selftest` are green and Codex is handled.
- Installing a build on Jamie's Playdate and publishing one (the zip on
  files.thingelstad.com, the Playdate games site, the Catalog) need his word each time.
- Where it runs: the cloud environment has the Playdate SDK and runs `make selftest`
  headless; Jamie's Mac (Otto) has the SDK and the Simulator with a device attached. The
  workstream's state is `STATE.md` in the private `throwingwood` repo.
- Other sessions share this checkout. Do side work in a `git worktree`, not by switching
  branches here.

## Commands

`make build`, `make test` (the vendor check, the Lua tests and the notation gate's tests),
`make selftest` (every scenario in the Simulator; use this target when a Playdate is
attached), `make selftest-check` (the proof that the last run passed on HEAD) and `make lint`
(misspelled names and wrong calls; docs/AGENT-REFERENCE.md "The linter"). The core's tests and measuring tools are kubb-engine's: run them there.
Releasing (`make release`: raise `version` and `buildNumber` in `source/pdxinfo`, the one
source; it refuses a build number not above the last release tag's) and every other
target: docs/AGENT-REFERENCE.md "Commands".

Tools are called by full path: SDK at `~/Developer/PlaydateSDK` (no `PLAYDATE_SDK_PATH`),
the Arm compiler at `~/Developer/arm-gnu-toolchain` (the device's C; Arm's own arm64 build),
`/opt/homebrew/opt/lua@5.4/bin/lua5.4` (keg-only), `/opt/homebrew/bin/node`. Install
nothing else without asking. On Linux (the cloud environment) the Makefile uses
`$PLAYDATE_SDK_PATH` or `/opt/playdate-sdk`, `lua5.4` and `node` from PATH.

Every Lua file uses Playdate's `import "dir/name"`, and modules store themselves on the
one global `tw` and return nothing (docs/AGENT-REFERENCE.md "Modules and `import`").

## The core is vendored

- `source/core/` is the Kubb Engine's `core/` (`jthingelstad/kubb-engine`) at the release
  tag in `engine-core.json`, byte for byte, and `source/engine/version.lua` is the engine's
  `version.lua` at the same tag (`tw.engine.version`, the version the title shows). Today:
  v4.3.4. `native/engine/` is the engine's physics in C at that tag, and `source/modes/` the game modes
  this game plays (Baseball Kubb: the list is `MODES` in `tools/vendor-engine.mjs`). Never edit any of the four. Fix behaviour in
  kubb-engine, release it there as a tag, then `make vendor-sync TAG=vX.Y.Z` here (it
  reads the tag from the checkout `../kubb-engine` or `$KUBB_ENGINE` through git, never
  its working tree, and refuses files that disagree with the tag's `engine.json`). Never
  write in the kubb-engine checkout from here.
- `make vendor-check` (in `make test` and CI) fails when `source/core`, `source/modes`, `native/engine` or
  `source/engine/version.lua` differs from `engine-core.json`; with an engine checkout present it also checks `engine-core.json`
  and the vendored bytes against the tag. CI fetches the tag from the public kubb-engine
  repository and runs that full check (`make vendor-check-tag`).
- The step runs in C when the build has it, with the Lua as the fallback and the reference:
  `native/kubbc.c` and `source/device/physics.lua` (docs/notes/native.md; the self-test
  `physicsc` holds one against the other). `device/physics` is imported before anything of
  the engine's.
- The core's rules (pure Lua, no `playdate.*`, no tables per physics step, tolerances not
  bit-exact) and its notes, tests and tools are in kubb-engine's `AGENTS.md`.
- Playdate-only pure modules live in `source/device/`, tested on the desktop like the core
  and kept free of `playdate.*`. In per-frame paths avoid making tables or closures. The
  engine's tune values the Playdate plays differently are the engine's `handheld` profile
  (`core/profile`), which `source/device/enginetune.lua` names and where each value's
  measurement stays; never in `source/core`. Import `core/scenes` first in any new
  entry point. Detail: docs/AGENT-REFERENCE.md "The core is vendored: the Playdate's own
  modules".

## Tests

- Lua: add `tests/lua/test_<thing>.lua` for a `source/device` module (`test(name, fn)`,
  `expect.*`).
- Every game file the game writes must pass the notation gate (docs/AGENT-REFERENCE.md
  "Tests"). Never edit `tests/vendor/pk-kubb-score/`; `make sync-notation` reads
  `../pk-kubb-score` through git, which is read only: never write there or run
  `npm install` there.

## Rules to know before editing

The rules engine, notation, physics, throwing order and tunables are kubb-engine's (its
`AGENTS.md`). The full wording of each rule below, with its detail, is
docs/AGENT-REFERENCE.md "Rules to know before editing".

- **Input**: scenes never read `playdate.buttonIsPressed`/`getCrankChange` directly; they
  read the input provider (`source/input.lua`, `tw.input`), so self-tests can script it.
- **Drawing**: change a piece's pose only through `render.world.setPose`; call
  `render.world.invalidate()` after changing what the caches cannot see; a new HUD part
  puts what it depends on in its layer's key.
- **Saved data**: player keys `p<n>` are never reused, and no self-test run (or a match
  with `noSave`) may touch a player's saved data.
- **Self-tests**: a scenario must also be imported from `main.lua`. The Simulator connects
  to a Playdate plugged in over USB: do not unplug or reboot it.
- **On the device**: delete `bench.txt`, `perf.txt`, `perf.json` and `perf-mark.txt` once read, and
  `nolock` when the testing is done; never touch
  `traces.jsonl`, `frames.jsonl` or `games/` (players' recordings and games).
- **Errors**: every frame runs under `xpcall`; failures go to `errors.txt` in the Data
  folder. Read `errors.txt` off the data disk when a player reports a crash
  (docs/AGENT-REFERENCE.md "Errors").

Read a file in `docs/notes/` before changing the part it covers (the list:
docs/AGENT-REFERENCE.md "Subsystem notes").
