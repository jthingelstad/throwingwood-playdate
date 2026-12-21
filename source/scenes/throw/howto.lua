-- The throw scene's HOW TO THROW, and the crank's flip and nudge words (scenes/throw):
-- throw.showHowTo, throw.stopHowTo, throw.howtoFrame, throw.flipCrank and
-- throw.setMenuName. scenes/throw imports it partway through its own load and hands it
-- freshPlan through tw.throwparts. Not on a per-frame path except throw.howtoFrame while
-- the walkthrough runs.
import "core/tw"

local swing = tw.swing
local crank = tw.crank
local timed = tw.timedcrank

local parts = tw.throwparts
local throw, freshPlan = parts.throw, parts.freshPlan

-- HOW TO THROW (core/howto, render/howto) over the practice pitch: every step
-- is done with the real crank, circle, walk and plan, and real throws. It
-- starts on batons (a drilling pitch turns back, as "Pitch: batons" does) with
-- the plan fresh; throw.howtoDone(s) runs when it ends (main.lua: remember it
-- was seen).
-- HOW TO THROW walks the timed throw since Kubb Engine 1.13.3 (core/howto): the scene throws
-- with its own gesture while it runs. A press of A or B that starts or releases a swing is
-- the throw's, not the walkthrough's (s.howtoPhase: the timed phase before this frame).
local function useGesture(s, g)
	if s.gesture == g then return end
	s.gesture = g
	swing.reset(s.swing)
	timed.reset(s.timed)
	s.arm, s.armed = nil, false
end

function throw.showHowTo(s)
	if s.drill then throw.setDrill(s, false) end
	useGesture(s, throw.tune.gesture)
	freshPlan(s)
	s.howto = tw.howto.new()
	s.howtoThrows = s.throws
	s.howtoB, s.howtoPad = nil, false
end

function throw.stopHowTo(s)
	if not s.howto then return end
	s.howto = nil
	useGesture(s, throw.tune.gesture)
	if throw.howtoDone then throw.howtoDone(s) end
end

-- One frame of HOW TO THROW: what it sees (s.howtoObs) and its step, only
-- while aiming (a throw in the air is the throw's).
function throw.howtoFrame(s, p, dt)
	-- B's tap: let go quickly with no d-pad while it was down
	local tapB = false
	-- the throw's own press: the arm was wound or swinging when it came
	local throwing = s.howtoPhase ~= nil and s.howtoPhase ~= "idle"
	s.howtoPhase = (s.gesture == "timed") and s.timed.phase or s.swing.phase
	if p:pressed("b") then s.howtoB, s.howtoPad = 0, throwing end
	if s.howtoB then
		if p:held("b") then
			s.howtoB = s.howtoB + dt
			if p:held("left") or p:held("right") or p:held("up") or p:held("down") then s.howtoPad = true end
		else
			tapB = s.howtoB <= throw.tune.howtoTap and not s.howtoPad
			s.howtoB = nil
		end
	end
	if s.mode ~= "aim" then return end
	local o = s.howtoObs
	o.back = (s.gesture == "timed" and s.timed.phase == "winding") and s.timed.back or 0
	o.thrown = s.throws > s.howtoThrows
	if o.thrown then
		s.howtoThrows = s.throws
		o.powerV, o.releaseV, o.steady = s.vPower, s.vRelease, s.vSteady
	end
	o.markerX, o.markerY, o.playerX, o.playerY = s.markerX, s.markerY, s.playerX, s.playerY
	o.release, o.tilt, o.spin = s.release, s.tilt, s.spin
	o.pressA, o.tapB = p:pressed("a") and not throwing, tapB
	if tw.howto.update(s.howto, o) == "close" then throw.stopHowTo(s) end
end

-- The crank flipped (the scene's System Menu item "crank", main.lua):
-- the device's crank direction turns over (device/crank sets
-- swing.tune.forwardSign), throw.crankSaved(flipped) keeps it (main.lua: the
-- datastore "crank", never during a self-test run), and CRANK FLIPPED shows
-- in the prompt flag. A wind-up in progress is dropped, never thrown: the
-- swing goes back to idle unarmed and the arm is read afresh, so the crank
-- must cross the bottom going back (the new back) before anything starts.
-- A throw in the air plays on; it was thrown the old way, and its trace is
-- kept and written when it lands with the sign it was thrown with (the
-- recorder's own): only an unfinished wind-up's samples are dropped.
function throw.flipCrank(s)
	crank.apply(not crank.flipped)
	if throw.crankSaved then throw.crankSaved(crank.flipped) end
	if not s then return end
	swing.reset(s.swing)
	timed.reset(s.timed)
	s.arm, s.armed = nil, false
	if s.mode == "aim" then tw.recorder.clear() end
	crank.nudgeClear(s.nudge)
	s.flipNote = throw.tune.flipNoteS
end

-- The scene's System Menu item ("PITCH", "DRILL", "MATCH"), for the nudge's
-- words. Made once, not per frame.
function throw.setMenuName(s, name)
	s.nudgeText = name and ("CRANK BACKWARD? MENU, " .. name .. ": CRANK FLIPS IT") or "CRANK BACKWARD? MENU: CRANK FLIPS IT"
end
