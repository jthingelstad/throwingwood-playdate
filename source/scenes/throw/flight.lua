-- The throw scene's flight and landing (scenes/throw): the knocks, the fire and the
-- launch, the playback shown at a time, the trace line, the landing, the drilled kubbs
-- kept, and the flight frame. scenes/throw imports it partway through its own load and
-- hands it nervesFor, planKey and replan through tw.throwparts. It gives back fire,
-- launch, showAt, flightUpdate, knocks, keepDrilled and baseDown. parts.linkFlight, which
-- scenes/throw calls once scenes/throw/camera is loaded, hands it watchLaunch and
-- watchFrame. Its scratch tables are made once, here: nothing per frame.
import "core/tw"

local camera, flight = tw.camera, tw.flight
local phys, playback, frametel, plan = tw.world, tw.playback, tw.frametel, tw.plan
local readyworld = tw.readyworld
local render, hud = tw.render.world, tw.render.hud
local burstpick = tw.burstpick
local batonhand = tw.batonhand
local sound = tw.sound
local min, rad, sqrt, floor = math.min, math.rad, math.sqrt, math.floor

local parts = tw.throwparts
local throw, nervesFor, planKey, replan = parts.throw, parts.nervesFor, parts.planKey, parts.replan
local watchLaunch, watchFrame

-- A knock for every piece struck (wood on wood: kubbs, the king, lying
-- batons, stakes), as the picture reaches the moment (sound.lua; Jamie,
-- 2026-11-14): those first touched since the last frame's
-- shown time, nothing until the thrown piece's first hit is on screen
-- (before it nothing else is awake to touch), and none more than knockLate
-- behind the picture (a jump to the end of the calm tail plays no pile of
-- old knocks). No tables.
local knockBuf = {}
local function knocks(s)
	local pb = s.pb
	if not pb then return end
	local t1, fh = s.showTime, pb.w.firstHit
	local t0 = s.knockT or -1
	if not fh or t1 < fh.t or t1 <= t0 then return end
	local n = burstpick.touches(pb.w, t0, t1, knockBuf)
	local late = throw.tune.knockLate
	for i = 1, n do
		if t1 - knockBuf[i].touchT <= late then sound.knock() end
	end
	s.knockT = t1
end

-- One piece of the next throw's world, a frame of the aim at a time. Returns whether there
-- is more to do. Without the C there is nothing to pack, and the release makes the world.
function throw.getReady(s)
	if s.readyDone or not tw.physics.there then return false end
	-- practice picks its next baton up off the pitch before the throw (fire)
	local skip = nil
	if s.auto and s.projectile ~= "kubb" then
		local k = s.practiceBaton % 6 + 1
		skip = k == 1 and "baton" or ("baton" .. k)
	end
	local more
	s.ready, more = readyworld.step(s.ready, s.surface, s.windX, s.windY, s.items, s.nitems, skip)
	s.readyDone = not more
	return more
end

-- The pitch has changed: start over.
function throw.notReady(s) s.ready, s.readyDone = nil, false end

-- Launch a throw: L is a launch (plan.launch's fields: speed, loft, swivel,
-- tilt, tumble, legal; a drill's noseDown, rollLand, spin, wobble, scatter)
-- from where the player stands; how is "baton", "drill" or "lob" (the
-- Playdate's kubb tosses, end over end). sol (optional) is the plan the
-- throw was made on: a baton leaves its hand (plan.solve's handZ, handFwd,
-- handTip; flight.handAt of the planned distance): under flight.tune.nearM
-- lower, ahead of the feet and tipped toward the target, the short throw's
-- firm bowl (engine 0.8, docs/notes/throw.md "The short throw"); without a
-- plan, or from nearM out, from the feet at handHeight as always. From engine
-- 1.5.0 it leans as L.tip says when the launch has one, the square arrival's
-- release (device/batonhand: the session's throw.fire and autothrow.launch alike).
local function fire(s, L, how, sol)
	s.knockT = -1
	-- the follow camera starts from the aim camera as it is (normally first
	-- person); the next aim starts in first person
	s.camMix, s.planHeld, s.shF = 0, false, nil
	local t = throw.tune
	local fl = s.flight
	local kubb = how ~= "baton"
	local drilling = how == "drill"
	if drilling and not s.projectileId then
		-- practice: each drilled kubb is a piece of its own
		s.drillSeq = s.drillSeq + 1
		s.drillId = "d" .. s.drillSeq
	end
	s.thisDrill = drilling
	local id = s.projectileId or (drilling and s.drillId) or nil
	local tumble = drilling and 0 or (L.tumble or 0)
	local tilt = kubb and 0 or (L.tilt or 0)
	local handZ, handFwd, handTip = nil, nil, nil
	if not kubb then handZ, handFwd, handTip = batonhand.of(sol, L) end
	-- the stage 1 prediction: landing point and flight time for the cameras
	flight.launch(fl, s.playerX, s.playerY, L.swivel, L.loft, L.speed, tumble, tilt, handZ, handFwd, handTip)
	-- Pick up the next of the six practice batons before building the world.
	-- A match supplies its own projectile ID and turn debris.
	if not kubb and s.auto then
		s.practiceBaton = s.practiceBaton % 6 + 1
		id = s.practiceBaton == 1 and "baton" or ("baton" .. s.practiceBaton)
		for i = 1, s.nitems do
			if s.items[i].id == id then
				table.remove(s.items, i)
				s.nitems = s.nitems - 1
				break
			end
		end
	end
	-- the physics world: every piece where it lies now, then the thrown one
	-- (made ready while aiming: throw.getReady)
	local w = readyworld.take(s.ready, s.surface, s.windX, s.windY, s.items, s.nitems)
	s.ready, s.readyDone = nil, false
	for i = 1, s.nitems do s.bodyIndex[i] = w.byId[s.items[i].id].index end
	local b
	if kubb then
		if drilling then
			-- The crank supplies the player’s complete release (zero scatter).
			-- A computer throw carries the scatter from its level’s hand.
			b = phys.launchDrill(w, id, s.playerX, s.playerY, L.swivel, L.loft, L.speed, L.noseDown, L.rollLand,
				L.spin, L.wobble, L.scatter)
		else
			b = phys.launchKubb(w, id, s.playerX, s.playerY, L.swivel, L.loft, L.speed, tumble)
		end
		-- the thrown kubb is drawn as one more item after the pitch's
		local it = s.projItem
		if not it or it.id ~= id then
			it = render.item(id, "kubb")
			s.projItem = it
		end
		s.items[s.nitems + 1] = it
	else
		b = phys.launchBaton(w, s.playerX, s.playerY, L.swivel, L.loft, L.speed, tumble, tilt, id, handZ, handFwd, handTip)
	end
	s.batonIndex = b.index
	s.pb = playback.new(w, 1 / t.refreshRate)
	s.pb.v = 1
	watchLaunch(s, L, kubb, tilt)
	frametel.reset(s.ft)
	s.showTime = 0
	s.held = 0
	s.skipped = 0
	if playdate and not s.instant then playdate.display.setRefreshRate(t.flightRate) end
	s.result = nil
	s.focusX, s.focusY = fl.lx, fl.ly
	s.side = (fl.lx > 0) and 1 or -1
	s.swingFrom, s.swinging, s.swingStop = nil, false, nil
	camera.impact(s.impactCam, fl.lx, fl.ly, fl.dx, fl.dy, s.side)
	s.last = s.last or {}
	local l = s.last
	l.legal = L.legal ~= false
	l.tilt, l.launchSpeed, l.tumbleRate, l.launchLoft, l.launchSwivel = tilt, L.speed, tumble, L.loft, L.swivel
	l.back, l.planBack, l.stop, l.plan, l.flick, l.shake = nil, nil, nil, nil, nil, nil
	l.powerV, l.releaseV, l.steady, l.loft, l.swivelOff = nil, nil, nil, nil, nil
	l.sideDeg, l.lenShare, l.sideV, l.lenV = nil, nil, nil, nil
	l.distance, l.down, l.hit, l.restCm = nil, nil, nil, nil
	l.drill = drilling
	if drilling then
		l.markerX, l.markerY = s.markerX, s.markerY
		l.restX, l.restY = nil, nil
	end
	s.readout, s.restText = nil, nil
	s.flagText = (not l.legal) and "HELICOPTER" or nil
	s.mode = "flight"
	s.throws = s.throws + 1
end

-- The player's throw: the swing's result `r` (core/swing) against the plan
-- (plan.launch), and its verdicts and dots for the HUD.
local function launch(s, r)
	local kubb = s.projectile == "kubb"
	local o = s.launchOpts
	-- a person's throw: no level, so plan.launch reads the meter's from the plan
	local _, lv = throw.planBy(s)
	o.projectile, o.tilt, o.spin, o.level = kubb and "kubb" or "baton", s.tilt, s.spin, lv
	o.nerves = nervesFor(s) or nil
	if s.planDirty or s.planLevel ~= planKey(s) then replan(s) end
	local sol = s.sol
	local L = plan.launch(sol, r, o, s.launchOut)
	fire(s, L, kubb and "drill" or "baton", sol)
	s.lastBack, s.lastStop = r.back, r.releaseAngle
	s.vPower, s.vRelease, s.vSteady, s.vSide = L.powerV, L.releaseV, L.steady, L.sideV
	local l = s.last
	l.back, l.planBack, l.stop, l.plan = r.back, sol.back, r.releaseAngle, sol.release
	l.flick, l.shake = r.flickDps, r.shake
	l.powerV, l.releaseV, l.steady = L.powerV, L.releaseV, L.steady
	l.loft, l.swivelOff = sol.loft, math.deg(L.swivel - sol.swivel)
	l.sideDeg, l.lenShare, l.sideV, l.lenV = L.sideDeg, L.lenShare, L.sideV, L.lenV
end

-- Show the throw at time t (s from the release, between recorded frames):
-- move the items that ever moved and the baton.
local function showAt(s, t)
	local pb = s.pb
	local f = t / pb.frameDt
	for i = 1, s.nitems do
		local bi = s.bodyIndex[i]
		local rec = pb.rec[bi]
		if rec.start >= 0 and f > rec.start - 1 then
			render.setPose(s.items[i], playback.poseAt(pb, bi, t))
		end
	end
	local x, y, z, qw, qx, qy, qz = playback.poseAt(pb, s.batonIndex, t)
	if s.projectile == "kubb" then render.setPose(s.projItem, x, y, z, qw, qx, qy, qz) end
	local fl, bt = s.flight, s.baton
	fl.x, fl.y, fl.z = x, y, z
	fl.t = t
	bt.x, bt.y, bt.z = x, y, z
	-- the baton's long axis: column 3 of the rotation matrix
	bt.ax = 2 * (qx * qz + qw * qy)
	bt.ay = 2 * (qy * qz - qw * qx)
	bt.az = 1 - 2 * (qx * qx + qy * qy)
end

-- The trace line's plan and launch (core/trace's header): written once, at
-- rest, for the player's own throws.
local function writeTrace(s, l)
	local T = s.traceOut
	for k in pairs(T) do T[k] = nil end
	for k, v in pairs(s.swing.result) do T[k] = v end   -- what the swing measured
	T.gesture = s.gesture   -- "timed": a synthesized flick (device/timedcrank.flick)
	local y0, sol = s.lineY, s.sol
	local lv = throw.levelFor(s)
	T.level = type(lv) == "string" and lv or nil
	T.projectile = l.drill and "kubb" or "baton"
	T.drillId = s.drillRun
	T.tx, T.ty, T.px, T.py = s.markerX, s.markerY - y0, s.playerX, s.playerY - y0
	T.plan, T.loft = sol.release, sol.loft
	T.powerLo, T.powerHi, T.releaseLo, T.releaseHi = sol.powerLo, sol.powerHi, sol.releaseLo, sol.releaseHi
	if l.drill then T.spin = s.spin else T.planTilt = s.tilt end
	T.launchSpeed, T.launchLoft, T.swivelOff = l.launchSpeed, l.launchLoft, l.swivelOff
	T.tumbleRate, T.tilt, T.legal = l.tumbleRate, l.tilt, l.legal
	T.powerV, T.releaseV, T.steady = l.powerV, l.releaseV, l.steady
	T.sideDeg, T.lenShare, T.sideV, T.lenV = l.sideDeg, l.lenShare, l.sideV, l.lenV
	T.distance = l.distance
	if l.drill then
		-- lengths from the thrower's baseline, as the target's
		T.mode = "drill"
		T.markerX, T.markerY = l.markerX, l.markerY - y0
		T.landX, T.landY = l.landX, l.landY - y0
		T.restX, T.restY = l.restX, l.restY - y0
		T.throwerX = s.playerX
	end
	tw.recorder.write("release", T)
end

local function landed(s)
	local fl = s.flight
	local l = s.last
	local w = s.pb.w
	local res = phys.result(w)
	s.result = res
	-- the throw's length: from the release to where the baton first touched
	-- anything (the ground, a kubb or a stake), as in stage 1
	local fc = w.firstContact
	local ex, ey = fl.x, fl.y
	if fc then ex, ey = fc.x, fc.y end
	l.distance = sqrt((ex - fl.ox) ^ 2 + (ey - fl.oy) ^ 2)
	l.landX, l.landY = ex, ey
	l.down = #res.toppled
	l.hit = w.firstHit and w.firstHit.with or nil
	for i = 1, s.nitems do
		local it = s.items[i]
		local rb = res.bodies[it.id]
		render.setPose(it, rb.x, rb.y, rb.z, rb.qw, rb.qx, rb.qy, rb.qz)
		it.toppled = rb.toppled
	end
	if s.projectile == "kubb" then
		local rb = res.bodies[s.projItem.id]
		render.setPose(s.projItem, rb.x, rb.y, rb.z, rb.qw, rb.qx, rb.qy, rb.qz)
		s.projItem.toppled = rb.toppled
		if l.drill then l.restX, l.restY = rb.x, rb.y end
	end
	if l.drill and l.restX then
		local cm = floor(100 * sqrt((l.restX - l.markerX) ^ 2 + (l.restY - l.markerY) ^ 2) + 0.5)
		l.restCm = cm
		-- the drill's rest distance, in the plan chip's place (hud.cutFlag)
		s.restText = (cm < 100) and string.format("%d CM AWAY", cm) or string.format("%.1f M AWAY", cm / 100)
	end
	s.readout = hud.readoutText(l)
	-- the result flag (a match puts its own ruling there: throw.setFlag)
	if not l.legal then s.flagText = "HELICOPTER"
	elseif l.drill then s.flagText = nil
	elseif l.down > 0 then s.flagText = l.down .. " DOWN"
	else s.flagText = "MISS" end
	if not s.instant then
		-- the frame-time log: one line per throw, now that it is at rest
		local info, pb = s.ftInfo, s.pb
		info.scene, info.proj = s.sceneName, l.drill and "drill" or s.projectile
		info.awake, info.contacts, info.bodies = pb.awakeMax, pb.contactsMax, w.n
		info.steps, info.phys = pb.steps, pb.busy
		tw.framelog.write(s.ft, info)
	end
	-- the player's throws: the verdicts show until the next wind-up, and
	-- the trace line is written
	s.showVerdicts = not s.scripted
	if not s.scripted then writeTrace(s, l) end
	s.mode = "rest"
	s.restTime = 0
	if playdate and not s.instant then playdate.display.setRefreshRate(throw.tune.refreshRate) end
end

-- Practice: the drilled kubb at rest becomes a piece of the pitch, and the
-- oldest drilled kubb goes once there are more than tune.drillKeep.
local function keepDrilled(s)
	local it = s.projItem
	s.projItem = nil
	if not it then return end
	it.drilled = true
	s.nitems = s.nitems + 1
	s.items[s.nitems] = it
	local n = 0
	for i = 1, s.nitems do
		if s.items[i].drilled then n = n + 1 end
	end
	if n > throw.tune.drillKeep then
		for i = 1, s.nitems do
			if s.items[i].drilled then
				table.remove(s.items, i)
				s.nitems = s.nitems - 1
				break
			end
		end
	end
end

-- Are all the far base kubbs down?
local function baseDown(s)
	local any = false
	for i = 1, s.nitems do
		local it = s.items[i]
		if it.base then
			if not it.toppled then return false end
			any = true
		end
	end
	return any
end

local function flightUpdate(s, dt)
	local t = throw.tune
	local pb = s.pb
	if s.instant then
		-- self-tests: run the throw to rest now and show its last frame
		playback.finish(pb)
		pb.frame = pb.frames
		s.showTime = pb.frames * pb.frameDt
		showAt(s, s.showTime)
		landed(s)
		return
	end
	-- the calm tail (core/playback.calm): nothing visibly moves any more, so
	-- the picture holds and the physics gets nearly the whole frame
	local tail = pb.calmFrom and s.showTime >= pb.calmFrom * pb.frameDt
	-- the physics gets what is left of the frame: the period, less the time
	-- this update has taken so far and the draw and the display to come
	local budget = t.physicsBudget
	local period = t.framePeriod
	if s.input.raw then
		if s.swinging then period = t.swingPeriod end
		budget = (tail and t.tailPeriod or period) - (s.clock() - s.frameStart) - s.drawEst - s.postEst
		if budget < t.minBudget then budget = t.minBudget end
	end
	-- (no look-ahead cap in the tail: the picture is held, so the cap would
	-- never move and a calm body that cannot sleep would stop the physics
	-- short of rest for good)
	playback.advance(pb, budget, s.clock, (not tail) and t.ahead or nil)
	-- real time on screen, slow motion around the first hit (the physics is
	-- ahead, so the hit is known before it is shown), and slower still when
	-- the physics cannot keep up (playback.pace: a steady ease, so the
	-- picture never has to stop and wait), never past what is recorded
	local hitAt = pb.w.firstHit and pb.w.firstHit.t or nil
	local slow = playback.speed(s.showTime, hitAt)
	s.slowMo = slow < 1     -- the HUD's slow motion flag
	local pace = playback.pace(pb, s.showTime, dt)
	local speed = min(slow, pace)
	local have = pb.frames * pb.frameDt
	local want = s.showTime + dt * speed
	-- starved: the picture had to wait for the physics this frame
	local starved = want > have and not pb.done and not tail
	frametel.frame(s.ft, s.input.raw or dt, slow, starved)
	local shown = s.showTime
	if tail then
		-- hold until the throw is at rest, then show its last frame (what
		-- moves in the calm moves by a few millimetres)
		if pb.done then s.showTime = have else s.held = s.held + 1 end
	else
		s.showTime = min(want, have)
	end
	-- the picture holds (starved, nothing new recorded): no draw this frame
	-- (throw.tune.holdStarved), and the physics gets the frame's draw time
	if t.holdStarved and s.input.raw and not tail and s.showTime == shown and pb.frames > 0 and not pb.done then
		s.skipDraw = true
		s.skipped = s.skipped + 1
		local left = period - (s.clock() - s.frameStart) - s.postEst
		if left >= t.minBudget then
			playback.advance(pb, left, s.clock, t.ahead)
			have = pb.frames * pb.frameDt
		end
	end
	pb.frame = min(pb.frames, floor(s.showTime / pb.frameDt + 0.5))
	if s.showTime ~= shown or pb.frames == 0 then showAt(s, s.showTime) end
	watchFrame(s)
	-- the impact camera slews to the first body hit once the physics knows it
	local w, fl = pb.w, s.flight
	local tx, ty = fl.lx, fl.ly
	local hit = w.firstHit
	if hit then tx, ty = hit.x, hit.y end
	-- the half circle goes round the piece its burst is for (the first hit may
	-- have been a stake, or a kubb that stayed up)
	if s.swingFrom and s.burst.x1 then tx, ty = s.burst.x1, s.burst.y1 end
	local dx, dy = tx - s.focusX, ty - s.focusY
	local d, step = sqrt(dx * dx + dy * dy), t.focusSpeed * dt
	if d > step then dx, dy = dx * step / d, dy * step / d end
	-- (held still in the calm tail, so the held picture is one cached image)
	if not tail then s.focusX, s.focusY = s.focusX + dx, s.focusY + dy end
	-- the half circle: from the impact of the piece the burst is for, by
	-- shown time (so it holds when the picture holds)
	local B = s.burst
	if not s.swingFrom and t.swingDeg ~= 0 and B.kind and not B.takenBack then
		s.swingFrom = B.first and burstpick.hitTime(B.first) or s.showTime
	end
	local orbit, open = 0, 0
	s.swinging = false
	if s.swingFrom then
		-- a burst taken back (the piece stood after all) stops the turn where it is
		if B.takenBack and not s.swingStop then s.swingStop = s.showTime end
		open = camera.smooth(((s.swingStop or s.showTime) - s.swingFrom) / t.swingTime)
		orbit = rad(t.swingDeg) * open
		s.swinging = open < 1 and not s.swingStop
	end
	camera.impact(s.impactCam, s.focusX, s.focusY, fl.dx, fl.dy, s.side, orbit, open)
	if pb.done and s.showTime >= have then landed(s) end
end

parts.fire, parts.launch, parts.showAt, parts.flightUpdate = fire, launch, showAt, flightUpdate
parts.knocks, parts.keepDrilled, parts.baseDown = knocks, keepDrilled, baseDown
function parts.linkFlight()
	watchLaunch, watchFrame = parts.watchLaunch, parts.watchFrame
end
