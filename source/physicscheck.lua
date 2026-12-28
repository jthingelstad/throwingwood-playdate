-- The world's step in C (native/kubbc.c, device/physics) held against the engine's own Lua:
-- the same throws both ways must record the same poses in the same frames and leave the same
-- world, number for number. The self-test `physicsc` runs it in the Simulator and the
-- performance check (perfbench) on the device, where the C is another compiler's.
import "core/tw"
import "core/world"
import "core/playback"
import "core/bench"
import "device/physics"

local check = {}

local world, playback = tw.world, tw.playback
local POSE <const> = { "x", "y", "z", "qw", "qx", "qy", "qz" }

-- what differs between two tables of plain values, lists and bodies, or nil
local function differ(a, b, path, depth)
	for k, v in pairs(a) do
		local o = b[k]
		if type(v) == "table" then
			if type(o) ~= "table" then return path .. "." .. tostring(k) end
			if v.index and v.id then
				if v.index ~= o.index then return path .. "." .. tostring(k) end
			elseif depth < 3 then
				local d = differ(v, o, path .. "." .. tostring(k), depth + 1)
				if d then return d end
			end
		elseif type(v) ~= "function" and v ~= o and not (v ~= v and o ~= o) and not (not v and not o) then
			return string.format("%s.%s: %s, %s", path, tostring(k), tostring(v), tostring(o))
		end
	end
	return nil
end
-- the C's own marks, which no rule or picture reads
local MARKS <const> = { solveGroup = true, manifoldFrame = true, isle = true }
local function sameWorlds(a, b)
	if a.steps ~= b.steps or a.time ~= b.time then
		return string.format("%d steps and %.5f s, %d and %.5f", a.steps, a.time, b.steps, b.time)
	end
	for i = 1, a.n do
		local p, q = {}, {}
		for k, v in pairs(a.bodies[i]) do if not MARKS[k] then p[k] = v end end
		for k, v in pairs(b.bodies[i]) do if not MARKS[k] then q[k] = v end end
		local d = differ(p, q, a.bodies[i].id, 1) or differ(q, p, b.bodies[i].id, 1)
		if d then return d end
	end
	for _, k in ipairs({ "firstContact", "firstHit" }) do
		local p, q = a[k], b[k]
		if (p == nil) ~= (q == nil) then return k end
		local d = p and differ(p, q, k, 1)
		if d then return d end
	end
	return nil
end
local function sameTapes(a, b)
	if a.frames ~= b.frames or a.calmFrom ~= b.calmFrom or a.completion ~= b.completion
		or a.awakeMax ~= b.awakeMax or a.contactsMax ~= b.contactsMax then
		return string.format("frames %d %d, calm %s %s, ends %s %s, awake %d %d, contacts %d %d", a.frames, b.frames,
			tostring(a.calmFrom), tostring(b.calmFrom), tostring(a.completion), tostring(b.completion),
			a.awakeMax, b.awakeMax, a.contactsMax, b.contactsMax)
	end
	for i = 1, a.w.n do
		local p, q = a.rec[i], b.rec[i]
		if p.start ~= q.start or #p.data ~= #q.data then
			return string.format("%s starts %d %d, %d %d numbers", a.w.bodies[i].id, p.start, q.start, #p.data, #q.data)
		end
		for k = 1, #p.data do
			if p.data[k] ~= q.data[k] then
				return string.format("%s frame %d %s: %.9g %.9g", a.w.bodies[i].id, p.start + (k - 1) // 7, POSE[(k - 1) % 7 + 1], p.data[k], q.data[k])
			end
		end
	end
	return nil
end

local THROWS <const> = {
	{ 0, 35, 6.11, 7, 0 }, { 2, 22, 7.4, 9, 10 }, { -3, 48, 6.6, 5, 0 }, { 1, 12, 9.5, 11, 25 },
	{ 6, 30, 6.4, 8, 90 }, { -1, 18, 8.2, 12, -15 }, { 0, 60, 7.2, 3, 5 }, { 12, 25, 7.0, 6, 0 },
}
local function thrown(t, debris)
	local w = tw.bench.world(debris)
	-- (the bench's own throw is replaced by this one)
	w.projectile = nil
	world.launchBaton(w, 0, 0, t[1], t[2], t[3], t[4], t[5])
	return w
end
-- What a scene reads while the throw is in the air: the Lua's world at the same step.
local LIVE <const> = { "x", "y", "z", "qw", "qx", "qy", "qz", "vx", "vy", "vz", "wx", "wy", "wz",
	"awake", "everAwake", "toppled", "touched", "leftPitch", "touchT", "toppleT", "batonT" }
local function sameLive(w, twin)
	while twin.steps < w.steps do world.step(twin) end
	if w.time ~= twin.time or w.awakeCount ~= twin.awakeCount or w.contacts ~= twin.contacts then
		return string.format("live at step %d: time %.5f %.5f, awake %d %d, contacts %d %d", w.steps, twin.time, w.time,
			twin.awakeCount, w.awakeCount, twin.contacts, w.contacts)
	end
	for i = 1, w.n do
		local a, b = twin.bodies[i], w.bodies[i]
		for _, k in ipairs(LIVE) do
			if (a[k] or false) ~= (b[k] or false) then
				return string.format("live at step %d: %s.%s: %s, %s", w.steps, a.id, k, tostring(a[k]), tostring(b[k]))
			end
		end
	end
	for _, k in ipairs({ "firstContact", "firstHit" }) do
		if (twin[k] and twin[k].t) ~= (w[k] and w[k].t) then return "live " .. k end
	end
	return nil
end

-- One throw, `how`: "lua", "whole" (one call), "slices" (as a scene does) or "handover"
-- (the C turned off and on again as it flies). The playback; what differed live, if anything.
-- `timed`: no live check, so that only the throw is timed. `y` (perfbench's yield): called
-- between slices, the C as it was found, since a throw in Lua takes about as long on the
-- device as its watchdog allows one update (10 s). "whole" is one call to the C all the same.
local function play(i, debris, how, timed, y)
	local t, was = THROWS[i], world.native
	world.native = how ~= "lua"
	local live
	local pb = playback.new(thrown(t, debris), 1 / playdate.display.getRefreshRate())
	local slices = 0
	local twin = how == "slices" and not timed and thrown(t, debris)
	local function pause()
		local now = world.native
		world.native = was
		y()
		world.native = now
	end
	if how == "whole" or (how == "lua" and not y) then playback.finish(pb)
	elseif how == "lua" then
		while not pb.done do
			playdate.resetElapsedTime()
			playback.advance(pb, playdate.isSimulator and 0.005 or 0.5, playdate.getElapsedTime)
			pause()
		end
	else
		while not pb.done do
			slices = slices + 1
			if how == "handover" then world.native = slices % 6 < 3 end
			-- a millisecond and a half in the Simulator; on the device a frame's worth
			playdate.resetElapsedTime()
			playback.advance(pb, playdate.isSimulator and 0.0015 or 0.03, playdate.getElapsedTime, 40)
			-- a scene's own frame: it has seen all there is
			pb.frame = pb.frames
			live = live or (twin and sameLive(pb.w, twin))
			if slices > 20000 then error(how .. " never ends", 0) end
			if y then pause() end
		end
	end
	world.native = was
	return pb, live
end


check.throws = THROWS
check.play = play
function check.same(a, b) return sameTapes(a, b) or sameWorlds(a.w, b.w) end

-- world.run, the way a throw is played out with nobody watching.
function check.run(i, debris)
	local was = world.native
	world.native = false
	local a = thrown(THROWS[i], debris)
	world.run(a)
	world.native = true
	local b = thrown(THROWS[i], debris)
	world.run(b)
	world.native = was
	return sameWorlds(a, b)
end

tw.physicscheck = check
