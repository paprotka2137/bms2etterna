-- 7k: the "Profile" window (key 2, its look is Scripts/ECFNWindow.lua).
-- BEST lists the best play of every 7k chart sorted by its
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
local rows = 14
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

local gathered = false
local t = W.frame(tab, "BMSProfile", function()
	-- new scores only come from playing, and that loads the screen again
	if not gathered then
		gathered = true
		gather()
	end
	loadSite()
	page = 0
end)
t.BMSProfileRefreshMessageCommand = function(self)
	if self.open then
		self:playcommand("Show")
	end
end
local function refresh()
	MESSAGEMAN:Broadcast("BMSProfileRefresh")
end

---------------------------------------------------------------------------
-- the header: the player on the title bar; the views on the left, which game
-- (BMS / O2JAM) and where the lists come from (SITE) on the right; under them
-- the lamps of the BEST plays as one bar, or in SKILLS the skillsets
---------------------------------------------------------------------------

t[#t + 1] = W.info(function()
	local name = PROFILEMAN:GetProfile(PLAYER_1):GetDisplayName()
	return siteLists and name .. "  (site)" or name
end)
t[#t + 1] = W.drop(0, {
	W.switch {
		x = W.LEFT, y = W.CONTROLS, items = {{"best", "BEST"}, {"recent", "RECENT"}, {"top", "TOP EX"}, {"skills", "SKILLS"}},
		get = function()
			return mode == "skill" and "skills" or mode
		end,
		set = function(m)
			mode = m
			page = 0
			refresh()
		end,
		-- skillsets are for BMS charts
		enabled = function(m)
			return m ~= "skills" or not isO2()
		end,
	},
	W.switch {
		x = 1080, y = W.CONTROLS, align = 1, px = 24, gap = 24, items = {{"bms", "BMS"}, {"o2jam", "O2JAM"}},
		get = function()
			return BMSProfileGame
		end,
		set = function(g)
			BMSProfileGame = g
			-- O2Jam charts have no skillsets
			if g == "o2jam" and (mode == "skills" or mode == "skill") then
				mode = "best"
			end
			page = 0
			refresh()
		end,
	},
	-- local scores by default, every computer's plays from the site when lit
	W.button {
		x = W.RIGHT, y = W.CONTROLS, w = 90, align = 1, label = "SITE",
		lit = function()
			return BMSProfileSite
		end,
		click = function()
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
		end,
	},
})

-- BEST / RECENT / TOP EX: how many charts have each lamp, on a bar
local LAMPS_Y, LAMPS_H = 262, 36
local function inSkills()
	return not isO2() and (mode == "skills" or mode == "skill")
end
-- [lamp] = {n = how many, x, w}, the best lamp first; one with few charts
-- stays wide enough for its number
local THIN = 34
local function lampParts()
	local best = currentGame().best or {}
	local counts = {0, 0, 0, 0, 0}
	for _, e in ipairs(best) do
		counts[e.lamp] = (counts[e.lamp] or 0) + 1
	end
	local room = W.RIGHT - W.LEFT
	local function isThin(l)
		return counts[l] / #best * room < THIN
	end
	-- what is left for the wide ones, and how many charts share it
	local left, sharing = room, 0
	for l = 1, 5 do
		if counts[l] > 0 and isThin(l) then
			left = left - THIN
		else
			sharing = sharing + counts[l]
		end
	end
	local parts, x = {}, W.LEFT
	for l = 1, 5 do
		local w = 0
		if counts[l] > 0 then
			w = isThin(l) and THIN or counts[l] / sharing * left
		end
		parts[l] = {n = counts[l], x = x, w = w}
		x = x + w
	end
	return parts
end
local lampBar = {
	ShowCommand = function(self)
		self:visible(not inSkills())
		if not inSkills() then
			self:playcommand("Lamps", {parts = lampParts()})
		end
	end,
}
for l = 1, 5 do
	lampBar[#lampBar + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):xy(W.LEFT, LAMPS_Y):zoomto(0, LAMPS_H):diffuse(rxSiteLampColor(l))
		end,
		LampsCommand = function(self, params)
			local part = params.parts[l]
			self.at, self.w = part.x, math.max(0, part.w - (part.n > 0 and 2 or 0))
			self:finishtweening():decelerate(0.2):x(self.at):zoomto(self.w, LAMPS_H)
		end,
		-- they grow from the left when the window opens
		HoldCommand = function(self)
			self:finishtweening():x(W.LEFT):zoomto(0, LAMPS_H)
		end,
		DropCommand = function(self, params)
			self:finishtweening():sleep((params and params.base or 0) + 0.04):decelerate(0.3):x(self.at):zoomto(self.w, LAMPS_H)
		end,
	}
	lampBar[#lampBar + 1] = LoadFont(rxFont.heavy) .. {
		InitCommand = function(self)
			self:halign(0):y(LAMPS_Y):zoom(rxZoom(rxFont.heavy, 19)):diffuse(W.ink)
		end,
		LampsCommand = function(self, params)
			local part = params.parts[l]
			local z = rxZoom(rxFont.heavy, 19)
			self:visible(part.n > 0):x(part.x + 10):settext(part.n .. "  " .. W.lampName(l))
			-- only the number when the name doesn't fit
			if self:GetWidth() * z > part.w - 18 then
				self:settext(tostring(part.n))
			end
			self:maxwidth(math.max(1, part.w - 14) / z)
		end,
	}
end
t[#t + 1] = W.drop(0.02, lampBar)

-- SKILLS: OVERVIEW and the skillsets, each lists its top plays
do
	local items = {{"overview", "OVERVIEW"}}
	for _, s in ipairs(BMSSkillsets or {}) do
		items[#items + 1] = {s.key, function()
			local r = inSkills() and skillData().r[s.key]
			local text = s.name:upper()
			if mode == "skill" and r and r.rating then
				text = text .. " " .. BMSStarText(r.rating, "%.1f")
			end
			return text, getBMSPatternColor and color(getBMSPatternColor(s.key)) or nil
		end}
	end
	t[#t + 1] = W.drop(0.02, {
		W.switch {
			x = W.LEFT, y = LAMPS_Y, px = 23, gap = 30, items = items, shown = inSkills,
			get = function()
				return mode == "skill" and skillKey or "overview"
			end,
			set = function(key)
				if key == "overview" then
					mode = "skills"
				else
					mode, skillKey = "skill", key
				end
				page = 0
				refresh()
			end,
		},
	})
end

---------------------------------------------------------------------------
-- the lists
---------------------------------------------------------------------------

local listY = 326
local function listShown()
	return mode ~= "skills"
end
t[#t + 1] = W.list {
	y = listY, rows = rows, entry = entry, shown = listShown,
	id = function()
		return table.concat({BMSProfileGame, mode, skillKey or "", page, tostring(siteLists ~= nil)}, " ")
	end,
	lamp = function(e)
		return rxSiteLampColor(e.lamp)
	end,
	click = function(e)
		if e.song then
			W.pickSong(e.song, e.steps)
		else
			ms.ok("This chart isn't on this computer")
		end
	end,
	cols = {
		{x = 76, align = 1, px = 18, w = 46, get = function(_, i)
			return tostring(page * rows + i), W.dim
		end},
		{x = 96, head = "LEVEL", w = 108, get = function(e)
			-- BMS: every table the chart is in, worked out once per row
			if not e.o2 and not e.tablesText then
				e.tablesText = rxTablesLabel and rxTablesLabel(e.ck, e.steps, e.song, nil, e.levelName) or e.levelName
			end
			return e.tablesText or e.levelName, W.lime
		end},
		-- invalid scores in red like Til Death, charts that aren't on this
		-- computer (site plays) in gray
		{x = 220, head = "TITLE", font = rxFont.bold, px = 23, w = 350, get = function(e)
			return e.title, not e.valid and W.red or not e.song and W.gray or W.pale
		end},
		-- the rating of the chart for its lamp, as on the site
		{
			x = 690, align = 1, px = 25, w = 104,
			head = function()
				return isO2() and "O2 LEVEL" or "RATING", W.gray
			end,
			get = function(e)
				local v = e.gr or lampGR(e)
				if e.o2 then
					return v and string.format("%.1f", v) or "", W.white
				end
				return v and BMSStarText(v, "%.2f") or "", W.white
			end,
		},
		{
			x = 850, align = 1, px = 25, w = 140,
			head = function()
				return isO2() and "SCORE" or "EX", W.gray
			end,
			get = function(e)
				if e.o2 then
					-- DMJam score with its O2Jam grade, in the grade's color
					local g = getO2JamGrade(e.rate * 100)
					return string.format("%s %.2f%%", g, e.rate * 100), getO2JamGradeColor(g)
				end
				return string.format("%.2f%%", e.rate * 100), W.white
			end,
		},
		W.lampCol(940, 130, function(e)
			return e.lamp
		end),
		{x = 1075, align = 1, head = "RATE", px = 17, get = function(e)
			return e.rateText, W.gray
		end},
		{x = W.RIGHT, align = 1, head = "DATE", px = 17, get = function(e)
			return e.date, W.gray
		end},
	},
}
t[#t + 1] = W.empty(listY + 60, function()
	if not listShown() or #current() > 0 then
		return ""
	elseif mode == "skill" then
		return "No clears on " .. skillName(skillKey) .. " charts yet"
	end
	return isO2() and "No O2Jam plays yet" or "No plays yet"
end)
t[#t + 1] = W.pager {
	tab = tab, rows = rows, shown = listShown,
	count = function()
		return #current()
	end,
	get = function()
		return page
	end,
	set = function(to)
		page = to
		refresh()
	end,
}
t[#t + 1] = W.hint(function()
	if isO2() and listShown() and #current() > 0 and mode == "best" then
		local sum = 0
		for _, e in ipairs(current()) do
			sum = sum + e.rate
		end
		return string.format("%.2f%% on average", sum / #current() * 100)
	end
	return ""
end)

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

-- the overall rating huge, then a bar per skillset in its color
local SK_Y, SK_GAP, SK_X, SK_W = 530, 88, 330, 610
-- the longest bar: the highest linear rating shown
local function skillMost()
	local most = 0
	for _, s in ipairs(BMSSkillsets or {}) do
		local v = skillData().r[s.key]
		most = math.max(most, v and v.lin or 0)
	end
	return most
end
local overall = {
	ShowCommand = function(self)
		self:visible(skillsShown())
	end,
}
overall[#overall + 1] = W.text {x = W.LEFT - 4, y = 380, px = 112, font = rxFont.black, get = function()
	local v = skillsShown() and skillData().r.overall
	return v and v.rating and BMSStarText(v.rating, "%.2f") or "-"
end}
overall[#overall + 1] = W.text {x = W.RIGHT, y = 366, px = 26, align = 1, get = function()
	local v = skillsShown() and skillData().r.overall
	return string.format("%d charts", v and v.charts or 0)
end}
overall[#overall + 1] = W.text {x = W.RIGHT, y = 396, px = 16, align = 1, text = "OVERALL RATING", color = W.gray}
overall[#overall + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):xy(W.edge(), 456):zoomto(W.END - W.edge(), 2):diffuse(W.white)
	end,
}
t[#t + 1] = W.drop(0.03, overall)

for i, s in ipairs(BMSSkillsets or {}) do
	local y = SK_Y + (i - 1) * SK_GAP
	local c = color(getBMSPatternColor and getBMSPatternColor(s.key) or "#ededed")
	t[#t + 1] = W.drop(0.05 + i * 0.03, {
		ShowCommand = function(self)
			self:visible(skillsShown())
		end,
		-- a click lists the skillset's top plays
		UIElements.QuadButton(1, 1) .. {
			InitCommand = function(self)
				self:halign(0):xy(W.edge(), y):zoomto(W.END - W.edge(), SK_GAP):diffusealpha(0)
			end,
			MouseOverCommand = function(self)
				self:diffusealpha(0.1)
			end,
			MouseOutCommand = function(self)
				self:diffusealpha(0)
			end,
			MouseDownCommand = function(self, params)
				if params.event == "DeviceButton_left mouse button" and skillsShown() then
					mode, skillKey, page = "skill", s.key, 0
					refresh()
				end
			end,
		},
		W.text {x = W.LEFT, y = y, px = 32, w = 260, text = s.name:upper()},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):xy(SK_X, y):zoomto(SK_W, 34):diffuse(rxColor("white", 0.07))
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):xy(SK_X, y):zoomto(0, 34):diffuse(c)
			end,
			ShowCommand = function(self)
				self.w = 0
				if skillsShown() then
					local v, most = skillData().r[s.key], skillMost()
					self.w = v and v.lin and most > 0 and math.max(0, SK_W * v.lin / most) or 0
				end
				self:finishtweening():zoomto(0, 34):decelerate(0.35):zoomto(self.w, 34)
			end,
			DropCommand = function(self, params)
				self:finishtweening():zoomto(0, 34):sleep((params and params.base or 0) + 0.1):decelerate(0.35):zoomto(self.w or 0, 34)
			end,
		},
		W.text {x = W.RIGHT, y = y - 6, px = 38, align = 1, get = function()
			local v = skillsShown() and skillData().r[s.key]
			return v and v.rating and BMSStarText(v.rating, "%.2f") or "-"
		end},
		W.text {x = W.RIGHT, y = y + 24, px = 15, align = 1, get = function()
			local v = skillsShown() and skillData().r[s.key]
			local n = v and v.charts or 0
			return n == 1 and "1 chart" or n .. " charts", W.gray
		end},
	})
end
t[#t + 1] = W.drop(0.2, {
	LoadFont(rxFont.semibold) .. {
		InitCommand = function(self)
			local z = rxZoom(rxFont.semibold, 18)
			self:halign(0):valign(0):xy(W.LEFT, 876):zoom(z):wrapwidthpixels((W.RIGHT - W.LEFT) / z):diffuse(W.gray)
		end,
		ShowCommand = function(self)
			self:visible(skillsShown())
			if not skillsShown() then
				return
			end
			local u = skillData().unknown
			self:settext("Every clear counts for its chart's main skillset, and the second one when it is close, at the chart's best lamp."
				.. " Click a skillset to see its top plays."
				.. (u > 0 and string.format(" %d rated clear%s on charts not on this computer have no skillset.", u, u == 1 and "" or "s") or ""))
		end,
	},
})

return t
