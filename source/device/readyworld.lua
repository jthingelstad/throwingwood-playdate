-- The next throw's world, made ready while the player aims (docs/notes/native.md "Ready
-- before the throw"). Making a world and packing it for the C took 52 to 72 ms of a throw's
-- first flight frame on the device. Here it is done a piece a frame during the aim; the
-- release takes the world as it stands and adds what is missing.
--
-- readyworld.step(r, surface, windX, windY, items, n, skip) does one piece and returns the
-- state to keep, and whether there is more to do. skip is the id of an item the throw will
-- pick up first (practice's next baton). readyworld.take(r, ...) gives the world of these
-- items, as world.new with them as its pieces would: the prepared one when every piece in
-- it is where the item is now, else a new one.
-- Pure: no playdate.*.
import "core/tw"
import "device/physics"
import "core/world"

local world, physics = tw.world, tw.physics
local readyworld = { used = 0, stale = 0 }   -- worlds taken ready, and thrown away (perfbench, tests)

local FIELDS <const> = { "id", "kind", "x", "y", "z", "qw", "qx", "qy", "qz", "toppled" }

local function pieceOf(it)
	return { id = it.id, kind = it.kind, x = it.x, y = it.y, z = it.z,
		qw = it.qw, qx = it.qx, qy = it.qy, qz = it.qz, toppled = it.toppled }
end

local function same(p, it)
	for i = 1, #FIELDS do
		local k = FIELDS[i]
		if p[k] ~= it[k] then return false end
	end
	return true
end

local function new(surface, windX, windY)
	return world.new { surface = surface, windX = windX, windY = windY }
end

function readyworld.step(r, surface, windX, windY, items, n, skip)
	if not r or r.surface ~= surface or r.windX ~= windX or r.windY ~= windY or r.skip ~= skip then
		r = { surface = surface, windX = windX, windY = windY, skip = skip, w = new(surface, windX, windY),
			pieces = {}, at = 0, packed = 0 }
		return r, true
	end
	local w = r.w
	if r.packed == w.n then
		local it
		repeat
			r.at = r.at + 1
			it = r.at <= n and items[r.at] or nil
		until not it or it.id ~= skip
		if not it then
			r.at = n
			return r, false
		end
		local p = pieceOf(it)
		r.pieces[#r.pieces + 1] = p
		world.addPiece(w, p)
	end
	r.packed = r.packed + 1
	physics.ready(w, r.packed)
	return r, true
end

function readyworld.take(r, surface, windX, windY, items, n)
	local w, from = nil, 0
	if r and r.surface == surface and r.windX == windX and r.windY == windY and #r.pieces <= n then
		w, from = r.w, #r.pieces
		for i = 1, from do
			if not same(r.pieces[i], items[i]) then w = nil; break end
		end
	end
	if w then readyworld.used = readyworld.used + 1
	else
		if r then readyworld.stale = readyworld.stale + 1 end
		w, from = new(surface, windX, windY), 0
	end
	for i = from + 1, n do world.addPiece(w, pieceOf(items[i])) end
	return w
end

tw.readyworld = readyworld
