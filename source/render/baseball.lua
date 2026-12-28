-- What Baseball Kubb draws (scenes/baseball, scenes/match): the scoreboard over the pitch,
-- the mark on a field kubb that must fall first, and the cards (first bat, rules, box
-- score, winner), each card built once into an image. The words are device/baseballwords.
import "CoreLibs/graphics"
import "core/tw"
import "core/camera"
import "device/baseballwords"
import "render/ui"
import "render/cards"

local gfx <const> = playdate.graphics
local ui, words, camera = tw.render.ui, tw.baseballwords, tw.camera
local BLACK <const>, WHITE <const> = gfx.kColorBlack, gfx.kColorWhite

local rb = {}

rb.tune = {
	board = { x = 4, y = 18, w = 132, row = 13, nameRoom = 86 },   -- the scoreboard, under the rail
	markZ = 0.26,          -- m: the mark's tip, over a standing kubb (0.15 m)
	left = 16, buttonY = 215,
	-- the line score on the cards: the name's room, then a column an inning, then R and K
	nameRoom = 76, col = 15, total = 22,
}

-- ---------- the scoreboard ----------

local board, key = nil, {}

-- Away's runs over home's, a mark by the side batting; under them the inning and the
-- strikes. Drawn again only when one of its values changes.
function rb.board(g)
	local v, K = g.variant, key
	local home = v.away == "A" and "B" or "A"
	local a, h = v.box[v.away].runs, v.box[home].runs
	local round = v.throwoff and v.throwoff.round or 0
	local bat = words.batting(g)
	if not (board and K[1] == g and K[2] == a and K[3] == h and K[4] == v.inning and K[5] == v.half
		and K[6] == v.strikes and K[7] == round and K[8] == bat) then
		K[1], K[2], K[3], K[4], K[5], K[6], K[7], K[8] = g, a, h, v.inning, v.half, v.strikes, round, bat
		local t = rb.tune.board
		local hgt = 3 * t.row + 5
		board = board or gfx.image.new(t.w + 2, hgt + 2, gfx.kColorClear)
		board:clear(gfx.kColorClear)
		gfx.pushContext(board)
		local f = ui.label()
		gfx.setColor(BLACK)
		gfx.fillRect(2, 2, t.w, hgt)
		gfx.setColor(WHITE)
		gfx.fillRect(0, 0, t.w, hgt)
		gfx.setColor(BLACK)
		gfx.setLineWidth(2)
		gfx.drawRect(0, 0, t.w, hgt)
		gfx.setLineWidth(1)
		for i = 1, 2 do
			local side = i == 1 and v.away or home
			local y = 2 + (i - 1) * t.row
			if side == bat then
				gfx.setColor(BLACK)
				gfx.fillTriangle(5, y + 3, 5, y + 11, 10, y + 7)
			end
			ui.text(f, ui.fitName(g.teams[side].name, t.nameRoom), 14, y, false)
			ui.text(f, tostring(i == 1 and a or h), t.w - 6, y, false, "right")
		end
		local y = 3 + 2 * t.row
		gfx.setColor(BLACK)
		gfx.fillRect(0, y, t.w, hgt - y)
		ui.text(f, words.inning(g), 6, y, true)
		if not v.throwoff then
			gfx.setColor(WHITE)
			for i = 1, tw.baseball.STRIKES do
				local x = t.w - 6 - (tw.baseball.STRIKES - i) * 9 - 7
				if i <= v.strikes then gfx.fillRect(x, y + 4, 7, 7) else gfx.drawRect(x, y + 4, 7, 7) end
			end
		end
		gfx.popContext()
	end
	board:draw(rb.tune.board.x, rb.tune.board.y)
end

-- ---------- field kubbs on the baseline ----------

-- A black arrow in a white edge over each kubb in `first` (ids) that still stands.
function rb.marks(ts, cam, first)
	for i = 1, ts.nitems do
		local it = ts.items[i]
		if first[it.id] and not it.toppled then
			local x, y = camera.project(cam, it.x, it.y, rb.tune.markZ)
			if x then
				gfx.setColor(WHITE)
				gfx.fillTriangle(x, y + 3, x - 8, y - 10, x + 8, y - 10)
				gfx.setColor(BLACK)
				gfx.fillTriangle(x, y, x - 5, y - 8, x + 5, y - 8)
			end
		end
	end
end

-- ---------- the cards ----------

local function card(draw)
	local img = gfx.image.new(400, 240, BLACK)
	gfx.pushContext(img)
	draw(ui.label(), ui.display(16), ui.display(32))
	gfx.popContext()
	return img
end

local function rule(y, w)
	gfx.setColor(WHITE)
	gfx.fillRect(rb.tune.left, y, w, 3)
end

local function buttons(a, b)
	local t = rb.tune
	local w = a and ui.button("A", a, t.left, t.buttonY, true) + 18 or 0
	if b then ui.button("B", b, t.left + w, t.buttonY, true) end
end

-- The player picks: last or first bat after winning the throw to go. chosen: 1 last, 2 first.
rb.BATS = { { bat = "last", head = "bat last", line = "THE FINAL REPLY IS YOURS" },
	{ bat = "first", head = "bat first", line = "SCORE BEFORE THEY DO" } }
function rb.bat(chosen)
	return card(function(label, d16, d32)
		local t = rb.tune
		ui.text(label, "YOU WON THE THROW", t.left, 18, true)
		ui.text(d32, "YOUR CALL", t.left - 1, 42, true)
		rule(90, 240)
		for i, b in ipairs(rb.BATS) do
			local y = 106 + (i - 1) * 46
			local on = i == chosen
			if on then
				gfx.setColor(WHITE)
				gfx.fillRect(t.left - 8, y - 5, 384, 42)
			end
			ui.text(d16, b.head, t.left, y, not on)
			ui.text(label, b.line, t.left, y + 19, not on)
		end
		buttons("choose")
	end)
end

function rb.rules()
	return card(function(label, d16)
		local t = rb.tune
		ui.text(d16, "baseball kubb", t.left, 16, true)
		rule(40, 240)
		for i, l in ipairs(words.RULES) do
			local y = 50 + (i - 1) * 19
			gfx.setColor(WHITE)
			gfx.fillRect(t.left, y + 5, 5, 5)
			ui.text(label, l, t.left + 14, y, true)
		end
		buttons("play")
	end)
end

-- The line score at x, y: away over home, an inning a column, runs and kings.
local function line(g, x, y)
	local t, label = rb.tune, ui.label()
	local L = words.line(g)
	local x0 = x + t.nameRoom + 10
	local xr = x0 + L.innings * t.col + 6
	for i = 1, L.innings do ui.text(label, tostring(i), x0 + (i - 1) * t.col, y, true, "center") end
	ui.text(label, "R", xr, y, true, "center")
	ui.text(label, "K", xr + t.total, y, true, "center")
	gfx.setColor(WHITE)
	gfx.fillRect(x, y + 15, xr + t.total + 8 - x, 1)
	for k, row in ipairs(L.rows) do
		local ry = y + 4 + k * 15
		ui.text(label, ui.fitName(row.name, t.nameRoom), x, ry, true)
		for i = 1, L.innings do
			local c = row.cells[i]
			ui.text(label, c and tostring(c) or "-", x0 + (i - 1) * t.col, ry, true, "center")
		end
		ui.text(label, tostring(row.R), xr, ry, true, "center")
		ui.text(label, tostring(row.K), xr + t.total, ry, true, "center")
	end
end

-- System Menu "sheet": the line score and the box score so far.
function rb.box(g)
	return card(function(label, d16)
		local t = rb.tune
		ui.text(d16, g.variant.phase == "over" and "final" or words.saved(g), t.left, 16, true)
		rule(40, 240)
		line(g, t.left, 52)
		local y = 116
		for i, c in ipairs(words.BOX) do
			ui.text(label, c[1], 132 + (i - 1) * 47, y, true, "center")
		end
		gfx.setColor(WHITE)
		gfx.fillRect(t.left, y + 15, 368, 1)
		for k, row in ipairs(words.line(g).rows) do
			local ry = y + 4 + k * 15
			ui.text(label, ui.fitName(row.name, 88), t.left, ry, true)
			for i, c in ipairs(words.BOX) do
				ui.text(label, tostring(g.variant.box[row.side][c[2]]), 132 + (i - 1) * 47, ry, true, "center")
			end
		end
		buttons("rules", "back")
	end)
end

local burst = nil
function rb.winner(g)
	burst = burst or gfx.image.new("images/winner")
	return card(function(label, d16, d32)
		local t, rt = rb.tune, tw.render.cards.tune
		burst:draw(0, 0)
		local name = string.upper(g.teams[g.winner].name)
		if d32:getTextWidth(name) <= rt.winNameRoom then ui.text(d32, name, t.left - 1, 17, true)
		elseif d16:getTextWidth(name) <= rt.winNameRoom then ui.text(d16, name, t.left - 1, 29, true)
		else ui.text(label, ui.fitName(name, rt.winNameRoom), t.left, 32, true) end
		ui.text(d32, name == "YOU" and "win" or "wins", t.left - 1, 61, true)
		rule(106, rt.winRuleW)
		ui.text(label, words.how(g), t.left, 116, true)
		line(g, t.left, 142)
		buttons("rematch", "title")
	end)
end

tw.render.baseball = rb
