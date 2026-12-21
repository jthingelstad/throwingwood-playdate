-- The game's version, read from source/pdxinfo (`version` and `buildNumber`), its one
-- source: on the Playdate and in the Simulator the SDK reads that file for us and
-- main.lua hands it over as tw.pdxinfo; the desktop tests (tests/lua/run.lua) read the
-- same file into tw.pdxinfo. Raise both fields there for every release (`make release` refuses a
-- build number that is not above the last release tag's).
--
-- text is what a player sees: the game's version and, in parentheses, the
-- Kubb Engine's ("1.0.0 (1.0.0)"), read from the engine's own version.lua
-- (source/engine/version.lua, vendored with the core at the same tag). The
-- build number is not in the label; where detail is shown it is printed on
-- its own as "build 17".
import "core/tw"
import "engine/version"

local version = {}

-- tw.version from the pdxinfo fields (strings, as playdate.metadata gives them).
function version.make(meta, engine)
	local v, b = meta and meta.version or "?", tonumber(meta and meta.buildNumber)
	engine = engine or "?"
	return { version = v, build = b, engine = engine, text = v .. " (" .. engine .. ")" }
end

tw.version = version.make(tw.pdxinfo, tw.engine and tw.engine.version)
tw.versionOf = version
