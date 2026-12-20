-- Scenario "match-stacking": match-whole's scripted match with Kubb Stacking on
-- (kubb-engine 3.3.0, the STACKING row: core/matchopts.apply sets opts.stacking and
-- scenes/match passes it to core/match.new). The game must play with stacking, and
-- the match must reach a winner (or a resignation after 30 turns) with its game file
-- written. Frames: 1 the first aim view with a kubb standing on a stack (when one
-- forms), 2 the winner card. The marker notes the most kubbs on stacks at once.
import "selftest/_match"

local st = tw.selftest

local stackShot, most = false, 0

local function onStacks(g)
	local n = 0
	for _, k in pairs(g.kubbs) do
		if k.pose and k.pose.stack and k.pose.standing then n = n + 1 end
	end
	return n
end

st.scenarios["match-stacking"] = st.matchScenario {
	opts = { seed = 5, instant = true, skipHandoff = true, maxTurns = 30, stacking = true },
	refreshRate = 0,
	maxFrames = 20000,
	step = function(ms, ctx)
		local g = ms.m.game
		if not g.stacking then error("the match plays without Kubb Stacking") end
		local n = onStacks(g)
		if n > most then most = n end
		if not stackShot and n > 0 and ms.phase == "play" and ms.ts.mode == "aim" then
			ctx:capture()
			stackShot = true
		end
		if ms.phase == "over" then
			if not ms.file then error("no game file: " .. tostring(ms.fileError)) end
			if not playdate.file.exists(ms.file) then error(ms.file .. " missing") end
			if not stackShot then ctx:capture() end
			ctx:capture()
			ctx.note = ctx.note .. string.format(" turns=%d throws=%d stacked=%d winner=%s file=%s", g.turn,
				ms.throws, most, g.winner, ms.file)
			return true
		end
		return false
	end,
}
