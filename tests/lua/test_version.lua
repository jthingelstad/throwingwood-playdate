-- device/version reads source/pdxinfo (version and buildNumber), its one source, and its
-- label is the game's version with the engine's in parentheses.
import "device/version"

local function read(rel)
	local here = arg[0]:match("^(.*)/[^/]*$") or "."
	local h = assert(io.open(here .. "/../../" .. rel))
	local s = h:read("a")
	h:close()
	return s
end

test("device/version is source/pdxinfo's version and buildNumber", function()
	local info = read("source/pdxinfo")
	expect.eq(tw.version.version, info:match("\nversion=([^\n]+)"), "version")
	expect.eq(tw.version.build, tonumber(info:match("\nbuildNumber=(%d+)")), "buildNumber")
	expect.truthy(tw.version.version:match("^%d+%.%d+%.%d+$"), "a version x.y.z: " .. tw.version.version)
	expect.truthy(math.type(tw.version.build) == "integer" and tw.version.build > 0, "a whole build number")
end)

test("device/version's engine is the vendored engine's own version", function()
	expect.eq(tw.version.engine, tw.engine.version, "tw.engine (source/engine/version.lua)")
	local manifest = read("engine-core.json")
	expect.eq(tw.version.engine, manifest:match('"version": "([^"]+)"'), "engine-core.json's version")
end)

test("device/version's text is version (engine version), no build", function()
	expect.eq(tw.version.text, tw.version.version .. " (" .. tw.version.engine .. ")")
	expect.truthy(tw.version.text:match("^%d+%.%d+%.%d+ %(%d+%.%d+%.%d+%)$"), "shape " .. tw.version.text)
end)

test("device/version.make takes the strings playdate.metadata gives", function()
	local v = tw.versionOf.make({ version = "9.8.7", buildNumber = "42" }, "1.2.3")
	expect.eq(v.version, "9.8.7")
	expect.eq(v.build, 42)
	expect.eq(v.text, "9.8.7 (1.2.3)")
	expect.eq(tw.versionOf.make(nil, nil).text, "? (?)")
end)
