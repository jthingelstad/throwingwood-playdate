-- The Playdate's own settings of the Kubb Engine: every play the engine offers that
-- this game switches off on the device because it stalls a frame, each with the
-- measurement that justified it (docs/notes/performance.md "Engine 0.13 on the
-- device"). Since engine 3.3.2 the engine holds them as data, the tune profile
-- `handheld` (core/profile): this file names it once and writes nothing into the
-- engine's tables itself; the profile checks every field it sets and is the engine's
-- to keep in step with its own renames (kubb-engine tests/lua/test_profile.lua, which
-- also holds the two caches' tests). The measurements stay here, the client's. Imported
-- once by main.lua, so the game, its self-tests and the device checks all run with it.
-- Pure: no playdate.*; tests/lua/test_enginetune.lua holds what the game relies on.
--
-- Measured on the device with the performance check (perfbench), engine 0.9.0
-- against 0.13.1, 2026-11-21, eight kubbs lying in a tight group:
--   one raise decision: apart 0.9 ms, par 33 ms (cpu.raise at pro the same);
--   the settle of the eight in one call (match.settle, the frame the match
--   scene makes it in at the end of a turn): 292 ms on 0.9 at every level,
--   on 0.13.1 290 / 297 ms with the Playdate at beginner / club, 490 ms at pro
--   and 482 ms for a person's kubbs (the engine's advice, par);
--   that transition frame through the match scene: 356 ms on 0.9, 550 ms with
--   the Playdate pro raising, 535 ms for a person's kubbs raised by RAISING:
--   AUTOMATIC.
-- The frame budget is 20 ms while aiming (50 fps) and 40 ms in flight
-- (throw.tune), and the soak counts frames over 100 and 200 ms as slow; the
-- transition was already over both on 0.9, and par adds about 200 ms to it, a
-- half-second freeze. The match scene has no way to spread it (match.setup
-- makes every raise in one call, with the screen still), so:
import "core/tw"
import "core/profile"

tw.profile.use("handheld")

local enginetune = {}

-- What `handheld` sets, and why (the values are the profile's; these are the measurements):
--
-- The carry cache (core/carrycache, in front of flight.speedForCarry). Repeated low-drive
-- carry requests cost a frame on the device; it keeps one exact answer. (Core 1.11 stops
-- the drive floor's search at adjacent floats, kubb-engine edef72d, so the drive's repeats
-- are gone: in the Simulator the drive solves cost the same with the cache and without
-- it, 1.5 m 0.50 ms and 3 m 1.35, where core 1.8 took 1.19 and 3.58 without it. It stays
-- for the plans that still ask the same carry again: a drilled kubb's plan 0.054 ms with
-- it against 0.104 without, a baton at 1.5 m 0.039 against 0.049; at 1, 3 and 8 m the
-- same. docs/notes/performance.md "Engine 1.11".) The engine's own function, the
-- reference for drive-solves, is tw.profile.engine.speedForCarry.
--
-- 1. cpu.raising.pro "apart": the Playdate at pro raises `apart`, as on engine 0.11, not
-- `par` (cpu.raising, 0.12). Nothing is lost in strength: against 0.12's attacker `par`
-- and `apart` are level at pro (kubb-engine docs/VERSIONING.md 0.12.0: 50.3% and 51.8%).
--
-- 3. names.max at namegen.max.player (16), not core/names' 10. Every name is generated
-- since the game's 0.12.0 (kubb-engine docs/NAMES.md 10.2), and core/names.finish, which
-- the roster, the lineup and the saved players' load all clean a name through, would cut
-- "Mighty Maple" to "Mighty Map". Fitted on the screens that show a name (the
-- names-fit self-test measures the widest generated names there).
--
-- 4. cpu.tune.king.step 0.3: field.king's stance search (engine 1.5.0, on at every level:
-- cpu.tune.king) tries the throwing line every 0.3 m, not the engine's 0.15. When a
-- baton's line passes the king, the computer walks the line for a stance that clears it;
-- at eight field kubbs that search took autothrow.choose from 0.049 to 0.185 ms on the
-- desktop at kid, beginner and club (about 18 -> 65 to 68 ms on the device by choose's
-- ratio, a choose frame over the soak's 100 ms); at 0.3 m it is 0.12 ms (about 45 ms).
-- The play still does its job: the engine's probe (a field kubb straight behind the king,
-- thrown at from the baseline, 100 seeds; king toppled, off / 0.15 / 0.3) club gap 0.3 m
-- 83 / 10 / 10, 0.6 m 76 / 0 / 0, 1.0 m 52 / 5 / 2; pro 98 / 2 / 2, 93 / 0 / 0, 62 / 0 / 0
-- (2026-11-28). The Playdate shares no match with another client, so its computer may
-- search more coarsely.
--
-- The raise cache (core/raisecache, in front of raising.options and raising.obstruction):
-- the turn 20 device replay in docs/notes/performance.md, the same neighbours tested at
-- 3,188 possible centres. It caches their projections only while choosing ends. The
-- engine's own functions are tw.profile.engine.options and .obstruction.
--
-- Reviewed for Kubb Engine 1.12.0 (game 1.6.0, 2026-12-02): 1.9 to 1.12 renamed or
-- removed none of these tune values. 1.12 touched core/cpu (field.line's lane estimate
-- reads autothrow.batonHand) and core/autothrow (batonHand, for core/togo's baton to go),
-- not the code each switch stands in front of, so each measurement still holds.
-- autothrow.choose with eight field kubbs in a group costs the same on 1.11 and 1.12 in
-- desktop Lua (beginner 0.047 to 0.048 ms, club 0.053 to 0.054, pro 0.091 to 0.098;
-- docs/notes/performance.md "Engine 1.12"). None was dropped.

-- 2. The game's own, not the engine's: a person's kubbs raised by the match option
-- RAISING: AUTOMATIC (match.setup, in one call) go up `apart`, not by the engine's advice
-- (cpu.advice, par): scenes/match names this for a person's sides in core/match's
-- `raising` when the match raises automatically. The advice stays everywhere it is spread
-- over frames: the end the raise view offers first and REST OF GAME (one kubb a view,
-- 33 ms each).
enginetune.autoRaising = "apart"

-- Kept off, as the engine ships them (not in the profile): the faithful pieces of engine
-- 1.7.0 (the weighed weights, the baton's flat end, bevels, the seated base, islands, the
-- moment of touch), which only the engine's tune/pointer.lua switches on for the web and
-- the iPhone; the Playdate vendors core/ alone. It may run the cheaper physics model and
-- shares no match with another client; switching one on is a device measurement and a
-- decision first (device/corepieces lists them and checks them off;
-- docs/notes/performance.md "Engine 1.7"). The computer's hand is the core's (1.7.0: its
-- tilt apart from its shake).
--
-- Kept on (measured, no stall): field.line and inkast.depth at pro (cpu.tune.line,
-- cpu.tune.depth). autothrow.choose with eight field kubbs standing in a tight group:
-- 15 ms on 0.9, 50 ms at pro on 0.13.1 (17 at club); the Playdate's choose frame 55
-- to 89 ms, once, while its aim is shown still for cpuThink (0.9 s): under the 100 ms
-- the soak counts.

tw.enginetune = enginetune
