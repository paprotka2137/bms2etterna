-- 7k: the "Profile" window (key 2) in the Dan window's look (Scripts/
-- ECFNWindow.lua). BEST lists the best play of every 7k chart sorted by its
-- Good enough rating (like the site's profile; O2Jam charts by level and
-- lamp), RECENT the latest plays, TOP EX the best EX rates, SKILLS the
-- rating per skillset (clicking a skillset, or one of the skillset buttons
-- under the name, lists its top plays like Etterna's per-skillset top
-- scores). Clicking a row
-- moves the wheel to its song. The lists are worked out from this computer's
-- scores; the SITE button (when logged in to the ranking site) switches to the
-- site's lists instead (every computer's plays).
-- BMS / O2JAM switches between BMS charts (EX%, LR2 lamps) and O2Jam charts
-- (.ojn: DMJam score in percent with its grade, O2Jam lamps).
local W = ECFNWindow
local tab = 4
local listY = W.top + 80
local rows = 17

-- bms1.6: as many rows as fit above the window's bottom edge (the page
-- buttons sit under the rows, the 1-8 tabs under the window)
rows = math.max(8, math.min(rows, math.floor((W.bottom() - listY - 24) / W.rowH)))
local mode = "best"
-- mode "skill": the BEST plays on charts of this skillset (picked in SKILLS)
local skillKey = nil
-- kept in a global so the choice stays when the screen is reloaded
BMSProfileGame = BMSProfileGame or "bms"
-- local scores by default, the site's lists only when SITE is switched on
BMSProfileSite = BMSProfileSite or false
local page = 0
local lists = {bms = {}, o2jam = {}}

local function isO2()
	return BMSProfileGame == "o2jam"
end

-- best 1.0x play of an O2Jam chart: best lamp, highest DMJam score (failed
-- plays count for the score once the chart is cleared, like BMS)
local function bestO2Jam(ck)
	local lamp, bestScore, bestValue
	local rates = SCOREMAN:GetScoresByKey(ck)
	if not rates then
		return nil
	end
	for _, hsl in pairs(rates) do
		for _, s in ipairs(hsl:GetScores()) do
			if s:GetMusicRate() > 0.999 then
				local l = getBMSLampFromScore(s)
				if l < 6 and (lamp == nil or l < lamp) then
					lamp = l
				end
				local v = getO2JamScore(s)
				if bestValue == nil or v > bestValue then
					bestValue, bestScore = v, s
				end
			end
		end
	end
	if lamp == nil then
		return nil
	end
	return lamp, bestScore, bestValue
end

-- Good enough rating of a chart: its clear calc Easy and Hard values on the
-- insane ★ scale, the numbers the site shows. They come from the site's
-- calcrating.json when it is on this computer (the exact site numbers), else
-- from the game's clear calc.
local GR_FILE = "/leaderboard/site/public/calcrating.json"
local function loadGR()
	if BMSGoodRatingFile then
		return BMSGoodRatingFile
	end
	local out = {}
	local f = RageFileUtil.CreateRageFile()
	if f:Open(GR_FILE, 1) then
		local str = f:Read() or ""
		f:Close()
		-- made by another calc version: the game's own calc rates the charts
		if BMSCalcFileCurrent and not BMSCalcFileCurrent(str) then
			str = ""
		end
		for k, e, h in str:gmatch('"([^"]+)":%[(-?[%d%.]+),(-?[%d%.]+)%]') do
			out[k] = {tonumber(e), tonumber(h)}
		end
	end
	f:destroy()
	-- kept in a global: read once per game start
	BMSGoodRatingFile = out
	return out
end

local grCalc = {}
local function chartGR(ck, steps)
	local v = loadGR()[ck]
	if v then
		return v
	end
	if grCalc[ck] ~= nil then
		return grCalc[ck] or nil
	end
	grCalc[ck] = false
	steps = steps or SONGMAN:GetStepsByChartKey(ck)
	if steps and getBMSClearDifficulty then
		-- the calc on the insane scale, whatever scale the wheel shows
		local was = BMSClearScale
		BMSClearScale = "insane"
		local ok, e, _, h = pcall(getBMSClearDifficulty, steps, 1)
		BMSClearScale = was
		if ok and e and h then
			grCalc[ck] = {e, h}
		end
	end
	return grCalc[ck] or nil
end

-- the rating a lamp is worth: Easy value for EASY and CLEAR, Hard value for
-- HARD, EX HARD and FC, nil when failed or the chart has no rating
-- O2Jam: the O2Jam calc's level of the chart at 1.0x (like the site's O2
-- rating), for any clear; worked out once per chart
local o2Calc = {}
local function lampGR(e)
	if e.o2 then
		if not e.lamp or e.lamp < 1 or e.lamp > 5 or not e.steps or not getO2JamCalcLevel then
			return nil
		end
		if o2Calc[e.ck] == nil then
			o2Calc[e.ck] = getO2JamCalcLevel(e.steps, 1) or false
		end
		return o2Calc[e.ck] or nil
	end
	if e.other or not e.lamp or e.lamp < 1 or e.lamp > 5 then
		return nil
	end
	local g = chartGR(e.ck, e.steps)
	return g and (e.lamp <= 3 and g[2] or g[1]) or nil
end

local function sortLists(best, top)
	for _, e in ipairs(best) do
		e.gr = lampGR(e)
	end
	table.sort(best, function(a, b)
		-- highest rating first, charts without one after (like the site)
		local ga, gb = a.gr or -99, b.gr or -99
		if ga ~= gb then return ga > gb end
		if a.level ~= b.level then return a.level > b.level end
		if a.lamp ~= b.lamp then return a.lamp < b.lamp end
		return a.rate > b.rate
	end)
	table.sort(top, function(a, b)
		return a.rate > b.rate
	end)
end

-- every play (7K, 9K, 10K, DP), latest first. The Good enough rating and the
-- skillsets are for 7K charts: the others (e.other) have none and sit after
-- the rated ones in BEST
local function gather()
	local all = {}
	SCOREMAN:SortRecentScoresForGame()
	local n = 1
	local hs = SCOREMAN:GetRecentScoreForGame(n)
	while hs do
		local ck = hs:GetChartKey()
		local steps = SONGMAN:GetStepsByChartKey(ck)
		if steps and isBMSStepsType(steps:GetStepsType()) then
			local other = steps:GetStepsType() ~= "StepsType_Kb7_Single"
			local song = SONGMAN:GetSongByChartKey(ck)
			-- the play's rules (a BMS chart can be played in O2Jam mode)
			local o2 = isO2JamScore(hs)
			local level, levelName
			if isO2JamSteps(steps) then
				level = steps:GetMeter()
				levelName = "Lv" .. level
			else
				level, levelName = getBMSLevel(song, steps)
				-- a chart in no table (not an SPxx pack): "?", not its meter
				-- (9K, 10K and DP charts show their own level)
				if level == -2 and not other then
					levelName = "?"
				end
			end
			all[#all + 1] = {
				score = hs, ck = ck, song = song, steps = steps, level = level, levelName = levelName,
				o2 = o2, other = other, rate = o2 and getO2JamScore(hs) / 100 or getBMSScoreRate(hs),
				lamp = getBMSLampFromScore(hs),
			}
			local e = all[#all]
			e.title = song and song:GetDisplayMainTitle() or ""
			e.rateText = getRateString(notShit.round(hs:GetMusicRate(), 3))
			e.date = hs:GetDate():sub(1, 10)
			e.valid = hs:GetEtternaValid()
		end
		n = n + 1
		hs = SCOREMAN:GetRecentScoreForGame(n)
	end

	for _, g in ipairs({"bms", "o2jam"}) do
		local o2 = g == "o2jam"
		-- failed plays are left out
		local shown = {}
		for _, e in ipairs(all) do
			if e.o2 == o2 and e.lamp < 6 then
				shown[#shown + 1] = e
			end
		end

		-- best per chart: lamp from 1.0x plays, the best EX rate (DMJam score) among them
		local best, top = {}, {}
		local seen = {}
		for _, e in ipairs(all) do
			if e.o2 == o2 and not seen[e.ck] then
				seen[e.ck] = true
				local lamp, bestScore, value
				if o2 then
					lamp, bestScore, value = bestO2Jam(e.ck)
				else
					lamp, bestScore = getBestBMSLamp(e.ck)
					-- the best EX counts failed plays too, like BMS
					bestScore = lamp and lamp < 6 and getBestBMSExScore(e.ck) or bestScore
				end
				if lamp and lamp < 6 then
					best[#best + 1] = {
						score = bestScore, ck = e.ck, song = e.song, steps = e.steps, level = e.level,
						levelName = e.levelName, o2 = o2, other = e.other, lamp = lamp,
						rate = o2 and value / 100 or getBMSScoreRate(bestScore),
						title = e.title, rateText = getRateString(notShit.round(bestScore:GetMusicRate(), 3)),
						date = bestScore:GetDate():sub(1, 10), valid = bestScore:GetEtternaValid(),
					}
				end
			end
		end
		for _, e in ipairs(best) do
			top[#top + 1] = e
		end
		sortLists(best, top)
		lists[g] = {best = best, recent = shown, top = top}
	end
end

---------------------------------------------------------------------------
-- the same lists from the ranking site (POST /api/game/myscores)
---------------------------------------------------------------------------

local siteLists -- {bms = {best, recent, top}, o2jam = {...}} once the site answered
local sitePending = false
local siteTime
-- how hard a level is on the insane scale, to sort the tables together
-- (the site's SL_AS_INSANE / ST_AS_INSANE / OJ_AS_INSANE)
local SL = {[0] = 0, 1.5, 3.5, 5, 6.75, 9.25, 11, 12, 14, 16, 17.2, 18, 19}
local ST = {[0] = 19.5, 21, 22, 22.75, 23.5, 24, 24.5, 25.25, 25.75, 26.5, 27.25, 27.75, 28.5}
local OJ = {[0] = 23, 24, 25, 26, 27, 28, 29, 30, 31}
local prefix = {insane = "★", satellite = "sl", stella = "st", overjoy = "★★", o2jam = "Lv"}

-- songs by their full title, to find a site chart whose key isn't on this
-- computer (played on another computer, or converted again since then)
local titleIndex
local function songsTitled(title)
	if not titleIndex then
		titleIndex = {}
		for _, s in ipairs(SONGMAN:GetAllSongs()) do
			for _, t in ipairs({s:GetDisplayFullTitle(), s:GetTranslitFullTitle()}) do
				local l = titleIndex[t] or {}
				titleIndex[t] = l
				if l[#l] ~= s then
					l[#l + 1] = s
				end
			end
		end
	end
	return titleIndex[title] or {}
end

-- the song and 7k chart of a site row: by chart key, else the same title
-- (the same pack first) with the same difficulty
local function siteSong(ck, title, pack, diff)
	local steps = SONGMAN:GetStepsByChartKey(ck)
	local song = steps and SONGMAN:GetSongByChartKey(ck)
	if song then
		return song, steps
	end
	if not title or title == "" then
		return nil
	end
	local pick
	for _, s in ipairs(songsTitled(title)) do
		if not pick or (s:GetGroupName() == pack and pick:GetGroupName() ~= pack) then
			pick = s
		end
	end
	if not pick then
		return nil
	end
	local charts = pick:GetStepsByStepsType("StepsType_Kb7_Single") or {}
	local chart = charts[1]
	for _, st in ipairs(charts) do
		if st:GetDifficulty() == "Difficulty_" .. (diff or "") then
			chart = st
		end
	end
	return pick, chart
end

local function siteEntry(f)
	local ck, tbl, lv = f[2], f[8] or "", tonumber(f[9])
	local notes = math.max(tonumber(f[6]) or 0, 1)
	local o2 = tbl == "o2jam"
	local hard = lv or -1
	if tbl == "satellite" then
		hard = (SL[lv or -1] or (lv or 0) * 1.6) + 0.01
	elseif tbl == "stella" then
		hard = (ST[lv or -1] or 19.5 + (lv or 0) * 0.75) + 0.02
	elseif tbl == "overjoy" then
		hard = (OJ[lv or -1] or 23 + (lv or 0)) + 0.03
	end
	local song, steps = siteSong(ck, f[10], f[12], f[11])
	local ex = tonumber(f[5]) or 0
	return {
		ck = ck, song = song, steps = steps, o2 = o2,
		level = hard,
		levelName = lv and ((prefix[tbl] or "★") .. lv) or "?",
		title = song and song:GetDisplayMainTitle() or (f[10] or "?"),
		lamp = math.max(1, math.min(6, tonumber(f[4]) or 6)),
		playLamp = math.max(1, math.min(6, tonumber(f[3]) or 6)),
		-- O2Jam: the site keeps the DMJam score in thousandths of a percent
		rate = o2 and ex / 100000 or ex / (notes * 2),
		rateText = "1.0x", -- the site keeps 1.0x plays only
		date = (f[7] or ""):sub(1, 10),
		valid = true,
	}
end

local function loadSite()
	if not BMSProfileSite or not (BMSRanking and BMSRanking.loggedIn and BMSRanking.loggedIn()) then
		siteLists = nil
		return
	end
	if sitePending or (siteTime and GetTimeSinceStart() - siteTime < 20) then
		return
	end
	sitePending = true
	DLMAN:BMSRequest("POST", "/api/game/myscores", {}, function(status, body)
		sitePending = false
		siteTime = GetTimeSinceStart()
		local rows = {}
		for l in ((body or ""):gsub("\r", "")):gmatch("[^\n]+") do
			local f = {}
			for v in (l .. "\t"):gmatch("([^\t]*)\t") do
				f[#f + 1] = v
			end
			rows[#rows + 1] = f
		end
		if status ~= 200 or not rows[1] or rows[1][1] ~= "OK" then
			return -- keep the local lists
		end
		local out = {}
		for _, g in ipairs({"bms", "o2jam"}) do
			out[g] = {best = {}, recent = {}, top = {}}
		end
		for i = 2, #rows do
			local f = rows[i]
			-- failed plays are left out
			if f[1] == "B" then
				local e = siteEntry(f)
				local l = out[e.o2 and "o2jam" or "bms"]
				-- the best EX play can be a failed one, the chart only needs a clear
				if e.lamp < 6 then
					l.best[#l.best + 1] = e
					l.top[#l.top + 1] = e
				end
			elseif f[1] == "R" then
				local e = siteEntry(f)
				local l = out[e.o2 and "o2jam" or "bms"]
				e.lamp = e.playLamp -- a single play shows its own lamp
				if e.lamp < 6 then
					l.recent[#l.recent + 1] = e
				end
			end
		end
		for _, l in pairs(out) do
			sortLists(l.best, l.top)
		end
		if not BMSProfileSite then
			return -- switched back to local while the site answered
		end
		siteLists = out
		MESSAGEMAN:Broadcast("BMSProfileRefresh")
	end)
end

local function currentGame()
	return (siteLists or lists)[BMSProfileGame] or {}
end

-- the BEST plays whose chart has skillset key (BMSChartSkillsets), worked
-- out once per list and skillset
local skillList
local function skillPlays(key)
	local best = currentGame().best or {}
	if not skillList or skillList.list ~= best or skillList.key ~= key then
		local out = {}
		for _, e in ipairs(best) do
			local sk = not e.o2 and not e.other and BMSChartSkillsets and BMSChartSkillsets(e.ck, e.steps)
			for _, k in ipairs(sk or {}) do
				if k == key then
					out[#out + 1] = e
					break
				end
			end
		end
		skillList = {list = best, key = key, out = out}
	end
	return skillList.out
end

local function skillName(key)
	for _, s in ipairs(BMSSkillsets or {}) do
		if s.key == key then
			return s.name
		end
	end
	return key or ""
end

-- the SKILLS ratings (worked out further down)
local skillData

local function current()
	if mode == "skills" then
		return {}
	elseif mode == "skill" then
		return skillPlays(skillKey)
	end
	return currentGame()[mode] or {}
end

local function entry(i)
	return current()[page * rows + i]
end

local function pages()
	return math.max(1, math.ceil(#current() / rows))
end

local t = W.frame(tab, "BMSProfile", function()
	gather()
	loadSite()
	page = 0
end)

-- the header, in three rows:
--   1. the player's name (and the picked skillset's rating) on the left,
--      which game (BMS / O2JAM) and where the lists come from (SITE) on the right
--   2. the views: BEST, RECENT, TOP EX, SKILLS
--   3. BEST / RECENT / TOP EX: the lamp counts; SKILLS: OVERVIEW (the rating
--      per skillset) and a tab per skillset listing its top plays (its BEST
--      clears by rating, like Etterna's per-skillset top scores)
local hY1, hY2, hY3 = W.top + 10, W.top + 30, W.top + 50

local function refresh()
	MESSAGEMAN:Broadcast("BMSProfileRefresh")
end

-- row 1: name
t[#t + 1] = W.text(8, hY1, 0.42, 0) .. {
	ShowCommand = function(self)
		local profile = PROFILEMAN:GetProfile(PLAYER_1)
		local sk = ""
		if mode == "skill" then
			local v = not isO2() and skillData().r[skillKey]
			sk = "  ·  " .. skillName(skillKey) .. (v and v.rating and string.format("  ★%.2f", v.rating) or "")
		end
		self:settext(profile:GetDisplayName() .. (siteLists and "  (site)" or "") .. sk)
		self:maxwidth((W.width - 8 - 176) / 0.42)
	end,
}

-- row 1, right: BMS / O2JAM, then SITE (local scores by default)
local games = {{"bms", "BMS"}, {"o2jam", "O2JAM"}}
for k, g in ipairs(games) do
	t[#t + 1] = W.button(g[2], W.width - 8 - 50 - 10 - (3 - k) * 54 + 27, hY1, 50, function()
		BMSProfileGame = g[1]
		-- O2Jam charts have no skillsets
		if g[1] == "o2jam" and (mode == "skills" or mode == "skill") then
			mode = "best"
		end
		page = 0
		refresh()
	end, nil, function()
		return BMSProfileGame == g[1]
	end)
end
t[#t + 1] = W.button("SITE", W.width - 8 - 25, hY1, 50, function()
	if BMSProfileSite then
		BMSProfileSite = false
		siteLists = nil
	elseif BMSRanking and BMSRanking.loggedIn and BMSRanking.loggedIn() then
		BMSProfileSite = true
		siteTime = nil
		loadSite()
	else
		ms.ok("Log in to the ranking site to see your site profile")
		return
	end
	page = 0
	refresh()
	-- the footer RATING follows the switch
	if BMSSiteRating and BMSSiteRating.refresh then
		BMSSiteRating.refresh()
	end
end, nil, function()
	return BMSProfileSite
end)

-- row 2: the views, across the window
do
	local views = {{"best", "BEST"}, {"recent", "RECENT"}, {"top", "TOP EX"}, {"skills", "SKILLS"}}
	local gap = 4
	local bw = math.floor((W.width - 16 - gap * (#views - 1)) / #views)
	for k, v in ipairs(views) do
		t[#t + 1] = W.button(v[2], 8 + (k - 1) * (bw + gap) + bw / 2, hY2, bw, function()
			mode = v[1]
			page = 0
			refresh()
		end, function()
			-- skillsets are for BMS charts
			return v[1] ~= "skills" or not isO2()
		end, function()
			return mode == v[1] or (v[1] == "skills" and mode == "skill")
		end)
	end
end

-- row 3 (BEST / RECENT / TOP EX): the lamp counts of the BEST plays
t[#t + 1] = W.text(10, hY3, 0.34, 0) .. {
	ShowCommand = function(self)
		local counts = {0, 0, 0, 0, 0}
		local best = currentGame().best or {}
		for _, e in ipairs(best) do
			counts[e.lamp] = (counts[e.lamp] or 0) + 1
		end
		if isO2() then
			local sum = 0
			for _, e in ipairs(best) do
				sum = sum + e.rate
			end
			self:settextf("%d charts   FC %d   HARD %d   avg %.2f%%", #best, counts[1], counts[3],
				#best > 0 and sum / #best * 100 or 0)
		else
			self:settextf("%d charts   FC %d   EXH %d   HARD %d   CLEAR %d   EASY %d", #best,
				counts[1], counts[2], counts[3], counts[4], counts[5])
		end
		self:diffuse(W.gray):maxwidth((W.width - 20) / 0.34)
		-- the skillset tabs take this row in SKILLS
		self:visible(isO2() or (mode ~= "skills" and mode ~= "skill"))
	end,
}

-- row 3 (SKILLS): OVERVIEW and a tab per skillset
local function skillButtonsShown()
	return not isO2() and (mode == "skills" or mode == "skill")
end
do
	local tabs = {{key = nil, name = "Overview"}}
	for _, s in ipairs(BMSSkillsets or {}) do
		tabs[#tabs + 1] = s
	end
	local short = {delay = "DELAY", chordstream = "CHSTREAM", chordjack = "CHJACK", technical = "TECH"}
	local gap = 4
	local bw = math.floor((W.width - 16 - gap * (#tabs - 1)) / #tabs)
	for k, s in ipairs(tabs) do
		local label = bw >= 84 and s.name:upper() or short[s.key] or s.name:upper()
		t[#t + 1] = Def.ActorFrame {
			ShowCommand = function(self)
				self:visible(skillButtonsShown())
			end,
			W.button(label, 8 + (k - 1) * (bw + gap) + bw / 2, hY3, bw, function()
				if not skillButtonsShown() then
					return
				end
				if s.key then
					mode, skillKey = "skill", s.key
				else
					mode = "skills"
				end
				page = 0
				refresh()
			end, nil, function()
				if s.key then
					return mode == "skill" and skillKey == s.key
				end
				return mode == "skills"
			end),
		}
	end
end

-- a line between the header and the list
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:xy(W.x + 8, hY3 + 12):halign(0):zoomto(W.width - 16, 1):diffuse(W.gray):diffusealpha(0.25)
	end,
}
t.BMSProfileRefreshMessageCommand = function(self)
	if self.open then
		self:playcommand("Show")
	end
end

-- column names
local col = {num = 18, lv = 24, title = 90, gr = W.width - 206, rateX = W.width - 186, ex = W.width - 128, lamp = W.width - 72, date = W.width - 10}
local function head(x, align, label, o2label)
	t[#t + 1] = W.text(x, listY - 14, 0.3, align, function(self)
		self:settext(label):diffuse(W.gray)
	end) .. {
		ShowCommand = function(self)
			self:visible(mode ~= "skills")
			self:settext(o2label and isO2() and o2label or label)
		end,
	}
end
head(col.lv, 0, "LV")
head(col.title, 0, "TITLE")
t[#t + 1] = W.text(col.gr, listY - 14, 0.3, 1, function(self)
	self:diffuse(W.gray)
end) .. {
	ShowCommand = function(self)
		self:visible(mode ~= "skills")
		self:settext(isO2() and "O2 LV" or "RATING")
	end,
}
head(col.rateX, 0.5, "RATE")
head(col.ex, 1, "EX%", "SCORE")
head(col.lamp, 1, "LAMP")
head(col.date, 1, "DATE")

for i = 1, rows do
	local y = listY + (i - 1) * W.rowH
	t[#t + 1] = Def.ActorFrame {
		ShowCommand = function(self)
			self:visible(entry(i) ~= nil)
		end,
		W.rowBand(i, y, nil, function(i)
			local e = entry(i)
			if e and e.song then
				W.pickSong(e.song, e.steps)
			elseif e then
				ms.ok("This chart isn't on this computer")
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
				-- BMS: every table the chart is in, worked out once per row
				if e and not e.o2 and not e.tablesText then
					e.tablesText = rxTablesLabel and rxTablesLabel(e.ck, e.steps, e.song, nil, e.levelName) or e.levelName
				end
				self:settext(e and (e.tablesText or e.levelName) or ""):diffuse(rxColor("assist"))
			end,
		},
		W.text(col.title, y, 0.32, 0, function(self)
			self:maxwidth((col.gr - 40 - col.title) / 0.32)
		end) .. {
			ShowCommand = function(self)
				local e = entry(i)
				self:settext(e and e.title or "")
				-- invalid scores in red like Til Death, charts that aren't on
				-- this computer (site plays) in gray
				self:diffuse(e and not e.valid and W.red or e and not e.song and W.gray or W.white)
			end,
		},
		-- the Good enough rating of the lamp (BEST), as on the site
		W.text(col.gr, y, 0.3, 1) .. {
			ShowCommand = function(self)
				local e = entry(i)
				local v = e and (e.gr or lampGR(e))
				if e and e.o2 then
					self:settext(v and string.format("Lv%.1f", v) or ""):diffuse(color("#ff9f40"))
				else
					self:settext(v and BMSStarText(v, "%.2f") or ""):diffuse(rxColor("accent"))
				end
			end,
		},
		W.text(col.rateX, y, 0.3, 0.5) .. {
			ShowCommand = function(self)
				local e = entry(i)
				self:settext(e and e.rateText or "")
			end,
		},
		W.text(col.ex, y, 0.32, 1) .. {
			ShowCommand = function(self)
				local e = entry(i)
				if e and e.o2 then
					-- DMJam score with its O2Jam grade, in the grade's color
					local v = e.rate * 100
					local g = getO2JamGrade(v)
					self:settext(string.format("%s  %.2f%%", g, v)):diffuse(getO2JamGradeColor(g))
				else
					self:settext(e and string.format("%.2f%%", e.rate * 100) or ""):diffuse(W.white)
				end
			end,
		},
		-- right-aligned and capped so long lamps never reach the date
		W.text(col.lamp, y, 0.3, 1, function(self)
			self:maxwidth(50 / 0.3)
		end) .. {
			ShowCommand = function(self)
				local e = entry(i)
				if e then
					self:settext(getBMSLampInfo(e.lamp, 1)):diffuse(getBMSLampInfo(e.lamp, 2))
				end
			end,
		},
		W.text(col.date, y, 0.28, 1) .. {
			ShowCommand = function(self)
				local e = entry(i)
				self:settext(e and e.date or ""):diffuse(W.gray)
			end,
		},
	}
end

---------------------------------------------------------------------------
-- SKILLS: the player's rating per skillset (Scripts/BMSSkillsetRating.lua
-- in _fallback, the same as the site's profile): every BEST clear counts for
-- its chart's main skillset(s) from the clear calc, each skillset rated
-- Etterna style like the overall rating
---------------------------------------------------------------------------
local skills
skillData = function()
	local best = currentGame().best or {}
	if not skills or skills.list ~= best then
		local entries = {}
		for _, e in ipairs(best) do
			if not e.o2 and not e.other then
				entries[#entries + 1] = {ck = e.ck, steps = e.steps, gr = e.gr or lampGR(e)}
			end
		end
		local r, u = {}, 0
		if BMSSkillsetRatings then
			local ok, a, b = pcall(BMSSkillsetRatings, entries)
			if ok and a then
				r, u = a, b or 0
			end
		end
		skills = {list = best, r = r, unknown = u}
	end
	return skills
end
local function skillsShown()
	return mode == "skills" and not isO2()
end

local skY = listY + 2
local skGap = 24
local skBar = {x = 112, w = math.max(60, W.width - 112 - 196)}
local skRows = {{key = "overall", name = "Overall", color = "#ffd080"}}
for _, s in ipairs(BMSSkillsets or {}) do
	skRows[#skRows + 1] = {key = s.key, name = s.name, color = getBMSPatternColor and getBMSPatternColor(s.key) or "#ededed"}
end
-- the longest bar: the highest linear rating shown
local function skMax(d)
	local m = 0
	for _, row in ipairs(skRows) do
		local v = d.r[row.key]
		if v and v.lin and v.lin > m then
			m = v.lin
		end
	end
	return m
end
t[#t + 1] = W.text(skBar.x, skY - 14, 0.3, 0, function(self)
	self:diffuse(W.gray)
end) .. {
	ShowCommand = function(self)
		self:visible(skillsShown()):settext("RATING PER SKILLSET")
	end,
}
for i, row in ipairs(skRows) do
	local y = skY + (i - 1) * skGap + (i > 1 and 6 or 0)
	t[#t + 1] = Def.ActorFrame {
		ShowCommand = function(self)
			self:visible(skillsShown())
		end,
		-- a skillset row lists its BEST plays (not Overall: that is BEST)
		row.key ~= "overall" and W.rowBand(i, y, nil, function()
			if not skillsShown() then
				return
			end
			mode, skillKey, page = "skill", row.key, 0
			MESSAGEMAN:Broadcast("BMSProfileRefresh")
		end) or Def.Actor {},
		W.text(16, y, 0.38, 0, function(self)
			self:settext(row.name):diffuse(color(row.color)):maxwidth((skBar.x - 24) / 0.38)
		end),
		Def.Quad {
			InitCommand = function(self)
				self:xy(W.x + skBar.x, y):halign(0):zoomto(skBar.w, 10):diffuse(W.white):diffusealpha(0.06)
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:xy(W.x + skBar.x, y):halign(0):zoomto(0, 10):diffuse(color(row.color))
			end,
			ShowCommand = function(self)
				if not skillsShown() then
					return
				end
				local d = skillData()
				local v, m = d.r[row.key], skMax(d)
				local w = v and v.lin and m > 0 and skBar.w * v.lin / m or 0
				self:zoomto(math.max(0, w), 10):diffusealpha(0.75)
			end,
		},
		W.text(W.width - 128, y, 0.36, 1) .. {
			ShowCommand = function(self)
				if not skillsShown() then
					return
				end
				local v = skillData().r[row.key]
				self:settext(v and v.rating and BMSStarText(v.rating, "%.2f") or "-"):diffuse(rxColor("accent"))
			end,
		},
		W.text(W.width - 70, y, 0.3, 1) .. {
			ShowCommand = function(self)
				if not skillsShown() then
					return
				end
				local v = skillData().r[row.key]
				self:settext(v and v.lin and string.format("%.2f lin", v.lin) or ""):diffuse(W.gray)
			end,
		},
		W.text(W.width - 10, y, 0.3, 1) .. {
			ShowCommand = function(self)
				if not skillsShown() then
					return
				end
				local v = skillData().r[row.key]
				local n = v and v.charts or 0
				self:settext(n == 1 and "1 chart" or n .. " charts"):diffuse(W.gray)
			end,
		},
	}
end
t[#t + 1] = W.text(16, skY + #skRows * skGap + 16, 0.28, 0, function(self)
	self:valign(0):wrapwidthpixels((W.width - 32) / 0.28)
end) .. {
	ShowCommand = function(self)
		self:visible(mode == "skills")
		if isO2() then
			self:settext("Skillset ratings are for BMS charts (O2Jam charts have no clear calc rating).")
		else
			local u = skillsShown() and skillData().unknown or 0
			self:settext("Every BEST clear counts for its chart's main skillset (and the second one when it is close)"
				.. " from the clear calc. Each skillset's rating is worked out like the overall one, Etterna style"
				.. " from those clears at their best lamp, on the linear scale and shown in ★. Click a skillset (or its tab above) to see its top plays."
				.. (u > 0 and string.format(" %d rated clear%s on charts not on this computer have no skillset.", u, u == 1 and "" or "s") or ""))
		end
		self:diffuse(W.gray)
	end,
}

-- pages
local pageY = listY + rows * W.rowH + 8
t[#t + 1] = W.button("PREV", 34, pageY, 56, function()
	page = (page - 1) % pages()
	MESSAGEMAN:Broadcast("BMSProfileRefresh")
end)
t[#t + 1] = W.button("NEXT", W.width - 34, pageY, 56, function()
	page = (page + 1) % pages()
	MESSAGEMAN:Broadcast("BMSProfileRefresh")
end)
t[#t + 1] = W.text(W.width / 2, pageY, 0.3, 0.5) .. {
	ShowCommand = function(self)
		local n = #current()
		if mode == "skills" then
			self:settext("")
		elseif n == 0 then
			self:settext(mode == "skill" and (isO2() and "Skillsets are for BMS charts" or "No clears on " .. skillName(skillKey) .. " charts yet")
				or isO2() and "No O2Jam plays yet" or "No plays yet"):diffuse(W.gray)
		else
			self:settextf("%d-%d of %d", page * rows + 1, math.min(n, (page + 1) * rows), n):diffuse(W.gray)
		end
	end,
}

return t
