-- The throw scene's cameras for the Playdate's throws (scenes/throw): throw.showAim,
-- the end camera (throw.endCamera) and the watch camera, and throw.autoLaunch with the
-- clean swing it fires. scenes/throw imports it partway through its own load and hands it
-- fire, aimCamera, clearLast, replan and showAt through tw.throwparts. It gives back
-- autoFire, which the Playdate's swing calls, and watchLaunch and watchFrame, which the
-- flight calls (scenes/throw/flight, through parts.linkFlight). Its tables are made once:
-- here, and the watch camera's in throw.new.
import "core/tw"

local camera, pitch, plan = tw.camera, tw.pitch, tw.plan
local playback = tw.playback
local watch = tw.watch

local parts = tw.throwparts
local throw = parts.throw
local fire, aimCamera, clearLast, replan, showAt = parts.fire, parts.aimCamera, parts.clearLast,
	parts.replan, parts.showAt
local autoFire, turnCam, watchLaunch, watchFrame

-- The Playdate's throws (core/autothrow; self-tests; the autobench): `a` is
-- {x, y, swivel, loftDeg, speed, tumbleRate, tilt, legal}, optionally a.plan
-- (its plan: tx, ty and the clock's targets) and a.swing (its swing: back,
-- releaseAngle). throw.showAim shows its stance and aim before it throws
-- (s.watching hides the player's controls and prompts WATCH); a lobbed kubb
-- (the Playdate's tosses: no a.drill) is aimed like a baton, so no drill
-- circle is shown that the toss will not go to.
function throw.showAim(s, a)
	if s.projectile == "kubb" and not a.drill then s.drill = false end
	s.playerX, s.playerY, s.swivel, s.loftDeg = a.x, a.y, a.swivel, a.loftDeg
	local P = a.plan
	s.cpuPlan, s.cpuSpeed = P, a.speed
	s.cpuTarget = P ~= nil and P.tx ~= nil
	-- the circle on the plan's target; the piece the last circle was on is not
	-- this one (autothrow.choose names it, a.on, for a label the Playdate does not show)
	if s.cpuTarget then s.markerX, s.markerY, s.markerOn = P.tx, P.ty, nil end
	aimCamera(s)
	if s.turned then throw.endCamera(s) end
end

-- The camera for a throw seen from the far end (s.turned, 1.1.0): core/camera.fromEnd
-- at the player's own end (kind "end"), made in the player's view frame from the king,
-- the thrower and where it aims (the thrower's frame turned: x, y -> -x, 8 - y), then
-- turned back into the thrower's frame, where the pieces and the physics are, so nothing
-- else changes. The points are the engine session's (session/wide.endCamera, 1.4.1):
-- from engine 1.4.1 the camera is a person's eyes on the player's baseline, so the
-- baseline, under their feet, is no longer kept (keeping it put it across the middle of
-- the screen, its kubbs against the WATCH tab). One camera for the whole throw (the
-- engine's camera.endFollow is not used): the baton comes from the far end toward the
-- player.
-- The box the kept points are fitted into: under the rail, over the SPEED / SKIP plaque
-- (214), and between the minimap (to x 51) and the WATCH tab and clock (from x 318), so
-- the circle, the king and the thrower never stand behind them. Engine 1.4.1's eyes on the
-- baseline put a targeted base kubb behind the clock with the whole screen as the box
-- (left 6, right 394); a box above the HUD row instead (bottom 156) brought the base kubbs
-- back on screen, large, against the minimap, the clock and the plaque.
throw.tune.endBox = { left = 56, top = 18, right = 314, bottom = 212 }
local endPts = {}
for i = 1, 3 do endPts[i] = { 0, 0, 0 } end
-- A camera made in the player's view frame into the thrower's frame: a point (x, y, z) ->
-- (-x, 8 - y, z), a direction (x, y, z) -> (-x, -y, z).
turnCam = function(c)
	c.px, c.py = -c.px, 8 - c.py
	c.lx, c.ly = -c.lx, 8 - c.ly
	c.fx, c.fy = -c.fx, -c.fy
	c.rx, c.ry = -c.rx, -c.ry
	c.ux, c.uy = -c.ux, -c.uy
	return c
end
function throw.endCamera(s)
	local n = 0
	local function add(x, y, z)
		n = n + 1
		local p = endPts[n]
		p[1], p[2], p[3] = -x, 8 - y, z
	end
	add(pitch.king.x, pitch.king.y, 0.3)
	add(s.playerX, s.playerY, 1.2)
	if s.cpuTarget or s.drill then add(s.markerX, s.markerY, 0) end
	local pts = {}
	for i = 1, n do pts[i] = endPts[i] end
	local c = turnCam(camera.fromEnd(s.endCam, pts, throw.tune.endBox, "end"))
	s.endCam = c
	return c
end

-- The watch camera (Kubb Engine 1.13.3's core/watch, the web's and the iPhone's TV camera,
-- Jamie 2026-12-04: "TV is great!"): while the Playdate's own throw flies and comes to rest,
-- a camera that follows it in place of the end camera. "tv" is the director: a shot list
-- for each throw (near, side, target), cut once a moment before the strike, so the slow
-- motion plays on the second angle. nil keeps the end camera; so does Reduce Flashing (the
-- web keeps the end camera under Reduce Motion), and a skipped throw (shown at rest).
-- The web samples a whole recording before it plays; here the physics runs ahead of the
-- picture, so the track (the projectile in the player's view frame, one sample a recorded
-- frame) grows as it is recorded, the landing is the stage 1 prediction until the physics
-- knows the first contact, and the shot list is picked at the launch from whether the
-- Playdate aimed at a piece (the web's picks from the first hit, which is not known yet).
-- Tables are made once (throw.new); core/watch makes one small table a frame (its goal).
throw.tune.watchCam = "tv"
throw.tune.watchBox = { left = 0, top = 14, right = 400, bottom = 240 }

local function watchOn(s)
	if not s.turned or s.instant or not throw.tune.watchCam then return false end
	return not (playdate and playdate.getReduceFlashing and playdate.getReduceFlashing())
end

-- At the launch of a throw seen from the player's end (fire).
watchLaunch = function(s, L, kubb, tilt)
	local wc = s.wc
	wc.on = watchOn(s)
	if not wc.on then return end
	local tr, r, fl = wc.tr, wc.rec, s.flight
	tr.n, tr.dur, tr.dt = 0, 0, s.pb.frameDt
	r.projectile.kind = kubb and "kubb" or "baton"
	local la = r.launch
	la.speed, la.loft, la.swivel, la.x, la.tilt = L.speed, L.loft, L.swivel, s.playerX, tilt
	r.timeline.firstHit, r.timeline.firstContact = nil, nil
	local ld = r.landing
	ld.x, ld.y, ld.T = -fl.lx, 8 - fl.ly, fl.T
	wc.expectHit = s.cpuTarget and true or false
	wc.cam.kind = nil
end

local function toView(dst, src)
	dst.x, dst.y, dst.z, dst.t = -src.x, 8 - src.y, src.z, src.t
	return dst
end

-- Each flight frame, after showAt: the track as recorded so far, the contacts once known,
-- and the camera at the time shown (into s.wc.cam, turned into the thrower's frame).
watchFrame = function(s)
	local wc, pb = s.wc, s.pb
	if not wc.on or not pb then return end
	local tr, tl = wc.tr, wc.rec.timeline
	while tr.n <= pb.frames do
		local x, y, z = playback.poseAt(pb, s.batonIndex, tr.n * tr.dt)
		tr.n = tr.n + 1
		tr.xs[tr.n], tr.ys[tr.n], tr.zs[tr.n] = -x, 8 - y, z
	end
	tr.dur = (tr.n - 1) * tr.dt
	local w = pb.w
	if w.firstHit and not tl.firstHit then tl.firstHit = toView(wc.hit, w.firstHit) end
	if w.firstContact and not tl.firstContact then tl.firstContact = toView(wc.contact, w.firstContact) end
	local mode, t = throw.tune.watchCam, s.showTime
	if mode == "tv" then
		local goal = watch.goal(wc.rec, tr)
		goal.hit = wc.expectHit
		mode = watch.directed(wc.rec, goal, t)
	end
	local c = watch.camera(wc.cam, mode, wc.rec, tr, t, throw.tune.watchBox)
	if c then turnCam(c) end
end

-- The clean swing of the autobench's drill (a circle and no launch): exactly
-- on the plan's targets.
local CLEAN = { back = 0, releaseAngle = 0, flickFrac = 1, smoothness = 1, shake = 0, pull = 1, how = "stopped" }

-- Launch the Playdate's throw `a` as it is (its own speed, loft and swivel,
-- mistakes included). A kubb with a.drill's launch fields (core/autothrow:
-- noseDown, rollLand, spin, wobble, scatter) is drilled with them; a.drill
-- with only a circle (the autobench's match case: markerX, markerY) is
-- drilled as the plan's clean drill onto it at the drill arc; a kubb with no
-- a.drill is lobbed end over end.
autoFire = function(s, a)
	local L = s.launchOut
	local d = a.drill
	if s.projectile == "kubb" and d then
		s.markerX, s.markerY, s.markerOn = d.markerX, s.lineY + d.markerY, nil
		if d.noseDown then
			L.speed, L.loft, L.swivel, L.tilt, L.tumble, L.legal = a.speed, a.loftDeg, a.swivel, 0, 0, true
			L.noseDown, L.rollLand, L.spin, L.wobble, L.scatter = d.noseDown, d.rollLand, d.spin, d.wobble, d.scatter
			L.tip = nil
		else
			s.stanceSet, s.arcSet, s.tilt, s.spin = false, false, 0, 0
			s.projectile, s.drill = "kubb", true
			replan(s)
			CLEAN.back, CLEAN.releaseAngle = s.sol.back, s.sol.release
			local o = s.launchOpts
			local _, lv = throw.planBy(s)
			o.projectile, o.tilt, o.spin, o.level = "kubb", 0, 0, lv
			plan.launch(s.sol, CLEAN, o, L)
		end
		s.drill = true
		fire(s, L, "drill")
		return
	end
	L.speed, L.loft, L.swivel, L.tilt, L.tumble, L.legal = a.speed, a.loftDeg, a.swivel, a.tilt or 0, a.tumbleRate,
		a.legal ~= false
	-- the square arrival's lean (engine 1.5.0: autothrow.choose's and togo.cpuThrow's
	-- a.tip, the club and pro computers'); nil leaves the plan's own hand. L is reused,
	-- so it is set every throw
	L.tip = a.tip
	-- the computer's batons leave the hand of their own plan (a.plan): it
	-- never stands nearer than nearM, so that is the feet at handHeight
	fire(s, L, s.projectile == "kubb" and "lob" or "baton", a.plan)
end

-- Throw `a` now (only in aim mode). With a.swing, and not in instant mode,
-- the Playdate's arm plays on the clock first (mode "cpuswing", about
-- cpuSwingTime), then the throw leaves.
function throw.autoLaunch(s, a)
	assert(s.mode == "aim", "autoLaunch while " .. s.mode)
	s.playerX, s.playerY, s.swivel, s.loftDeg = a.x, a.y, a.swivel, a.loftDeg
	s.scripted = true
	clearLast(s)
	if a.swing and not s.instant then
		s.cpuThrow, s.cpuT, s.cpuArm, s.cpuBack, s.cpuPhase = a, 0, 0, 0, "winding"
		s.cpuPlan = s.cpuPlan or a.plan
		s.mode = "cpuswing"
		return
	end
	autoFire(s, a)
	showAt(s, 0)
end

parts.autoFire, parts.watchLaunch, parts.watchFrame = autoFire, watchLaunch, watchFrame
