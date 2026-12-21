-- Scenario "short-throw": the plan's clean crank throw at a field kubb a
-- step away (selftest/_short) topples it.
import "selftest/_short"

local st = tw.selftest

st.scenarios["short-throw"] = st.throwScenario {
	-- physics steps from launch to rest (2026-12-21, engine 3.3.0: 233); docs/notes/performance.md budgets
	steps = { 233, 12 },
	setup = st.shortSetup,
	script = function(s) return st.planned(s) end,
	shots = { function(s, f) return f == 3 end, st.restShot(30) },
	maxFrames = 400,
	check = st.shortCheck(true),
}
