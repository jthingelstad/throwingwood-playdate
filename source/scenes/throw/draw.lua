-- The throw scene's drawing (scenes/throw): the target circle, the planned arc and the
-- plan view's fit, the timed throw's dial and prompt, the frame (throw.draw,
-- throw.drawFrame), the rail, and the setters the match calls for the rail, the flag and
-- the cue. scenes/throw imports it partway through its own load, hands it the scene table
-- and aimCamera through tw.throwparts, and takes back shoulderFit, which aimCamera calls.
-- It only reads the scene state `s`, and its scratch tables are made once, here: nothing
-- per frame.
import "core/tw"

local gfx <const> = playdate.graphics
local camera, swing, flight = tw.camera, tw.swing, tw.flight
local drill = tw.drill
local render, hud, burst = tw.render.world, tw.render.hud, tw.render.burst
local crank = tw.crank
local timed = tw.timedcrank
local max, sqrt, floor = math.max, math.sqrt, math.floor

local parts = tw.throwparts
local throw, aimCamera = parts.throw, parts.aimCamera
local drawMarker, drawRail, drawArc, shoulderFit

-- The target circle on the ground: a ring with a cross in it (white under
-- black, so it reads on the grass pattern and on a kubb), and for a drill a
-- dotted line to it from the thrower's spot on the baseline. Drawn over the
-- world image each frame (a few calls: the ring is one polygon a pass), so
-- moving it leaves the cached scenery be. No tables.
local ringPts = {}
local unpack = table.unpack

-- The arc's launch: start velocity and time to the ground for the plan's
-- clean throw from the stance onto the target (its loft and speed).
-- A drilled kubb's is drill.solveAt's: the same launch from the hand, down
-- to where it lands (its centre at drill.tune.landZ, its edge short of the
-- circle by what it slides on: sol.land out), in the plan's sol.T. The flight
-- has the air's drag (flight.carry); the arc is drawn as the plain parabola
-- from the hand to the same landing in the same time, within 2 to 4 cm of it.
-- A baton's plan already sends its center through the target (plan.solve: sol.dist
-- out, at sol.aimZ, in sol.flightT), so the arc reads them and carries nothing: it is
-- drawn twice a frame (drawArc, shoulderFit), and a carry costs about half a
-- millisecond on the device. On a piece (replan's s.aimFace) the arc stops
-- where it reaches the piece's near face, a hair above the aim height: the
-- fourth value is the time drawn to, not the flight's.
local function arcLaunch(s)
	local sol = s.sol
	local speed, loft, sw = sol.speed or 0, sol.loft or 32, sol.swivel or 0
	local T, R, z1 = sol.T, sol.land, drill.tune.landZ
	local Tdraw = nil
	if s.projectile ~= "kubb" and sol.flightT and sol.dist then
		T, R, z1 = sol.flightT, sol.dist > 0.1 and sol.dist or 0.1, sol.aimZ or 0
		-- a square plan's line (replan's s.arcR, from the hand: put back the hand's step
		-- ahead, which is taken off below)
		if s.arcR then R = s.arcR + (sol.handFwd or 0) end
		local face = s.aimFace
		if face and face > 0 and face < R then Tdraw = T * face / R end
	elseif not (s.drill and T and R) then
		local lx, ly
		lx, ly, T = flight.predict(s.playerX, s.playerY, sw, loft, speed)
		lx, ly = lx - s.playerX, ly - s.playerY
		R, z1 = sqrt(lx * lx + ly * ly), 0
	end
	if T <= 0 then return 0, 0, 0, 0 end
	-- a baton's hand (plan.solve's handZ, handFwd): on a short throw lower and
	-- ahead of the feet, so the arc starts there and carries the rest
	local h, g = flight.tune.handHeight, flight.tune.g
	if s.projectile ~= "kubb" and sol.handZ then
		h = sol.handZ
		if sol.flightT and sol.dist then
			local fwd = sol.handFwd or 0
			R = R - fwd
			if Tdraw then
				local f = s.aimFace - fwd
				Tdraw = f > 0 and T * f / R or nil
			end
		end
	end
	local vh = R / T
	return vh * math.sin(sw), vh * math.cos(sw), (z1 - h + 0.5 * g * T * T) / T, Tdraw or T
end

-- Where the planned arc starts: the hand (x, y, z), ahead of the stance and
-- lower on a short baton (plan.solve's handZ, handFwd). No tables.
local function arcOrigin(s)
	local sol = s.sol
	local h, f = flight.tune.handHeight, 0
	if s.projectile ~= "kubb" and sol and sol.handZ then h, f = sol.handZ, sol.handFwd or 0 end
	local sw = sol and sol.swivel or 0
	return s.playerX + f * math.sin(sw), s.playerY + f * math.cos(sw), h
end

-- (self-tests) the planned arc's start and launch: a drive's leaves the hand going
-- down (engine 0.16)
throw.arcLaunch, throw.arcOrigin = arcLaunch, arcOrigin

-- The arc shows for a baton and a drilled kubb (not the Playdate's lobbed
-- kubb tosses, which have no plan).
local function arcShown(s)
	return throw.tune.arc and (s.drill or s.projectile ~= "kubb")
end

-- The plan view's fit (camera.shoulder): the planned arc (the one drawArc
-- shows; before point arcFitFrom, its first rise near the hand, only inside
-- the sides: it may come in from the lower edge; a drill's too), and the
-- target circle's four sides. Scratch arrays, filled in place: no tables per
-- frame.
local fitX, fitY, fitZ = {}, {}, {}
shoulderFit = function(s, c)
	local t = throw.tune
	local n, across = 0, 0
	if arcShown(s) and not s.watching then
		local vx, vy, vz, T = arcLaunch(s)
		local x0, y0, h = arcOrigin(s)
		local g = flight.tune.g
		across = t.arcFitFrom - t.arcSkip
		for i = t.arcSkip, t.arcPoints do
			local tt = T * i / t.arcPoints
			n = n + 1
			fitX[n], fitY[n], fitZ[n] = tw.arcpoint(x0, y0, h, vx, vy, vz, g, tt)
		end
	end
	local R = t.markerRadius
	for k = 0, 3 do
		n = n + 1
		local a = k * math.pi / 2
		fitX[n], fitY[n], fitZ[n] = s.markerX + R * math.cos(a), s.markerY + R * math.sin(a), 0
	end
	camera.shoulder(c, s.playerX, s.playerY, s.swivel, s.lineY, n, fitX, fitY, fitZ, across)
end

-- The arc while aiming (Jamie and Tyler, 2026-11-14; a drill's too,
-- 2026-11-15): the plan's clean throw from where the player stands onto the
-- target circle (a drilled kubb's to where it lands, just short of it), the arc
-- the plan view is framed for (shoulderFit). It shows the plan, not the throw: the
-- backswing, the flick and where the crank stops still decide it. A dashed
-- line of arcPoints projected points (every other gap drawn), ending in (or,
-- for a drill, just short of) the circle. Drawn over the world each aim frame, outside its caches; no tables.
drawArc = function(s, c)
	local t = throw.tune
	local vx, vy, vz, T = arcLaunch(s)
	local x0, y0, h = arcOrigin(s)
	local g = flight.tune.g
	local n = t.arcPoints
	gfx.setColor(gfx.kColorBlack)
	-- a plan waiting for the movement to stop (s.planStale, a kept drive): the last
	-- good plan's arc, greyed, so it does not pass for the throw from here
	if s.planStale then gfx.setDitherPattern(0.5, gfx.image.kDitherTypeBayer2x2) end
	-- a drill's path is a row of dots, a black dot in a white one at each point (2026-12-20:
	-- the dashes were read as a line on the ground; the landing spot drawn over it after
	-- covers the dots that climb through it); a baton's stays dashed
	local dots = s.drill
	if dots then
		-- the flight's shadow on the grass (the web's 3.2.34): dashes from the thrower
		-- to the landing spot's rim, the clear line to where the kubb comes down
		local run = math.sqrt(vx * vx + vy * vy) * T
		local stop = run > t.markerRadius and T * (1 - t.markerRadius / run) or 0
		local m = t.shadowDashes * 2
		gfx.setLineWidth(t.shadowWidth)
		local qx, qy = camera.project(c, x0, y0, 0)
		for i = 1, m do
			local tt = stop * i / m
			local sx, sy = camera.project(c, x0 + vx * tt, y0 + vy * tt, 0)
			if sx and qx and i % 2 == 1 then gfx.drawLine(qx, qy, sx, sy) end
			qx, qy = sx, sy
		end
	end
	-- the top of the flight: before it a drill's dots climb, smaller and dithered, so
	-- the dots coming down into the spot read as the end of the path
	local apex = g > 0 and vz / g or 0
	gfx.setLineWidth(t.arcWidth)
	local px, py = nil, nil
	for i = t.arcSkip, n do
		local tt = T * i / n
		local sx, sy = camera.project(c, tw.arcpoint(x0, y0, h, vx, vy, vz, g, tt))
		if dots then
			if sx then
				local climb = tt < apex
				local r = climb and t.climbDot or t.arcDot
				gfx.setColor(gfx.kColorWhite)
				gfx.fillCircleAtPoint(sx, sy, r + 1)
				gfx.setColor(gfx.kColorBlack)
				if s.planStale or climb then gfx.setDitherPattern(0.5, gfx.image.kDitherTypeBayer2x2) end
				gfx.fillCircleAtPoint(sx, sy, r)
			end
		elseif sx and px and i % 2 == 0 then
			gfx.drawLine(px, py, sx, sy)
		end
		px, py = sx, sy
	end
	gfx.setLineWidth(1)
	gfx.setColor(gfx.kColorBlack)
end

-- (self-tests) the aim camera for this frame, then where the target circle
-- and drawArc's arc fall on it: the circle's screen box (minX, minY, maxX,
-- maxY), the box of the arc's points on screen, and how many of its points
-- are on screen and in all. nil when no arc shows.
function throw.arcBox(s)
	if not arcShown(s) then return nil end
	aimCamera(s)
	local c, t = s.aimCam, throw.tune
	local vx, vy, vz, T = arcLaunch(s)
	local x0, y0, h = arcOrigin(s)
	local g = flight.tune.g
	local huge = math.huge
	local ring = { huge, huge, -huge, -huge }
	local arc = { huge, huge, -huge, -huge }
	local function add(b, sx, sy)
		if sx < b[1] then b[1] = sx end; if sx > b[3] then b[3] = sx end
		if sy < b[2] then b[2] = sy end; if sy > b[4] then b[4] = sy end
	end
	local on, all = 0, 0
	for i = t.arcSkip, t.arcPoints do
		local tt = T * i / t.arcPoints
		local sx, sy = camera.project(c, tw.arcpoint(x0, y0, h, vx, vy, vz, g, tt))
		all = all + 1
		if sx and sy <= 240 then on = on + 1; add(arc, sx, sy) end
	end
	local R = t.markerRadius
	for k = 1, t.markerSegments do
		local a = 2 * math.pi * k / t.markerSegments
		local sx, sy = camera.project(c, s.markerX + R * math.cos(a), s.markerY + R * math.sin(a), 0)
		if not sx then return ring, arc, on, all, true end
		add(ring, sx, sy)
	end
	return ring, arc, on, all
end

drawMarker = function(s, c, line)
	local t = throw.tune
	local mx, my = s.markerX, s.markerY
	if line then
		local x0, y0, x1, y1 = camera.projectSegment(c, s.playerX, s.lineY, 0, mx, my, 0)
		if x0 then
			gfx.setLineWidth(2)
			gfx.setColor(gfx.kColorBlack)
			gfx.setDitherPattern(0.5, gfx.image.kDitherTypeBayer2x2)
			gfx.drawLine(x0, y0, x1, y1)
		end
	end
	local n, R = t.markerSegments, t.markerRadius
	for i = 1, n do
		local a = 2 * math.pi * i / n
		local sx, sy = camera.project(c, mx + R * math.cos(a), my + R * math.sin(a), 0)
		if not sx then return end
		ringPts[2 * i - 1], ringPts[2 * i] = sx, sy
	end
	for i = 2 * n + 1, #ringPts do ringPts[i] = nil end
	local cx, cy = camera.project(c, mx, my, 0)
	local w = (ringPts[2 * n - 1] - ringPts[n - 1]) * 0.3
	if s.drill then
		-- (2026-12-20) a drill's circle is where the kubb first touches the ground: a white
		-- spot in a thick black ring with a black dot in the middle, no cross (a place, not
		-- a sight), drawn over the path's dots so none cross it
		gfx.setColor(gfx.kColorWhite)
		gfx.fillPolygon(unpack(ringPts))
		gfx.setColor(gfx.kColorBlack)
		gfx.setLineWidth(3)
		gfx.drawPolygon(unpack(ringPts))
		gfx.setLineWidth(1)
		if cx then gfx.fillCircleAtPoint(cx, cy, max(2, w * 0.45)) end
		return
	end
	for pass = 1, 2 do
		gfx.setColor(pass == 1 and gfx.kColorWhite or gfx.kColorBlack)
		gfx.setLineWidth(pass == 1 and 4 or 2)
		gfx.drawPolygon(unpack(ringPts))
		gfx.drawLine(cx - w, cy, cx + w, cy)
		gfx.drawLine(cx, cy - w * 0.6, cx, cy + w * 0.6)
	end
	gfx.setLineWidth(1)
	gfx.setColor(gfx.kColorBlack)
end

-- The wind for the next throw (core/wind: m/s in the view frame), or nil
-- for still air. The match sets it before each throw; practice has none.
function throw.setWind(s, wx, wy, text)
	s.windX, s.windY, s.windText = wx, wy, text
end

function throw.draw(s)
	-- a held flight frame (throw.tune.holdStarved): the screen keeps the last picture
	if s.skipDraw then return true end
	s.drawStart = s.clock() - (s.frameStart or 0)
	local ok = throw.drawFrame(s)
	s.drawEnd = s.clock() - (s.frameStart or 0)
	return ok
end

-- What the prompt over the clock says while the player aims: WIND BACK
-- (idle, or short of the power target), FLICK! inside it, EASE OFF past it;
-- CRANK DOWN while the crank sits behind the bottom unarmed (it must come
-- down through 6 first); nothing during the flick.
-- The timed throw: WIND BACK, then the start (timed.tune.start) inside the power target,
-- EASE OFF past it; PRESS ON THE MARK while it swings.
local START_WORDS <const> = { forward = "CRANK ON!", stop = "HOLD STILL", button = "PRESS!" }
local function timedPrompt(T, sol)
	local ph = T.phase
	if ph == "swinging" then return "PRESS ON THE MARK!" end
	if ph == "winding" and sol.powerLo then
		local b = T.back
		if b < sol.powerLo then return "WIND BACK" end
		if b <= sol.powerHi then return START_WORDS[timed.tune.start] end
		return "EASE OFF"
	end
	return "WIND BACK"
end

local function promptFor(s, sw, sol)
	if s.gesture == "timed" then return timedPrompt(s.timed, sol) end
	local ph = sw.phase
	if ph == "winding" then
		local b = sw.back
		if b < sol.powerLo then return "WIND BACK" end
		if b <= sol.powerHi then return "FLICK!" end
		return "EASE OFF"
	elseif ph == "idle" then
		if not s.armed and (s.arm or 0) < -3 then return "CRANK DOWN" end
		return "WIND BACK"
	end
	return nil
end

-- hud.clock's state for this frame (s.dial, reused).
local function dialState(s, aiming)
	local st, sw, sol = s.dial, s.swing, s.sol
	local P = nil   -- the targets shown: the player's plan, or the Playdate's
	if s.watching or s.scripted and not aiming then P = s.cpuPlan else P = sol end
	st.powerLo, st.powerHi = P and P.powerLo, P and P.powerHi
	st.releaseLo, st.releaseHi = P and P.releaseLo, P and P.releaseHi
	st.deadDeg, st.overDeg = swing.tune.startBackDeg, throw.tune.overDeg
	local stop = s.lastStop
	if stop and stop > 180 then stop = 180 end
	st.lastBack, st.lastStop, st.prompt = s.lastBack, stop, nil
	if s.mode == "cpuswing" then
		st.phase, st.arm, st.crank, st.back = s.cpuPhase, s.cpuArm, 0, s.cpuBack
		st.lastBack, st.lastStop = nil, nil
	elseif aiming and not s.watching and s.gesture == "timed" then
		-- the timed throw: no dead zone but the wind too short to swing; the arm where the
		-- crank left it, then sweeping
		local T = s.timed
		st.deadDeg = timed.tune.minBack
		st.phase, st.arm, st.crank, st.back = T.phase, T.arm, 0, T.back
		st.prompt = promptFor(s, sw, sol)
		if s.flipNote > 0 and T.phase == "idle" then st.prompt = "CRANK FLIPPED" end
	elseif aiming and not s.watching then
		st.phase, st.arm, st.crank, st.back = sw.phase, sw.arm, s.arm or 0, sw.back
		st.prompt = promptFor(s, sw, sol)
		-- just flipped (throw.flipCrank): say so while the crank is still idle
		if s.flipNote > 0 and sw.phase == "idle" then st.prompt = "CRANK FLIPPED" end
	elseif aiming then
		-- the Playdate thinking: the hand at rest
		st.phase, st.arm, st.crank, st.back = "idle", 0, 0, 0
	else
		-- in flight and at rest: the hand where the crank stopped
		st.phase, st.arm, st.crank, st.back = "idle", 0, stop or 0, 0
	end
	return st
end

function throw.drawFrame(s)
	local aiming = s.mode == "aim" or s.mode == "cpuswing"
	local b = nil
	local n = s.nitems
	if not aiming then
		if s.projectile == "kubb" then n = n + 1 else b = s.baton end
	end
	render.advantageY = s.advY
	render.setTurned(s.turned and s.endCam ~= nil)
	local cam = s.viewCam or s.aimCam
	render.draw(cam, s.items, n, b)
	burst.draw(s.burst, cam)
	-- the target circle: while aiming (the Playdate's only when its plan says
	-- where), and under a drilled kubb's flight and rest
	local marker = (aiming and (not s.watching or s.cpuTarget)) or (not aiming and s.thisDrill)
	local arc = s.mode == "aim" and not s.watching and arcShown(s)
	-- a drill's path goes under its landing spot (drawMarker covers the dots in it)
	if arc and s.drill then drawArc(s, cam) end
	if marker then drawMarker(s, cam, s.drill) end
	if arc and not s.drill then drawArc(s, cam) end

	local hs = s.hudState
	hs.playerX, hs.lineY = s.playerX, s.playerY
	if marker or not s.watching then
		hs.aimX, hs.aimY = s.markerX, s.markerY
	else
		hs.aimX, hs.aimY = flight.aimPreview(s.playerX, s.playerY, s.swivel, s.loftDeg, s.cpuSpeed or 9)
	end
	hs.baton = (not aiming) and s.baton or nil
	hs.pieces, hs.npieces = s.items, s.nitems
	hs.advY = s.advY
	hs.turned = (s.turned and s.endCam ~= nil) or false
	local fl = s.flight
	if not aiming then
		hs.landX, hs.landY = fl.lx, fl.ly
	elseif s.last and s.last.landX then
		hs.landX, hs.landY = s.last.landX, s.last.landY
	else
		hs.landX, hs.landY = nil, nil
	end
	hud.minimap(hs)
	-- the wind (a match with WIND on): an arrow on the minimap, the speed above it
	if s.windText and (aiming or s.mode == "flight") then
		if hs.turned then hud.wind(s.windText, -s.windX, -s.windY) else hud.wind(s.windText, s.windX, s.windY) end
	end
	drawRail(s)
	-- a game mode's own marks and scoreboard (scenes/baseball)
	if s.over then s.over.draw(s, cam, aiming) end

	-- s.covered: a card is over the pitch (the match's hand-off and winner
	-- cards), so the plaques stay out of the way
	if s.covered then return end
	-- the Playdate's turn: SPEED and SKIP (scenes/match)
	if s.watching and s.watchBar then tw.render.watchbar.draw(s.speed or 1) end
	-- throwing from the advantage line (yours or the Playdate's): a flag under
	-- the rail while aiming
	if aiming and s.advText then hud.advantage(s.advText) end
	-- a status cue (throw.setCue): the match's turn and the throw to go, for a moment
	if aiming and s.cueT > 0 and s.cueText then hud.flag(s.cueText) end
	-- the clock, always: the arm while aiming, the last throw's dots after it
	local st = dialState(s, aiming)
	if s.gesture == "timed" then hud.bar(st) else hud.clock(st) end
	s.promptText = st.prompt    -- (self-tests read it)
	local sw = (s.gesture == "timed") and s.timed or s.swing
	s.hintText = nil
	if aiming and s.watching then
		hud.prompt("WATCH", true)
		s.promptText = "WATCH"
	elseif aiming then
		local kubb = s.projectile == "kubb"
		local pv = kubb and s.spin or s.tilt
		hud.planChip(kubb and "kubb" or "baton", pv)
		local idle = sw.phase == "idle" or sw.phase == "cooldown"
		-- the last throw's verdicts, until the next wind-up (and a drill's
		-- rest distance where the plan chip would be)
		if s.showVerdicts and idle then
			hud.verdicts(s.vPower, s.vRelease, s.vSteady, s.vSide)
			if pv == 0 and s.restText then hud.cutFlag(s.restText) end
		end
		if s.showReadout and s.readout and idle then hud.readout(s.readout) end
		s.arcWords = nil
		if s.planHeld and s.mode == "aim" then
			-- ARC with B held (engine 0.16): the planned launch angle, DRIVE under
			-- the knee, and in the hint what a lower arc does
			local drive = throw.isDrive(s)
			hud.arcChip(s.sol.loft or 0, drive)
			s.arcWords = throw.arcWords(s, drive)    -- (self-tests read it)
			hud.hint(s.arcWords)
		-- the nudge (device/crank): turning forward again and again, never back
		elseif sw.phase == "idle" and s.mode == "aim" and crank.nudgeShown(s.nudge, throw.tune) then
			s.hintText = s.nudgeText    -- (self-tests read it)
			hud.hint(s.nudgeText)
		-- a timed throw that threw nothing: why, for a moment
		elseif sw.phase == "idle" and s.mode == "aim" and s.timedNoteT > 0 and s.timedNote then
			s.hintText = s.timedNote
			hud.hint(s.timedNote)
		end
		if s.input:docked() then hud.crankPrompt() end
	elseif s.last then
		-- after the release: the result flag; at rest the verdicts and a
		-- drilled kubb's rest distance
		hud.flag(s.flagText)
		if s.mode == "flight" then
			if s.slowMo then hud.slow() end
		else
			if s.showVerdicts then hud.verdicts(s.vPower, s.vRelease, s.vSteady, s.vSide) end
			if s.restText then hud.cutFlag(s.restText) end
		end
		if s.showReadout and s.readout then hud.readout(s.readout) end
	end
	-- HOW TO THROW's panel under the rail, while aiming
	if s.howto and s.mode == "aim" then tw.render.howto.draw(s.howto, s.camMix > 0) end
end

-- The rail's targets on the right. Practice: the far base kubbs standing,
-- or how far the drill marker is from the baseline. Strings are made only
-- when the number changes.
local BASE, FIELD = {}, {}
for i = 0, 12 do BASE[i], FIELD[i] = "BASE " .. i, "FIELD " .. i end
throw.railBase, throw.railField = BASE, FIELD
drawRail = function(s)
	local r1, r2 = s.railR1, s.railR2
	if s.drill then
		local d = floor((s.markerY - s.lineY) * 10 + 0.5)
		if d ~= s.railDm then
			s.railDm = d
			s.railDist = string.format("%d.%d M", d // 10, d % 10)
		end
		-- the marker's distance, and beside it what the caller gave (a drill's
		-- score; a match's kubb toss gives nothing)
		r1, r2 = s.railDist, s.railR1
	elseif s.railName == "PRACTICE" then
		local n = 0
		for i = 1, s.nitems do
			local it = s.items[i]
			if it.base and not it.toppled then n = n + 1 end
		end
		r1, r2 = BASE[n] or BASE[12], nil
	end
	hud.rail(s.railName, s.railKind, s.railN, s.railOf, r1, r2)
end

-- The match's rail: the team's name (capitals), "baton" | "kubb" pips, n of
-- `of`, and the targets (strings, or nil). Once per throw.
function throw.setRail(s, name, kind, n, of, r1, r2)
	s.railName, s.railKind, s.railN, s.railOf, s.railR1, s.railR2 = name, kind, n, of, r1, r2
end

-- The match's ruling on the throw, for the result flag (hud.short).
function throw.setFlag(s, text)
	s.flagText = text
end

-- A status cue while aiming (Jamie, 2026-12-04: no tap-to-continue cards in play; the web's
-- Cards.cue): the match's "YOUR TURN: 6 BATONS", the throw to go and its verdict, as the
-- flag at the top right instead of a card to press A on. It goes after throw.tune.cueS
-- seconds or at the first press or crank turn, whichever comes first; it blocks nothing.
throw.tune.cueS = 2.5
function throw.setCue(s, text)
	s.cueText, s.cueT = text, text and throw.tune.cueS or 0
end

parts.shoulderFit = shoulderFit
