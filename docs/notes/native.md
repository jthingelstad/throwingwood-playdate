# The physics in C

The Kubb Engine's physics is written once, in Lua (`source/core/world.lua` and the files it
uses). The engine also ships it as C, made from that Lua by its own tools and checked there
to give the same numbers. The Playdate runs the C when the build has it and the Lua when it
does not. Nothing about a throw changes: only how long a step takes.

**Not yet measured on a Playdate.** In the Simulator on a Mac a step takes 4 us in C and
about 155 us in Lua, the strings between the two included. The device's figure comes from
`perfbench`, whose first section runs four throws both ways (below). Until then no budget,
frame period or physics switch has been changed to spend the time saved.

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
binary. Arm GNU 14.2 and the SDK's own GCC 9.2.1 both build it. Without the Arm compiler the pdx still runs on a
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
