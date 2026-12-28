# The physics in C

The Kubb Engine's physics is written once, in Lua (`source/core/world.lua` and the files it
uses). The engine also ships it as C, made from that Lua by its own tools and checked there
to give the same numbers. The Playdate runs the C when the build has it and the Lua when it
does not. Nothing about a throw changes: only how long a step takes.

**On a Playdate** (2026-12-28, `perfbench`, engine 4.3.4, built with GCC 9.2.1; raw in
`telemetry/2026-12-28/bench/`), ms a step:

| Throw | Steps | Lua | C, whole | C, in slices |
| --- | --- | --- | --- | --- |
| 1 | 428 | 23.21 | 2.64 | 3.03 |
| 2 | 364 | 10.23 | 1.93 | 2.24 |
| 3 | 499 | 8.66 | 1.25 | 1.40 |
| 4 | 572 | 27.01 | 3.29 | 4.15 |
| all | 1863 | 17.94 | 2.33 | 2.78 |

Slices are how the game plays a throw: 6.5 times faster than the Lua, with the same result in
all four. In the performance check's throws, release to rest went from 3.9 to 12.7 s in Lua
(d928a00, `PHYSICS=lua`) to 2.2 to 2.9 s in C (aa4c103). The slowest frame of each throw got
longer, from 62 to 82 ms to 100 to 130 ms. The cause was packing the world for the C, all on
the throw's first flight frame: 29 pieces of 112 fields, in Lua. Packing a piece in one string
took about 11 ms off (b58f207: 90 to 119 ms); `perfbench` then showed the first flight frame as
the longest in all five throws, with packing 52 to 72 ms of it.

Three whole matches on the C (`tw.soak`, 285 throws, 21 minutes) had no error, 39 good save
checks and flat memory (2,464 KB after each match). 156 frames took over 200 ms: 16 of the 18
slowest were the end of a throw, whose landing, ruling and save now take a frame each
([match.md](match.md) "The end of a throw"). The other two (366 and 360 ms, rest to the next
aim) were the soak's own: a scripted match has the engine raise a turn's kubbs in one frame
(8 take 353 to 361 ms there), while a played match raises them one at a time in the raising
view, or all at once only behind SKIP. The soak's report now names it ("scripted raise").

The same soak on 2625d56 (other seeds): 15 frames over 200 ms in 231 throws, where it was 156
in 285, and none of the slowest is a landing any more. Fifteen of the 18 slowest listed are
at the step from rest to the aim, 3 are saves (156 to 205 ms while the picture is still; the
benchmark's save is 73 ms, and why these took longer is not measured).

The time saved is not spent on a smoother half circle: at a `swingPeriod` of 50 or 40 ms the
throws got longer ([presentation.md](presentation.md)). No budget, frame period or physics
switch has been changed.

## Ready before the throw

`source/device/readyworld.lua` makes the next throw's world while the player (or the
Playdate) aims, a step a frame, from `throw.getReady`: the empty world, the six stakes, the
parts that are the same for every throw (`physics.readyPart`: the tunes and the surface),
then each piece. The release takes
that world, adds what the aim had no time for and launches, so the first flight frame packs
the thrown piece alone. Only what cannot change is packed early: a piece at rest, before the
world's first step. A new pitch (`throw.setPieces`, `throw.standUp`) starts over, and at the
release every piece is compared with the pitch, with the surface and the wind; if one
differs the world is made afresh, as before. In every self-test each piece packed early is
compared byte for byte with a fresh one (`physics.checking`).

On the device (2625d56, 2026-12-28) the slowest frame of the five throws fell from 90 to 119
ms to 56 to 73 ms, and packing in the throw from 52 to 72 ms to 18 to 22 ms. That version made
the empty world and its stakes in one step, 27 ms in one frame of the aim (on top of the
Playdate's choice of throw, already its longest), and left the fixed parts in the throw. Both
are now spread over the aim, and the frame that chooses does none of it: on e7c33fd the longest
step of the aim is 7 to 8 ms, and the choice is back from 117 to 92 ms. The fixed parts were
only about 2 ms of what the throw still packs (now 15 to 20 ms); what the rest is has not been
timed, and the slowest frame of a throw did not move (49 to 75 ms).
`perfbench` prints the packing left in the throw, and the longest step in the aim.

## The parts

| File | What it is |
| --- | --- |
| `native/engine/*.h` | The engine's C, vendored byte for byte with the core (`make vendor-sync`). Never edited. |
| `tools/physics32.mjs` | Makes the 32-bit form in `build/native`: `double` to `float`, 64-bit integers to 32-bit, each constant and maths function to its 32-bit twin. The Playdate's Lua has 32-bit numbers, so this C does the same sums. It stops on any 64-bit code it does not know. |
| `native/kubbc.c` | The Playdate's bridge, and the only C written here. |
| `source/device/physics.lua` | The bridge's Lua half. `main.lua` imports it before anything of the engine's, because `core/world` looks for `kubbPhysics` once, as it loads. |
| `source/physicscheck.lua` | The C held against the Lua, for the self-test and the performance check. |

The SDK gives C no way to read a Lua table, so the world crosses as one packed string. It
then stays in C for the whole throw. Each slice hands back the new poses, the first touches
and each moved piece's place, speed and outcome, which is what a scene reads while a throw
is in the air. The rest of the Lua world catches up when the throw ends, or when the Lua
has to go on by itself (`physics.sync`).

The C refuses a world with listeners, patches, a blast or the faithful rims, and the Lua
runs it. A step that needs more room than the C has (128 contacts, 32 pieces) is dropped
and the Lua goes on from the last good step. `tw.world.native = false` turns the C off.

The C keeps about 0.6 MB for good. Its deepest function takes under 500 bytes of stack.

## Building

`make build` compiles a library for the Simulator (`clang`, or `gcc` on Linux) and, when
`arm-none-eabi-gcc` is at `~/Developer/arm-gnu-toolchain/bin` or on PATH, the device's
binary. Arm GNU 14.2 and the SDK's own GCC 9.2.1 both build it (2.54 and 2.77 ms a step in slices
on the device). Without the Arm compiler the pdx still runs on a
Playdate, on the Lua. `make release` refuses to build without it. `make build PHYSICS=lua`
leaves the C out.

The flags that keep the sums the same are `CMATHS` in the Makefile: no fused multiply and
add, no rearranged maths. Do not add `-ffast-math` or `-O3` without the check below.

## Checking

- `make selftest SCENARIOS=physicsc`: eight throws in the Lua, in one call to the C, in
  slices with every live value compared at each one, with the C turned off and on as the
  throw flies, and through `world.run`. Every pose, body field and count must be equal, to
  the last digit.
- `perfbench` (docs/notes/performance.md) does the same for four throws on the device,
  where the C comes from another compiler: ms a step for each, and `the same` or what
  differed. The Lua's throw is run half a second at a time: whole, it took about the 10 s
  after which the Playdate's watchdog resets it, and did (2026-12-28).
- After an engine update both run again. A new field the C needs arrives by itself: the
  names come from the engine's own tables (`kubbcFields`).
