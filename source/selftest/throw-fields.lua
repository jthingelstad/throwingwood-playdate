-- Scenario "throw-fields": the throw scene's public table, tw.scenes.throw, and its
-- tune table keep every field, with its type. Other scenes, main.lua and the
-- self-tests reach the scene through these names, so a change that moves code out
-- of scenes/throw.lua (into scenes/throw/) must leave this list as it is. A field
-- added on purpose is added here in the same pull request. Its one frame shows the
-- two counts.
import "core/tw"
import "scenes/throw"

local FIELDS = {
	ARC_WORDS = "table", aimAt = "function", arcBox = "function", arcFloor = "function",
	arcLaunch = "function", arcOrigin = "function", arcWords = "function",
	autoLaunch = "function", defaultArc = "function", defaultLayout = "function",
	draw = "function", drawFrame = "function", endCamera = "function", enter = "function",
	flipCrank = "function", getReady = "function", howtoFrame = "function", isDrive = "function",
	keptDrive = "function", knownFloor = "function", level = "string", levelFor = "function",
	nerves = "boolean", new = "function", notReady = "function", planBy = "function", prepare = "function",
	railBase = "table", railField = "table", replan = "function", reset = "function",
	setArc = "function", setCue = "function", setDrill = "function", setFlag = "function",
	setLayout = "function", setMenuName = "function", setPieces = "function",
	setRail = "function", setSpin = "function", setStance = "function", setTilt = "function",
	setTogo = "function", setWind = "function", showAim = "function", showHowTo = "function",
	standUp = "function", stepArc = "function", stopHowTo = "function", tune = "table",
	update = "function",
}

local TUNE = {
	"ahead", "arc", "arcDot", "arcFitFrom", "arcPoints", "arcSkip", "arcWidth", "backMax",
	"besideMax",
	"climbDot", "cpuBackShare", "cpuSwingTime", "cueS", "drillKeep", "endBox", "estRise",
	"flightRate", "flipNoteS", "focusSpeed", "framePeriod", "frameRadius", "gesture",
	"halfRateM", "halfWidth", "holdStarved", "howtoTap", "instantHold", "keepNear",
	"knockLate", "lineY", "markerRadius", "markerSegments", "minBudget", "nudgeBottomDeg",
	"nudgeTurnDeg", "nudgeTurns", "overDeg", "physicsBudget", "refreshRate", "restHold",
	"shadowDashes", "shadowWidth", "snapRadius", "surface", "swingDeg", "swingPeriod",
	"swingTime", "tailPeriod", "tickHold", "timedNoteS", "walkSpeed", "watchBox", "watchCam",
}

local function listOf(t, withType)
	local out = {}
	for k, v in pairs(t) do
		if type(k) == "string" then out[#out + 1] = withType and (k .. "=" .. type(v)) or k end
	end
	table.sort(out)
	return out
end

local function wanted(t, withType)
	local out = {}
	for k, v in pairs(t) do out[#out + 1] = withType and (k .. "=" .. v) or v end
	table.sort(out)
	return out
end

local function same(a, b)
	if #a ~= #b then return false end
	for i = 1, #a do if a[i] ~= b[i] then return false end end
	return true
end

tw.selftest.scenarios["throw-fields"] = {
	step = function(ctx)
		local throw = tw.scenes.throw
		local have, want = listOf(throw, true), wanted(FIELDS, true)
		if not same(have, want) then
			error("tw.scenes.throw fields changed; now: " .. table.concat(have, " "))
		end
		local haveT, wantT = listOf(throw.tune, false), wanted(TUNE, false)
		if not same(haveT, wantT) then
			error("tw.scenes.throw.tune fields changed; now: " .. table.concat(haveT, " "))
		end
		ctx.note = string.format("fields=%d tune=%d", #have, #haveT)
		local gfx = playdate.graphics
		gfx.clear(gfx.kColorWhite)
		gfx.drawText(string.format("tw.scenes.throw: %d fields, tune: %d", #have, #haveT), 20, 110)
		ctx:capture()
		return true
	end,
}
