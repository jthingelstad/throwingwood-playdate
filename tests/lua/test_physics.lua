-- device/physics without its C half (a build made with no compiler, this desktop run): it
-- does nothing, and the engine runs its own Lua. The C itself is the self-test `physicsc`.
import "device/physics"
import "core/world"
import "core/bench"

test("physics: with no C in the build the engine runs its Lua", function()
	expect.eq(tw.physics.there, false)
	expect.eq(rawget(_G, "kubbPhysics"), nil)
	expect.eq(tw.world.native, false)
	tw.physics.sync()
	local w = tw.bench.world()
	tw.world.run(w)
	expect.eq(tw.world.completion(w), "rest")
	expect.eq(tw.physics.carried, 0)
end)

test("physics: main imports it before anything of the engine's", function()
	local here = (arg and arg[0] and arg[0]:match("^(.*)/tests/lua/[^/]*$")) or "."
	local f = assert(io.open(here .. "/source/main.lua"))
	local src = f:read("a")
	f:close()
	local names = {}
	for name in src:gmatch('\nimport "([^"]+)"') do names[#names + 1] = name end
	expect.eq(names[1], "CoreLibs/graphics")
	expect.eq(names[2], "core/tw")
	expect.eq(names[3], "device/physics")
end)
