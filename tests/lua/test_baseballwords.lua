-- device/baseballwords: Baseball Kubb's words and the numbers on its cards, on games the
-- engine's own rules are played into.
import "device/physics"
import "core/match"
import "modes/baseball/mode"
import "device/baseballwords"
local match, words = tw.match, tw.baseballwords

local function new(innings, bat)
	local m = match.new { variant = "baseball",
		variantOptions = tw.modes.get("baseball").options { innings = innings },
		start = { year = 2026, month = 12, day = 27, hour = 9, min = 0 },
		teams = { A = { name = "Ash", players = { { name = "Ash" } } },
			B = { name = "Playdate", players = { { name = "Playdate" } } } } }
	tw.baseball.def.firstDecided({ m = m }, "A")
	expect.eq(words.saved(m.game), "FIRST BAT")
	assert(m.game:chooseBat("A", bat or "first"))
	return m, m.game
end
local function parts(...) return { parts = { ... } } end

test("baseballwords: innings", function()
	local _, g = new(6)
	expect.eq(words.inning(g), "TOP 1ST")
	expect.eq(words.batting(g), "A")
	g.variant.half, g.variant.inning = "bottom", 4
	expect.eq(words.inning(g), "BOTTOM 4TH")
	expect.eq(words.batting(g), "B")
	expect.eq(words.ordinal(2) .. words.ordinal(3) .. words.ordinal(9), "2ND3RD9TH")
end)

test("baseballwords: the flag says what mattered most", function()
	expect.eq(words.flag(parts({ code = "strike", n = 2 }, { code = "miss" })), "STRIKE 2")
	expect.eq(words.flag(parts({ code = "field", n = 2 }, { code = "run", n = 1 })), "1 RUN")
	expect.eq(words.flag(parts({ code = "run", n = 2 })), "2 RUNS")
	expect.eq(words.flag(parts({ code = "field", n = 1 })), "1 DOWN")
	expect.eq(words.flag(parts({ code = "kingEarly" }, { code = "strike", n = 1 })), "KING TOO SOON")
	expect.eq(words.flag(parts({ code = "king" })), "KING! 1 RUN")
	expect.eq(words.flag(parts({ code = "run", n = 1 }, { code = "kingRebound" })), "KING! 2 RUNS")
	expect.eq(words.flag(parts({ code = "baseEarly" }, { code = "strike", n = 1 })), "FIELD FIRST. NO RUN")
	expect.eq(words.flag(nil), nil)
end)

test("baseballwords: the line score follows the runs", function()
	local _, g = new(7)
	local L = words.line(g)
	expect.eq(L.innings, 7)
	expect.eq(L.rows[1].name, "Ash")
	expect.eq(L.rows[1].cells[1], 0, "the half being played shows")
	expect.eq(L.rows[2].cells[1], nil, "one not begun does not")
	g:throwBaton { toppled = { "b1" } }
	expect.eq(words.flag { parts = { { code = "run", n = 1 } } }, "1 RUN")
	L = words.line(g)
	expect.eq(L.rows[1].cells[1], 1)
	expect.eq(L.rows[1].R, 1)
end)

test("baseballwords: resigned", function()
	local _, g = new(6)
	g:resign()
	expect.eq(words.how(g), "ASH RESIGNED")
	expect.eq(words.line(g).rows[1].cells[1], 0)
end)
