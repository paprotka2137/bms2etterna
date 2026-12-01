-- The player's rating per skillset (stream, chordstream, jack, chordjack,
-- chords, delay, trill), for the Profile window's SKILLS view. The same as
-- the site's profile ("Skillsets" in public/app.js skillsetRatings):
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
	{key = "stream", name = "Stream"},
	{key = "chordstream", name = "Chordstream"},
	{key = "jack", name = "Jack"},
	{key = "chordjack", name = "Chordjack"},
	{key = "chord", name = "Chords"},
	{key = "delay", name = "Delay"},
	{key = "trill", name = "Trill"},
}

local SK_FILE = "/leaderboard/site/public/calcskills.json"

-- chart key -> "stream" / "stream,jack", read once per game start
local function loadFile()
	if BMSSkillsetFile then
		return BMSSkillsetFile
	end
	local out = {}
	local f = RageFileUtil.CreateRageFile()
	if f:Open(SK_FILE, 1) then
		local str = f:Read() or ""
		f:Close()
		-- made by another calc version: the game's own calc labels the charts
		if BMSCalcFileCurrent and not BMSCalcFileCurrent(str) then
			str = ""
		end
		for k, v in str:gmatch('"([^"]+)":"([%a,]*)"') do
			out[k] = v
		end
	end
	f:destroy()
	BMSSkillsetFile = out
	return out
end

-- chart key -> {"stream", "jack"} (false: the calc has no skillset for it),
-- kept for the whole game
BMSSkillsetChart = BMSSkillsetChart or {}

-- the main skillsets of a chart (a list of keys), nil when unknown
function BMSChartSkillsets(ck, steps)
	local c = BMSSkillsetChart[ck]
	if c ~= nil then
		return c or nil
	end
	local list = {}
	local v = loadFile()[ck]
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
