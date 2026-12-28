-- A match in progress as the JSON its save file holds, made in time that does not grow
-- with the match. The score sheet is most of a long match's save, and a turn that has
-- ended is never written to again (core/notation: a Sheet writes to `current` alone), so
-- its text is made once and kept. What is left each time is the rest of the save and the
-- turn being played. The text is what encoding the whole table would give, byte for byte
-- (matchsave.checking holds one against the other; the self-tests turn it on).
-- Pure: no playdate.*; the caller hands over the encoder (json.encode).
import "core/tw"

local matchsave = { checking = false }

local MARK <const> = "@turns@"   -- (no name can hold an @: core/names.clean)

-- the finished turns of the last sheet written: its turns table, how many, their text
local kept, count, text = setmetatable({}, { __mode = "v" }), 0, ""

-- d (core/save.write's table) as text, in the pieces to write one after another.
function matchsave.pieces(d, encode)
	local sheet = d.game.sheet
	local turns = sheet and sheet.turns
	local n = turns and #turns or 0
	if n < 2 then return { encode(d) } end
	if kept.turns ~= turns or count > n - 1 then kept.turns, count, text = turns, 0, "" end
	if count < n - 1 then
		local new = { text }
		for i = count + 1, n - 1 do new[#new + 1] = encode(turns[i]) .. "," end
		count, text = n - 1, table.concat(new)
	end
	sheet.turns = MARK
	local ok, rest = pcall(encode, d)
	sheet.turns = turns
	if not ok then error(rest, 0) end
	local a, b = rest:find('"' .. MARK .. '"', 1, true)
	if not a then error("matchsave: the save has no place for its turns") end
	local out = { rest:sub(1, a - 1) .. "[", text, encode(turns[n]) .. "]" .. rest:sub(b + 1) }
	if matchsave.checking and table.concat(out) ~= encode(d) then
		error("matchsave: a finished turn changed after its text was made")
	end
	return out
end

tw.matchsave = matchsave
