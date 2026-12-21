-- Scenario "saves-31": the saved data of game 3.2.0 build 31 (the released build), as this
-- build loads it in the Simulator. The 15 files are tests/fixtures/saves/build-31/ (their
-- README says how build 31 wrote them); `make selftest` copies them into the build's pdx
-- as fixtures-31/ for the run and takes them out after, so no other build carries them.
-- tests/lua/test_saves31.lua checks the same outcomes under desktop Lua.
--
-- Each file's bytes go, unchanged, into the Data folder under a self-test key, and the
-- game's own code reads them back:
--   players, players-five: players.load keeps every player, name and nextKey
--   player-p1, player-p2: players.history keeps every game (its file and result)
--   match, match-togo-off (a 3.2 match in progress): savedmatch.atLaunch sets it aside as
--     <key>-old, its bytes kept, and nothing is left to resume
--   match-finishing (a 3.2 match whose result was still to write): "finish", handed back
--   crank, matchopts, togo, howto, watch: crank.valid, matchopts.valid and the scenes'
--     own conditions read them as they were set
--   teams: lineup.unpack puts p1 and p2 back on their sides; drills: a new run is kept on
--     top of the records; practice: the practice player is on the roster
-- Self-test keys only (selftest-*), deleted afterwards. One frame: the outcomes.
import "core/tw"
import "core/matchopts"
import "core/lineup"
import "core/drills"
import "core/roster"
import "device/crank"
import "device/savekeys"
import "device/savetag"
import "players"
import "savedmatch"

local file, store = playdate.file, playdate.datastore
local K = tw.savekeys
local DIR = "fixtures-31/"

local FIXTURES = {
	"crank", "drills", "howto", "match", "match-finishing", "match-togo-off", "matchopts",
	"player-p1", "player-p2", "players", "players-five", "practice", "teams", "togo", "watch",
}

local function bytesOf(name)
	local f = file.open(DIR .. name .. ".json", file.kFileRead)
	if not f then error("fixture " .. name .. ".json is not in the build (make selftest copies it)") end
	local b = f:read(1 << 20)
	f:close()
	return b
end

-- the fixture's bytes, unchanged, as the datastore file `key`
local function place(name, key)
	local b = bytesOf(name)
	local f = file.open(key .. ".json", file.kFileWrite)
	f:write(b)
	f:close()
	return json.decode(b)
end

local written = {}
local function key(k)
	local full = K.selftest .. k
	written[#written + 1] = full
	return full
end

local function check(ok, what) if not ok then error(what) end end

tw.selftest.scenarios["saves-31"] = {
	step = function(ctx)
		local lines = {}
		for _, n in ipairs(FIXTURES) do bytesOf(n) end

		-- the rosters
		for _, n in ipairs { "players-five", "players" } do
			local raw = place(n, key(K.players))
			local r = tw.players.load()
			check(#r.players == #raw.players, n .. ": players kept")
			check(r.nextKey == raw.nextKey, n .. ": nextKey kept")
			for _, p in ipairs(raw.players) do
				local got = tw.roster.find(r, p.key)
				check(got and got.name == p.name, n .. ": player " .. p.key)
			end
			lines[#lines + 1] = string.format("%s: %d players", n, #r.players)
		end

		-- the histories
		for _, k in ipairs { "p1", "p2" } do
			local raw = place("player-" .. k, key(K.player .. k))
			local h = tw.players.history(k)
			check(#raw.games > 0 and #h.games == #raw.games, k .. ": games kept")
			for i, e in ipairs(raw.games) do
				check(h.games[i].f == e.f and h.games[i].res == e.res, k .. ": game " .. i)
			end
			lines[#lines + 1] = string.format("player-%s: %d games", k, #h.games)
		end

		-- the matches
		local MK = key(K.match)
		local OLD = MK .. K.old
		written[#written + 1] = OLD
		for _, n in ipairs { "match", "match-togo-off" } do
			place(n, MK)
			if file.exists(OLD .. ".json") then file.delete(OLD .. ".json") end
			local fin, what = tw.savedmatch.atLaunch(MK)
			check(what == "aside" and fin == nil, n .. ": " .. tostring(what))
			check(store.read(MK) == nil, n .. ": still there to resume")
			check(file.exists(OLD .. ".json"), n .. ": its bytes not kept")
			lines[#lines + 1] = n .. ": aside"
		end
		local raw = place("match-finishing", MK)
		local fin, what = tw.savedmatch.atLaunch(MK)
		check(what == "finish" and fin and fin.completion and fin.completion.bytes == raw.completion.bytes,
			"match-finishing: " .. tostring(what))
		lines[#lines + 1] = "match-finishing: finish"

		-- the small files
		check(tw.crank.valid(place("crank", key(K.crank))), "crank: not flipped")
		local kept = place("matchopts", key(K.matchopts))
		local c = tw.matchopts.valid(store.read(K.selftest .. K.matchopts))
		for k, v in pairs(kept) do check(c[k] == v, "matchopts: " .. k) end
		local t = place("togo", key(K.togo))
		check(type(t) == "table" and t.on == false, "togo: not off")
		local hw = place("howto", key(K.howto))
		check(type(hw.seen) == "number" and hw.seen >= 2, "howto: not seen")
		local w = place("watch", key(K.watch))
		check(tonumber(w.speed) == 2, "watch: speed")
		local r = tw.roster.valid(store.read(K.selftest .. K.players))
		local d = place("teams", key(K.teams))
		local L = tw.lineup.unpack(d.match, r, false)
		check(#L.A == 1 and L.A[1].key == "p1" and #L.B == 1 and L.B[1].key == "p2", "teams: match sides")
		check(tw.lineup.unpack(d.vs, r, true).A[1].key == "p1", "teams: vs side")
		local rec = place("drills", key(K.drills))
		local runs = rec["8m"].runs
		local rr = tw.drills.record(rec, tw.drills.list[1], { score = 5 })
		check(rr.runs == runs + 1 and rr.best == 6, "drills: the new run")
		local pr = place("practice", key(K.practice))
		check(tw.roster.find(r, pr.key) ~= nil, "practice: player")
		lines[#lines + 1] = "crank, matchopts, togo, howto: as set"
		lines[#lines + 1] = "watch, teams, drills, practice: as set"

		for _, k in ipairs(written) do
			if file.exists(k .. ".json") then file.delete(k .. ".json") end
		end

		local gfx = playdate.graphics
		gfx.clear(gfx.kColorWhite)
		gfx.drawText("BUILD 31 SAVES", 12, 8)
		for i, l in ipairs(lines) do gfx.drawText(l, 12, 12 + i * 21) end
		ctx:capture()
		ctx.note = "fixtures=" .. #FIXTURES
		return true
	end,
}
