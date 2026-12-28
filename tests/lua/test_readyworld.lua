-- device/readyworld: a world made a piece at a time is the one made in one go, whenever the
-- throw takes it, and one whose pitch has changed since is not used.
import "device/readyworld"
import "core/bench"

local ready, world = tw.readyworld, tw.world

local function items()
	local list = {}
	for i = 1, 6 do
		list[i] = { id = "k" .. i, kind = "kubb", x = i * 0.4 - 1.2, y = 4 + i * 0.3, z = nil,
			qw = 1, qx = 0, qy = 0, qz = 0, toppled = false }
	end
	list[7] = { id = "baton2", kind = "baton", x = 0.2, y = 5, qw = 0.7071, qx = 0.7071, qy = 0, qz = 0, toppled = true }
	return list
end

local function bodies(w)
	world.launchBaton(w, 0, 0, 0, 12, 9, 8, 0)
	world.run(w)
	local out = { w.steps }
	for i = 1, w.n do
		local b = w.bodies[i]
		out[#out + 1] = string.format("%s %.17g %.17g %.17g %.17g %s", b.id, b.x, b.y, b.z, b.qw, tostring(b.toppled))
	end
	return table.concat(out, "\n")
end

local function fresh(list)
	return bodies(world.new { surface = "grass", windX = 0.5, windY = 0, pieces = list })
end

test("readyworld: the same throw, however far the aim got", function()
	local want = fresh(items())
	for _, steps in ipairs { 0, 1, 2, 9, 200 } do
		local list, r = items(), nil
		for _ = 1, steps do r = ready.step(r, "grass", 0.5, 0, list, #list, nil) end
		local used = ready.used
		expect.eq(bodies(ready.take(r, "grass", 0.5, 0, list, #list)), want)
		expect.eq(ready.used - used, steps > 0 and 1 or 0)
	end
end)

-- every plain field and list of numbers of a body, as text
local function fields(b)
	local out = {}
	for k, v in pairs(b) do
		if type(v) == "table" and k ~= "propBy" then
			local t = {}
			for i, x in pairs(v) do t[#t + 1] = tostring(i) .. ":" .. (type(x) == "table" and "t" or tostring(x)) end
			table.sort(t)
			v = table.concat(t, ",")
		end
		out[#out + 1] = tostring(k) .. "=" .. tostring(v)
	end
	table.sort(out)
	return table.concat(out, "\n")
end

test("readyworld: its bodies, stakes included, are world.new's field for field", function()
	local list = items()
	local want = world.new { surface = "grass", windX = 0.5, windY = 0, pieces = list }
	for _, steps in ipairs { 0, 3, 200 } do
		local r = nil
		for _ = 1, steps do r = ready.step(r, "grass", 0.5, 0, list, #list, nil) end
		local w = ready.take(r, "grass", 0.5, 0, list, #list)
		expect.eq(w.n, want.n)
		for i = 1, w.n do expect.eq(fields(w.bodies[i]), fields(want.bodies[i])) end
	end
end)

test("readyworld: it ends, and a piece that moved, the wind or a shorter pitch starts anew", function()
	local list, r, more, n = items(), nil, true, 0
	while more do
		r, more = ready.step(r, "grass", 0.5, 0, list, #list, nil)
		n = n + 1
		assert(n < 100, "no end")
	end
	expect.eq(#r.pieces, 7)
	local stale = ready.stale
	list[3].x = list[3].x + 0.01
	expect.eq(bodies(ready.take(r, "grass", 0.5, 0, list, #list)), fresh(list))
	r = ready.step(nil, "grass", 0, 0, list, #list, nil)
	expect.eq(bodies(ready.take(r, "grass", 0.5, 0, list, #list)), fresh(list))
	r, more = nil, true
	while more do r, more = ready.step(r, "grass", 0.5, 0, list, #list, nil) end
	list[7] = nil
	expect.eq(bodies(ready.take(r, "grass", 0.5, 0, list, #list)), fresh(list))
	expect.eq(ready.stale - stale, 3)
end)

test("readyworld: the baton practice picks up first is left out", function()
	local list, r, more = items(), nil, true
	table.insert(list, 4, table.remove(list, 7))
	while more do r, more = ready.step(r, "grass", 0.5, 0, list, #list, "baton2") end
	table.remove(list, 4)
	local used = ready.used
	expect.eq(bodies(ready.take(r, "grass", 0.5, 0, list, #list)), fresh(list))
	expect.eq(ready.used - used, 1)
end)
