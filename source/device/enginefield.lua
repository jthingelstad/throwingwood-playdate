-- The engine fields the Playdate patches or reads (device/enginetune, device/raisecache).
-- Assigning to a field the engine renamed would quietly make a new field and leave the
-- engine's own value in force, so each one is checked to exist with the type it had
-- before it is touched: a moved field stops the game at launch with its name, and the
-- Lua tests (tests/lua/test_enginefield.lua) and the self-tests fail before a release.
-- Pure: no playdate.*.
import "core/tw"

local enginefield = {}

-- The field at a dotted path under tw ("cpu.raising.pro"), or nil, and how far it got.
local function lookup(path)
	local value, walked = tw, "tw"
	for part in path:gmatch("[^%.]+") do
		if type(value) ~= "table" then return nil, walked end
		value, walked = value[part], walked .. "." .. part
	end
	return value, walked
end

-- Returns the value at tw.<path> when its type is kind; raises an error naming the path
-- otherwise. who names the caller in the message.
function enginefield.need(who, path, kind)
	local value, walked = lookup(path)
	if type(value) ~= kind then
		error(string.format("%s: the Kubb Engine has no %s tw.%s (found %s at %s); "
			.. "the engine moved it, so review %s against this tag before taking it",
			who, kind, path, type(value), walked, who), 2)
	end
	return value
end

tw.enginefield = enginefield
