-- Baseball Kubb inside the match scene (scenes/match): what a side does besides throwing.
-- The rules are the engine's (modes/baseball); this holds the player's two choices:
--   the first bat   after winning the throw to go: up/down, A
--   a kubb to place each field kubb the Playdate left standing goes on the player's own
--                   baseline: left/right or the crank, A. The engine checks the place.
-- The Playdate's own choices are made at once (def.cpu). Made for one player against the
-- Playdate (Jamie, 2026-12-27): PASS + PLAY plays Kubb alone.
import "CoreLibs/graphics"
import "core/tw"
import "core/pitch"
import "core/frame"
import "core/match"
import "modes/baseball/mode"
import "device/savekeys"
import "device/baseballwords"
import "render/ui"
import "render/baseball"
import "scenes/settle"

local gfx <const> = playdate.graphics
local pitch, frame, words = tw.pitch, tw.frame, tw.baseballwords
local ui, rb, parts = tw.render.ui, tw.render.baseball, tw.scenes.settle.parts
local floor, min, max = math.floor, math.min, math.max
local BLACK <const>, WHITE <const> = gfx.kColorBlack, gfx.kColorWhite

local bb = {}

bb.tune = {
	scale = 70, left = 25, baseY = 190,     -- px a metre, the left sideline, the baseline
	speed = 0.5, accel = 1.6, most = 2.0,   -- m/s: the kubb with the d-pad held
	crankM = 1 / 360,                       -- m a degree of crank
	kubbPx = 9, cursorPx = 13,
}

function bb.is(m) return m.game.variant ~= nil and m.game.variant.id == "baseball" end

-- ---------- the options file (scenes/options writes the game and the innings) ----------

-- { game = "kubb" | "baseball", innings = 6..9, rules = true once the rules were shown }
function bb.kept()
	local ok, d = pcall(playdate.datastore.read, tw.savekeys.game)
	d = ok and type(d) == "table" and d or {}
	local n = math.tointeger(tonumber(d.innings) or 0)
	return { game = d.game == "baseball" and "baseball" or "kubb",
		innings = (n and n >= 6 and n <= 9) and n or tw.baseball.INNINGS, rules = d.rules == true }
end
function bb.keep(d)
	if not tw.selftestRun then playdate.datastore.write(d, tw.savekeys.game) end
end

-- ---------- what is asked ----------

-- The side that owes a choice, or nil.
function bb.waiting(m)
	if tw.match.over(m) then return nil end
	local n = m.game:need()
	return n.kind == "variant" and n.side or nil
end

function bb.cpuActs(m)
	local def = tw.baseball.def
	local ok, why = def.act({ m = m }, def.cpu { m = m })
	assert(ok, why)
end

-- The player's choice now. `placed`: how many of this half's kubbs are placed already.
function bb.ask(m, provider, placed)
	local g = m.game
	local v = g.variant
	local a = { m = m, g = g, input = provider, side = v.wait, kind = v.phase, img = nil, done = false }
	if v.phase == "choose" then
		a.row = 1
	else
		a.placed, a.held, a.kubb = placed or 0, 0, v.place[1]
		a.x = frame.point(a.side, g:autoPlace(), pitch.baseline[a.side])
		a.why = nil
	end
	return a
end

-- One frame of the player's choice: true once it is made.
function bb.update(a)
	local p = a.input
	p:advance()
	if a.kind == "choose" then
		if p:pressed("up") or p:pressed("down") then a.row, a.img = 3 - a.row, nil end
		if p:pressed("a") then
			assert(a.g:chooseBat(a.side, rb.BATS[a.row].bat))
			return true
		end
		return false
	end
	local t = bb.tune
	local dt = p:dt()
	local dx = (p:held("right") and 1 or 0) - (p:held("left") and 1 or 0)
	local move = p:crank() * t.crankM
	if dx ~= 0 then
		a.held = a.held + dt
		move = move + dx * min(t.most, t.speed + t.accel * a.held) * dt
	else
		a.held = 0
	end
	if move ~= 0 then
		local edge = pitch.halfWidth - pitch.kubbSide / 2
		a.x = max(-edge, min(edge, a.x + move))
		local ok, why = a.g:placeCheck((frame.point(a.side, a.x, 0)))
		a.why = (not ok) and parts.whyLabel(why) or nil
	end
	if p:pressed("a") then
		local ok, why = a.g:placeKubb(a.side, (frame.point(a.side, a.x, 0)), a.kubb)
		if ok then return true end
		a.why = parts.whyLabel(why)
	end
	return false
end

-- ---------- the placing view ----------

local function at(x, y)
	local t = bb.tune
	return floor(t.left + (x + pitch.halfWidth) * t.scale + 0.5), floor(t.baseY - y * t.scale + 0.5)
end

local function box(cx, cy, k, fill)
	gfx.setColor(fill)
	gfx.fillRect(cx - k // 2, cy - k // 2, k, k)
	gfx.setColor(BLACK)
	gfx.setLineWidth(2)
	gfx.drawRect(cx - k // 2, cy - k // 2, k, k)
	gfx.setLineWidth(1)
end

-- The player's own end from above, the baseline at the bottom.
local function placeView(a)
	local t, st = bb.tune, tw.scenes.settle.tune
	local g = a.g
	local waiting = {}
	for _, id in ipairs(g.variant.place) do waiting[id] = true end
	gfx.setPattern(st.rough)
	gfx.fillRect(0, 14, 400, 226)
	local x0, y0 = at(-pitch.halfWidth, 0)
	local x1 = at(pitch.halfWidth, 0)
	gfx.setColor(WHITE)
	gfx.fillRect(x0, 14, x1 - x0, y0 - 14)
	gfx.setClipRect(0, 14, 400, 226)
	-- where no kubb may stand: a baton length from each stake
	local r = floor((pitch.batonLength + pitch.kubbSide / 2) * t.scale + 0.5)
	for _, s in ipairs(pitch.stakes) do
		local vx, vy = frame.point(a.side, s.x, s.y)
		if vy < 1 then
			local cx, cy = at(vx, vy)
			gfx.setPattern(st.keepOut)
			gfx.fillCircleAtPoint(cx, cy, r)
			gfx.setColor(BLACK)
			gfx.drawCircleAtPoint(cx, cy, r)
			gfx.fillRect(cx - 2, cy - 2, 4, 4)
		end
	end
	gfx.setColor(BLACK)
	gfx.setLineWidth(2)
	gfx.drawLine(x0, 14, x0, y0)
	gfx.drawLine(x1, 14, x1, y0)
	gfx.setLineWidth(3)
	gfx.drawLine(x0, y0, x1, y0)
	gfx.setLineWidth(1)
	-- the kubbs: white where they stand, grey the ones still to place, the one in hand a ring
	for _, k in ipairs(g:onPitch()) do
		local vx, vy = frame.point(a.side, k.pose.x, k.pose.y)
		if vy < 2.6 then
			local cx, cy = at(vx, vy)
			if k.id == a.kubb then
				gfx.setColor(BLACK)
				gfx.drawCircleAtPoint(cx, cy, 8)
				gfx.fillRect(cx - 1, cy - 1, 3, 3)
			else
				box(cx, cy, t.kubbPx, WHITE)
				if waiting[k.id] then
					gfx.setPattern(st.keepOut)
					gfx.fillRect(cx - 3, cy - 3, 6, 6)
				end
			end
		end
	end
	gfx.clearClipRect()
	local total = a.placed + #g.variant.place
	parts.rail(string.upper(tw.match.teamName(a.side, g)), "KUBB TO YOUR BASELINE", (a.placed + 1) .. " OF " .. total,
		"PLACE A KUBB")
	local bx = 6
	bx = bx + parts.hint("lr", "MOVE", bx, 214) + 8
	parts.buttonPlaque("A", "PLACE", bx, 214)
end

function bb.draw(a)
	if not a.img then
		if a.kind == "choose" then a.img = rb.bat(a.row)
		else
			a.img = gfx.image.new(400, 240, WHITE)
			gfx.pushContext(a.img)
			placeView(a)
			gfx.popContext()
		end
	end
	a.img:draw(0, 0)
	if a.kind ~= "place" then return end
	local cx, cy = at(a.x, 0)
	gfx.setColor(BLACK)
	gfx.fillTriangle(cx, cy - 12, cx - 6, cy - 21, cx + 6, cy - 21)
	box(cx, cy, bb.tune.cursorPx, a.why and BLACK or WHITE)
	if a.why then parts.whyFlag(a.why, 150) end
end

-- ---------- over the pitch ----------

-- scenes/throw's `over` hook: the scoreboard, and the marks while the player aims.
function bb.overlay(m)
	-- off: the throw to go, before anyone bats
	local o = { first = {}, count = 0, off = false }
	function o.set(setup)
		o.first, o.count = {}, 0
		local g = m.game
		if setup.projectile ~= "baton" or g.variant.phase ~= "play" then return end
		-- the engine's own list (baseball.view's `first`)
		for _, k in ipairs(tw.baseball.view(g).first) do o.first[k.id], o.count = true, o.count + 1 end
	end
	function o.draw(ts, cam, aiming)
		if aiming and o.count > 0 and not ts.watching then rb.marks(ts, cam, o.first) end
		if not ts.covered and not o.off then rb.board(m.game) end
	end
	return o
end

tw.scenes.baseball = bb
