# Saves from game 3.2.0 build 31

The saved data of the released build (tag `v3.2.0`, Kubb Engine 3.2.0), as `tests/lua/test_saves31.lua` loads it with today's code. Every file is named for the datastore key it was written under (`device/savekeys`). Names are the self-tests' own; nothing here came from a player.

- **From the Simulator.** A worktree at `v3.2.0` ran its own self-tests on 2026-12-21 with a scratch hook (never committed) that copied each datastore write. The files came from these self-tests:
  - `match-finish` (a match played to the end): `players`, `player-p1`, `player-p2`, and `match-finishing`, the save with its result still to write.
  - `players`: `players-five`.
  - `resume`: `match`, a match in progress.
  - `togo`: `match-togo-off`, a match in progress with THROW TO GO off.
- **From the desktop.** A self-test run never writes `crank`, `howto`, `matchopts`, `togo`, `watch`, `teams`, `drills` or `practice`. `make-small.lua` wrote them with build 31's own modules and the exact expressions its scenes write.

`tests/lua/test_saves31.lua` loads each file under desktop Lua. The `saves-31` self-test loads each one in the Simulator: it writes the file's bytes into the Data folder under a `selftest-` key and reads them back through the game's own loaders. What the game does with each file at launch, and why, is in `docs/notes/match.md` ("Saves from another engine").
