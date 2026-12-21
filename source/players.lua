-- Saved players on the Playdate (docs/PLAYERS.md section 2): the roster
-- (core/roster) in the datastore "players" and each player's history
-- (core/history) in "player-<key>". Self-test runs (tw.selftestRun) use
-- their own files ("selftest-players", "selftest-player-<key>") and never
-- read a player's.
--
-- The first load with no roster saved makes one from what earlier builds
-- kept: the names typed for matches (datastore "names") become players, and
-- the drill records (datastore "drills") go to the first of them ("You"
-- when there was none), so nobody's bests vanish. Those files are left as
-- they were.
--
-- A name is generated or typed (the Names screen, scenes/names; docs/notes/
-- saved-players.md "Names"), and a saved player keeps whatever name they have until
-- someone renames them (the owner, 2026-11-21: "Saved players keep their typed names
-- until someone renames them."): nothing here changes a kept name.
import "core/tw"
import "core/roster"
import "core/history"
import "core/names"
import "device/savekeys"

local roster, history, K = tw.roster, tw.history, tw.savekeys
local store = playdate.datastore

local players = {}

local function key(name)
	return tw.selftestRun and (K.selftest .. name) or name
end
players.fileKey = key

local function pad(n) return (n < 10 and "0" or "") .. n end

-- "YYYY-MM-DD" and "YYYY-MM-DD HH:MM" now.
function players.today()
	local t = playdate.getTime()
	return t.year .. "-" .. pad(t.month) .. "-" .. pad(t.day)
end
function players.now()
	local t = playdate.getTime()
	return players.today() .. " " .. pad(t.hour) .. ":" .. pad(t.minute)
end

-- The roster (made, from the old files, the first time).
function players.load()
	local d = store.read(key(K.players))
	if d then return roster.valid(d) end
	local r = roster.new()
	if not tw.selftestRun then
		local today = players.today()
		local added = roster.migrateNames(r, store.read(K.names), today)
		local recs = store.read(K.drills)
		if type(recs) == "table" and next(recs) then
			local owner = added[1] or roster.add(r, tw.names.defaults.you, nil, today)
			if owner then
				local h = history.valid { drills = recs }
				store.write(h, key(K.player .. owner.key))
			end
		end
	end
	players.save(r)
	return r
end

function players.save(r)
	store.write(r, key(K.players))
end

function players.history(k)
	return history.valid(store.read(key(K.player .. k)))
end

function players.saveHistory(k, h)
	store.write(h, key(K.player .. k))
end

-- Remove a player and their history file, and save the roster.
function players.remove(r, k)
	if not roster.remove(r, k) then return false end
	store.delete(key(K.player .. k))
	players.save(r)
	return true
end

tw.players = players
