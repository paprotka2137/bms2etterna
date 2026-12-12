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
-- (about δ12) up the level is shown as DP insane ★ (DPLevelText). A chart in
-- a δ folder ("BMS2SM - DPDeltaNN") is shown on δ whatever its level.
--
-- The scales come from leaderboard/site/tools/dpmodel.json: change them there
-- and run python3 tools/gen_dp.py (from leaderboard/site), which writes them
-- here, into the game's DPCalcModel.h and the calc's C copy.

-- BEGIN DP SCALES (written by tools/gen_dp.py from dpmodel.json, do not edit by hand)
DPClearCalcVersion = 2
local DP_SCALES = {
	star = {lo = 4.645438746273404, hi = 12.934436920681836, knots = {
		{2.5342353477194597, -9.176924198153852},
		{2.790426413836405, -8.176924198153852},
		{2.976039858880511, -7.176924198153852},
		{3.1392319642737094, -6.176924198153852},
		{3.286275578341664, -5.176924198153852},
		{3.4118910554205013, -4.176924198153852},
		{3.546108935914937, -3.176924198153852},
		{3.6272942718439634, -2.176924198153852},
		{3.730011755005211, -1.176924198153852},
		{3.876408720656131, -0.17692419815385207},
		{4.004249018973823, 0.8230758018461479},
		{4.096642944255887, 1.5},
		{4.138870364270256, 2.5},
		{4.1847772712687865, 3.5},
		{4.212167095494001, 4.5},
		{4.238304285143456, 5.5},
		{4.279861196390843, 6.5},
		{4.3292472263958715, 7.5},
		{4.357466874828201, 8.5},
		{4.393003579568896, 9.5},
		{4.420089051449427, 10.5},
		{4.474363909035118, 11.5},
		{4.536731708723655, 12.5},
		{4.638409816161928, 13.5},
	}},
	delta = {lo = 4.645438746273404, hi = 7.326501131836448, knots = {
		{2.5342353477194597, 1.5},
		{2.790426413836405, 2.5},
		{2.976039858880511, 3.5},
		{3.1392319642737094, 4.5},
		{3.286275578341664, 5.5},
		{3.4118910554205013, 6.5},
		{3.546108935914937, 7.5},
		{3.6272942718439634, 8.5},
		{3.730011755005211, 9.5},
		{3.876408720656131, 10.5},
		{4.004249018973823, 11.5},
	}},
}
local DP_HARD_MAP = {lo = 1.0, hi = 1.0, knots = {
		{2.9928913235150105, 2.9125734575644673},
		{3.278821137490426, 3.168038640432651},
		{3.4114777085446724, 3.294272975503552},
		{3.5030296982616984, 3.3805502199469224},
		{3.5857257195898176, 3.472995036166359},
		{3.6748383551376778, 3.5612881813923236},
		{3.755181480066199, 3.6225539191493548},
		{3.810665916128107, 3.7024137281581666},
		{3.882477637240525, 3.8101313098267937},
		{3.944643631038394, 3.9033803005235974},
		{3.9916714906320285, 3.952070591669126},
		{4.045657258876836, 4.007126459259027},
		{4.1050252800750355, 4.047389362066625},
		{4.16124602251492, 4.082300365411275},
		{4.206999770318449, 4.107942677492957},
		{4.252025897836604, 4.130455741252035},
		{4.285195714813481, 4.160429989309108},
		{4.321674047415956, 4.189847911268416},
		{4.348369305003772, 4.204799179065873},
		{4.371677373548028, 4.225393516244365},
		{4.4036392135566675, 4.256225511050106},
		{4.428776075048324, 4.293087249562168},
		{4.455972204194928, 4.317930795539242},
		{4.476176686066738, 4.333988160948337},
		{4.500857397421225, 4.348433353532336},
		{4.529688994178198, 4.375625710005641},
		{4.564696924952128, 4.407935922145196},
		{4.609529634921923, 4.470666303570804},
		{4.65830662652601, 4.5252598628847345},
		{4.752752163739222, 4.623449842289528},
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
-- HARD); one straight scale, ★1 is about δ12 (DPLevelText shows ★ from there)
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
