-- The baseline from one end (kubb-engine 3.3.3, docs/SESSION.md there; the engine's session
-- has it for the other clients, which this game does not vendor). A person's baton at the
-- baseline's kubbs is offered an end one first, then the next across.
import "core/tw"

local lineorder = {}
tw.lineorder = lineorder

local STAMP <const> = { "year", "month", "day", "hour", "min" }

-- The order of the throw the match is at: dir, 1 from left to right as the thrower sees it
-- or -1 from right to left; first, no baton of this turn was thrown at the baseline yet; and
-- fell, the last one took a kubb. All of it from what a saved match keeps (its start, its
-- turn and its score sheet), so a resumed turn goes on the same way.
function lineorder.of(game, start)
	local t = game.sheet.turns[game.turn]
	local last = t and t.batons[#t.batons]
	local token = last and last.token or nil
	-- one flip a turn: the start's minute and the turn, mixed (32-bit integers on the device)
	local h = 0
	for i = 1, 6 do
		local v = i == 6 and game.turn or start and start[STAMP[i]] or 0
		h = (h * 31 + math.floor(v)) & 0xffffff
	end
	h = (h * 0x6D2B) & 0x7fffffff
	h = ((h ~ (h >> 13)) * 0x4F35) & 0x7fffffff
	return (h >> 16) & 1 == 0 and 1 or -1,
		-- a baton that took the last field kubb (an F on the sheet) comes before the baseline's first
		token == nil or token:find("F", 1, true) ~= nil,
		token ~= nil and token:find("B", 1, true) ~= nil
end

-- The kubb offered among tg[1..n] ({ x }). from: where the circle was, across, or nil to
-- start at an end. After a kubb fell, the next one the order's way from there, and past the
-- last the nearest back; when none fell, the one nearest across.
function lineorder.target(tg, n, dir, from, fell)
	local ahead, back, near
	for i = 1, n do
		local it = tg[i]
		if from and (not near or math.abs(it.x - from) < math.abs(near.x - from)) then near = it end
		if from and it.x * dir <= from * dir then
			if not back or it.x * dir > back.x * dir then back = it end
		elseif not ahead or it.x * dir < ahead.x * dir then
			ahead = it
		end
	end
	if from and not fell then return near end
	return ahead or back
end
