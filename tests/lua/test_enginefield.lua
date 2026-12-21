-- device/enginefield: the engine fields device/enginetune and device/raisecache patch or
-- read are checked before they are touched, so a field the engine renamed fails loudly.
import "device/enginetune"
import "device/raisecache"
local ef, et = tw.enginefield, tw.enginetune
local root = (arg[0]:match("^(.*)/[^/]*$") or ".") .. "/../../source/device/"

-- Runs a source/device file again with tw.<path> taken away; returns its error.
local function without(path, file)
	local parent, key = tw, nil
	local parts = {}
	for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
	for i = 1, #parts - 1 do parent = parent[parts[i]] end
	key = parts[#parts]
	local kept = parent[key]
	parent[key] = nil
	local ok, err = pcall(assert(loadfile(root .. file)))
	parent[key] = kept
	expect.truthy(not ok, file .. " ran without tw." .. path)
	return tostring(err)
end

test("enginefield: need returns the field and names a missing or retyped one", function()
	expect.eq(ef.need("t", "cpu.raising.pro", "string"), "apart")
	local ok, err = pcall(ef.need, "t", "cpu.raising.prof", "string")
	expect.truthy(not ok and err:find("no string tw.cpu.raising.prof (found nil at tw.cpu.raising.prof)", 1, true), err)
	ok, err = pcall(ef.need, "t", "cpu.raising.pro.x", "number")
	expect.truthy(not ok and err:find("found nil at tw.cpu.raising.pro", 1, true), err)
	ok, err = pcall(ef.need, "t", "names.max", "string")
	expect.truthy(not ok and err:find("found number", 1, true), err)
end)

test("enginefield: every field enginetune touches is listed and exists in this engine", function()
	local listed = {}
	for _, f in ipairs(et.fields) do
		listed[f[1]] = true
		ef.need("test", f[1], f[2])
	end
	for _, path in ipairs { "flight.speedForCarry", "cpu.raising.pro", "names.max", "cpu.tune.king.step",
		"raising.options", "raising.obstruction", "namegen.max.player" } do
		expect.truthy(listed[path], path .. " is in enginetune.fields")
	end
end)

test("enginefield: enginetune stops at a renamed field before it patches anything", function()
	local carry, options = tw.flight.speedForCarry, tw.raising.options
	for _, f in ipairs(et.fields) do
		local err = without(f[1], "enginetune.lua")
		expect.truthy(err:find("tw." .. f[1], 1, true), err)
		expect.eq(tw.flight.speedForCarry, carry, "speedForCarry untouched after " .. f[1])
		expect.eq(tw.raising.options, options, "raising.options untouched after " .. f[1])
	end
end)

test("enginefield: raisecache stops at a renamed field it reads", function()
	for _, path in ipairs { "raising.kubbRect", "raising.kingRect", "raising.tune.searchMax" } do
		local err = without(path, "raisecache.lua")
		expect.truthy(err:find("raisecache: the Kubb Engine has no", 1, true) and err:find("tw." .. path, 1, true), err)
	end
end)
