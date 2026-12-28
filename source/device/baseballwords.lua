-- Baseball Kubb's words on the Playdate, and the numbers its cards show, read from the
-- engine's game (modes/baseball/rules) and its rulings. The web's words
-- (src/modes/baseball/words.ts), cut to what a 400 px screen holds. Pure: no playdate.*
-- (tests/lua/test_baseballwords.lua). Never call tw.baseball.view while a kubb is being
-- placed: it tries 501 places along the baseline, too slow for the device.
import "core/tw"

local words = {}

local function other(side) return side == "A" and "B" or "A" end

local ORD = { "1ST", "2ND", "3RD" }
function words.ordinal(n) return ORD[n] or (n .. "TH") end

-- the side batting now: in a throw-off the one to throw
function words.batting(g)
	local v = g.variant
	if v.throwoff then return v.throwoff[v.away] == nil and v.away or other(v.away) end
	return v.half == "top" and v.away or other(v.away)
end

-- "TOP 3RD" | "BOTTOM 3RD" | "THROW-OFF 2"
function words.inning(g)
	local v = g.variant
	if v.throwoff then return "THROW-OFF " .. v.throwoff.round end
	return (v.half == "top" and "TOP " or "BOTTOM ") .. words.ordinal(v.inning)
end

-- The title's line for a saved game: "TOP 3RD", or the bat not chosen yet.
function words.saved(g)
	if g.variant.phase == "choose" then return "FIRST BAT" end
	return words.inning(g)
end

-- The flag at rest, from the mode's ruling codes: what mattered most.
function words.flag(ruling)
	local n = {}
	for _, p in ipairs(ruling and ruling.parts or {}) do n[p.code] = p.n or 1 end
	if n.kingEarly then return "KING TOO SOON" end
	if n.king or n.kingRebound then
		local runs = (n.run or 0) + 1
		return "KING! " .. runs .. (runs == 1 and " RUN" or " RUNS")
	end
	if n.throwoffHit then return "HIT" end
	if n.throwoffMiss then return "MISS" end
	if n.run then return n.run .. (n.run == 1 and " RUN" or " RUNS") end
	if n.baseEarly then return "FIELD FIRST. NO RUN" end
	if n.strike then return (n.helicopter and "HELICOPTER. " or "") .. "STRIKE " .. n.strike end
	if n.field then return n.field .. " DOWN" end
	return nil
end

-- The cue as the player's batons begin. first: how many field kubbs stand on the baseline.
function words.cue(g, first)
	local v = g.variant
	if v.throwoff then return "THROW-OFF: ONE BATON EACH" end
	if first > 0 then return first == 1 and "MARKED KUBB FIRST: NO RUN" or "MARKED KUBBS FIRST: NO RUN" end
	if g:last() then return "LAST INNING: THREE STRIKES" end
	return words.inning(g) .. ": YOU BAT"
end

-- The line score: { away, innings = n, rows = { { side, name, cells = { runs | nil }, R, K }, ... } },
-- away first. A half being played shows its runs so far.
function words.line(g)
	local v = g.variant
	local out = { away = v.away, innings = tw.baseball.innings(g), rows = {} }
	local open = v.phase == "play" or v.phase == "place"
		or (v.phase == "over" and g.how == "resigned" and not v.throwoff)
	local batting = v.half == "top" and v.away or other(v.away)
	for _, side in ipairs { v.away, other(v.away) } do
		local cells = {}
		for i, r in ipairs(v.innings[side]) do cells[i] = r end
		if open and side == batting and #cells < v.inning then cells[v.inning] = v.halfRuns end
		local b = v.box[side]
		out.rows[#out.rows + 1] = { side = side, name = g.teams[side].name, cells = cells, R = b.runs, K = b.kings }
	end
	return out
end

-- The box score's columns after the name.
words.BOX = { { "THROWN", "batons" }, { "HITS", "hits" }, { "RUNS", "runs" }, { "KINGS", "kings" },
	{ "OUTS", "strikeouts" }, { "LEFT", "left" } }

-- How a finished game was won, one line.
function words.how(g)
	local A, B = g.variant.box.A, g.variant.box.B
	local W, L = g.winner == "A" and A or B, g.winner == "A" and B or A
	local score = W.runs .. " TO " .. L.runs
	if g.how == "resigned" then return string.upper(g.teams[other(g.winner)].name) .. " RESIGNED" end
	if g.how == "kings" then return "TIED " .. score .. ". KINGS " .. W.kings .. " TO " .. L.kings end
	if g.how == "throwoff" then return "TIED " .. score .. ". WON THE THROW-OFF" end
	if g.how == "walkoff" then return score .. ", A WALK-OFF" end
	return score
end

-- The rules, a line each.
words.RULES = {
	"SIX BATONS OR THREE STRIKES, THEN SWAP",
	"BASE KUBB DOWN: ONE RUN",
	"FIELD AND MARKED KUBBS FALL FIRST: NO RUN",
	"ALL CLEAR? KING: ONE RUN, AND A FRESH PITCH",
	"KING TOO SOON: THEIR RUN, YOUR HALF IS OVER",
	"FIELD KUBB LEFT UP: IT GOES TO THE BASELINE",
	"LAST INNING: THROW UNTIL THREE STRIKES",
	"TIED? MOST KINGS, THEN A THROW-OFF",
}

tw.baseballwords = words
