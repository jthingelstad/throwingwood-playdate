-- Writes the build-31 save files the Simulator self-tests skip, with v3.2.0's own code.
-- From a worktree at the v3.2.0 tag: lua5.4 make-small.lua source <out dir>
local src, out = arg[1], arg[2]
local done = {}
function import(n) n = n:gsub("%.lua$", ""); if done[n] then return end; done[n] = true; return assert(loadfile(src .. "/" .. n .. ".lua"))() end
import "core/tw"; import "core/scenes"; import "core/matchopts"; import "core/lineup"; import "core/drills"; import "device/crank"
local function enc(v)
  local t = type(v)
  if t == "table" then
    if next(v) == nil then return "{}" end
    if #v > 0 then local o = {}; for i, x in ipairs(v) do o[i] = enc(x) end; return "[" .. table.concat(o, ",") .. "]" end
    local ks = {}; for k in pairs(v) do ks[#ks + 1] = k end; table.sort(ks)
    local o = {}; for _, k in ipairs(ks) do o[#o + 1] = string.format("%q", k) .. ":" .. enc(v[k]) end
    return "{" .. table.concat(o, ",") .. "}"
  elseif t == "string" then return string.format("%q", v)
  else return tostring(v) end
end
local function write(name, v) local f = assert(io.open(out .. "/" .. name .. ".json", "w")); f:write(enc(v)); f:close() end
write("crank", tw.crank.save(true))                              -- main.lua: the flipped crank
write("howto", { seen = 2 })                                     -- main.lua
local c = tw.matchopts.defaults()                                -- scenes/options: s.choice
tw.matchopts.step(c, "wind", 1); tw.matchopts.step(c, "computer", 1)
write("matchopts", c)
write("togo", { on = false })                                    -- scenes/options: togoKey
write("watch", { speed = 2 })                                    -- scenes/match: saveSpeed
local L = tw.lineup.new(false)                                   -- scenes/teams: keep
tw.lineup.add(L, "A", { key = "p1", name = "P1" }); tw.lineup.add(L, "B", { key = "p2", name = "P2" })
local Lv = tw.lineup.new(true); tw.lineup.add(Lv, "A", { key = "p1", name = "P1" })
write("teams", { match = tw.lineup.pack(L), vs = tw.lineup.pack(Lv), throws = { p1 = "hard", p2 = "easy" } })
local rec = {}                                                   -- scenes/drills: guest records
tw.drills.record(rec, tw.drills.list[1], { score = 4 }); tw.drills.record(rec, tw.drills.list[1], { score = 6 })
tw.drills.record(rec, tw.drills.list[3], { score = 2 })
write("drills", rec)
write("practice", { key = "p1" })                                -- scenes/drills: the practice player
print("ok")
