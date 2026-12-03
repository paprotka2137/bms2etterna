-- The player's rating per skillset (delay, chordstream, chordjack,
-- technical), for the Profile window's SKILLS view. The same as the site's
-- profile ("Skillsets" in public/app.js skillsetRatings):
--   * a chart's skillsets are its main pattern labels from the clear calc
--     (getBMSMainSkillsets in BMSClearCalc.lua: the top one, and the second
--     when it has half the top one's share or more), so a chart counts for
--     one or two skillsets;
--   * each skillset's rating is BMSAggregateRating (the Etterna-style rating
--     on the linear scale, shown in ★) of the Good enough ratings of the
--     clears on its charts, each chart at its best lamp.
-- The labels come from the site's public/calcskills.json when it is on this
-- computer and made by this calc version (tools/calcskills.py, the exact
-- site numbers), else from the game's calc (once per chart per game start).

BMSSkillsets = {
	{key = "delay", name = "Delay"},
	{key = "chordstream", name = "Chordstream"},
	{key = "chordjack", name = "Chordjack"},
	{key = "technical", name = "Technical"},
}

local SK_FILE = "/leaderboard/site/public/calcskills.json"
-- the copy the Recommend window downloads from the ranking site (a plain
-- install has no site folder)
local SK_CACHE = "/Save/BMSCache/calcskills.json"

local function parseFile(str)
	local out = {}
	-- made by another calc version: the game's own calc labels the charts
	if BMSCalcFileCurrent and not BMSCalcFileCurrent(str) then
		return out
	end
	for k, v in (str or ""):gmatch('"([^"]+)":"([%a,]*)"') do
		out[k] = v
	end
	return out
end

local function readPath(path)
	local str
	local f = RageFileUtil.CreateRageFile()
	if f:Open(path, 1) then
		str = f:Read()
		f:Close()
	end
	f:destroy()
	return str
end

-- chart key -> "delay" / "delay,technical", read once per game start: the
-- site's folder first, else the downloaded copy
local function loadFile()
	if BMSSkillsetFile then
		return BMSSkillsetFile
	end
	local out = parseFile(readPath(SK_FILE))
	if not next(out) then
		out = parseFile(readPath(SK_CACHE))
	end
	BMSSkillsetFile = out
	return out
end

-- a calcskills.json downloaded from the ranking site (the Recommend window):
-- used when the site's own folder gave none. Returns whether it was taken.
function BMSSkillsetFileSet(str)
	local cur = loadFile()
	if next(cur) and readPath(SK_FILE) then
		return false
	end
	local out = parseFile(str)
	if not next(out) then
		return false
	end
	BMSSkillsetFile = out
	-- charts looked up before (some by the game's calc) are looked up again
	BMSSkillsetChart = {}
	return true
end

-- the game calc's skillsets of a chart from Save/BMSCache/gamecalc.txt
-- (Scripts/BMSCalcCache.lua), nil when not worked out (yet)
local function cachedSkills(ck)
	local g = BMSGameCalcGet and BMSGameCalcGet(ck)
	if g and g[3] and g[3] ~= "" then
		return g[3]
	end
	return nil
end

-- the main skillsets of a chart from calcskills.json, the game's calc cache
-- or an earlier lookup only, never running the calc: quick enough for every
-- chart of the tables (the Recommend window). nil when unknown.
function BMSChartSkillsetsKnown(ck)
	local c = BMSSkillsetChart[ck]
	if c then
		return c
	end
	local v = loadFile()[ck] or cachedSkills(ck)
	if not v then
		return nil
	end
	local list = {}
	for k in v:gmatch("[^,]+") do
		list[#list + 1] = k
	end
	BMSSkillsetChart[ck] = #list > 0 and list or false
	return BMSSkillsetChart[ck] or nil
end

-- chart key -> {"delay", "technical"} (false: the calc has no skillset for it),
-- kept for the whole game
BMSSkillsetChart = BMSSkillsetChart or {}

-- the main skillsets of a chart (a list of keys), nil when unknown
function BMSChartSkillsets(ck, steps)
	local c = BMSSkillsetChart[ck]
	if c ~= nil then
		return c or nil
	end
	local list = {}
	local v = loadFile()[ck] or cachedSkills(ck)
	if v then
		for k in v:gmatch("[^,]+") do
			list[#list + 1] = k
		end
	else
		steps = steps or SONGMAN:GetStepsByChartKey(ck)
		if steps and getBMSMainSkillsets then
			local ok, sk = pcall(getBMSMainSkillsets, steps, 1)
			if ok and type(sk) == "table" then
				for _, s in ipairs(sk) do
					list[#list + 1] = s.key
				end
			end
		end
	end
	BMSSkillsetChart[ck] = #list > 0 and list or false
	return BMSSkillsetChart[ck] or nil
end

-- entries: {ck, steps (optional), gr (the clear's Good enough rating, ★)},
-- one per chart at its best lamp. Returns
--   {overall = {rating, lin, n}, [key] = {rating, lin, n (clears above it), charts}}
-- (rating nil for a skillset with no rated clears) and how many rated clears
-- had no skillset.
function BMSSkillsetRatings(entries)
	local vals, all, unknown = {}, {}, 0
	for _, s in ipairs(BMSSkillsets) do
		vals[s.key] = {}
	end
	for _, e in ipairs(entries or {}) do
		if e.gr then
			all[#all + 1] = e.gr
			local sk = BMSChartSkillsets(e.ck, e.steps)
			if sk then
				for _, k in ipairs(sk) do
					if vals[k] then
						local l = vals[k]
						l[#l + 1] = e.gr
					end
				end
			else
				unknown = unknown + 1
			end
		end
	end
	local out = {}
	local function agg(list)
		local r = {charts = #list}
		if #list > 0 and BMSAggregateRating then
			r.rating, r.lin, r.n = BMSAggregateRating(list)
		end
		return r
	end
	out.overall = agg(all)
	for k, l in pairs(vals) do
		out[k] = agg(l)
	end
	return out, unknown
end
