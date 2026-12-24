-- res extensa: how hard a DP chart (14K, a scratch lane and 7 keys per
-- side) is to EASY and HARD clear, on the DP tables' scales: δ (DP delta)
-- and ★ (DP insane, the same symbol as SP insane).
--
-- The calc itself is in the game (src/Etterna/Models/BMS/DPClearCalc.cpp,
-- the site's leaderboard/site/tools/dpcalc.c): how dense the notes are for
-- both hands and each hand, which finger has to play what (each hand plays
-- one side), jacks and scratch, then the chance that a player clears the
-- gauge. It runs on every DP chart while songs load and
-- Steps:GetDPClearSkills(rate) gives its EASY / GROOVE / HARD skill. This
-- file turns a skill into a level, and has the debug view's numbers (F5).
--
-- One number per gauge, a δ value, on one straight scale: the middle of the
-- δ5 folder is 5.5, the middle of DP insane ★1 is 12.5. So ★1 is δ12, ★ = δ
-- value - 11, and from there up the level is shown as ★ (DPLevelText). A
-- chart in a δ folder ("BMS2SM - DPDeltaNN") is shown on δ whatever its
-- level.
--
-- The scale comes from leaderboard/site/tools/dpmodel.json: change them there
-- and run python3 tools/gen_dp.py (from leaderboard/site), which writes them
-- here, into the game's DPCalcModel.h and the calc's C copy.

-- BEGIN DP SCALES (written by tools/gen_dp.py from dpmodel.json, do not edit by hand)
DPClearCalcVersion = 11
-- the gauge EASY / GROOVE has to end on (the debug view's line)
DPClearTarget = 64.7
local DP_SCALE = {lo = 4.653944127960244, hi = 3.540654102448203, knots = {
		{3.4464551286167326, 1.5},
		{3.654829781316379, 2.5},
		{3.876616312997992, 3.5},
		{4.022941419643943, 4.5},
		{4.194428023169271, 5.5},
		{4.319386693395316, 6.5},
		{4.45947639884064, 7.5},
		{4.569965247784834, 8.5},
		{4.686077490610827, 9.5},
		{4.84870228966779, 10.5},
		{5.026516556803621, 11.5},
		{5.148711967853949, 12.5},
		{5.213873832534048, 13.5},
		{5.291323512502485, 14.5},
		{5.316714127699715, 15.5},
		{5.371045923167479, 16.5},
		{5.429448028617502, 17.5},
		{5.490974754348579, 18.5},
		{5.543536649253598, 19.5},
		{5.602944414971244, 20.5},
		{5.7092307111456915, 21.5},
		{5.784761332988758, 22.5},
		{5.8807803606511, 23.5},
		{6.035212257711285, 24.5},
		{6.1764291022638975, 25.0},
		{6.31764594681651, 25.5},
		{6.458862791369123, 26.0},
		{6.600079635921736, 26.5},
		{6.7412964804743485, 27.0},
		{6.882513325026962, 27.5},
	}}
local DP_HARD_MAP = {lo = 1.3063280502602406, hi = 1.0, knots = {
		{4.292456833660027, 3.8272250316017455},
		{4.52095545565995, 4.09710016743255},
		{4.6156028488288365, 4.232595120362578},
		{4.701111650299737, 4.306781670316833},
		{4.784273911146186, 4.420757312251126},
		{4.855192950202401, 4.508004981128246},
		{4.926444133934162, 4.597913649737225},
		{5.411484537415101, 5.326124636481441},
		{5.473924661003927, 5.360019874501224},
		{5.522993113684376, 5.419990217029182},
		{5.5628410208128285, 5.468981667382571},
		{5.610160548262555, 5.501652579734518},
		{5.643859718336546, 5.521588596327078},
		{5.673801945754208, 5.561878080091105},
		{5.693476904659765, 5.572030077021255},
		{5.722016743447349, 5.594709860920843},
		{5.7564703065009155, 5.627687912075709},
		{5.793060336756893, 5.6685278531454255},
		{5.829219512893209, 5.711104884986684},
		{5.867473045733656, 5.743321663149593},
		{5.896019035348566, 5.765890881057452},
		{5.952738889525225, 5.843516531972145},
		{5.999460573885245, 5.872939955370652},
		{6.039482469581603, 5.946348008306914},
		{6.071511365169242, 6.002973258329919},
		{6.121898942614906, 6.046399410974456},
		{6.168614476147599, 6.118339231680028},
		{6.306599060940972, 6.254621335019153},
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

-- the DP ★ level of a δ value (★1 is δ12; under 1 for a chart easier than ★1)
function DPDeltaToStar(v)
	return v - 11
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
-- HARD); one straight scale, ★1 is δ12 (DPLevelText shows ★ from there)
function getDPRating(steps, rate)
	local sk = skills(steps, rate)
	if not sk then return nil end
	local hs = through(sk[3], DP_HARD_MAP)
	return through(min(sk[1], hs), DP_SCALE), through(hs, DP_SCALE),
		through(min(sk[2], hs), DP_SCALE)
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

---------------------------------------------------------------------------
-- debug view (F5 in song select, BGAnimations/_dpcalcdebug.lua): what the
-- calc saw in a DP chart, and the patterns in it
---------------------------------------------------------------------------

-- pattern kinds, in the order the debug view lists them
DPCalcPatterns = {
	{key = "decides", name = "DECIDES EASY", color = "#ffffff"},
	{key = "stairs", name = "STAIRS", color = "#80ff80"},
	{key = "double", name = "DOUBLE STAIRS", color = "#ff60ff"},
	{key = "loop", name = "TRILLS / LOOPS", color = "#6aa8ff"},
	{key = "chord", name = "HAND CHORDS", color = "#ffd040"},
	{key = "rows", name = "BOTH ROWS", color = "#40e0d0"},
	{key = "ring", name = "KEYS 2/3 5/6", color = "#ff9a40"},
	{key = "slide", name = "FINGER MOVES", color = "#ff6060"},
	{key = "jack", name = "JACKS", color = "#c080ff"},
	{key = "scratch", name = "SCRATCH", color = "#ff4f8a"},
}
DPFingerNames = {[0] = "THUMB", "INDEX", "MIDDLE", "RING", "PINKY"}

-- Patterns are looked for in one hand at a time, in its rows (notes at the
-- same moment):
--   DECIDES EASY: the notes a player who just EASY clears misses most (the
--     top 5% of the chart, missed 5% of the time or more)
--   STAIRS: single keys one key on from the row before, twice or more the
--     same way; DOUBLE STAIRS: chords whose lowest and highest key both move
--     the same way, 1 or 2 keys
--   TRILLS / LOOPS: the hand repeats its last 2..8 rows for a whole turn
--   HAND CHORDS: 2+ keys in one hand; BOTH ROWS: a chord on 1357 and 246
--   KEYS 2/3 5/6: both ring finger keys (2 and 3 of 1P, 5 and 6 of 2P)
--     within 0.2 s
--   FINGER MOVES: a finger that hit another key less than 0.2 s ago
--   JACKS: a column again in the hand's next row, under 0.25 s
-- Returns [from, to] time ranges per kind and every note's kinds.
local function dpPatterns(d)
	local n = #d.t
	local found, kinds = {}, {}
	for _, k in ipairs(DPCalcPatterns) do found[k.key] = {} end
	for i = 1, n do kinds[i] = {} end
	-- decisive notes
	local sorted = {}
	for i = 1, n do sorted[i] = d.miss[1][i] end
	table.sort(sorted)
	local cut = max(.05, sorted[max(1, math.ceil(n * .95))])
	for i = 1, n do
		if d.miss[1][i] >= cut then kinds[i].decides = true end
	end
	for side = 0, 1 do
		-- the hand's rows: time, notes, keys (1-7 from the left), scratch
		local rows = {}
		for i = 1, n do
			local c = d.col[i]
			if (c >= 8) == (side == 1) then
				local r = rows[#rows]
				if not r or d.t[i] - r.t > .016 then
					r = {t = d.t[i], notes = {}, keys = {}, has = {}, id = ""}
					rows[#rows + 1] = r
				end
				local key = (c == 0 or c == 15) and 0 or (c < 8 and c or c - 7)
				r.notes[#r.notes + 1] = i
				r.has[key] = i
				if key > 0 then r.keys[#r.keys + 1] = key else r.scratch = true end
			end
		end
		local function mark(r, kind)
			for _, i in ipairs(r.notes) do kinds[i][kind] = true end
		end
		local dir, dir2, ringT, lastF = 0, 0, {}, {}
		local a, b = side == 0 and 2 or 5, side == 0 and 3 or 6
		local run = {}
		for q, r in ipairs(rows) do
			table.sort(r.keys)
			r.id = table.concat(r.keys, ",") .. (r.scratch and "s" or "")
			local p = rows[q - 1]
			local dt = p and r.t - p.t or 9
			local k = r.keys
			if r.scratch then kinds[r.has[0]].scratch = true end
			if #k >= 2 then
				mark(r, "chord")
				local odd, even
				for _, x in ipairs(k) do
					if x % 2 == 1 then odd = true else even = true end
				end
				if odd and even then mark(r, "rows") end
			end
			-- stairs
			local step, step2 = 0, 0
			if p and dt < .25 and #k > 0 and #p.keys > 0 then
				local lo, hi = k[1] - p.keys[1], k[#k] - p.keys[#p.keys]
				if #k == 1 and #p.keys == 1 and math.abs(lo) == 1 then step = lo end
				if #k >= 2 and #p.keys >= 2 and lo * hi > 0 and math.abs(lo) <= 2 and math.abs(hi) <= 2 then
					step2 = lo > 0 and 1 or -1
				end
			end
			if step ~= 0 and step == dir then mark(r, "stairs"); mark(p, "stairs") end
			if step2 ~= 0 and step2 == dir2 then mark(r, "double"); mark(p, "double") end
			dir, dir2 = step, step2
			-- loops
			for back = 2, 8 do
				local o = rows[q - back]
				run[back] = o and o.id == r.id and dt < .3 and (run[back] or 0) + 1 or 0
				if run[back] >= back then mark(r, "loop") end
			end
			-- the ring finger's two keys
			for _, x in ipairs({a, b}) do
				if r.has[x] then
					local other = x == a and b or a
					if r.has[other] or (ringT[other] and r.t - ringT[other] < .2) then kinds[r.has[x]].ring = true end
				end
			end
			if r.has[a] then ringT[a] = r.t end
			if r.has[b] then ringT[b] = r.t end
			-- fingers and jacks
			for key, i in pairs(r.has) do
				local f = d.finger[i]
				local l = f >= 0 and lastF[f]
				if l and l.key ~= key and r.t - l.t < .2 then kinds[i].slide = true end
				if p and p.has[key] and dt < .25 then kinds[i].jack = true end
			end
			for key, i in pairs(r.has) do
				if d.finger[i] >= 0 then lastF[d.finger[i]] = {key = key, t = r.t} end
			end
		end
	end
	for i = 1, n do
		for key in pairs(kinds[i]) do
			local list = found[key]
			local last = list[#list]
			-- the same kind closer than 300 ms is one range
			if last and d.t[i] - last[2] < .3 then last[2] = d.t[i] else list[#list + 1] = {d.t[i], d.t[i]} end
		end
	end
	return found, kinds
end

-- everything the debug view draws: Steps:GetDPClearDebug's tables, d.levels
-- (each gauge's level as text), d.patterns / d.kinds, d.ld (difficulty of a
-- note, all parts), d.decides: what the decisive notes are (left hand's
-- share, share of every kind, the seconds with most of them)
function getDPClearDebug(steps, rate)
	if not isDPSteps(steps) or not steps.GetDPClearDebug then return nil end
	local d = steps:GetDPClearDebug(rate or 1)
	if not d then return nil end
	local e, h, g = getDPRating(steps, rate)
	local inD = inDeltaFolder(steps)
	d.levels = {DPLevelText(e, "%.2f", inD), DPLevelText(g, "%.2f", inD), DPLevelText(h, "%.2f", inD)}
	d.d = {}
	for i, p in ipairs(d.parts) do d.d[i] = p[1] + p[2] + p[3] + p[4] end
	d.patterns, d.kinds = dpPatterns(d)
	local n, left, share, secs = 0, 0, {}, {}
	for i, k in ipairs(d.kinds) do
		if k.decides then
			n = n + 1
			if d.col[i] < 8 then left = left + 1 end
			for key in pairs(k) do share[key] = (share[key] or 0) + 1 end
			local s = math.floor(d.t[i])
			secs[s] = (secs[s] or 0) + 1
		end
	end
	local order = {}
	for s, c in pairs(secs) do order[#order + 1] = {s, c} end
	table.sort(order, function(x, y) return x[2] > y[2] or (x[2] == y[2] and x[1] < y[1]) end)
	for key, c in pairs(share) do share[key] = c / max(n, 1) end
	d.decides = {n = n, left = left / max(n, 1), share = share, seconds = order}
	return d
end
