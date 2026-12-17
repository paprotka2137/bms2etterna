-- 7k: the "Recommend" window (key 6) in the Dan window's look (Scripts/
-- ECFNWindow.lua), the game's side of the site's "Next clears": charts of
-- the tables whose Good enough rating would raise the player's rating,
-- closest to it first. HARD lists charts to hard clear (HARD or better):
-- EASY and CLEAR lamps and also charts never played or only failed. CLEAR
-- lists charts to clear (EASY or CLEAR) that are not cleared yet. The chips
-- pick the tables the rating counts, like on the site. Every chart of the
-- tables counts, also ones not on this computer (gray, a click does
-- nothing). The chart list and the ratings are the site's tablecharts.json
-- and calcrating.json: read from leaderboard/site/public when the site's
-- folder is on this computer, else from the copy in Save/BMSCache, and
-- downloaded from the ranking site once per game start (kept in
-- Save/BMSCache for the next start), so a plain install works too. Logged in to the ranking
-- site, the lamps of every computer's plays count too. Clicking a row moves
-- the wheel to its song. Only SHOWN charts of each list are shown (3 pages):
-- the closest ones first, and REFRESH draws another set from all of them,
-- still mostly the close ones (a weighted pick, see sample()).
-- The skillset chips (Scripts/BMSSkillsetRating.lua in _fallback, the
-- Profile window's SKILLS) narrow the lists to one skillset's charts: then
-- the rating and the gains are that skillset's rating (the clears of its
-- charts in the picked tables), so the list raises that skillset. WEAKEST
-- picks the skillset with the lowest rating. On ALL the SHOWN charts are
-- split evenly between the skillsets (balanced()). The SKILL column shows each
-- chart's main skillset(s) from calcskills.json, else from the game calc's
-- cache (Scripts/BMSCalcCache.lua in _fallback: charts the site's files
-- don't cover are worked out in the background after the game starts, so
-- this window never runs the calc; while it runs the bottom line says so).
local W = ECFNWindow
local tab = 12
local listY = W.top + 80
local rows = 16

-- bms1.6: as many rows as fit above the window's bottom edge (the page
-- buttons sit under the rows, the 1-8 tabs under the window)
rows = math.max(8, math.min(rows, math.floor((W.bottom() - listY - 24) / W.rowH)))
local page = 0
-- kept in globals so the choices stay when the screen is reloaded
BMSRecommendMode = BMSRecommendMode or "hard"
BMSRecommendTables = BMSRecommendTables or {insane = true, satellite = true, stella = true, overjoy = true}
local TABLES = {{"insane", "INSANE"}, {"satellite", "SATELLITE"}, {"stella", "STELLA"}, {"overjoy", "OVERJOY"}}
local prefix = {insane = "★", satellite = "sl", stella = "st", overjoy = "★★"}
-- every table of tablecharts.json, so the LV column can list them all (the
-- chips above still pick which ones the rating counts)
local ALL_TABLES = {"insane", "satellite", "stella", "overjoy", "delayjoy", "delay", "dystopia", "ude", "gachimijoy"}
local lists = {clear = {}, hard = {}}
-- how many charts a list shows: three pages of the window
local SHOWN = rows * 3
-- 0: the closest SHOWN charts; REFRESH counts it up for another pick (kept
-- in a global so the pick stays when the screen is reloaded)
BMSRecommendSeed = BMSRecommendSeed or 0
local nowRating
local counts = {clear = 0, hard = 0}
local sample

-- the skillset the lists are narrowed to: "all", "weak" (the lowest rated)
-- or a skillset key (kept in a global like the table chips)
BMSRecommendSkill = BMSRecommendSkill or "all"
local SKILLS = BMSSkillsets or {
	{key = "delay", name = "Delay"},
	{key = "chordstream", name = "Chordstream"},
	{key = "chordjack", name = "Chordjack"},
	{key = "technical", name = "Technical"},
}
local SKILL_SHORT = {delay = "DELAY", chordstream = "CSTREAM", chordjack = "CJACK", technical = "TECH"}
local function skillColor(key)
	return color(getBMSPatternColor and getBMSPatternColor(key) or "#ededed")
end
-- the rating of each skillset in the picked tables (nil: no clears), the
-- overall one, the weakest skillset and the skillset the lists show now
local skillRating = {}
local overallRating
local weakKey
local shownSkill
-- whether any chart of the tables has a skillset (calcskills.json read)
local skillsKnown = false

-- a chart's main skillsets: from calcskills.json, else from the game calc's
-- cache (Scripts/BMSCalcCache.lua), never running the calc here
local function skillsOf(ck)
	return BMSChartSkillsetsKnown and BMSChartSkillsetsKnown(ck) or nil
end
local function hasSkill(sk, key)
	for _, k in ipairs(sk or {}) do
		if k == key then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Good enough rating of a chart: {Easy, Hard} on the insane ★ scale, from
-- the site's calcrating.json (shared with the Profile window), else the
-- game's clear calc
---------------------------------------------------------------------------
local SITE_DIR = "/leaderboard/site/public/"
local CACHE_DIR = "/Save/BMSCache/"

local function readFile(path)
	local str
	local f = RageFileUtil.CreateRageFile()
	if f:Open(path, 1) then
		str = f:Read()
		f:Close()
	end
	f:destroy()
	if str and str ~= "" then
		return str
	end
	return nil
end

local function writeFile(path, str)
	local f = RageFileUtil.CreateRageFile()
	if f:Open(path, 2) then
		f:Write(str)
		f:Close()
	end
	f:destroy()
end

-- the site's folder first (the newest numbers on the computer that runs the
-- site), else the downloaded copy
local function readData(name)
	return readFile(SITE_DIR .. name) or readFile(CACHE_DIR .. name)
end

local function parseGR(str)
	local out = {}
	-- made by another calc version: the game's own calc rates the charts
	if BMSCalcFileCurrent and not BMSCalcFileCurrent(str) then
		return out
	end
	for k, e, h in (str or ""):gmatch('"([^"]+)":%[(-?[%d%.]+),(-?[%d%.]+)%]') do
		out[k] = {tonumber(e), tonumber(h)}
	end
	return out
end

-- BMSGoodRatingFile is shared with the Profile window, which reads only the
-- site's folder: an empty one is filled from the copy or the download
local grTried = false
local function loadGR()
	if BMSGoodRatingFile and next(BMSGoodRatingFile) then
		return BMSGoodRatingFile
	end
	if not grTried then
		grTried = true
		BMSGoodRatingFile = parseGR(readData("calcrating.json"))
	end
	return BMSGoodRatingFile or {}
end

-- a chart the site's file has no (current) rating for: the game calc's
-- numbers from Save/BMSCache/gamecalc.txt (Scripts/BMSCalcCache.lua, worked
-- out in the background after the game starts), never the calc itself, so
-- the window opens without lag
local function chartGR(ck)
	local v = loadGR()[ck]
	if v then
		return v
	end
	local g = BMSGameCalcGet and BMSGameCalcGet(ck)
	if g and g[1] and g[2] then
		return {g[1], g[2]}
	end
	return nil
end

---------------------------------------------------------------------------
-- every chart of the tables: {ck, song (name), lv = {{t, l}, ...}}, read
-- once per game start from the site's tablecharts.json
---------------------------------------------------------------------------
local function unescape(s)
	return (s:gsub('\\(["\\/])', "%1"))
end
local function parseTC(str)
	local byKey, order = {}, {}
	if str then
		-- where each table's part starts: {"insane":{"1":[["key","song"],...],...},"satellite":{...}}
		local starts = {}
		for _, t in ipairs(ALL_TABLES) do
			local a, b = str:find('"' .. t .. '":{', 1, true)
			if b then
				starts[#starts + 1] = {t = t, from = b}
			end
		end
		table.sort(starts, function(x, y)
			return x.from < y.from
		end)
		for i, s in ipairs(starts) do
			local part = str:sub(s.from, starts[i + 1] and starts[i + 1].from or #str)
			for l, body in part:gmatch('"([^"]+)":%[(.-)"%]%]') do
				local lv = tonumber(l)
				for ck, song in (body .. '"]'):gmatch('%["([^"]+)","(.-)"%]') do
					local c = byKey[ck]
					if not c then
						c = {ck = ck, song = unescape(song), lv = {}}
						byKey[ck] = c
						order[#order + 1] = c
					end
					c.lv[#c.lv + 1] = {t = s.t, l = lv}
				end
			end
		end
	end
	return order
end
local tcTried = false
local function loadTableCharts()
	if BMSTableCharts and #BMSTableCharts > 0 then
		return BMSTableCharts
	end
	if not tcTried then
		tcTried = true
		BMSTableCharts = parseTC(readData("tablecharts.json"))
	end
	return BMSTableCharts or {}
end

local function inTables(c)
	for _, x in ipairs(c.lv) do
		if BMSRecommendTables[x.t] then
			return x
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- the player's best lamp of every chart (1 FC .. 5 EASY, 6 failed)
---------------------------------------------------------------------------
local localLamps = {}
local siteLamps
local sitePending = false
local siteTime

local function gatherLocal()
	localLamps = {}
	SCOREMAN:SortRecentScoresForGame()
	local n = 1
	local hs = SCOREMAN:GetRecentScoreForGame(n)
	local seen = {}
	while hs do
		local ck = hs:GetChartKey()
		if not seen[ck] then
			seen[ck] = true
			local lamp = getBestBMSLamp(ck)
			localLamps[ck] = lamp or 6
		end
		n = n + 1
		hs = SCOREMAN:GetRecentScoreForGame(n)
	end
end

local function lampOf(ck)
	local a, b = localLamps[ck], siteLamps and siteLamps[ck]
	if a and b then
		return math.min(a, b)
	end
	return a or b
end

-- the rating of a list of clear ratings (★): Etterna style, the same as the
-- site's (BMSAggregateRating in Scripts/BMSClearCalc.lua); nil with none
local function topRating(vals)
	if #vals == 0 or not BMSAggregateRating then
		return nil
	end
	return (BMSAggregateRating(vals))
end

-- SHOWN charts of a sorted list (closest first): with seed 0 the first ones,
-- else a weighted pick from the whole list without repeats (a chart's
-- weight 1 / (1 + place / SHOWN), so close charts still come up more often),
-- shown in the list's order. A small random of its own (Park-Miller), so the
-- same seed picks the same charts when the list is built again.
local function sampleN(list, n, seed)
	if #list <= n then
		return list
	end
	if seed < 2 then
		local out = {}
		for i = 1, n do out[i] = list[i] end
		return out
	end
	local x = (seed * 7919 + 12345) % 2147483646 + 1
	local function rnd()
		x = (x * 16807) % 2147483647
		return x / 2147483647
	end
	for _ = 1, 4 do rnd() end
	local keyed = {}
	for i = 1, #list do
		local w = 1 / (1 + (i - 1) / n)
		keyed[i] = {i = i, k = math.log(rnd()) / w}
	end
	table.sort(keyed, function(a, b) return a.k > b.k end)
	local pick = {}
	for i = 1, n do pick[i] = keyed[i].i end
	table.sort(pick)
	local out = {}
	for i, p in ipairs(pick) do out[i] = list[p] end
	return out
end
sample = function(list, seed)
	return sampleN(list, SHOWN, seed)
end

-- the ALL lists: the same number of charts from each skillset (SHOWN / 4, each
-- chart counted for its main skillset), each skillset's share picked like
-- sample(); a skillset with too few charts leaves its places to the closest
-- (or a pick) of the rest. Kept in the list's order. The same as the site's
-- balancedList() (leaderboard/site/public/app.js).
local function balanced(list, seed)
	if #list <= SHOWN then
		return list
	end
	local quota = math.floor(SHOWN / #SKILLS)
	local taken, n = {}, 0
	for j, s in ipairs(SKILLS) do
		local bucket = {}
		for _, e in ipairs(list) do
			if e.sk and e.sk[1] == s.key then bucket[#bucket + 1] = e end
		end
		for _, e in ipairs(sampleN(bucket, quota, seed < 2 and seed or seed + 1000 * j)) do
			if not taken[e] then taken[e] = true; n = n + 1 end
		end
	end
	if n < SHOWN then
		local rest = {}
		for _, e in ipairs(list) do
			if not taken[e] then rest[#rest + 1] = e end
		end
		for _, e in ipairs(sampleN(rest, SHOWN - n, seed)) do
			taken[e] = true
		end
	end
	local out = {}
	for _, e in ipairs(list) do
		if taken[e] then out[#out + 1] = e end
	end
	return out
end

-- the site's nextClears: charts whose rating would raise the player's one
local function build()
	local charts = loadTableCharts()
	local bestAll, vals = {}, {}
	local skillVals = {}
	for _, s in ipairs(SKILLS) do
		skillVals[s.key] = {}
	end
	for _, c in ipairs(charts) do
		local l = lampOf(c.ck)
		if l and l >= 1 and l <= 5 and inTables(c) then
			local g = chartGR(c.ck)
			if g then
				local x = l <= 3 and g[2] or g[1]
				bestAll[c.ck] = x
				vals[#vals + 1] = x
				for _, k in ipairs(skillsOf(c.ck) or {}) do
					if skillVals[k] then
						local sv = skillVals[k]
						sv[#sv + 1] = x
					end
				end
			end
		end
	end
	overallRating = topRating(vals)
	-- each skillset's rating; the weakest is the lowest one, a skillset with
	-- no clears at all counting as the lowest (only once some have clears)
	skillRating, weakKey = {}, nil
	local anyRated, weakV = false, math.huge
	for _, s in ipairs(SKILLS) do
		skillRating[s.key] = topRating(skillVals[s.key])
		anyRated = anyRated or skillRating[s.key] ~= nil
	end
	if anyRated then
		for _, s in ipairs(SKILLS) do
			local v = skillRating[s.key] or -math.huge
			if v < weakV then
				weakKey, weakV = s.key, v
			end
		end
	end
	shownSkill = nil
	if BMSRecommendSkill == "weak" then
		shownSkill = weakKey
	elseif BMSRecommendSkill ~= "all" then
		shownSkill = BMSRecommendSkill
	end
	-- narrowed to a skillset: only its charts count, for the rating too
	local best = bestAll
	if shownSkill then
		best, vals = {}, skillVals[shownSkill] or {}
		for k, x in pairs(bestAll) do
			if hasSkill(skillsOf(k), shownSkill) then
				best[k] = x
			end
		end
	end
	local now = topRating(vals)
	nowRating = now
	-- a clear under the rating does not move it, and the clears under it never
	-- count: they are left out of the sums, which keeps the gains quick
	local floor = now or -math.huge
	local above = {}
	for k, x in pairs(best) do
		if x >= floor then above[k] = x end
	end
	-- the rating with the chart at value v
	local function gain(ck, v)
		if best[ck] and best[ck] >= v then
			return nil
		end
		local copy = {v}
		for k, x in pairs(above) do
			if k ~= ck then copy[#copy + 1] = x end
		end
		return topRating(copy) - (now or 0)
	end
	local out = {clear = {}, hard = {}}
	skillsKnown = false
	for _, c in ipairs(charts) do
		local x = inTables(c)
		local sk = x and skillsOf(c.ck)
		skillsKnown = skillsKnown or sk ~= nil
		if shownSkill and not hasSkill(sk, shownSkill) then
			x = nil
		end
		local g = x and chartGR(c.ck)
		if g then
			local l = lampOf(c.ck)
			local targets = {}
			if l == nil or l == 6 then
				targets[#targets + 1] = {"clear", g[1]}
			end
			if l == nil or l >= 4 then
				targets[#targets + 1] = {"hard", g[2]}
			end
			for _, tg in ipairs(targets) do
				local v = tg[2]
				if v > floor and not (now and v > now + 3) then
					local up = gain(c.ck, v)
					if up and up > 0.0005 then
						local list = out[tg[1]]
						list[#list + 1] = {
							ck = c.ck, v = v, gain = up, lamp = l, title = c.song, lv = c.lv, sk = sk,
							levelName = (prefix[x.t] or "★") .. (x.l or "?"),
						}
					end
				end
			end
		end
	end
	for _, list in pairs(out) do
		table.sort(list, function(a, b)
			local da = now and math.abs(a.v - now) or a.v
			local db = now and math.abs(b.v - now) or b.v
			if math.abs(da - db) > 1e-9 then
				return da < db
			end
			return a.gain > b.gain
		end)
	end
	counts = {clear = #out.clear, hard = #out.hard}
	for m, list in pairs(out) do
		out[m] = (shownSkill and sample or balanced)(list, BMSRecommendSeed * 2 + (m == "hard" and 1 or 0))
	end
	lists = out
end

-- the best lamps of every computer's plays from the ranking site (the
-- Profile window's POST /api/game/myscores, "B" rows: best lamp in field 4)
local function loadSite()
	if not (BMSRanking and BMSRanking.loggedIn and BMSRanking.loggedIn()) then
		siteLamps = nil
		return
	end
	if sitePending or (siteTime and GetTimeSinceStart() - siteTime < 20) then
		return
	end
	sitePending = true
	DLMAN:BMSRequest("POST", "/api/game/myscores", {}, function(status, body)
		sitePending = false
		siteTime = GetTimeSinceStart()
		local out, ok = {}, false
		for l in ((body or ""):gsub("\r", "")):gmatch("[^\n]+") do
			local f = {}
			for v in (l .. "\t"):gmatch("([^\t]*)\t") do
				f[#f + 1] = v
			end
			if f[1] == "OK" then
				ok = true
			elseif f[1] == "B" and f[2] then
				local lamp = math.max(1, math.min(6, tonumber(f[4]) or 6))
				out[f[2]] = math.min(out[f[2]] or 6, lamp)
			end
		end
		if status ~= 200 or not ok then
			return
		end
		siteLamps = out
		build()
		MESSAGEMAN:Broadcast("BMSRecommendRefresh")
	end)
end

-- the site's chart list and ratings, once per game start: kept in
-- Save/BMSCache and used right away (the site's own folder still wins)
local function fetchData()
	if BMSRecommendFetched then
		return
	end
	BMSRecommendFetched = true
	local function get(name, apply)
		DLMAN:BMSRequest("GET", "/" .. name, {}, function(status, body)
			if status ~= 200 or not body or body:sub(1, 1) ~= "{" then
				return
			end
			writeFile(CACHE_DIR .. name, body)
			if readFile(SITE_DIR .. name) then
				return
			end
			if apply(body) then
				build()
				MESSAGEMAN:Broadcast("BMSRecommendRefresh")
			end
		end)
	end
	get("tablecharts.json", function(body)
		local tc = parseTC(body)
		if #tc == 0 then
			return false
		end
		BMSTableCharts = tc
		return true
	end)
	-- the charts' skillsets (the SKILL column and the skillset chips)
	get("calcskills.json", function(body)
		return BMSSkillsetFileSet ~= nil and BMSSkillsetFileSet(body)
	end)
	get("calcrating.json", function(body)
		local gr = parseGR(body)
		if not next(gr) then
			return false
		end
		BMSGoodRatingFile = gr
		return true
	end)
end

local function current()
	return lists[BMSRecommendMode] or {}
end
local function entry(i)
	return current()[page * rows + i]
end
local function pages()
	return math.max(1, math.ceil(#current() / rows))
end
local function refresh()
	MESSAGEMAN:Broadcast("BMSRecommendRefresh")
end

local t = W.frame(tab, "BMSRecommend", function()
	gatherLocal()
	build()
	loadSite()
	fetchData()
	page = 0
end)
t.BMSRecommendRefreshMessageCommand = function(self)
	if self.open then
		self:playcommand("Show")
	end
end
-- the game calc's cache got its last charts: the lists take them in
t.BMSGameCalcDoneMessageCommand = function(self)
	if self.open then
		build()
		self:playcommand("Show")
	end
end

-- header: the rating now, HARD / CLEAR on the right
t[#t + 1] = W.text(8, W.top + 12, 0.42, 0) .. {
	ShowCommand = function(self)
		local function fmt(v)
			return v and BMSStarText(v, "%.2f") or "–"
		end
		if shownSkill then
			self:settext((SKILL_SHORT[shownSkill] or shownSkill) .. " RATING " .. fmt(nowRating) ..
				"  (overall " .. fmt(overallRating) .. ")" .. (siteLamps and "  (site)" or ""))
		else
			self:settext("RATING " .. fmt(nowRating) .. (siteLamps and "  (site)" or ""))
		end
		self:maxwidth((W.width - 130) / 0.42)
	end,
}
local modes = {{"hard", "HARD"}, {"clear", "CLEAR"}}
for k, m in ipairs(modes) do
	t[#t + 1] = W.button(m[2], W.width - 8 - (3 - k) * 54 + 27, W.top + 12, 50, function()
		BMSRecommendMode = m[1]
		page = 0
		refresh()
	end, nil, function()
		return BMSRecommendMode == m[1]
	end)
end
-- the tables the rating counts
for k, tb in ipairs(TABLES) do
	t[#t + 1] = W.button(tb[2], 8 + (k - 1) * 70 + 33, W.top + 32, 66, function()
		BMSRecommendTables[tb[1]] = not BMSRecommendTables[tb[1]]
		build()
		page = 0
		refresh()
	end, nil, function()
		return BMSRecommendTables[tb[1]]
	end)
end

-- another pick of SHOWN charts (both lists)
t[#t + 1] = W.button("REFRESH", W.width - 8 - 35, W.top + 32, 70, function()
	BMSRecommendSeed = BMSRecommendSeed + 1
	build()
	page = 0
	refresh()
end, function()
	return (counts[BMSRecommendMode] or 0) > SHOWN
end)

-- the skillset chips: ALL, WEAKEST and one per skillset with its rating
local chipY = W.top + 52
local chips = {{"all", 36}, {"weak", 92}}
do
	local left = W.width - 16 - 36 - 92 - #SKILLS * 4
	for _, s in ipairs(SKILLS) do
		chips[#chips + 1] = {s.key, math.floor(left / #SKILLS)}
	end
end
local chipX = 8
for _, ch in ipairs(chips) do
	local key, w = ch[1], ch[2]
	local x = chipX + w / 2
	chipX = chipX + w + 4
	t[#t + 1] = W.button("", x, chipY, w, function()
		BMSRecommendSkill = key
		build()
		page = 0
		refresh()
	end, nil, function()
		return BMSRecommendSkill == key
	end)
	t[#t + 1] = W.text(x, chipY, 0.3, 0.5, function(self)
		self:maxwidth((w - 6) / 0.3)
	end) .. {
		ShowCommand = function(self)
			if key == "all" then
				self:settext("ALL"):diffuse(W.white)
			elseif key == "weak" then
				self:settext("WEAKEST" .. (weakKey and (": " .. (SKILL_SHORT[weakKey] or weakKey)) or ""))
				self:diffuse(weakKey and W.white or W.gray)
			else
				local r = skillRating[key]
				self:settext((SKILL_SHORT[key] or key) .. " " .. (r and BMSStarText(r, "%.1f") or "–"))
				self:diffuse(skillColor(key))
			end
		end,
	}
end

-- column names
local col = {num = 18, lv = 24, title = 96, sk = W.width - 222, v = W.width - 112, now = W.width - 62, gain = W.width - 10}
local function head(x, align, label)
	t[#t + 1] = W.text(x, listY - 14, 0.3, align, function(self)
		self:settext(label):diffuse(W.gray)
	end)
end
head(col.lv, 0, "LV")
head(col.title, 0, "TITLE")
head(col.sk, 0, "SKILL")
head(col.v, 1, "RATING")
head(col.now, 0.5, "NOW")
head(col.gain, 1, "GAIN")

for i = 1, rows do
	local y = listY + (i - 1) * W.rowH
	t[#t + 1] = Def.ActorFrame {
		ShowCommand = function(self)
			self:visible(entry(i) ~= nil)
		end,
		W.rowBand(i, y, nil, function(i)
			local e = entry(i)
			local song = e and SONGMAN:GetSongByChartKey(e.ck)
			if song then
				W.pickSong(song)
			end
		end),
		W.text(col.num, y, 0.3, 1) .. {
			ShowCommand = function(self)
				self:settext(entry(i) and (page * rows + i) or ""):diffuse(W.gray)
			end,
		},
		W.text(col.lv, y, 0.32, 0, function(self)
			self:maxwidth((col.title - col.lv - 4) / 0.32)
		end) .. {
			ShowCommand = function(self)
				local e = entry(i)
				-- every table the chart is in, worked out once per row
				if e and not e.tablesText then
					local steps = SONGMAN:GetStepsByChartKey(e.ck)
					local song = steps and SONGMAN:GetSongByChartKey(e.ck)
					e.tablesText = rxTablesLabel and rxTablesLabel(e.ck, steps, song, e.lv, e.levelName) or e.levelName
				end
				self:settext(e and e.tablesText or ""):diffuse(rxColor("assist"))
			end,
		},
		W.text(col.title, y, 0.32, 0, function(self)
			self:maxwidth((col.sk - 4 - col.title) / 0.32)
		end) .. {
			ShowCommand = function(self)
				local e = entry(i)
				local song = e and SONGMAN:GetSongByChartKey(e.ck)
				self:settext(e and (song and song:GetDisplayMainTitle() or e.title) or "")
				-- charts not on this computer in gray
				self:diffuse(song and W.white or W.gray)
			end,
		},
		-- the chart's main skillsets, each in its color (none: "?")
		W.text(col.sk, y, 0.26, 0, function(self)
			self:maxwidth(34 / 0.26)
		end) .. {
			ShowCommand = function(self)
				local e = entry(i)
				local k = e and e.sk and e.sk[1]
				if k then
					self:settext(SKILL_SHORT[k] or k):diffuse(skillColor(k))
				else
					self:settext(e and "?" or ""):diffuse(W.gray)
				end
			end,
		},
		W.text(col.sk + 36, y, 0.26, 0, function(self)
			self:maxwidth(34 / 0.26)
		end) .. {
			ShowCommand = function(self)
				local e = entry(i)
				local k = e and e.sk and e.sk[2]
				self:settext(k and (SKILL_SHORT[k] or k) or ""):diffuse(k and skillColor(k) or W.gray)
			end,
		},
		-- the Good enough rating of the lamp to get
		W.text(col.v, y, 0.3, 1) .. {
			ShowCommand = function(self)
				local e = entry(i)
				self:settext(e and BMSStarText(e.v, "%.2f") or ""):diffuse(rxColor("accent"))
			end,
		},
		W.text(col.now, y, 0.3, 0.5) .. {
			ShowCommand = function(self)
				local e = entry(i)
				if e and e.lamp then
					self:settext(getBMSLampInfo(e.lamp, 1)):diffuse(getBMSLampInfo(e.lamp, 2))
				else
					self:settext(e and "NO PLAY" or ""):diffuse(W.gray)
				end
			end,
		},
		W.text(col.gain, y, 0.3, 1) .. {
			ShowCommand = function(self)
				local e = entry(i)
				self:settext(e and string.format("+%.2f", e.gain) or ""):diffuse(W.green)
			end,
		},
	}
end

-- pages
local pageY = listY + rows * W.rowH + 8
t[#t + 1] = W.button("PREV", 34, pageY, 56, function()
	page = (page - 1) % pages()
	refresh()
end)
t[#t + 1] = W.button("NEXT", W.width - 34, pageY, 56, function()
	page = (page + 1) % pages()
	refresh()
end)
t[#t + 1] = W.text(W.width / 2, pageY, 0.3, 0.5) .. {
	ShowCommand = function(self)
		local n = #current()
		if #loadTableCharts() == 0 then
			self:settext(BMSRecommendFetched and "Getting the table chart list from the ranking site..." or "No table chart list"):diffuse(W.gray)
		elseif n == 0 and BMSRecommendSkill ~= "all" and not skillsKnown then
			self:settext(BMSRecommendFetched and "No chart skillsets yet (calcskills.json)" or "No chart skillsets"):diffuse(W.gray)
		elseif n == 0 then
			self:settext(shownSkill and "Nothing of this skillset in these tables would raise its rating"
				or "Nothing in these tables would raise the rating"):diffuse(W.gray)
		else
			local all = counts[BMSRecommendMode] or n
			self:settextf("%d-%d of %d%s", page * rows + 1, math.min(n, (page + 1) * rows), n,
				all > n and string.format(" (picked from %d)", all) or ""):diffuse(W.gray)
			self:maxwidth((W.width - 140) / 0.3)
		end
	end,
}
t[#t + 1] = W.text(W.width / 2, pageY + 16, 0.26, 0.5) .. {
	ShowCommand = function(self)
		local s = BMSRecommendMode == "hard"
			and "HARD or better: EASY / CLEAR lamps and charts not played or not cleared yet"
			or "EASY or CLEAR: charts not played or not cleared yet"
		if shownSkill then
			s = s .. "; " .. (SKILL_SHORT[shownSkill] or shownSkill) .. " charts only, gains to that skillset's rating"
		end
		local st = BMSGameCalcState
		if st and st.running then
			s = string.format("Working out new charts with the calc: %d / %d (the lists fill in when done)", st.done, st.total)
		end
		self:settext(s):diffuse(W.gray):maxwidth((W.width - 16) / 0.26)
	end,
}

return t
