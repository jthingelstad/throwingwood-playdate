-- The throw scene's aim input (scenes/throw): the plan's ticks, the d-pad, A and B while
-- aiming, and the crank's swing, timed or on the clock. scenes/throw imports it partway
-- through its own load and hands it clampMarker, clearLast, forwardLimit, planKey, replan
-- and settleMarker through tw.throwparts, and takes back aimInput, which throw.update
-- calls every aiming frame. Nothing is made per frame.
import "core/tw"

local swing, drill, plan = tw.swing, tw.drill, tw.plan
local crank = tw.crank
local timed = tw.timedcrank
local max, min = math.max, math.min

local parts = tw.throwparts
local throw = parts.throw
local clampMarker, clearLast, forwardLimit = parts.clampMarker, parts.clearLast, parts.forwardLimit
local planKey, replan, settleMarker = parts.planKey, parts.replan, parts.settleMarker

local swingInput

-- How many ticks a plan control moves this frame (-1, 0 or 1): one the frame
-- its direction goes down, none until it has been held throw.tune.tickHold s,
-- then one a frame while it is held. s[key] is the time held (nil: let go).
local function planTicks(s, key, dir, dt)
	if dir == 0 then
		s[key] = nil
		return 0
	end
	local h = s[key]
	if h == nil or h.dir ~= dir then
		s[key] = { dir = dir, t = 0 }
		return dir
	end
	h.t = h.t + dt
	return h.t >= throw.tune.tickHold and dir or 0
end

local timedInput

-- Any release button went down this frame: the D-pad, A or B (the timed throw).
local function releasePressed(p)
	return p:pressed("a") or p:pressed("b") or p:pressed("left") or p:pressed("right") or p:pressed("up")
		or p:pressed("down")
end

local function aimInput(s, dt)
	local t = throw.tune
	local p = s.input
	local delta = p:crank()
	local arm = swing.armAngle(p:crankPos())
	local prevArm = s.arm
	s.arm = arm
	if s.timedNoteT > 0 then s.timedNoteT = s.timedNoteT - dt end
	-- the timed throw's swing (and, started by a press, its wind-up): the D-pad, A and B
	-- release it and do nothing else, and nothing else is read
	if s.gesture == "timed" then
		local ph = s.timed.phase
		-- (wound short of minBack the D-pad still moves the circle: a nudge of the crank
		-- does not take the aim away)
		if ph == "swinging" or (ph == "winding" and timed.tune.start == "button"
			and s.timed.back >= timed.tune.minBack) then
			s.planHeld, s.arcHeld, s.sideHeld, s.markerHeld = false, nil, nil, 0
			-- the aim as it was left: a circle still moving is let go, and a solve skipped
			-- while it moved (the half rate, a kept drive) is made now, so the bar shows the
			-- targets the throw is judged against
			if s.markerMoving then
				s.markerMoving = false
				settleMarker(s, false)
			end
			if s.planDirty or s.planSkipped or s.planStale or s.planLevel ~= planKey(s) then replan(s) end
			return timedInput(s, delta, arm, dt, releasePressed(p))
		end
	end
	local dx = (p:held("right") and 1 or 0) - (p:held("left") and 1 or 0)
	local dy = (p:held("up") and 1 or 0) - (p:held("down") and 1 or 0)
	local holdA, holdB = p:held("a"), p:held("b")
	s.planHeld = holdB
	if not holdB then s.arcHeld, s.sideHeld = nil, nil end
	local sw = s.swing
	local moving, walking = false, false
	if holdB then
		-- the plan: up/down move the release, left/right tilt a baton's spin
		-- plane or spin a kubb, any value in range (core 0.9): a tap moves one
		-- tick (plan.tune arcTickDeg, tiltTickDeg, spinTick), held past
		-- throw.tune.tickHold it slides a tick a frame
		local pt = plan.tune
		local v = planTicks(s, "arcHeld", (p:held("up") and 1 or 0) - (p:held("down") and 1 or 0), dt)
		-- from engine 0.16 down to the throw's floor (the drive): stepped from the
		-- release as planned (throw.stepArc)
		if v ~= 0 then throw.stepArc(s, v) end
		local side = planTicks(s, "sideHeld", dx, dt)
		if side ~= 0 then
			if s.projectile == "kubb" then
				s.spin = plan.clampSpin(s.spin + side * pt.spinTick)
				s.planDirty = true   -- the plan chip and trace carry the spin
			else
				s.tilt = plan.clampTilt(s.tilt + side * pt.tiltTickDeg)
			end
		end
	elseif holdA then
		-- walk: left/right along the line, down steps back from it, up comes
		-- forward again as far as this throw may stand (in a match, as far as
		-- the advantage line when the engine allows it: s.forwardY)
		if dx ~= 0 then
			s.playerX = max(-t.halfWidth, min(t.halfWidth, s.playerX + dx * t.walkSpeed * dt))
		end
		if dy ~= 0 then
			s.playerY = max(s.lineY - t.backMax, min(forwardLimit(s), s.playerY + dy * t.walkSpeed * dt))
		end
		if dx ~= 0 or dy ~= 0 then s.stanceSet, s.planDirty, walking = true, true, true end
	elseif (dx ~= 0 or dy ~= 0) and not s.markerFixed then
		-- the d-pad alone: the target circle, across and along, faster the
		-- longer it is held (not a drill's fixed marker)
		local dtn = drill.tune
		s.markerHeld = s.markerHeld + dt
		local v = min(dtn.markerSpeedMax, dtn.markerSpeed + dtn.markerAccel * s.markerHeld)
		local mx, my = clampMarker(s, s.markerX + dx * v * dt, s.markerY - s.lineY + dy * v * dt)
		s.markerX, s.markerY, s.markerOn, s.markerSet = mx, s.lineY + my, nil, true
		s.planDirty = true
		moving = true
	end
	if not moving then
		s.markerHeld = 0
		-- let go: the arc follows the nearest target's kind (no snap)
		if s.markerMoving then settleMarker(s, false) end
	end
	s.markerMoving = moving
	local by = planKey(s)
	if s.planDirty or s.planLevel ~= by then
		-- a short throw's plan costs most of a frame on the device (plan.solve at
		-- 1 m, about 23 ms): while only the moving circle changed it, solve every
		-- other frame; the circle let go, or anything else, solves it now
		local skip = false
		if moving and not s.planSkipped and s.planLevel == by then
			local ddx, ddy, r = s.markerX - s.playerX, s.markerY - s.playerY, t.halfRateM
			skip = ddx * ddx + ddy * ddy < r * r
		end
		-- A drive kept by B (throw.keptDrive) may sit under the floor of the throw as it
		-- now is, and plan.solve then works out the new floor: on core 1.0 0.04 to 0.10 ms
		-- in desktop Lua from 1.5 to 4 m (worst about 0.15; 0.5 on 0.18), about 11 to 42 ms
		-- on the device (worst 40 to 65) by the two device factors, against a 20 ms aim
		-- frame. So while the circle or the stance moves (the d-pad,
		-- A + d-pad: the only inputs that change the plan frame after frame) it is not
		-- solved at all; the frame the movement stops solves it once. Meanwhile the
		-- clock keeps the last good plan's targets and the arc is drawn greyed
		-- (s.planStale). Every other change (a snap, a retarget, a new throw, a switch
		-- of projectile, a reset, a launch) solves once when it happens. Core 1.0 made a
		-- new floor ten times cheaper but still several default plans' worth (the perf
		-- check's "a kept drive raised to a new floor" row measures it on the device), so
		-- this guard and s.planStale stay until that solve fits an aim frame with room.
		-- docs/notes/performance.md "Engine 1.0", docs/notes/throw.md "The drive".
		if (moving or walking) and s.planLevel == by and throw.keptDrive(s) then
			skip = true
			s.planStale = true
		end
		if skip then s.planSkipped = true else replan(s) end
	end
	-- while A or B is held the crank does not throw
	if holdA or holdB then
		if sw.phase ~= "idle" then swing.reset(sw) end
		if s.timed.phase ~= "idle" then timed.reset(s.timed) end
		s.armed = false
		return nil
	end
	if s.gesture == "timed" then return timedInput(s, delta, arm, dt, false) end
	return swingInput(s, sw, delta, arm, prevArm, dt)
end

-- What a timed throw that threw nothing says (device/timedcrank's T.why), in the hint.
local TIMED_WORDS <const> = { pull = "WIND FURTHER", early = "TOO EARLY", late = "TOO LATE: PRESS SOONER" }

-- The timed throw (device/timedcrank): the crank winds, the swing starts by
-- timed.tune.start, a press releases. At the release the throw goes to core/swing as a
-- clean full flick (timed.flick), so the launch reads s.swing.result as the clock's did,
-- and the trace recorder gets that flick's samples.
timedInput = function(s, delta, arm, dt, press)
	local T = s.timed
	if T.phase == "idle" and not s.watching then crank.nudgeArm(s.nudge, arm, throw.tune) end
	local was = T.phase
	local ev = timed.update(T, delta * swing.tune.forwardSign, dt, press, s.throwLevel)
	-- a new wind-up: the last throw's dots and verdicts go, and the nudge hides
	if was == "idle" and T.phase == "winding" then
		if s.lastBack or s.showVerdicts then clearLast(s) end
		s.timedNoteT = 0
		crank.nudgeWound(s.nudge, throw.tune)
	end
	if ev == "release" then
		local rec = tw.recorder
		rec.clear()
		timed.flick(s.swing, T.back, T.stop, rec.add)
		crank.nudgeClear(s.nudge)
		return "release"
	end
	if ev == "letdown" or ev == "late" then
		local words = T.why and TIMED_WORDS[T.why]
		if words then s.timedNote, s.timedNoteT = words, throw.tune.timedNoteS end
		return "letdown"
	end
	return nil
end

-- The crank throws: arming at the bottom of the turn, the wind-up and the
-- flick (core/swing), with the trace recorder fed alongside (not in the
-- cooldown after a release: the crank swinging back is not part of the swing).
swingInput = function(s, sw, delta, arm, prevArm, dt)
	-- the nudge counts the idle crank's forward turns (device/crank)
	if sw.phase == "idle" and not s.watching then crank.nudgeArm(s.nudge, arm, throw.tune) end
	-- the wind-up starts when the crank crosses the bottom of the turn going
	-- back; until then the crank does nothing
	if sw.phase == "idle" then
		if not s.armed then
			if swing.crossedBack(prevArm, arm) then
				s.armed = true
				delta = arm * swing.tune.forwardSign   -- only the part past the bottom
			else
				delta = 0
			end
		elseif arm >= 0 then
			s.armed = false
			sw.pending = 0
			delta = 0
		end
	end
	local rec = tw.recorder
	local ph = sw.phase
	if ph == "idle" and sw.pending == 0 then rec.clear() end
	if ph == "winding" or ph == "swinging" or (ph == "idle" and delta ~= 0) then rec.add(dt, delta) end
	local ev = swing.update(sw, delta, dt)
	if ev then s.armed = false end
	-- a new wind-up: the last throw's dots and verdicts go, and the nudge hides
	if sw.phase == "winding" then
		if s.lastBack or s.showVerdicts then clearLast(s) end
		crank.nudgeWound(s.nudge, throw.tune)
	end
	if ev == "release" then crank.nudgeClear(s.nudge) end
	if ev == "letdown" then
		rec.write("letdown", nil)
	end
	return ev
end

parts.aimInput = aimInput
