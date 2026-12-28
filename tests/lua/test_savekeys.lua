-- device/savekeys: every datastore key, one place. The strings are file names on players'
-- Playdates and never change.
import "device/savekeys"
local K = tw.savekeys

test("savekeys: every key is the file name players' Playdates already have", function()
	local want = {
		players = "players", player = "player-", practice = "practice", drills = "drills",
		howto = "howto", crank = "crank", match = "match", old = "-old", raise = "-raise",
		matchopts = "matchopts", game = "game", togo = "togo", watch = "watch", teams = "teams",
		names = "names", level = "level", selftest = "selftest-", selftestMatch = "selftest-match",
		soakMatch = "soak-match", soakReplay = "soak-replay", benchSave = "benchsave",
		perfMatch = "perfbench-match",
	}
	local n = 0
	for k, v in pairs(K) do
		n = n + 1
		expect.eq(v, want[k], "savekeys." .. k)
	end
	for k in pairs(want) do expect.truthy(K[k], "savekeys." .. k .. " is there") end
	expect.eq(n, 22)
end)

test("savekeys: no game file names a datastore key in a string of its own", function()
	local here = arg[0]:match("^(.*)/[^/]*$") or "."
	local src = here .. "/../../source/"
	local p = io.popen('cd "' .. src .. '" && find . -name "*.lua" -not -path "./core/*" -not -path "./selftest/*" -not -path "./engine/*"')
	local found = {}
	for f in p:lines() do
		local h = assert(io.open(src .. f))
		local i = 0
		for line in h:lines() do
			i = i + 1
			local code = line:gsub("%-%-.*$", "")
			if code:match('datastore%.%a+%b()') and code:match('datastore%.%a+%([^)]*"[%w%-]+"') then
				found[#found + 1] = f .. ":" .. i
			end
		end
		h:close()
	end
	p:close()
	expect.eq(table.concat(found, ", "), "", "datastore calls with a literal key")
end)
