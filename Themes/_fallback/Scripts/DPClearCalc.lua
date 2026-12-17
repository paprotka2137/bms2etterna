-- res extensa: how hard a DP chart (14K, a scratch lane and 7 keys per
-- side) is to EASY and HARD clear, on the DP tables' scales: δ (DP delta)
-- and ★ (DP insane, the same symbol as SP insane).
--
-- The calc itself is in the game (src/Etterna/Models/BMS/DPClearCalc.cpp,
-- the site's leaderboard/site/tools/dpcalc.c): the 7k clear calc's note
-- model made for two sides, each hand playing one side, with its own
-- settings fitted on the DP table folders. It runs on every DP chart while
-- songs load and Steps:GetDPClearSkills(rate) gives its EASY / GROOVE / HARD
-- skill. This file only turns a skill into a level.
--
-- One number per gauge, a δ value: the δ scale runs on past δ11 and from ★1
-- (about δ11) up the level is shown as DP insane ★ (DPLevelText). A chart in
-- a δ folder ("BMS2SM - DPDeltaNN") is shown on δ whatever its level.
--
-- The scales come from leaderboard/site/tools/dpmodel.json: change them there
-- and run python3 tools/gen_dp.py (from leaderboard/site), which writes them
-- here, into the game's DPCalcModel.h and the calc's C copy.

-- BEGIN DP SCALES (written by tools/gen_dp.py from dpmodel.json, do not edit by hand)
DPClearCalcVersion = 6
local DP_SCALES = {
	star = {lo = 5.4389830208446455, hi = 10.980784600481517, knots = {
		{4.5774317871354455, 1.5},
		{4.623572484128903, 1.5},
		{4.651151169229617, 1.8},
		{4.681428264416617, 2.1},
		{4.6989120620461176, 2.2},
		{4.722289503114575, 2.5},
		{4.747511256929796, 3.2},
		{4.763096030643636, 3.2},
		{4.781342013541819, 4.6},
		{4.7938219967542555, 4.7},
		{4.807166739465914, 5.6},
		{4.8248203596236205, 5.6},
		{4.840918040926718, 6.7},
		{4.863503709937715, 6.8},
		{4.876620414734935, 7.0},
		{4.896430926212744, 7.1},
		{4.917724263288619, 7.3},
		{4.94267531443892, 8.9},
		{4.97293837902601, 9.0},
		{5.016009756362605, 10.1},
		{5.04917484715361, 10.8},
		{5.090123116909053, 11.4},
		{5.143862174124752, 12.0},
		{5.2364847365915255, 13.0},
	}},
	delta = {lo = 7.24888945147327, hi = 7.753759502838352, knots = {
		{3.4114435046500344, 1.5},
		{3.5459644586131445, 2.5},
		{3.687527457087891, 3.5},
		{3.8054841812513835, 4.5},
		{3.917200126785055, 5.5},
		{4.004637834110167, 6.5},
		{4.1110940161731095, 7.5},
		{4.19900884055949, 8.5},
		{4.283247101381069, 9.5},
		{4.408103290432918, 10.5},
		{4.541466772736134, 11.5},
	}},
}
local DP_HARD_MAP = {lo = 1.2104469931432162, hi = 0.5908890530274623, knots = {
		{4.018638432812996, 3.670582395731711},
		{4.186037526851642, 3.8642919365236432},
		{4.260110502387484, 3.9578995859152366},
		{4.326248726429675, 4.0371374951686985},
		{4.407575234771574, 4.138613257450798},
		{4.473644288523662, 4.213682527900781},
		{4.540049979026883, 4.320184383655576},
		{4.589793702394157, 4.422798238502077},
		{4.638829837850851, 4.497553063876849},
		{4.69472373616814, 4.563805845546851},
		{4.761199677764006, 4.637816814415393},
		{4.838051430932243, 4.8012357427051775},
		{4.87347603038402, 4.8012357427051775},
		{4.897453543516006, 4.8379911897807},
		{4.921049473308039, 4.839454615353709},
		{4.943037226825977, 4.9224025853793005},
		{4.961208976460664, 4.9224025853793005},
		{4.98144634614577, 4.930199788863769},
		{5.005841599644226, 4.941115873742026},
		{5.018884511281352, 4.941115873742026},
		{5.034606836412133, 5.000347437331115},
		{5.052338667247746, 5.004263017088988},
		{5.068202017809485, 5.012094176604732},
		{5.08187493546401, 5.030223366701607},
		{5.097719449181544, 5.039699106927609},
		{5.116226604653369, 5.055999558779517},
		{5.136102774526913, 5.055999558779517},
		{5.158504054031987, 5.083298405283147},
		{5.182340184682172, 5.125949155052853},
		{5.214724204603817, 5.134905664588802},
		{5.249062710090061, 5.199435711604815},
		{5.283933026179923, 5.217960224098171},
		{5.343094787794071, 5.282018823470716},
		{5.435075605217477, 5.291125640846554},
	}}
-- END DP SCALES

local min, max = math.min, math.max
local STAR = "\226\152\133" -- ★
local DELTA = "\206\180" -- δ

local function through(x, m)
	local k = m.knots
	if x <= k[1][1] then return k[1][2] + (x - k[1][1]) * m.lo end
	for i = 2, #k do
		if x <= k[i][1] then
			return k[i - 1][2] + (x - k[i - 1][1]) * (k[i][2] - k[i - 1][2]) / (k[i][1] - k[i - 1][1])
		end
	end
	return k[#k][2] + (x - k[#k][1]) * m.hi
end
local function back(y, m)
	local k = m.knots
	if y <= k[1][2] then return k[1][1] + (y - k[1][2]) / m.lo end
	for i = 2, #k do
		if y <= k[i][2] then
			return k[i - 1][1] + (y - k[i - 1][2]) * (k[i][1] - k[i - 1][1]) / (k[i][2] - k[i - 1][2])
		end
	end
	return k[#k][1] + (y - k[#k][2]) / m.hi
end

function isDPSteps(steps)
	return steps ~= nil and steps:GetStepsType() == "StepsType_Kb7_Double14"
end

-- {EASY, GROOVE, HARD} skill of a DP chart at a rate, nil when it can't be rated
local function skills(steps, rate)
	if not isDPSteps(steps) or not steps.GetDPClearSkills then return nil end
	local ok, v, sk = pcall(steps.GetDPClearSkills, steps, rate or 1)
	if not ok or v ~= DPClearCalcVersion or not sk then return nil end
	return sk
end

-- the DP ★ level of a δ value (any value, also under δ12)
function DPDeltaToStar(v)
	return through(back(v, DP_SCALES.delta), DP_SCALES.star)
end

-- a DP level (δ value) as text: "★3.2" from ★1 up, else "δ9.8";
-- inDelta: always δ (a chart of a δ folder)
function DPLevelText(v, fmt, inDelta)
	if v == nil then return nil end
	fmt = fmt or "%.1f"
	local s = DPDeltaToStar(v)
	if s >= 1 and not inDelta then return STAR .. string.format(fmt, s) end
	return DELTA .. string.format(fmt, max(v, -9.9))
end

-- the level and prefix to show for a δ value
local function shown(v, inDelta)
	local s = DPDeltaToStar(v)
	if s >= 1 and not inDelta then return s, STAR end
	return v, DELTA
end

local function inDeltaFolder(steps)
	local ok, group = pcall(function()
		return SONGMAN:GetSongByChartKey(steps:GetChartKey()):GetGroupName()
	end)
	return ok and group and group:lower():match("^bms2sm %- dpdelta") ~= nil
end

-- EASY, HARD and GROOVE of a DP chart as δ values at a rate (EASY never above
-- HARD); one straight scale, ★1 is about δ11 (DPLevelText shows ★ from there)
function getDPRating(steps, rate)
	local sk = skills(steps, rate)
	if not sk then return nil end
	local hs = through(sk[3], DP_HARD_MAP)
	return through(min(sk[1], hs), DP_SCALES.delta), through(hs, DP_SCALES.delta),
		through(min(sk[2], hs), DP_SCALES.delta)
end

-- like getBMSClearDifficulty: EASY, GROOVE, HARD level, then the prefix of
-- EASY, HARD and GROOVE (δ or ★), EX HARD (HARD's) and its prefix
function getDPClearDifficulty(steps, rate)
	local e, h, gr = getDPRating(steps, rate)
	if not e then return nil end
	local d = inDeltaFolder(steps)
	local e1, pe = shown(e, d)
	local h1, ph = shown(h, d)
	local g1, pg = shown(gr, d)
	return e1, g1, h1, pe, ph, pg, h1, ph
end

-- the chart's rating as the ranking site keeps it: EASY and HARD at 1.0x as
-- δ values (the numbers tools/dpcalcrating.py writes to the site's
-- public/dpcalcrating.json)
function getDPSiteRating(steps)
	local e, h = getDPRating(steps, 1)
	return e, h
end
