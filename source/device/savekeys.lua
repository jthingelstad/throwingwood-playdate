-- Every datastore key the game reads or writes, in one place. A key is a file name in the
-- game's Data folder (<key>.json) on players' Playdates: renaming one loses what they
-- saved, so these strings never change (tests/lua/test_savekeys.lua holds each one, and
-- tests/fixtures/saves/build-31/ holds what game 3.2.0 build 31 wrote under them).
-- Self-test runs put `selftest` in front (players.fileKey, the match scene's save key) and
-- never touch a player's file. Pure: no playdate.*.
import "core/tw"

tw.savekeys = {
	-- saved players (players.lua): the roster and one history per player, "player-<key>"
	players = "players",
	player = "player-",
	-- the drill menu's chosen player ({ key }), and the Playdate's own drill records
	-- (before saved players, game 0.x, the records of whoever practised)
	practice = "practice",
	drills = "drills",
	-- HOW TO PLAY seen ({ seen = 2 }) and the crank's direction ({ flipped })
	howto = "howto",
	crank = "crank",
	-- the match in progress (core/save), what a launch sets aside (savedmatch: "<key>-old"),
	-- and an older build's side file ("<key>-raise", deleted with it)
	match = "match",
	old = "-old",
	raise = "-raise",
	-- the last match options, THROW TO GO ({ on }), the Playdate's turn speed ({ speed })
	-- and the last lineups per mode (players.fileKey: per run kind)
	matchopts = "matchopts",
	-- which game VS PLAYDATE plays ({ game, innings, rules }: scenes/baseball)
	game = "game",
	togo = "togo",
	watch = "watch",
	teams = "teams",
	-- read once for what earlier builds kept, never written: the names typed for matches
	-- (before saved players) and an old System Menu's throw level
	names = "names",
	level = "level",
	-- self-test and developer runs' own keys
	selftest = "selftest-",
	selftestMatch = "selftest-match",
	soakMatch = "soak-match",
	soakReplay = "soak-replay",
	benchSave = "benchsave",
	perfMatch = "perfbench-match",
}
