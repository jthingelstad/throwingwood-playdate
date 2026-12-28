# Agent reference

Detail moved out of [`AGENTS.md`](../AGENTS.md) so each session loads less. The rules are
in `AGENTS.md`; this page is the reference behind them. Read the section named there
before working in the part it covers.

## Commands

- `make build`: `pdc` compiles `source/` to `build/ThrowingWood.pdx`.
- `make test`: `make vendor-check`, the Lua tests (`tests/lua/run.lua` on Lua 5.4: the
  Playdate's own modules) and the notation gate's own tests (`tests/node/notation-gate.mjs`
  over `tests/fixtures/games/`, `tests/node/gate-rejects.mjs` over `tests/fixtures/bad/`).
- `make lint`: the linter and type checker ("The linter" below); `make lint-tools` for the JavaScript, Python and shell; `make lint-sdk` after using a
  console function the game did not use before.
- `make selftest`: builds, then runs every scenario in `source/selftest/` in the Simulator,
  and gates the game files its matches write. Frames land in `build/selftest/`.
  Use this target when a Playdate is attached. It keeps the automated Simulator off
  USB serial and the mounted Playdate disk so the hardware stays available.
  Every run ends by writing `build/selftest/result.json` (`tools/selftest-proof.mjs`):
  pass or fail, the commit (none when `source/`, `tools/`, `tests/` or the Makefile had
  uncommitted changes), the scenarios and the seconds.
- `make scenarios`: today's scenario names (CI shards them). `make selftest
  SCENARIOS="a b"` runs only those.
- `make selftest-check`: fails unless that record says the last run passed on HEAD, with
  a clean tree, over exactly today's scenarios, and prints one line (CI's `selftest` job
  runs it over the shards' merged proof).
- `make vendor-sync TAG=vX.Y.Z` and `make vendor-check`: see "The core is vendored".
- `make bench`: the physics benchmark on the desktop (`tools/bench.lua`; `--micro` adds
  `device/microbench`). The device side: `docs/notes/performance.md`.
- `make games`, `realgames`, `physfuzz`, `mjref` and the core's tests and measuring tools
  are kubb-engine's: run them there.
- `make clean`.
- `make release`: a clean build zipped as `build/ThrowingWood-<version>.pdx.zip`, for
  friends to sideload (play.date/account/sideload). `source/pdxinfo` is the version's one
  source: raise `version` and `buildNumber` there for each one. `device/version`
  (`tw.version`) reads the pair through `playdate.metadata`, which `main.lua` hands over
  as `tw.pdxinfo` (the desktop tests read the file). `make release` refuses unless
  `buildNumber` is above the last release tag's (`v*`, read from that tag's pdxinfo) and
  `v<version>` is not tagged yet (a Playdate keeps the higher build), runs
  `test_version.lua`, builds, and prints the ZIP's size and SHA-256 and the tag to create
  once it is published (`tools/release-check.mjs`; it tags nothing). The
  title shows the game's version with the Kubb Engine's in parentheses, `3.2.0 (3.2.0)`
  (`tw.version.text`; the engine's from `source/engine/version.lua`). The build number is
  not in the label: it stays in pdxinfo and `tw.version.build`, and the bench logs print it
  on its own as `build 17`.
  Since 3.2.0 the Playdate games site hosts the ZIP under `public/throwing-wood/downloads/`.
  Both https://playdate.thingelstad.xyz/throwing-wood/ and https://throwingwood.com/playdate/
  link to that file. See `docs/notes/releases.md` for the release history.

Tools are called by full path: SDK at `~/Developer/PlaydateSDK` (no `PLAYDATE_SDK_PATH`),
`/opt/homebrew/opt/lua@5.4/bin/lua5.4` (keg-only), `/opt/homebrew/bin/node`. Install
nothing else without asking. On Linux (the cloud environment) the Makefile uses
`$PLAYDATE_SDK_PATH` or `/opt/playdate-sdk`, `lua5.4` and `node` from PATH, and runs
`make selftest` headless under `xvfb-run` (`docs/notes/selftests.md`).

## Modules and `import`

- Every Lua file uses Playdate's `import "dir/name"` (path from `source/`, no `.lua`). Import
  runs a file once; a second import does nothing and returns nil, so modules do not return
  values.
- One global namespace table, `tw`, made in `source/core/tw.lua`. A module builds a local
  table and stores it as a field: `tw.vec`, `tw.scenes.title`, `tw.selftest`. Callers do
  `import "core/vec"` and then `local vec = tw.vec`.
- `tests/lua/run.lua` defines a global `import` that loads `source/<name>.lua` once the same
  way, so core files run unchanged under desktop Lua and under `pdc`.

## The core is vendored: the Playdate's own modules

- Playdate-only pure modules live in `source/device/` (`version`, `readyworld`, `crank`, `frametel`,
  `microbench`, `namepick`, `enginetune`, `batonhand`, `corepieces`, `savetag`, `matchsave`, `timedcrank`,
  `errlog`, `savekeys`, `lineorder`, `arcpoint`, `feedback`, `raisebudget`, `physics`), tested on the desktop like the core and kept
  free of `playdate.*`.
  Drawing, input and files live in `main.lua`, `input.lua`, `recorder.lua`, `scenes/`,
  `render/` and `selftest/`. In per-frame paths avoid making tables or closures.
- Since engine 0.14 `core/scenes` stores itself as `tw.scenes`, the table the game's
  screens register under; `main.lua` imports it before any screen so both share one
  table (no name is shared). Import it first in any new entry point.
- The engine's tune values the Playdate plays differently (plays that stall a frame on
  the device, names up to 16 letters, the carry and raise caches) are the engine's tune
  profile `handheld` (`core/profile`, since engine 3.3.2). `source/device/enginetune.lua`
  names it once, `tw.profile.use("handheld")`, before any match, and keeps each value's
  measurement; it writes nothing into the engine's tables. The profile checks that every
  field it sets exists with its type, and a field the engine renames is renamed in the
  profile in the same engine commit (kubb-engine `tests/lua/test_profile.lua`, which also
  holds the caches' tests). The engine's own functions behind the caches are
  `tw.profile.engine.speedForCarry`, `.options` and `.obstruction` (the `drive-solves` and
  `crowded-raise` self-tests compare against them). A new value goes into the profile in
  kubb-engine, never into `source/core` here. `enginetune.autoRaising` (`apart` for a
  person's kubbs raised by RAISING: AUTOMATIC) is the game's own, not the engine's.

## Tests

- Lua: add `tests/lua/test_<thing>.lua` for a `source/device` module. Use `test(name,
  fn)`, `expect.eq`, `expect.near`, `expect.truthy`. The runner picks up every
  `test_*.lua`.
- Notation gate: every game file the game writes is Planet Kubb Notation 2 in its
  canonical form (since engine 0.13.1) and must pass the pk-kubb-score grammar's canonical form,
  be unchanged by its canonical writer, give zero `kubb.js` warnings and the same winner
  as `[Win]` (`make selftest` runs it over the self-tests' matches). The gate, its
  rejects and `tests/fixtures/games` and `bad` are kubb-engine's at the vendored tag;
  `tests/fixtures/legacy` holds files in the older notation (the `(@ ...)` comments),
  which `core/gamefile` must still read (`test_gamefiles.lua`). `tests/vendor/pk-kubb-score/`
  holds copies of a tagged pk-kubb-score release's parser, canonical writer and scorer
  (`SOURCE` names the tag and commit; Jamie approved the copy 2026-11-13). Never edit
  them; `make sync-notation` refreshes them from `../pk-kubb-score` (or `$PK_KUBB_SCORE`)
  at its latest tag (or `PKTAG=`) through git, which is read only: never write there or
  run `npm install` there.

## The linter

`make lint` (`tools/lint.mjs`, a step of CI's `validate`) runs `lua-language-server` over the
game, the tests and the tools on types `tools/types.lua` makes by loading the game with a
stand-in for the console, so nothing is annotated by hand. It fails on:

- a global nobody defines;
- a field a module does not have (`tw.render.world.setPoze`, `plan.tune.aimHieght`), through
  `tw` or a local that names a module, and one written to a module's settings
  (`plan.tune.aimHieght = 1`) that the module never reads. A hook main.lua gives a module
  (`throw.howtoDone = function`) counts as its own;
- in `source/`, more arguments than a module's function takes;
- in `source/`, a console name or method that is not in `tools/sdk-names.json`: the names the
  game uses that the SDK's documentation has. CI has no SDK there, so the list is kept in git.
  After using a new one, `make lint-sdk` looks it up in the SDK and rewrites the list; what the
  SDK does not have stays a failure. Review the diff.

It does not report what it cannot know: a value that may be nil, a field of a game's own table.
Each run must also find every mistake in `tests/fixtures/lint/planted.lua`. A line that reads a
missing field on purpose ends in `---@diagnostic disable-line: undefined-field`. `source/core` and
`source/modes` are only read: kubb-engine's own `make lint` checks them. `node tools/lint.mjs --unused` lists the
locals nothing uses. An editor with the Lua language server reads the same settings from
`.luarc.json`, and the types once `make lint` has run.

Install the checker with `brew install lua-language-server`. It is not in `make test`, which
needs only Lua and Node. CI pins its version and sha256 in `validate.yml`.

The JavaScript, Python and shell tools have `make lint-tools` (`tools/lint-tools.sh`, a step of
CI's `validate`): oxlint and ruff at versions pinned in the script, which `npx` and `pipx` fetch
on first use, and the machine's own shellcheck. The rules are named in
`.oxlintrc.json` and `ruff.toml`: names that do not exist, code nothing uses, promises nobody
waits for, comparisons that cannot be true. No style and no layout. What was there
when it came is excused by file at the end of each; new code is not.

## Rules to know before editing

The detail behind each of these is in the subsystem notes below. The rules engine,
notation, physics, throwing order and tunables are kubb-engine's (its `AGENTS.md`).

- **Input**: scenes never read `playdate.buttonIsPressed`/`getCrankChange` directly; they
  read the input provider (`source/input.lua`, `tw.input`), so self-tests can script it.
- **Drawing**: change a piece's pose only through `render.world.setPose`; after changing
  `render.world.tune` or anything else the caches cannot see, call
  `render.world.invalidate()`. A new HUD part that depends on something must put it in its
  layer's key, or the layer shows a stale image (`make selftest` compares frames with
  `cache = false` and `true`). The `drawcalls` self-test fails when a kind of frame's mean
  graphics calls leave its budget, and eight throw scenarios when their physics steps to
  rest move more than 5% (`docs/notes/performance.md` "Current budgets and baselines").
- **Saved data**: player keys `p<n>` are never reused; `roster.valid` cleans what the
  datastore gives back and never errors at launch; removing a player deletes the history
  and keeps the game files. Self-test runs put `selftest-` in front of the players files
  and save a match under `selftest-match`, the soak under `soak-match`, and matches with
  `noSave` never save: none of them may touch a player's saved data. A version 1 match save is
  deleted at launch and never resumed; one saved on another Kubb Engine major.minor, or with
  no engine tag (every build to 1.4.0 build 22), is set aside as `match-old` and never
  resumed, unless that engine's vendored core is byte for byte this build's
  (`savetag.sameCore`, proved against `tests/fixtures/engine-core/`) (`device/savetag`,
  `savedmatch.lua`; docs/notes/match.md "Saves from another engine"). Every datastore key
  is named once, in `device/savekeys` (`tw.savekeys`): never write a key's string at a call
  site, and never change one (a renamed key loses that file for every player).
  The released build's own saves (`tests/fixtures/saves/build-31/`) are loaded twice: by
  `tests/lua/test_saves31.lua` under desktop Lua, and by the `saves-31` self-test in the
  Simulator through the game's own loaders (`make selftest` puts them in the pdx as
  `fixtures-31/` for the run only). Add a folder like it for each release that changes a
  save.
- **Self-tests**: a scenario is `source/selftest/<name>.lua` and must also be imported
  from `main.lua`; files starting with `_` are helpers. A Simulator that segfaults on quit
  after writing `DONE` is not a failure; a run with no marker is. The Simulator connects
  to a Playdate plugged in over USB: do not unplug or reboot it. Screenshots for Jamie are
  the 2x frames.
- **On the device**: the flag files `autobench`, `perfbench`, `soak`, `nolock` and `debug`
  go in the game's Data folder (`debug` also records the crank traces, `traces.jsonl`). Read `bench.txt`, `perf.txt` and `perf.json` and delete them when done (a `perf-mark.txt` left by
  the performance check names the step it stalled in; delete it too), delete `nolock` when the
  testing is done, and never touch `traces.jsonl`, `frames.jsonl` or `games/` (players'
  recordings and games).

## Errors

- **Errors**: every frame runs under `xpcall` in `main.lua`. An error, and each failure the
  game catches (a resume, the save on exit, a finished match's file), is printed and appended
  to `errors.txt` in the Data folder with the time, version, build and scene
  (`device/errlog`; past 32 KB it becomes `errors-1.txt`). A frame's error is then raised
  again for the system's crash screen; the match was saved after the last action. Read
  `errors.txt` off the data disk when a player reports a crash.

## Subsystem notes

Detail, measurements and history live in `docs/notes/`. Read a file before changing the
part it covers; section names quoted in code comments are headings or bold items there.
The core's notes (rules engine, real games, physics, physics fuzz and the rest) are
kubb-engine's `docs/notes/`: a `docs/notes/` path in a comment under `source/core` (the
vendored core) is that repository's, not this one's.

- `docs/notes/throw.md`: the throw scene, HOW TO PLAY, HOW TO THROW, the aim camera,
  the input provider, playback, and the scene's files (`scenes/throw.lua` and its parts in
  `scenes/throw/`). Before touching any of them or the input.
- `docs/notes/saved-players.md`: the roster, histories, PLAYERS, TEAMS, the save version,
  throw levels. Before touching the players screens or the datastore files.
- `docs/notes/selftests.md`: running the Simulator, film mode, the helpers and every
  scenario. Before adding or changing a self-test.
- `docs/notes/performance.md`: Measuring on the device (autobench, the performance check,
  soak, flag files),
  Drawing speed (caches, layers, plates, the clock), Frame-time log, Crank traces. Before
  touching `render/`, the HUD, or anything on a per-frame path.
- `docs/notes/drills.md`: Practice drills, Throw scene practice, Drilling. Before touching
  the practice pitch.
- `docs/notes/match.md`: the match scene, debris, raising and settling, saves, Kubb sets.
  Before touching `scenes/match`.
- `docs/notes/presentation.md`: Woodcut type, title, cards and launcher; Slow motion; Hit
  bursts; Knocks. Before changing the look, the cards, the bursts or the sounds.
- `docs/notes/releases.md`: every release so far.
