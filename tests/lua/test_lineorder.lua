import "device/lineorder"

local function row(...)
	local t = {}
	for i, x in ipairs { ... } do t[i] = { x = x } end
	return t
end
local function at(t, dir, from, fell) return tw.lineorder.target(t, #t, dir, from, fell).x end
local START = { year = 2026, month = 12, day = 22, hour = 10, min = 5 }
local function game(turn, ...)
	local b = {}
	for i, token in ipairs { ... } do b[i] = { token = token } end
	return { turn = turn, sheet = { turns = { [turn] = { batons = b } } } }
end

test("line order: an end first, the next across after a hit, the same after a miss", function()
	expect.eq(at(row(-2, -1, 0, 1, 2), 1), -2)
	expect.eq(at(row(-2, -1, 0, 1, 2), -1), 2)
	expect.eq(at(row(-1, 0, 1, 2), 1, -2, true), -1)
	expect.eq(at(row(-2, -1, 0, 1), -1, 2, true), 1)
	expect.eq(at(row(-2, 1, 2), 1, -1, true), 1, "over a gap")
	expect.eq(at(row(-2, -1, 0, 1, 2), 1, 0.2, false), 0, "a miss")
end)

test("line order: on from a kubb picked by hand, then back for those left", function()
	expect.eq(at(row(-2, -1, 0, 2), 1, 1, true), 2)
	expect.eq(at(row(-2, -1, 0), 1, 2, true), 0)
	expect.eq(at(row(-2, -1), 1, 0, true), -1)
	expect.eq(at(row(-2), 1, -1, true), -2)
end)

test("line order: the first at the baseline follows the last field kubb", function()
	local function of(...)
		local _, first, fell = tw.lineorder.of(game(3, ...), START)
		return tostring(first) .. " " .. tostring(fell)
	end
	expect.eq(of(), "true false")
	expect.eq(of("-"), "false false")
	expect.eq(of("-", "B"), "false true")
	expect.eq(of("2F"), "true false")
	expect.eq(of("FB"), "true true")
	expect.eq(of("F", "2B", "-"), "false false")
end)

test("line order: the flip holds for its turn and is about even over turns and matches", function()
	local n, left, changes = 0, 0, 0
	for min = 0, 59 do
		for day = 1, 5 do
			local s = { year = 2026, month = 12, day = day, hour = 10, min = min }
			local was
			for turn = 1, 10 do
				local dir = tw.lineorder.of(game(turn), s)
				expect.eq(tw.lineorder.of(game(turn, "-", "B"), s), dir)
				n = n + 1
				if dir == 1 then left = left + 1 end
				if was and dir ~= was then changes = changes + 1 end
				was = dir
			end
		end
	end
	expect.truthy(left > 0.45 * n and left < 0.55 * n, "from the left: " .. left .. " of " .. n)
	expect.truthy(changes > 0.4 * n * 0.9 and changes < 0.6 * n * 0.9, "changes: " .. changes)
end)
