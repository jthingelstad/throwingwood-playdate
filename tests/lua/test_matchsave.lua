-- device/matchsave: the save's text, with the finished turns' kept.
import "core/match"
import "core/save"
import "device/matchsave"

local ms, cmatch, save = tw.matchsave, tw.match, tw.save
local here = arg[0]:match("^(.*)/[^/]*$") or "."
local decode = dofile(here .. "/jsonread.lua")

-- a small JSON encoder that counts what it is given
local made = 0
local function encode(v)
	local t = type(v)
	if t == "string" then made = made + #v; return '"' .. v .. '"' end
	if t ~= "table" then made = made + 8; return t == "number" and string.format("%.17g", v) or tostring(v) end
	local out = {}
	if #v > 0 then
		for i = 1, #v do out[i] = encode(v[i]) end
		return "[" .. table.concat(out, ",") .. "]"
	end
	for k, x in pairs(v) do out[#out + 1] = '"' .. k .. '":' .. encode(x) end
	return "{" .. table.concat(out, ",") .. "}"
end

local function text(m)
	local out
	save.write(m, { vs = "B" }, function(d) out = table.concat(ms.pieces(d, encode)) end)
	return out
end
local function whole(m)
	local out
	save.write(m, { vs = "B" }, function(d) out = encode(d) end)
	return out
end

-- a match of misses: the turn changes hands every few batons
local function play(m, turns, each)
	while m.game.turn < turns do
		cmatch.settle(m)
		if m.game:need().kind == "toss" then m.game:toss({ x = 0, y = 6, standing = false, angle = 0 })
		else m.game:throwBaton({}) end
		each()
	end
end

test("matchsave: the text is the whole table's, at every throw", function()
	local m = cmatch.new { start = "A", mode = "x" }
	play(m, 14, function() expect.eq(text(m), whole(m)) end)
	local back = save.unpack(decode(text(m)))
	expect.eq(#back.game.sheet.turns, #m.game.sheet.turns)
	expect.eq(back.game.sheet.current, back.game.sheet.turns[#back.game.sheet.turns])
end)

test("matchsave: two matches in turn never share their turns", function()
	local a, b = cmatch.new { start = "A", mode = "x" }, cmatch.new { start = "B", mode = "y" }
	play(a, 6, function() end); play(b, 9, function() end)
	for _ = 1, 3 do expect.eq(text(a), whole(a)); expect.eq(text(b), whole(b)) end
end)

test("matchsave: a finished turn is encoded once, so a long match costs what a short one does", function()
	local m = cmatch.new { start = "A", mode = "x" }
	local cost = {}
	for _, turn in ipairs { 10, 40 } do
		play(m, turn, function() end)
		text(m); made = 0; text(m)
		cost[turn] = made
	end
	expect.truthy(cost[40] < cost[10] * 1.1, "turn 40 costs " .. cost[40] .. ", turn 10 " .. cost[10])
end)

test("matchsave: checking names a finished turn that changed", function()
	local m = cmatch.new { start = "A", mode = "x" }
	play(m, 5, function() end)
	text(m)
	m.game.sheet.turns[1].side = "Z"
	ms.checking = true
	local ok = pcall(text, m)
	ms.checking = false
	expect.eq(ok, false)
end)

test("matchsave: a failed encode leaves the sheet as it was", function()
	local m = cmatch.new { start = "A", mode = "x" }
	play(m, 5, function() end)
	local turns = m.game.sheet.turns
	local ok = pcall(save.write, m, {}, function(d) ms.pieces(d, function(v)
		if v == d then error("full") end
		return "{}"
	end) end)
	expect.eq(ok, false)
	expect.eq(m.game.sheet.turns, turns)
end)
