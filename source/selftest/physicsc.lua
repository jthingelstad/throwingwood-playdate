-- Scenario "physicsc": the world's step in C against the engine's own Lua, in the game as
-- built (physicscheck). Each throw is run whole, in slices as a scene does with every
-- live value checked, with the C turned off part of the way, and by
-- world.run; and the Lua's own throw with perfbench's pauses in it. Then a throw in the
-- scene, its world made ready while aiming (device/readyworld): the C must take every
-- resting piece as it was packed then, each held against a fresh one.
import "core/tw"
import "device/physics"
import "physicscheck"
import "scenes/title"
import "scenes/throw"
import "core/bench"
import "input"

local function readyThrow(physics)
	local throw = tw.scenes.throw
	local s = throw.new(tw.input.scripted({}))
	local setup = tw.bench.matchSetup("baton")
	throw.prepare(s, setup)
	local frames, used = 0, tw.readyworld.used
	while throw.getReady(s) do frames = frames + 1 end
	throw.autoLaunch(s, tw.autothrow.choose(setup, tw.autothrow.rng(5)))
	for _ = 1, 200 do
		if s.pb and s.pb.steps > 0 then break end
		throw.update(s)
	end
	local n = s.pb and s.pb.w.n or 0
	if tw.readyworld.used ~= used + 1 then error("the world made ready was not used", 0) end
	if physics.partsAhead ~= physics.PARTS then error("the fixed parts were not packed ahead", 0) end
	if physics.ahead ~= n - 1 then error(physics.ahead .. " pieces packed ahead of " .. n - 1, 0) end
	return string.format("; ready: %d pieces in %d frames", physics.ahead, frames)
end

tw.selftest.scenarios.physicsc = {
	step = function(ctx)
		local physics, check = tw.physics, tw.physicscheck
		if not physics.there then error("this build has no C physics", 0) end
		ctx.at = (ctx.at or 0) + 1
		local debris = ctx.at % 2 == 0
		local function different(how, d) error(string.format("throw %d %s: Lua and C differ: %s", ctx.at, how, d), 0) end
		local ms = playdate.getCurrentTimeMilliseconds
		local t0 = ms()
		local lua = check.play(ctx.at, debris, "lua")
		ctx.lua = (ctx.lua or 0) + ms() - t0
		local carried = physics.carried
		t0 = ms()
		local whole = check.play(ctx.at, debris, "whole")
		ctx.c = (ctx.c or 0) + ms() - t0
		if physics.carried == carried then error("the C carried nothing (" .. physics.refused .. " refused)", 0) end
		ctx.steps = (ctx.steps or 0) + lua.w.steps
		local d = check.same(lua, whole)
		if d then different("whole", d) end
		-- as perfbench runs it on the device: the Lua's throw with pauses, the C on in each
		local pauses = 0
		local paused = check.play(ctx.at, debris, "lua", true, function()
			pauses = pauses + 1
			if not tw.world.native then error("the C was left off in a pause", 0) end
		end)
		d = check.same(lua, paused)
		if d then different("lua with pauses", d) end
		if pauses < 2 then error("the Lua's throw ran in one go", 0) end
		for _, how in ipairs({ "slices", "handover" }) do
			local pb, live = check.play(ctx.at, debris, how)
			d = live or check.same(lua, pb)
			if d then different(how, d) end
		end
		d = check.run(ctx.at, debris)
		if d then different("run", d) end
		if ctx.at < #check.throws then return false end
		local title = tw.scenes.title
		title.draw(title.new(tw.input.scripted({})))
		ctx:capture()
		ctx.note = string.format("throws=%d steps=%d lua=%.0fus c=%.0fus a step", ctx.at, ctx.steps,
			ctx.lua * 1000 / ctx.steps, ctx.c * 1000 / ctx.steps) .. readyThrow(physics)
		return true
	end,
}
