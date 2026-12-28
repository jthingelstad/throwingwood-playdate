-- The engine's Baseball Kubb folder as this game carries it (source/modes/baseball, with
-- nothing else of the engine's modes/): it loads on the core alone, a game between two
-- computers reaches its end on the real physics, and a save taken at any point of it, the
-- bat's choice and a kubb being placed included, comes back the same and plays on.
import "device/physics"
import "core/match"
import "core/world"
import "core/autothrow"
import "core/save"
import "modes/baseball/mode"
local match, world, auto, save = tw.match, tw.world, tw.autothrow, tw.save

local function new(innings)
	return match.new { variant = "baseball",
		variantOptions = tw.modes.get("baseball").options { innings = innings },
		surface = "Grass", start = { year = 2026, month = 12, day = 27, hour = 9, min = 0 },
		teams = { A = { name = "Ash", players = { { name = "Ash" } } },
			B = { name = "Playdate", players = { { name = "Playdate" } } } } }
end

-- What a save must keep: the mode's state and where every kubb is.
local function stateText(m)
	local out = {}
	local function add(t, at)
		if type(t) ~= "table" then out[#out + 1] = at .. "=" .. tostring(t) return end
		local keys = {}
		for k in pairs(t) do keys[#keys + 1] = k end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		for _, k in ipairs(keys) do add(t[k], at .. "." .. tostring(k)) end
	end
	add(m.game.variant, "v")
	for _, id in ipairs(m.game.ids) do add(m.game.kubbs[id], id) end
	return table.concat(out, "\n")
end

local function again(m)
	local d = save.pack(m)
	local back, why = save.unpack(d)
	expect.truthy(back, "the save loads: " .. tostring(why))
	expect.eq(stateText(back), stateText(m), "the save is the same game")
	return back
end

local function act(m)
	local def = tw.modes.of(m.game)
	local a = def.cpu({ m = m })
	expect.truthy(a, "the computer has an answer to what it owes")
	local ok, why = def.act({ m = m }, a)
	expect.truthy(ok, tostring(why))
	return a.act
end

local function play(seed, level)
	local m = new()
	match.setFirst(m, "A", "test")
	tw.modes.of(m.game).firstDecided({ m = m }, "A")
	local r, did, throws = auto.rng(seed), { choose = 0, place = 0 }, 0
	expect.eq(m.game:need().kind, "variant", "the winner of the throw to go owes the bat")
	while m.game.phase ~= "over" do
		while m.game:need().kind == "variant" do
			m = again(m)
			local k = act(m)
			did[k] = did[k] + 1
		end
		m.game.raisePolicy = tw.cpu.raisePolicy(level)
		if throws % 10 == 0 then m = again(m) end
		local s = match.setup(m)
		if not s then break end
		local a = auto.choose(s, r, nil, level)
		local w = world.new { surface = s.surface, pieces = match.worldPieces(s) }
		auto.launch(w, s, a)
		world.run(w)
		match.resolve(m, world.result(w), not a.legal)
		throws = throws + 1
		expect.truthy(throws < 1500, "the game ends")
	end
	return m, did
end

test("baseball: only what the core has is imported", function()
	local here = (arg and arg[0] and arg[0]:match("^(.*)/tests/lua/[^/]*$")) or "."
	for _, f in ipairs { "mode", "rules" } do
		for line in io.lines(here .. "/source/modes/baseball/" .. f .. ".lua") do
			local what = line:match('^import "([^"]+)"')
			expect.truthy(not what or what:match("^core/") or what:match("^modes/baseball/"), tostring(what))
		end
	end
end)

test("baseball: a game between computers ends, with a save at every choice", function()
	local m, did = play(11, "club")
	local g = m.game
	expect.eq(did.choose, 1, "one choice of bat")
	expect.truthy(did.place > 0, "kubbs were placed")
	local over = tw.modes.of(g).over({ m = m })
	expect.eq(over.winner, g.winner)
	local back = again(m)
	expect.eq(back.game.how, g.how)
end)

test("baseball: a longer game keeps its innings in the save", function()
	local m = again(new(9))
	expect.eq(tw.baseball.innings(m.game), 9)
end)
