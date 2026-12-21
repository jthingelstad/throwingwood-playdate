-- Scenario "drawcalls": the hit throw (as "hit") with every graphics call
-- counted (selftest/_drawcount.lua wraps them when launched with this
-- scenario). The note gives, per kind of frame, the mean and largest number
-- of graphics calls and the text calls: aim (aiming and winding), flight
-- (the baton in the air), impact (from its first touch to rest) and rest.
-- On the device each call costs 20 to 50 us, a text call about 0.6 ms.
-- It fails when a kind's mean leaves its BUDGET below.
-- Frames: 1 in flight, 2 just after the hit.
import "selftest/_throw"

local st = tw.selftest
local throw = tw.scenes.throw

local KINDS = { "aim", "flight", "impact", "rest" }

-- The budget: mean graphics calls per frame of each kind, and how far from it a change
-- may move them before this scenario fails (docs/notes/performance.md, "Current budgets
-- and baselines"). Counts, not milliseconds: the same on every machine. Measured
-- 2026-12-21 on engine 3.3.0: aim 48.1, flight 116.8, impact 136.3, rest 20.5. A change
-- that moves one on purpose measures on the device and moves the number here with it.
local BUDGET = { aim = { 48, 15 }, flight = { 117, 30 }, impact = { 136, 30 }, rest = { 21, 10 } }

st.scenarios.drawcalls = {
	step = function(ctx)
		local C = tw.drawcount
		if not ctx.scene then
			if not C.on then error("draw calls are not counted (launch with selftest=drawcalls)") end
			local steps = {}
			ctx.scene = throw.new(tw.input.scripted(steps))
			for _, x in ipairs(st.planned(ctx.scene)) do steps[#steps + 1] = x end
			throw.enter()
			ctx.sum, ctx.max, ctx.cnt, ctx.txt = {}, {}, {}, {}
			for _, k in ipairs(KINDS) do ctx.sum[k], ctx.max[k], ctx.cnt[k], ctx.txt[k] = 0, 0, 0, 0 end
			ctx.shot = 1
		end
		local s = ctx.scene
		throw.update(s)
		local kind = s.mode
		if kind == "flight" then
			local d = st.sinceContact(s)
			kind = (d and d >= 0) and "impact" or "flight"
		end
		C.n, C.text = 0, 0
		throw.draw(s)
		if ctx.sum[kind] then
			ctx.sum[kind] = ctx.sum[kind] + C.n
			ctx.cnt[kind] = ctx.cnt[kind] + 1
			ctx.txt[kind] = ctx.txt[kind] + C.text
			if C.n > ctx.max[kind] then ctx.max[kind] = C.n end
		end
		if ctx.shot == 1 and kind == "flight" and s.showTime > 0.3 then ctx:capture(); ctx.shot = 2 end
		if ctx.shot == 2 and kind == "impact" then
			local d = st.sinceHit(s)
			if d and d >= 0.05 then ctx:capture(); ctx.shot = 3 end
		end
		local parts = {}
		for _, k in ipairs(KINDS) do
			local n = ctx.cnt[k]
			parts[#parts + 1] = string.format("%s=%.1f/%d/t%.2f", k, n > 0 and ctx.sum[k] / n or 0, ctx.max[k],
				n > 0 and ctx.txt[k] / n or 0)
		end
		ctx.note = "calls(mean/max/text-per-frame) " .. table.concat(parts, " ")
		if s.mode == "aim" and s.throws == 1 and ctx.shot == 3 then
			for _, k in ipairs(KINDS) do
				local n, b = ctx.cnt[k], BUDGET[k]
				local mean = n > 0 and ctx.sum[k] / n or 0
				if n == 0 then error("no " .. k .. " frames counted") end
				if math.abs(mean - b[1]) > b[2] then
					error(string.format("%s frames make %.1f graphics calls on average, budget %d +/- %d", k, mean, b[1], b[2]))
				end
			end
			return true
		end
		if ctx.frame > 500 then error("no throw back to aim by frame 500") end
		return false
	end,
}
