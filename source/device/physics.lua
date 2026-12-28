-- The world's step in C (native/kubbc.c, docs/notes/native.md): the Kubb Engine's own
-- physics, compiled for the Playdate. This is the Lua half of the bridge. The engine asks a
-- global table `kubbPhysics` to carry a whole run of steps (core/world, world.carry), and
-- reads it once, when core/world loads: import this file before anything of the engine's.
--
-- The world stays in C for the whole throw. physics.advance hands back, each slice, what a
-- scene reads while a throw is in the air: the recorded poses, the notes of the first touch,
-- and each moving piece's place, speed and outcome. Everything else in the Lua world waits
-- until the throw ends or the Lua has to go on by itself (physics.sync).
--
-- Without the C (a build made without a compiler, the desktop tests) nothing here does
-- anything and the engine runs its Lua. tw.world.native = false turns it off.
-- Pure: no playdate.*; main.lua gives physics.clock.
import "core/tw"

local physics = {
	-- the clock the C reads for itself; a throw paced by another one is stepped singly
	clock = nil,
	there = false,
	packing = 0,                -- s the last throw's world took to pack and hand over
	carried = 0, refused = 0,   -- throws, for the benchmark and the self-test
	checking = false,           -- hold each piece packed ahead against a fresh one (self-tests)
	ahead = 0, partsAhead = 0,  -- pieces and fixed parts of the last world that came packed ahead
}
tw.physics = physics

local fieldsOf <const>, begin <const> = rawget(_G, "kubbcFields"), rawget(_G, "kubbcBegin")
local runC <const>, advanceC <const>, stateC <const> = rawget(_G, "kubbcRun"), rawget(_G, "kubbcAdvance"), rawget(_G, "kubbcState")
local pack <const>, unpack <const>, rep <const>, byte <const> = string.pack, string.unpack, string.rep, string.byte
local spread <const>, concat <const>, move <const>, huge <const> = table.unpack, table.concat, table.move, math.huge
local names = fieldsOf and fieldsOf()

if names then
	physics.there = true
	-- the C's nil: a number that is not one (native/engine/phys_base.h, NILBITS)
	local NILN <const> = unpack("<f", "\x00\xbb\xc0\x7f")
	local NILI <const> = math.mininteger
	local FORMAT <const> = { n = "<f", i = "<i4", b = "<i4" }

	-- the engine's fields, as the C lists them: set -> { name, ... } with a kind each
	local sets = {}
	for set, kind, name in names:gmatch("(%w+) (%w) (%w+)\n") do
		local s = sets[set]
		if not s then s = { n = 0, name = {}, kind = {} }; sets[set] = s end
		s.n = s.n + 1
		s.name[s.n], s.kind[s.n] = name, kind
	end
	for _, s in pairs(sets) do
		local f = {}
		for i = 1, s.n do f[i] = s.kind[i] == "n" and "f" or "i4" end
		s.format = "<" .. concat(f)
		-- the fields of one kind stand together: { kind, first, last } for each run of them
		s.runs = {}
		for i = 1, s.n do
			local last = s.runs[#s.runs]
			if last and last[1] == s.kind[i] then last[3] = i else s.runs[#s.runs + 1] = { s.kind[i], i, i } end
		end
	end
	local SLOTS <const> = sets.slots.name
	local WARM <const> = { "S", "F", "N", "X", "Y", "Z" }

	-- A world is packed in one go on a throw's first frame, so this is written for the
	-- Playdate's Lua: a loop a kind, and one string a body.
	local buf = {}
	local function gather(s, t)
		local name, runs = s.name, s.runs
		for q = 1, #runs do
			local run = runs[q]
			local k = run[1]
			if k == "n" then for i = run[2], run[3] do buf[i] = t[name[i]] or NILN end
			elseif k == "b" then for i = run[2], run[3] do buf[i] = t[name[i]] and 1 or 0 end
			else for i = run[2], run[3] do buf[i] = t[name[i]] or NILI end end
		end
		return s.n
	end
	local function packed(set, t)
		local s = sets[set]
		return pack(s.format, spread(buf, 1, gather(s, t)))
	end
	-- a body: its fields, what it leans on, its ground slots and its warm contacts
	local bodySet <const>, nslots <const>, nwarm <const> = sets.body, #SLOTS, #WARM
	local formats = {}
	local function packedBody(b)
		local slots, pw = #b.gN, b.pw
		local m = pw.n
		local at = gather(bodySet, b)
		buf[at + 1], buf[at + 2] = b.propBy and b.propBy.index or 0, slots
		at = at + 3
		for j = 1, nslots do move(b[SLOTS[j]], 1, slots, at, buf); at = at + slots end
		buf[at] = m
		at = at + 1
		for j = 1, nwarm do move(pw[WARM[j]], 1, m + 1, at, buf); at = at + m + 1 end
		for q = 1, m do buf[at] = pw.B[q] and pw.B[q].index or 0; at = at + 1 end
		local key = slots * 64 + m
		local f = formats[key]
		if not f then
			f = bodySet.format .. "i4i4" .. rep("f", nslots * slots) .. "i4" .. rep("f", nwarm * (m + 1)) .. rep("i4", m)
			formats[key] = f
		end
		return pack(f, spread(buf, 1, at - 1))
	end
	local function int(v) return pack("<i4", v) end

	-- Pack body i of a world not yet thrown in, ahead of its first step (device/readyworld).
	-- Only a piece at rest: the thrown one is not there yet.
	function physics.ready(w, i)
		local r = w.readyBytes
		if not r then r = {}; w.readyBytes = r end
		r[i] = packedBody(w.bodies[i])
	end

	local function surfaceBytes(w)
		local s = w.surface
		return packed("surface", s) .. int(s.texture and 1 or 0) .. (s.texture and packed("texture", s.texture) or "")
			.. int(s.field and 1 or 0) .. (s.field and packed("texture", s.field) or "")
			.. int(w.law and 1 or 0) .. (w.law and packed("law", w.law) or "")
	end

	-- The part of a world that is the same for every throw on its surface, ahead of time
	-- too: the three tune tables and the surface, a part a call (1 to physics.PARTS).
	local TUNES <const> = { "worldTune", "bodyTune", "collideTune" }
	physics.PARTS = 4
	function physics.readyPart(w, i)
		local r = w.readyParts
		if not r then r = {}; w.readyParts = r end
		if i == 4 then r[4] = surfaceBytes(w)
		else r[i] = packed(TUNES[i], (i == 1 and tw.world or i == 2 and tw.body or tw.collide).tune) end
	end

	-- a part of the world: as it was packed ahead, or packed now
	local function part(ready, i, make, a, b)
		local bytes = ready and ready[i]
		if not bytes then return make(a, b) end
		if physics.checking and bytes ~= make(a, b) then error("part " .. i .. " of the world changed after it was packed ahead") end
		return bytes
	end

	-- the world that is in the C now, the playback it records and the step it is at
	local held, heldPb, heldSteps = nil, nil, 0

	-- Take a world in; false when the C does not carry it.
	local function take(w, wt, bt, ct, lone, pb)
		held, heldPb = nil, nil
		if w.special or w.patches or w.onContact or w.onGround or w.blast then return false end
		-- (what was packed ahead is good for the world's first step only)
		local first = w.steps == 0
		local ready, parts = first and w.readyBytes or nil, first and w.readyParts or nil
		w.readyBytes, w.readyParts = nil, nil
		local out = { int(lone and 1 or 0), packed("world", w), part(parts, 1, packed, "worldTune", wt),
			part(parts, 2, packed, "bodyTune", bt), part(parts, 3, packed, "collideTune", ct),
			part(parts, 4, surfaceBytes, w) }
		local n = #out
		local function add(x) n = n + 1; out[n] = x end
		physics.ahead, physics.partsAhead = ready and #ready or 0, parts and #parts or 0
		for i = 1, w.n do
			local b = w.bodies[i]
			if b.ring or b.crown then return false end
			local bytes = ready and ready[i]
			if bytes and physics.checking and bytes ~= packedBody(b) then
				error("piece " .. tostring(b.id) .. " changed after it was packed ahead")
			end
			add(bytes or packedBody(b))
		end
		add(pack("<i4i4i4i4i4", w.projectile and w.projectile.index or 0, w.lone and w.lone.index or 0,
			w.firstContact and 1 or 0, w.firstHit and 1 or 0, pb and 1 or 0))
		if pb then
			add(pack("<fffi4i4i4i4", pb.frameDt, pb.calmLin2, pb.calmAng2, pb.frames, pb.calmFrom or -1, pb.awakeMax, pb.contactsMax))
			for i = 1, w.n do
				if not pb.rec[i] then return false end
				add(int(pb.rec[i].start))
			end
		end
		if not begin(concat(out)) then return false end
		held, heldPb, heldSteps = w, pb, w.steps
		return true
	end

	local function note(w, s, at)
		local new
		new, at = unpack("<i4", s, at)
		if new == 0 then return nil, at end
		local t, x, y, z, with
		t, x, y, z, with, at = unpack("<ffffi4", s, at)
		return { t = t, x = x, y = y, z = z, with = with > 0 and w.bodies[with].id or "ground" }, at
	end
	-- the start of every reply: the counts, the time and the first touches
	local function head(w, s)
		local epoch, n, more, lost, ends, at, first, hit
		epoch, n, more, lost, ends, w.steps, w.awakeCount, w.contacts, w.time, at = unpack("<i4i4i4i4i4i4i4i4f", s)
		first, at = note(w, s, at)
		hit, at = note(w, s, at)
		if first and not w.firstContact then w.firstContact = first end
		if hit and not w.firstHit then
			-- one touch that is the first of both is one record, as it is in the Lua
			local a = w.firstContact
			if first and a.t == hit.t and a.with == hit.with and a.x == hit.x and a.y == hit.y then hit = a end
			w.firstHit = hit
		end
		heldSteps = w.steps
		return epoch, n, more ~= 0, lost, ends, at
	end

	local function fields(set, t, s, at)
		local names_, kinds = sets[set].name, sets[set].kind
		while true do
			local i = byte(s, at)
			at = at + 1
			if i == 0 then return at end
			local k, v = kinds[i], nil
			v, at = unpack(FORMAT[k], s, at)
			if k == "b" then v = v ~= 0
			elseif v ~= v or (k == "i" and v == NILI) then v = nil end
			t[names_[i]] = v
		end
	end

	-- Bring the Lua world up to where the C is and let it go. Nothing to do when none is held.
	function physics.sync()
		local w = held
		if not w then return end
		held, heldPb = nil, nil
		local s = stateC()
		if not s then error("the world in C could not be read back") end
		local bodies = w.bodies
		local at = fields("world", w, s, 1)
		local i, v
		i, at = unpack("<i4", s, at)
		w.lone = bodies[i] or (w.lone and false)
		while true do
			i, at = unpack("<i4", s, at)
			if i == 0 then break end
			local b = bodies[i]
			at = fields("body", b, s, at)
			i, at = unpack("<i4", s, at)
			b.propBy = bodies[i] or false
			while true do
				local j = byte(s, at)
				at = at + 1
				if j == 0 then break end
				local q = byte(s, at)
				v, at = unpack("<f", s, at + 1)
				b[SLOTS[j]][q] = v
			end
			local pw, last = b.pw, nil
			pw.n, last, at = unpack("<i4i4", s, at)
			local S, F, N, X, Y, Z, B = pw.S, pw.F, pw.N, pw.X, pw.Y, pw.Z, pw.B
			for q = 1, last do
				S[q], F[q], N[q], X[q], Y[q], Z[q], i, at = unpack("<ffffffi4", s, at)
				B[q] = bodies[i] or false
			end
		end
	end

	-- Is this world, at this step, the one in the C?
	local function holds(w, pb) return held == w and heldPb == pb and w.steps == heldSteps end

	local native = {}
	function native.run(w, wt, bt, ct, epoch, lone, stop)
		if held == w then physics.sync() end
		if not take(w, wt, bt, ct, lone, nil) then physics.refused = physics.refused + 1; return nil end
		physics.carried = physics.carried + 1
		local e, n, more = head(w, runC(epoch, stop))
		physics.sync()
		return e, n, more
	end

	local ENDS <const> = { "rest", "deadline" }
	function native.advance(w, wt, bt, ct, epoch, lone, pb, want, stop, clock, t0)
		if not holds(w, pb) then
			if held == w then physics.sync() end
			local from = clock()
			if not take(w, wt, bt, ct, lone, pb) then physics.refused = physics.refused + 1; return nil end
			physics.packing = clock() - from
			physics.carried = physics.carried + 1
		end
		local bodies, rec = w.bodies, pb.rec
		local own = clock == physics.clock
		local most = (own or stop == huge) and 1000000 or 1
		local steps, last = 0, t0
		while true do
			-- the C's clock starts now: what is left of the slice, this frame's packing taken off
			local left = own and stop - clock() or huge
			local s = advanceC(epoch, want < 1000000000 and want or 1000000000, left, most)
			if not s then error("the C physics gave no answer") end
			local n, more, lost, ends, at, full
			epoch, n, more, lost, ends, at = head(w, s)
			steps = steps + n
			local calm
			full, pb.frames, calm, pb.awakeMax, pb.contactsMax, at = unpack("<i4i4i4i4i4", s, at)
			pb.calmFrom = calm >= 0 and calm or nil
			local upto = pb.frames
			while true do
				local i, flags, start, touch, topple, baton
				i, at = unpack("<i4", s, at)
				if i == 0 then break end
				local b, r = bodies[i], rec[i]
				flags, b.x, b.y, b.z, b.qw, b.qx, b.qy, b.qz, b.vx, b.vy, b.vz, b.wx, b.wy, b.wz,
					touch, topple, baton, start, at = unpack("<i4ffffffffffffffffi4", s, at)
				b.awake, b.toppled, b.touched = flags & 1 ~= 0, flags & 2 ~= 0, flags & 4 ~= 0
				b.leftPitch, b.everAwake = flags & 8 ~= 0, flags & 16 ~= 0
				b.touchT = touch == touch and touch or nil
				b.toppleT = topple == topple and topple or nil
				b.batonT = baton == baton and baton or nil
				if start >= 0 then
					r.start = start
					local d = r.data
					-- (every frame before these is there already, so the list's end is the next one's place)
					for k = #d, (upto - start) * 7, 7 do
						d[k + 1], d[k + 2], d[k + 3], d[k + 4], d[k + 5], d[k + 6], d[k + 7], at = unpack("<fffffff", s, at)
					end
				end
			end
			if more then
				-- a step ran out of room: the Lua goes on from here, and past that step
				pb.luaUntil = w.steps + lost + 1
				physics.sync()
				return epoch, steps, true
			end
			if ends > 0 then
				pb.completion, pb.done = ENDS[ends], true
				physics.sync()
				return epoch, steps, false
			end
			if pb.frames >= want then break end
			if full == 0 then
				if own then break end
				local now = clock()
				if now + (now - last) * 0.5 >= stop then break end
				last = now
			end
		end
		return epoch, steps, false
	end

	kubbPhysics = native
	import "core/world"
	import "core/playback"
	-- The engine's Lua steps a world itself for a slice of nothing, after a step that ran out
	-- of room, and when the C is off: bring the world up to date first.
	local world, playback = tw.world, tw.playback
	local advance = playback.advance
	function playback.advance(pb, budget, clock, ahead)
		if held == pb.w and (budget <= 0 or pb.luaUntil or not world.native or world.prof) then physics.sync() end
		return advance(pb, budget, clock, ahead)
	end
else
	function physics.sync() end
	function physics.ready(_, _) end
	function physics.readyPart(_, _) end
	physics.PARTS = 0
end
