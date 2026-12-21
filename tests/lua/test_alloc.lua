-- Allocation budgets: the per-frame functions in source/device and the caches the
-- engine's handheld profile puts in front of it (core/profile) allocate nothing (AGENTS.md: "In per-frame paths avoid making tables or
-- closures"). Each is called once to warm up, then many times with the collector
-- stopped; collectgarbage("count") must not move. Desktop Lua 5.4 makes the same tables
-- and closures as the Playdate's, so a count that moves here moves on the device.
import "device/arcpoint"
import "device/crank"
import "device/frametel"
import "device/timedcrank"
import "device/raisebudget"
import "device/enginetune"
import "core/raising"

local REPS = 1000

-- KB allocated by `reps` calls of fn after a warm-up of as many.
-- The warm-up runs every call once first, with the collector already stopped: Lua
-- allocates a call frame the first time a call goes deeper than before (once, not per
-- call), and a collection frees those frames again.
local function allocated(fn, reps)
	collectgarbage("collect")
	collectgarbage("stop")
	for _ = 1, reps or REPS do fn() end
	local before = collectgarbage("count")
	for _ = 1, reps or REPS do fn() end
	local after = collectgarbage("count")
	collectgarbage("restart")
	return after - before
end

local function none(what, fn, reps)
	local kb = allocated(fn, reps)
	expect.truthy(kb == 0, string.format("%s allocates %.3f KB over %d calls", what, kb, reps or REPS))
end

test("alloc: the harness sees a table, so a zero is a real zero", function()
	local keep = {}
	expect.truthy(allocated(function() keep[#keep + 1] = {} end, 100) > 0, "a table per call counted")
end)

test("alloc: the planned flight sample (device/arcpoint, 0d4038f) allocates nothing", function()
	local t, x, y, z = 0, 0, 0, 0
	none("tw.arcpoint", function()
		t = t + 0.01
		x, y, z = tw.arcpoint(1, 2, 0.4, 2, -3, 10, 9.81, t)
	end)
	expect.truthy(z ~= nil and x ~= nil and y ~= nil)
end)

test("alloc: the crank nudge counter allocates nothing", function()
	local crank, tune = tw.crank, { nudgeBottomDeg = 20, nudgeTurnDeg = 120, nudgeTurns = 3 }
	local N, arm = crank.nudgeNew(), -40
	none("crank.nudge*", function()
		arm = arm + 17
		if arm > 180 then arm = -40 end
		crank.nudgeArm(N, arm, tune)
		if crank.nudgeShown(N, tune) then crank.nudgeWound(N, tune) end
		if arm == -6 then crank.nudgeClear(N) end
	end)
end)

test("alloc: the frame-time log's per-frame count allocates nothing", function()
	local ft, i = tw.frametel.new(), 0
	none("frametel.frame", function()
		i = i + 1
		tw.frametel.frame(ft, 0.02 + (i % 7) * 0.003, (i % 50 < 20) and 0.3 or 1, i % 11 == 0)
	end)
end)

test("alloc: the timed crank's update allocates nothing through wind, swing and release", function()
	local timed, T, i = tw.timedcrank, tw.timedcrank.new(), 0
	local seen = {}
	for _, e in ipairs { "start", "release" } do seen[e] = false end
	none("timedcrank.update", function()
		i = i + 1
		local k = i % 60
		local ev
		if k < 15 then ev = timed.update(T, -12, 0.02, false)          -- wind back (the default start: B)
		else ev = timed.update(T, 0, 0.02, k == 15 or k == 44) end     -- B starts it, B releases it
		if seen[ev] == false then seen[ev] = true end
		if ev == "release" or ev == "late" or ev == "letdown" or k == 59 then timed.reset(T) end
	end)
	expect.truthy(seen.start and seen.release, "the cycle starts a swing and releases it")
end)

test("alloc: the raise budget's probe allocates nothing between yields", function()
	local b, now = tw.raisebudget, 0
	local function clock() return now end
	none("raisebudget", function()
		b.beginFrame(clock, nil)
		for _ = 1, 100 do b.probe() end   -- under its 128 a slice: never yields
	end)
end)

test("alloc: the handheld profile's carry cache allocates nothing on a repeated question", function()
	local carry, ft = tw.flight.speedForCarry, tw.flight.tune
	none("flight.speedForCarry (cached)", function()
		carry(3, 0.3, 0.5, ft.dragK.baton)
	end)
end)

test("alloc: the handheld profile's raise check allocates nothing per candidate once prepared", function()
	local pos = tw.raising.pose
	local ctx = { king = pos(0, 4, true), others = {
		{ id = "a", pose = pos(0.6, 3.6, true) }, { id = "b", pose = pos(-0.5, 4.3, true, 0.4) },
	} }
	local points = {}
	-- all within raising.tune.searchMax of the first prepared candidate: farther ones go to
	-- the engine's own check, which makes its rectangles (the engine's cost, not the cache's)
	for i = 1, 64 do points[i] = pos(-0.3 + i * 0.005, 3.2 + (i % 8) * 0.02, true) end
	local kb, check
	-- inside one decision, after the first two ordinary checks have prepared the cache
	local decide
	decide, check = tw.raisecache.wrap(function(_, c)
		for i = 1, 3 do check(points[i], c) end
		kb = allocated(function()
			for i = 1, #points do check(points[i], c) end
		end, 50)
	end, tw.profile.engine.obstruction)
	decide(nil, ctx)
	expect.truthy(kb == 0, string.format("raise check allocates %.3f KB over 50 x %d candidates", kb, #points))
end)
