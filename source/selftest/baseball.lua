-- Scenario "baseball": Baseball Kubb against the Playdate, by hand, to a winner. The
-- options screen turns it on; the player (its throws from core/autothrow) picks the bat,
-- places every kubb left standing, and the match is saved and resumed while a kubb is
-- being placed: the resumed game must be the same one. Then a rematch keeps the mode, and
-- a match resigned at the bat's choice ends. No game file and no history are written.
-- Frames: 1 VS PLAYDATE's options for Kubb, 2 for Baseball, 3 the rules, 4 a
-- throw-off, 5 the bat's choice, 6 the player at bat, 7 a marked kubb and 8 the box score (on a copy of the
-- game), then a throw's flag, the placing view, a refused place and the winner.
import "core/tw"
import "input"
import "savedmatch"
import "scenes/match"
import "scenes/options"
import "scenes/baseball"

local scene, options = tw.scenes.match, tw.scenes.options
local A, B = { press = { "a" } }, { press = { "b" } }

-- the game's own state as text: what a save must keep
local function state(g)
	local out = {}
	local function add(t, at)
		if type(t) ~= "table" then out[#out + 1] = at .. "=" .. tostring(t) return end
		local keys = {}
		for k in pairs(t) do keys[#keys + 1] = k end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		for _, k in ipairs(keys) do add(t[k], at .. "." .. tostring(k)) end
	end
	add(g.variant, "v")
	for _, id in ipairs(g.ids) do add(g.kubbs[id].zone, id) end
	return table.concat(out, "\n")
end

local function base()
	return { vs = "B", seed = 5, cpuSeed = 3, cpuThink = 0.12, skipHandoff = true, instant = true,
		byHand = true, computer = "club", togo = true, variant = "baseball", innings = 6 }
end

local function start(r, opts)
	r.p = tw.input.scripted({})
	r.ms = scene.new(r.p, opts)
	r.ms.autoRaise.on = true   -- raising by hand is Kubb's own and has its scenarios
	scene.enter()
end
local function feed(r, ...) r.p.steps, r.p.i, r.p.k = { ... }, 1, 0 end

local function optionsFrames(ctx)
	local o = options.new(tw.input.scripted {}, "vs", { scripted = true })
	if o.rows[1].key ~= "game" or #o.rows ~= 7 then error("VS PLAYDATE's rows: " .. #o.rows) end
	options.draw(o)
	ctx:capture()
	o = options.new(tw.input.scripted { { press = { "right" } }, { n = 1 }, { press = { "down" } }, { press = { "right" } } }, "vs",
		{ scripted = true })
	for _ = 1, 5 do options.update(o) end
	options.draw(o)
	ctx:capture()
	local opts = {}
	options.apply(o, opts)
	if opts.variant ~= "baseball" or opts.innings ~= 7 then
		error("the options gave " .. tostring(opts.variant) .. " " .. tostring(opts.innings))
	end
	for _, row in ipairs(o.rows) do
		if row.key == "opening" or row.key == "stacking" then error("Baseball shows " .. row.key) end
	end
	tw.render.baseball.rules():draw(0, 0)
	ctx:capture()
end

local function resumed(ctx, r)
	local d = playdate.datastore.read(scene.saveKey())
	if not d then error("no save while a kubb is placed") end
	local opts, rematch = tw.savedmatch.resumeOptions(d)
	if opts.variant ~= "baseball" or opts.innings ~= 6 then error("the resumed options lost the mode") end
	if rematch.variant ~= "baseball" or rematch.innings ~= 6 then error("the rematch lost the mode") end
	local was = state(r.ms.m.game)
	if state(opts.resume.game) ~= was then error("the resumed game is another one") end
	local o = base()
	o.resume, o.saveKey = opts.resume, scene.saveKey()
	start(r, o)
	if r.ms.phase ~= "ask" or r.ms.ask.kind ~= "place" then error("resumed at " .. r.ms.phase) end
	if state(r.ms.m.game) ~= was then error("resuming changed the game") end
end

-- A copy of the game with a field kubb standing by the Playdate's baseline (a toss seldom
-- stops there): the player's aim shows its mark, and A on the box score the rules.
local function marked(ctx, m)
	local copy = tw.save.unpack(tw.save.pack(m, { vs = "B" }))
	local k = copy.game:fieldKubbs("B")[1]
	k.pose = { x = 0.25, y = tw.pitch.baseline.B - 0.1, standing = true, angle = 0 }
	local p = tw.input.scripted {}
	local ms = scene.new(p, { vs = "B", resume = copy, noSave = true, noFile = true, variant = "baseball", innings = 6 })
	scene.enter()
	if ms.ts.over.count ~= 1 then error(ms.ts.over.count .. " kubbs marked, not 1") end
	for _ = 1, 2 do scene.update(ms) scene.draw(ms) end
	ctx:capture()
	ms.sheetWanted = true
	scene.update(ms)
	scene.draw(ms)
	ctx:capture()
	p.steps, p.i, p.k = { A, { n = 1 }, B, { n = 1 }, B }, 1, 0
	scene.update(ms)
	if not ms.rules then error("A on the box score opened no rules") end
	for _ = 1, 4 do scene.update(ms) end
	if ms.rules or ms.box then error("the box score did not close") end
end

-- A tie after six, runs and kings: the throw-off, one baton each (the rules' own turn over
-- to it, from a bottom of the sixth that ends on a third strike).
local function throwoff(ctx)
	local m = tw.match.new { variant = "baseball", variantOptions = tw.modes.get("baseball").options { innings = 6 },
		start = { year = 2026, month = 12, day = 27, hour = 9, min = 0 }, teams = tw.names.teams { A = "You", B = "Playdate" } }
	local g = m.game
	local n = 0
	while not g.variant.throwoff do
		n = n + 1
		if n > 400 then error("no throw-off after 400 throws") end
		local need = g:need()
		if need.kind == "variant" then tw.scenes.baseball.cpuActs(m)
		else g:throwBaton({ toppled = {} }) end   -- nobody scores
	end
	local ms = scene.new(tw.input.scripted {}, { vs = "B", resume = tw.save.unpack(tw.save.pack(m, { vs = "B" })), noSave = true,
		noFile = true, variant = "baseball", innings = 6 })
	scene.enter()
	if ms.setup.side ~= "A" then error("the throw-off starts with " .. ms.setup.side) end
	for _ = 1, 2 do scene.update(ms) scene.draw(ms) end
	ctx:capture()
end

tw.selftest.scenarios.baseball = {
	step = function(ctx)
		if ctx.frame == 1 then
			playdate.display.setRefreshRate(0)
			optionsFrames(ctx)
			throwoff(ctx)
			ctx.run = { shots = {}, placed = 0, t0 = playdate.getCurrentTimeMilliseconds() }
			local o = base()
			o.saveKey = scene.saveKey()   -- (a seeded match saves nothing by itself)
			start(ctx.run, o)
		end
		local r = ctx.run
		-- the player wins every throw to go here
		local tg = r.ms.tg
		if tg and tg.mode == "verdict" then tg.v.first, tg.v.how = "A", tg.v.how == "again" and "closest" or tg.v.how end
		scene.update(r.ms)
		scene.draw(r.ms)
		local ms, shots = r.ms, r.shots
		local ts, g = ms.ts, ms.m.game
		local function shot(name)
			if shots[name] then return false end
			shots[name] = true
			ctx:capture()
			return true
		end
		if r.resign then
			if ms.phase == "togo" then return false end
			if ms.phase == "ask" then scene.resign(ms) return false end
			if ms.phase ~= "over" then error("the resigned match goes on: " .. ms.phase) end
			if g.winner ~= "B" then error("resigned, and " .. tostring(g.winner) .. " won") end
			ctx.note = string.format("placed %d, %s, %d frames", r.placed, r.note, ctx.frame)
			return true
		end
		if ms.phase == "ask" and r.p:finished() then
			if ms.ask.kind == "choose" then
				shot("bat")
				feed(r, A)   -- last
			elseif not shots.place then
				shot("place")
				feed(r, { hold = { "left" }, n = 90 })
			elseif not shots.refused then
				if not ms.ask.why then error("a corner's stake refuses nothing") end
				shot("refused")
				resumed(ctx, r)
			else
				r.placed = r.placed + 1
				feed(r, A)
			end
		elseif ms.phase == "play" and ms.setup and ms.setup.side == "A" and ms.setup.projectile == "baton" then
			if ts.mode == "aim" then
				shot("aim")
				if not shots.marked and #g:fieldKubbs("B") > 0 then
					marked(ctx, ms.m)
					shots.marked, shots.box = true, true
				end
			elseif ts.flagText then shot("flag") end
		elseif ms.phase == "over" then
			shot("winner")
			for _, k in ipairs { "bat", "aim", "flag", "place", "refused", "marked", "box" } do
				if not shots[k] then error("no frame of " .. k) end
			end
			if ms.file then error("a Baseball match wrote a game file") end
			if playdate.datastore.read(scene.saveKey()) then error("the finished match is still saved") end
			r.note = tw.baseballwords.how(g)
			-- another, resigned at the choice of the bat
			local o = base()
			o.noSave = true
			start(r, o)
			r.resign = true
		end
		if ctx.frame > 60000 or playdate.getCurrentTimeMilliseconds() - r.t0 > 100000 then
			error(string.format("not done by frame %d: %s, %s, %s, %s to throw, %s", ctx.frame, ms.phase, ts.mode,
				tw.baseballwords.inning(g), tostring(ms.setup and ms.setup.side), g:need().kind))
		end
		return false
	end,
}
