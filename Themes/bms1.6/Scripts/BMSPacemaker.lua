-- 7k pacemaker: the score the ECFN score graph and the goal tracker pace
-- against (on 7k it replaces Tracker Goal / Tracker Mode: MYBEST is the PB
-- mode, Custom % the Pacemaker % row, which is the Tracker Goal value), picked like beatoraja's TARGET option. Grades are 27ths of the
-- max EX score (A = 18/27 = 6/9, AA = 21/27, AAA = 24/27), with a third of
-- a grade below (-) and above (+) each, as in beatoraja.

-- O2Jam play paces against O2Jam grades of the O2Jam score instead
-- (Scripts/BMSRules.lua getO2JamGrade): the A / AA / AAA slots are the O2Jam
-- A (90) / S (96) / SS (99) cutoffs, - and + a third of the way to the
-- grade below / above, MAX is P (100).

-- {config value, option name, rate, row of the ECFN "PACEMAKER ..." label,
--  O2Jam name, O2Jam score rate}
local targets = {
	{"A-", "A-", 17 / 27, 0, "A-", (90 - 4 / 3) / 100},
	{"A", "A", 18 / 27, 1, "A", 0.90},
	{"A+", "A+", 19 / 27, 2, "A+", 0.92},
	{"AA-", "AA-", 20 / 27, 3, "S-", 0.94},
	{"AA", "AA", 21 / 27, 4, "S", 0.96},
	{"AA+", "AA+", 22 / 27, 5, "S+", 0.97},
	{"AAA-", "AAA-", 23 / 27, 6, "SS-", 0.98},
	{"AAA", "AAA", 24 / 27, 7, "SS", 0.99},
	{"AAA+", "AAA+", 25 / 27, 8, "SS+", (99 + 1 / 3) / 100},
	{"MAX", "MAX", 1, 9, "P", 1},
	{"NEXT", "NEXT", nil, 10, "NEXT"},
	{"MYBEST", "MYBEST", nil, nil, "MYBEST"},
	{"GOAL", "Custom %", nil, nil, "Custom %"},
}

-- O2Jam grade cutoffs (score rate) and names, low to high, for NEXT
local o2jamGrades = {
	{0.50, "D"}, {0.78, "C"}, {0.86, "B"}, {0.90, "A"}, {0.96, "S"}, {0.99, "SS"}, {1, "P"},
}
function getO2JamGradeCutoffs()
	return o2jamGrades
end

function getPacemakerTargets()
	return targets
end

local function find(value)
	for _, t in ipairs(targets) do
		if t[1] == value then
			return t
		end
	end
	return targets[#targets]
end

function getPacemakerSetting()
	local v = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).PacemakerTarget
	return find(v)[1]
end

-- the best EX rate (O2Jam: score / 100) at the current music rate on the
-- current chart, or nil without a score. Only scores of the mode being
-- played count: a BMS chart played in O2Jam mode (or an O2Jam chart in BMS
-- mode) has scores of both kinds on the same chart, and an EX rate is not an
-- O2Jam score.
function getBMSPBRateForCurrentChart()
	local best
	local rate = getCurRateValue()
	local o2jam = isO2JamPlay()
	for k, scores in pairs(getRateTable() or {}) do
		local r = tonumber((k:gsub("x", "")))
		if r and math.abs(r - rate) < 0.001 then
			for _, sc in ipairs(scores) do
				local v = isO2JamScore(sc) == o2jam and getBMSScoreRate(sc) or 0
				if v > 0 and (best == nil or v > best) then
					best = v
				end
			end
		end
	end
	return best
end

-- 7k: a rival as the pacemaker (the Rival row in Player Options, Theme page).
-- When one is picked and they have a score on the chart, the goal tracker and
-- the score graph pace against their best EX there instead of the Pacemaker
-- setting, which is still used on charts they have not played.

-- the player's rivals for the Rival row: the chat's list (sent by the site
-- when the game logs in), the Rivals window's (key 7) and the saved one
function getPacemakerRivalNames()
	local seen, out = {}, {}
	local function add(n)
		if n and n ~= "" and not seen[string.lower(n)] then
			seen[string.lower(n)] = true
			out[#out + 1] = n
		end
	end
	if BMSChat and BMSChat.rivals then
		for _, n in pairs(BMSChat.rivals) do
			add(n)
		end
	end
	if BMSRivals and BMSRivals.list then
		for _, r in ipairs(BMSRivals.list) do
			add(r.name)
		end
	end
	add(playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).PacemakerRival)
	table.sort(out, function(a, b)
		return string.lower(a) < string.lower(b)
	end)
	return out
end

-- the picked rival's best rate (0-1) on the current chart and their nick, from
-- the ranking site's board of the chart (Scripts/BMSRanking.lua: every
-- player's best play there, failed ones too; the site keeps 1.0x plays only).
-- nil when no rival is picked, they have no score on the chart, or the board
-- is not loaded yet: then it is asked for, and BMSBoardLoaded {chartkey}
-- comes when it is in (gameplay asks again then).
function getPacemakerRivalRate()
	local rival = string.lower(playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).PacemakerRival or "")
	if rival == "" or BMSRanking == nil or not BMSRanking.available() then
		return nil
	end
	local steps = GAMESTATE:GetCurrentSteps()
	local ck = steps and steps:GetChartKey()
	if not ck then
		return nil
	end
	local c = BMSRanking.cache[ck]
	if c == nil then
		BMSRanking.chart(ck)
		return nil
	end
	for _, row in ipairs(c.board.rows or {}) do
		if string.lower(row.name) == rival then
			if isO2JamPlay() then
				-- the site keeps O2Jam scores as percent * 1000
				return math.max(0, math.min(row.ex / 100000, 1)), row.name
			end
			local notes = c.board.notes or 0
			if notes <= 0 then
				return nil
			end
			return math.max(0, math.min(row.ex / (notes * 2), 1)), row.name
		end
	end
	return nil
end

-- the pacemaker rate (0-1), its ECFN label row (nil: drawn as text) and the
-- text for it. pbRate is the PB from getBMSPBRateForCurrentChart.
function getPacemakerRate(pbRate)
	-- a rival picked in the Rival row comes first (ported from ECFN)
	local rivalRate, rivalName = getPacemakerRivalRate()
	if rivalRate then
		return rivalRate, nil, "RIVAL " .. rivalName
	end
	local t = find(getPacemakerSetting())
	local goal = (playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).TargetGoal or 93) / 100
	local o2jam = isO2JamPlay()
	if o2jam and t[1] == "NEXT" then
		-- the next O2Jam grade above the PB, P past SS
		local pb = pbRate or 0
		for _, g in ipairs(o2jamGrades) do
			if pb < g[1] then
				return g[1], nil, "NEXT"
			end
		end
		return 1, nil, "NEXT"
	elseif o2jam and t[6] then
		return t[6], nil, t[5]
	elseif t[1] == "NEXT" then
		-- the next DJ level (ninths) above the PB, MAX past AAA
		local pb = pbRate or 0
		for i = 1, 8 do
			if pb < i / 9 then
				return i / 9, t[4], "NEXT"
			end
		end
		return 1, t[4], "NEXT"
	elseif t[1] == "MYBEST" then
		if pbRate then
			return pbRate, nil, "MYBEST"
		end
		return goal, nil, string.format("%g%%", goal * 100)
	elseif t[1] == "GOAL" then
		return goal, nil, string.format("%g%%", goal * 100)
	end
	return t[3], t[4], t[2]
end

-- notes an O2Jam score counts on the chart as it is played: every note and
-- every long note tail, plus the taps FLN / SLN turn into long notes (the
-- same rule as ApplyBMSLNMod in NoteDataUtil.cpp, which the chart's radar
-- values do not include). S-RANDOM / H-RANDOM move notes between lanes
-- before the LN mod, so with those it is close but not exact.
function getO2JamPlayNoteCount(steps)
	steps = steps or GAMESTATE:GetCurrentSteps()
	if not steps then
		return 0
	end
	local rv = steps:GetRadarValues()
	local n = (rv:GetValue("RadarCategory_Notes") or 0) + (rv:GetValue("RadarCategory_Holds") or 0)
	local po = GAMESTATE:GetPlayerState():GetPlayerOptions("ModsLevel_Current")
	local mod = po and po.LNModSetting and po:LNModSetting() or "BMSLNMod_Off"
	if mod ~= "BMSLNMod_FLN" and mod ~= "BMSLNMod_SLN" then
		return n
	end
	local nd = steps:GetNonEmptyNoteData()
	local rows = nd and nd[1]
	if not rows then
		return n
	end
	local fln = mod == "BMSLNMod_FLN"
	local gap = math.min(math.max(po:FLNGap(), 1), 192)
	local sln = math.min(math.max(po:SLNLength(), 1), 192)
	local minLen = fln and 3 or math.min(3, sln) -- ROWS_PER_BEAT / 16
	-- 1 tap, 2 long note head, 4 mine, -1 lift: these end a long note
	-- before them, fakes (5) do not
	local blocks = {[1] = true, [2] = true, [4] = true, [-1] = true}
	for col = 2, #nd do
		local c = nd[col]
		local nextRow
		for i = #rows, 1, -1 do
			local v = c[i]
			if v == 1 then
				local len
				if fln then
					len = nextRow and (nextRow - rows[i] - gap) or 48
				else
					len = sln
					if nextRow then
						len = math.min(len, nextRow - rows[i] - gap)
					end
				end
				if len >= minLen then
					n = n + 1
				end
			end
			if blocks[v] then
				nextRow = rows[i]
			end
		end
	end
	return n
end
