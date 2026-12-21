-- The saved data of game 3.2.0 build 31 (Kubb Engine 3.2.0, the released build), as
-- this build reads it at launch. The files in tests/fixtures/saves/build-31/ were written
-- by build 31 itself (the v3.2.0 tag) in the Simulator on 2026-12-21:
--   players, player-p1, player-p2, match-finishing: the "match-finish" self-test (a match
--     played to the end, its roster and histories as matchfinish installs them, and the
--     save with its result still to write)
--   players-five: the "players" self-test's roster (five players, added and renamed)
--   match: the "resume" self-test's match in progress; match-togo-off: the "togo"
--     self-test's, with THROW TO GO off
--   crank, howto, matchopts, togo, watch, teams, drills, practice: the files the self-tests
--     never write (a self-test run keeps off them), made on the desktop by build 31's own
--     code with the exact expressions its scenes write (tests/fixtures/saves/build-31/README.md)
-- Names are the self-tests' own; nothing here came from a player.
import "core/scenes"
import "device/savekeys"
import "device/savetag"
import "device/crank"
import "core/save"
import "core/matchopts"
import "core/history"
import "core/roster"
import "core/lineup"
import "core/drills"

local here = (arg and arg[0] and arg[0]:match("^(.*)/tests/lua/[^/]*$")) or "."
local decode = dofile(here .. "/tests/lua/jsonread.lua")
local DIR = "/tests/fixtures/saves/build-31/"

local function load(name)
	local f = assert(io.open(here .. DIR .. name .. ".json"), name)
	local s = f:read("a")
	f:close()
	return decode(s)
end

local savetag, roster, history, lineup = tw.savetag, tw.roster, tw.history, tw.lineup

test("saves 31: every fixture is a file of a key the game reads", function()
	local K = tw.savekeys
	local keyed = {
		players = K.players, ["players-five"] = K.players, ["player-p1"] = K.player .. "p1",
		["player-p2"] = K.player .. "p2", match = K.match, ["match-togo-off"] = K.match,
		["match-finishing"] = K.match, crank = K.crank, howto = K.howto, matchopts = K.matchopts,
		togo = K.togo, watch = K.watch, teams = K.teams, drills = K.drills, practice = K.practice,
	}
	local p = io.popen('ls "' .. here .. DIR .. '"')
	local n = 0
	for f in p:lines() do
		if f:match("%.json$") then
			n = n + 1
			local name = f:gsub("%.json$", "")
			expect.truthy(keyed[name], f .. " is listed with its key")
			expect.eq(type(load(name)), "table", f)
		end
	end
	p:close()
	expect.eq(n, 15, "fixture files")
end)

test("saves 31: the rosters load with every player and the next key", function()
	for _, name in ipairs { "players", "players-five" } do
		local raw = load(name)
		local r = roster.valid(raw)
		expect.eq(#r.players, #raw.players, name .. " players kept")
		expect.eq(r.nextKey, raw.nextKey, name .. " nextKey kept (keys are never reused)")
		for i, p in ipairs(raw.players) do
			expect.eq(roster.find(r, p.key).name, p.name, name .. " player " .. i)
		end
	end
end)

test("saves 31: each player's history keeps its games, drills and levels", function()
	for _, k in ipairs { "p1", "p2" } do
		local raw = load("player-" .. k)
		local h = history.valid(raw)
		expect.truthy(#raw.games > 0, k .. " played the match")
		expect.eq(#h.games, #raw.games, k .. " games")
		expect.eq(#h.levels, #(raw.levels or {}), k .. " levels")
		for i, e in ipairs(raw.games) do
			expect.eq(h.games[i].f, e.f, k .. " game " .. i .. " file")
			expect.eq(h.games[i].res, e.res, k .. " game " .. i .. " result")
		end
	end
end)

test("saves 31: an unfinished 3.2 match is set aside, never resumed", function()
	for _, name in ipairs { "match", "match-togo-off" } do
		local d = load(name)
		expect.eq(d.engine, "3.2.0", name .. " engine")
		expect.truthy(d.game.phase ~= "over", name .. " is in progress")
		expect.eq(savetag.fits(d), false, name .. " fits")
		-- docs/notes/match.md "Saves from another engine": a 3.2 match moves to match-old
		expect.eq(savetag.launch(d), "aside", name)
	end
end)

test("saves 31: a 3.2 match whose result was still to write is finished", function()
	local d = load("match-finishing")
	expect.eq(d.game.phase, "over")
	expect.eq(type(d.completion.bytes), "string")
	expect.eq(savetag.launch(d), "finish")
end)

test("saves 31: the crank, options and THROW TO GO files read as they were set", function()
	expect.eq(tw.crank.valid(load("crank")), true, "crank flipped")
	local kept = load("matchopts")
	local c = tw.matchopts.valid(kept)
	for k, v in pairs(kept) do expect.eq(c[k], v, "matchopts " .. k) end
	-- scenes/options: THROW TO GO is on unless the file says on = false
	local t = load("togo")
	expect.eq(type(t) == "table" and t.on == false, true, "togo off")
	-- scenes/drills.howtoSeen: seen >= 2
	local h = load("howto")
	expect.truthy(type(h.seen) == "number" and h.seen >= 2, "howto seen")
	-- scenes/match loadSpeed: 2 or 4, else 1
	local w = load("watch")
	expect.eq(tonumber(w.speed), 2, "watch speed")
end)

test("saves 31: the teams file puts the saved players back on their sides", function()
	local r = roster.valid(load("players"))
	local d = load("teams")
	local L = lineup.unpack(d.match, r, false)
	expect.eq(#L.A, 1, "A")
	expect.eq(L.A[1].key, "p1")
	expect.eq(#L.B, 1, "B")
	expect.eq(L.B[1].key, "p2")
	local V = lineup.unpack(d.vs, r, true)
	expect.eq(V.A[1].key, "p1", "vs A")
	expect.eq(d.throws.p1, "hard")
end)

test("saves 31: the guest drill records take a new run, and the practice player is found", function()
	local rec = load("drills")
	local before = rec["8m"].runs
	local r = tw.drills.record(rec, tw.drills.list[1], { score = 5 })
	expect.eq(r.runs, before + 1, "runs")
	expect.eq(r.best, 6, "best kept")
	local practice = load("practice")
	expect.truthy(roster.find(roster.valid(load("players")), practice.key), "practice player")
end)
