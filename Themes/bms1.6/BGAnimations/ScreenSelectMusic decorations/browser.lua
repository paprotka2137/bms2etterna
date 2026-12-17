-- bms1.6: the chart browser (user asked 2026-12-16), like the server browser
-- of the old shooters. It is the song select's only song list (the old wheel
-- is off screen, metrics.ini): every song in one table with its lamp, level,
-- notes, BPM, your best EX, BP and plays. A click on a column header sorts by
-- it (again: the other way), a click on a row picks that song, a second click
-- starts it. The mouse wheel scrolls the table, the arrow keys that moved the
-- wheel move through the table. The song's picture, the chart, your best and
-- the options are in a column on the right (mono.lua, rightcol.lua, the
-- underlay and stepsdisplay7k.lua follow the BMS16BrowserState message).
-- Tabs over the table: Folders, All charts, Tables, Favorites, Recent,
-- Rivals, Played.
local s = ecfnScale()
local OFFX = (SCREEN_WIDTH - 1920 * s) / 2
local WX, WY, WW, WH = 24, 92, 1322, 840 -- a gap above the profile bar (user asked 2026-12-16), the 1-8 tabs inside (tabstrip.lua)
local TABY = WY + 40          -- the filter tabs
local HY = WY + 74            -- column header top
local RY0, PITCH, ROWS = HY + 30, 26, 24
local FX, FW = WX + 12, WW - 24

local cols = {
	{key = "lamp", x = FX + 12, w = 24, label = ""},
	{key = "title", x = FX + 40, w = 440, label = "Title"},
	{key = "artist", x = FX + 490, w = 250, label = "Artist"},
	{key = "lv", x = FX + 750, w = 70, label = "Lv"},
	{key = "notes", x = FX + 830, w = 80, label = "Notes"},
	{key = "bpm", x = FX + 920, w = 90, label = "BPM"},
	{key = "best", x = FX + 1020, w = 140, label = "Best EX"},
	{key = "bp", x = FX + 1170, w = 50, label = "BP"},
	{key = "plays", x = FX + 1230, w = 60, label = "Plays"},
}

local open = false
local previewOn = false
-- the tabs over the table: Folders (the folders, a click opens one), All
-- charts, Favorites, Recent (your last plays, newest first), Rivals (the
-- charts where a rival is ahead of you, from the ranking site) and Played
local filters = {
	{key = "folders", label = "Folders"},
	{key = "all", label = "All charts"},
	{key = "tables", label = "Tables"},
	{key = "fav", label = "Favorites"},
	{key = "recent", label = "Recent"},
	{key = "rivals", label = "Rivals"},
	{key = "played", label = "Played"},
	-- opens the Recommend window (recommend7k.lua) inside the Charts window
	{key = "recommend", label = "Recommend"},
}
local REC_TAB = 12 -- tabs.lua: tabNames[13] "Recommend", tab index 13 - 1
local prevFilter = nil
-- where the browser was is kept for the next visit of the screen (back from
-- a song, or from Esc on the song's screen): tab, opened folder/table/level, sort
BMS16BrowserSaved = BMS16BrowserSaved or {}
local saved = BMS16BrowserSaved
local filterIndex = saved.filterIndex or 2
local folderOpen = saved.folderOpen  -- the folder opened in the Folders tab
local tableOpen = saved.tableOpen    -- the table and the level pack opened in the Tables tab
local levelOpen = saved.levelOpen
local rivalRows = nil   -- the site's answer for the Rivals tab
local rivalState = nil  -- nil, "loading", "done", "nologin", "error"
local entries = {}
local scroll = 0
local sortKey, sortDir = saved.sortKey, saved.sortDir or 1
local lastClick = {song = nil, t = -10}
local f
local F -- the frame's actor (f is only its definition)

local function wheel()
	local top = SCREENMAN:GetTopScreen()
	return top and top.GetMusicWheel and top:GetMusicWheel() or nil
end

-- the chart of a song shown in the table: the one of the selected chart's
-- type, else its hardest 7k chart
local function chartOf(song)
	local cur = GAMESTATE:GetCurrentSteps()
	local st = cur and cur:GetStepsType()
	if st then
		local best
		for _, x in ipairs(song:GetAllSteps()) do
			if x:GetStepsType() == st and (best == nil or x:GetMeter() > best:GetMeter()) then
				best = x
			end
		end
		if best then
			return best
		end
	end
	return getBMSSongSteps(song) or song:GetAllSteps()[1]
end

-- your plays of a chart in the play mode and rate picked now
local function stats(e)
	if e.stats then
		return e.stats
	end
	local r = {best = -1, bp = nil, plays = 0, lamp = 0}
	if e.steps then
		local rates = SCOREMAN:GetScoresByKey(e.steps:GetChartKey())
		if rates then
			for _, hsl in pairs(rates) do
				for _, sc in ipairs(hsl:GetScores()) do
					if not bmsScoreInView or bmsScoreInView(sc, e.steps) then
						local t = function(x) return sc:GetTapNoteScore("TapNoteScore_" .. x) end
						local ex = t("W1") * 2 + t("W2")
						local bp = t("W4") + t("W5") + t("Miss")
						r.plays = r.plays + 1
						r.best = math.max(r.best, ex)
						r.bp = math.min(r.bp or bp, bp)
						r.lamp = math.max(r.lamp, getBMSLampFrame(sc))
						local d = sc:GetDate()
						if r.last == nil or d > r.last then
							r.last = d
						end
					end
				end
			end
		end
		r.notes = e.steps:GetRadarValues(PLAYER_1):GetValue("RadarCategory_Notes")
	end
	e.stats = r
	return r
end

local function songEntry(song, st)
	st = st or chartOf(song)
	local lv, row = nil, 0
	if st then
		lv, row = getBMSLevelDisplay(song, st)
	end
	local bpms = song:GetDisplayBpms()
	local lo, hi = math.floor((bpms[1] or 0) + 0.5), math.floor((bpms[2] or 0) + 0.5)
	return {
		song = song, steps = st, title = song:GetDisplayMainTitle(), artist = song:GetDisplayArtist(),
		lv = lv, lvRow = row, bpm = hi, bpmText = lo == hi and tostring(hi) or (lo .. "-" .. hi),
	}
end

local function split(str, sep)
	local out, start = {}, 1
	while true do
		local i = str:find(sep, start, true)
		if not i then
			out[#out + 1] = str:sub(start)
			return out
		end
		out[#out + 1] = str:sub(start, i - 1)
		start = i + #sep
	end
end

-- the charts where a rival is ahead of you (the same request as the message
-- of the day), asked once per visit of the screen
local function loadRivals()
	if rivalState == "loading" or rivalState == "done" then
		return
	end
	if not (BMSRanking and BMSRanking.loggedIn and BMSRanking.loggedIn() and DLMAN.BMSRequest) then
		rivalState = "nologin"
		return
	end
	rivalState = "loading"
	DLMAN:BMSRequest("POST", "/api/game/chat/rival", {op = "beaten", name = ""}, function(status, body)
		rivalRows = {}
		rivalState = "error"
		if status == 200 then
			local ls = split((body or ""):gsub("\r", ""), "\n")
			if ls[1] and split(ls[1], "\t")[1] == "OK" then
				rivalState = "done"
				for i = 2, #ls do
					local fl = split(ls[i], "\t")
					if fl[1] == "B" then
						rivalRows[#rivalRows + 1] = {rival = fl[2] or "?", ck = fl[3] or "", them = tonumber(fl[7]) or 0, me = tonumber(fl[8]) or 0,
							o2 = fl[6] == "o2jam"}
					end
				end
			end
		end
		MESSAGEMAN:Broadcast("BMS16BrowserRivals")
	end)
end

-- difficulty tables from the pack names ("BMS2SM - sl08": Satellite level 8)
local tableNames = {
	sp = "Insane  \226\152\133", sl = "Satellite  sl", st = "Stella  st", oj = "Overjoy  \226\152\133\226\152\133",
	overjoy = "Overjoy  \226\152\133\226\152\133", dl = "Delayjoy  dl", dy = "Dystopia  dy", ude = "Ude",
	gachi = "Gachimijoy", normal = "Normal  \226\152\134", normalx = "Normal  \226\152\134", sr = "Starlight  sr",
	dpdelta = "DP delta  \206\180", dpinsane = "DP insane  \226\152\133",
}
local function packTableOf(group)
	local key, lv = string.match(group or "", "^BMS2SM %- (%a+)(%-?%d+)$")
	if not key then
		return nil
	end
	key = string.lower(key)
	if key == "x" or key == "normalx" then
		key = "normal"
	end
	return key, tonumber(lv)
end

-- tables worked out from the charts themselves, like Res Extensa's sort by
-- difficulty: the good enough rating EASY and HARD and the O2Jam level (the
-- calc, at 1.0x). The levels are read a few charts per frame (the O2Jam calc
-- reads the notes) and kept until the game closes (BMS16LvCache).
local calcTables = {
	{id = "rx-o2jam", name = "O2Jam level", symbol = "Lv.", get = function(st)
		if isO2JamPlayOf and isO2JamPlayOf(st) and getO2JamCalcLevel then
			return getO2JamCalcLevel(st, 1)
		end
	end},
	{id = "rx-ge-easy", name = "Good enough EASY", symbol = "\226\152\133", get = function(st)
		if not (isO2JamPlayOf and isO2JamPlayOf(st)) and st.GetBMSClearCache and getBMSSiteRating and st:GetBMSClearCache() == BMSClearCalcVersion then
			local ok, e = pcall(getBMSSiteRating, st)
			return ok and e or nil
		end
	end},
	{id = "rx-ge-hard", name = "Good enough HARD", symbol = "\226\152\133", get = function(st)
		if not (isO2JamPlayOf and isO2JamPlayOf(st)) and st.GetBMSClearCache and getBMSSiteRating and st:GetBMSClearCache() == BMSClearCalcVersion then
			local ok, e, h = pcall(getBMSSiteRating, st)
			return ok and (h or e) or nil
		end
	end},
}
local calcById = {}
for _, c in ipairs(calcTables) do
	calcById[c.id] = c
end
BMS16LvCache = BMS16LvCache or {}
local calcJob = nil -- {id, songs, i}
local function calcLevel(c, st)
	local key = c.id .. "|" .. st:GetChartKey() .. "|" .. getBMSPlayMode()
	local v = BMS16LvCache[key]
	if v == nil then
		local ok, r = pcall(c.get, st)
		v = (ok and type(r) == "number") and r or false
		BMS16LvCache[key] = v
	end
	return v or nil
end
-- true when every chart of the list has its level for this table
local function calcReady(c, songs)
	if calcJob and calcJob.id == c.id and calcJob.i >= #songs then
		return true
	end
	if not calcJob or calcJob.id ~= c.id then
		calcJob = {id = c.id, songs = songs, i = 0}
	end
	return calcJob.i >= #songs
end

local function build()
	entries = {}
	local key = filters[filterIndex].key
	if key == "recommend" then
		return -- the Recommend window covers the table
	end
	local w = wheel()
	local songs = w and w:GetSongs() or {}
	local calc = key == "tables" and tableOpen and calcById[tableOpen]
	if calc then
		if not calcReady(calc, songs) then
			entries[1] = {back = true, title = "..   " .. calc.name, artist = "back to the tables", go = function() tableOpen, levelOpen = nil, nil end}
			entries[2] = {info = true, title = string.format("Working out the levels...  %d / %d charts", calcJob.i, #songs), artist = ""}
			return
		end
		if not levelOpen then
			local count, order = {}, {}
			for _, song in ipairs(songs) do
				local st = chartOf(song)
				local v = st and calcLevel(calc, st)
				if v then
					local lv = math.max(0, math.floor(v))
					if not count[lv] then
						count[lv] = 0
						order[#order + 1] = lv
					end
					count[lv] = count[lv] + 1
				end
			end
			table.sort(order)
			entries[1] = {back = true, title = "..   " .. calc.name, artist = "back to the tables", go = function() tableOpen = nil end}
			for _, lv in ipairs(order) do
				entries[#entries + 1] = {title = calc.symbol .. lv, artist = count[lv] .. (count[lv] == 1 and " chart" or " charts"), go = function() levelOpen = lv end}
			end
			if #entries == 1 then
				entries[2] = {info = true, title = "No chart has a level in this table yet.", artist = ""}
			end
			return
		end
		entries[1] = {back = true, title = "..   " .. calc.symbol .. levelOpen, artist = "back to the levels", go = function() levelOpen = nil end}
		for _, song in ipairs(songs) do
			local st = chartOf(song)
			local v = st and calcLevel(calc, st)
			if v and math.max(0, math.floor(v)) == levelOpen then
				entries[#entries + 1] = songEntry(song, st)
			end
		end
		return
	end
	if key == "tables" and not levelOpen then
		local count, levels, order = {}, {}, {}
		for _, song in ipairs(songs) do
			local g = song:GetGroupName()
			local tk, lv = packTableOf(g)
			if tk and (tableOpen == nil or tk == tableOpen) then
				local k = tableOpen and g or tk
				if not count[k] then
					count[k] = 0
					order[#order + 1] = k
					levels[k] = lv
				end
				count[k] = count[k] + 1
			end
		end
		if tableOpen then
			entries[1] = {back = true, title = "..   " .. (tableNames[tableOpen] or tableOpen), artist = "back to the tables", go = function() tableOpen = nil end}
			table.sort(order, function(a, b) return (levels[a] or 0) < (levels[b] or 0) end)
		else
			table.sort(order, function(a, b) return string.lower(tableNames[a] or a) < string.lower(tableNames[b] or b) end)
			for _, c in ipairs(calcTables) do
				entries[#entries + 1] = {title = c.name, artist = "worked out from the charts", go = function() tableOpen = c.id end}
			end
		end
		for _, k in ipairs(order) do
			local n = count[k] .. (count[k] == 1 and " chart" or " charts")
			if tableOpen then
				entries[#entries + 1] = {title = k:gsub("^BMS2SM %- ", ""), artist = n, go = function() levelOpen = k end}
			else
				entries[#entries + 1] = {title = tableNames[k] or k, artist = n, go = function() tableOpen = k end}
			end
		end

		return
	elseif key == "folders" and not folderOpen then
		local count, order = {}, {}
		for _, song in ipairs(songs) do
			local g = song:GetGroupName()
			if not count[g] then
				count[g] = 0
				order[#order + 1] = g
			end
			count[g] = count[g] + 1
		end
		table.sort(order, function(a, b) return string.lower(a) < string.lower(b) end)
		for _, g in ipairs(order) do
			entries[#entries + 1] = {title = g, artist = count[g] .. (count[g] == 1 and " chart" or " charts"), go = function() folderOpen = g end}
		end
		return
	elseif key == "rivals" then
		loadRivals()
		if rivalState ~= "done" then
			local msg = rivalState == "nologin" and "Log in to the ranking site to see your rivals here." or
				rivalState == "error" and "The ranking site did not answer." or "Asking the ranking site..."
			entries[1] = {info = true, title = msg, artist = ""}
			return
		end
		for _, r in ipairs(rivalRows) do
			local song = SONGMAN:GetSongByChartKey(r.ck)
			local st = SONGMAN:GetStepsByChartKey(r.ck)
			if song then
				local e = songEntry(song, st)
				-- the Artist column is the rival there (its header says Player)
				if r.o2 then
					e.mode = "o2"
					e.artist = string.format("%s  +%.2f%% ahead", r.rival, (r.them - r.me) / 1000)
				else
					e.mode = "bms"
					e.artist = string.format("%s  +%d EX ahead", r.rival, r.them - r.me)
				end
				entries[#entries + 1] = e
			end
		end
		if #entries == 0 then
			entries[1] = {info = true, title = "No rival is ahead of you on a chart you have.", artist = ""}
		end
		return
	end
	local inGroup = (key == "folders" and folderOpen) or (key == "tables" and levelOpen)
	if key == "folders" then
		entries[1] = {back = true, title = "..   " .. folderOpen, artist = "back to the folders", go = function() folderOpen = nil end}
	elseif key == "tables" then
		entries[1] = {back = true, title = "..   " .. levelOpen:gsub("^BMS2SM %- ", ""), artist = "back to the levels", go = function() levelOpen = nil end}
	end
	for _, song in ipairs(songs) do
		if not inGroup or song:GetGroupName() == inGroup then
			local e = songEntry(song)
			if key == "all" or inGroup or
				(key == "fav" and song:IsFavorited()) or
				((key == "played" or key == "recent") and stats(e).plays > 0) then
				entries[#entries + 1] = e
			end
		end
	end
	if key == "recent" then
		table.sort(entries, function(a, b) return (stats(a).last or "") > (stats(b).last or "") end)
		for k = #entries, 201, -1 do
			entries[k] = nil
		end
	end
end

-- O2Jam charts played by O2Jam rules show their O2Jam level (the calc, at
-- the rate picked now) in place of the chart's own level number
local function o2Level(e)
	if e.o2 == nil then
		e.o2 = false
		if e.mode == "bms" then
			return nil
		end
		if e.steps and getO2JamCalcLevel and (e.mode == "o2" or (isO2JamPlayOf and isO2JamPlayOf(e.steps))) then
			local ok, v = pcall(getO2JamCalcLevel, e.steps, e.mode == "o2" and 1 or getCurRateValue())
			e.o2 = ok and v or false
		end
	end
	return e.o2 or nil
end

-- BMS charts (not played by O2Jam rules) show their good enough EASY rating
-- (the site's clear rating, kept in the chart's clear cache) when it is known
local function geLevel(e)
	if e.ge == nil then
		e.ge = false
		local st = e.steps
		if st and e.mode ~= "o2" and (e.mode == "bms" or not (isO2JamPlayOf and isO2JamPlayOf(st))) and st.GetBMSClearCache
			and getBMSSiteRating and st:GetBMSClearCache() == BMSClearCalcVersion then
			local ok, v = pcall(getBMSSiteRating, st)
			e.ge = (ok and type(v) == "number" and v > 0) and v or false
		end
	end
	return e.ge or nil
end

local sorters = {
	title = function(e) return string.lower(e.title) end,
	artist = function(e) return string.lower(e.artist) end,
	lv = function(e) return o2Level(e) or geLevel(e) or e.lv or -1 end,
	notes = function(e) return stats(e).notes or 0 end,
	bpm = function(e) return e.bpm end,
	best = function(e) return stats(e).best end,
	bp = function(e) return stats(e).bp or 99999 end,
	plays = function(e) return stats(e).plays end,
	lamp = function(e) return stats(e).lamp end,
}
local function sortEntries()
	if not sortKey then
		return
	end
	local get = sorters[sortKey]
	for i, e in ipairs(entries) do
		e.order = i
		if e.back then
			e.sortValue = nil
		elseif e.song then
			e.sortValue = get(e)
		else
			e.sortValue = (sortKey == "title" or sortKey == "artist") and get(e) or 0
		end
	end
	local back = entries[1] and entries[1].back and table.remove(entries, 1)
	table.sort(entries, function(a, b)
		if a.sortValue ~= b.sortValue then
			if sortDir > 0 then
				return a.sortValue < b.sortValue
			end
			return a.sortValue > b.sortValue
		end
		return a.order < b.order
	end)
	if back then
		table.insert(entries, 1, back)
	end
end

local function clampScroll()
	scroll = math.max(0, math.min(scroll, #entries - ROWS))
end

local function showCurrent()
	local cur = GAMESTATE:GetCurrentSong()
	for i, e in ipairs(entries) do
		if e.song == cur then
			if i <= scroll or i > scroll + ROWS then
				scroll = i - math.floor(ROWS / 2)
			end
			break
		end
	end
	clampScroll()
end

-- the Artist column holds the rival in the Rivals tab
local function colLabel(c)
	if c.key == "artist" and filters[filterIndex].key == "rivals" then
		return "Player"
	end
	return c.label
end

local function refresh()
	if filters[filterIndex].key ~= "recommend" then
		saved.filterIndex = filterIndex
	end
	saved.folderOpen, saved.tableOpen, saved.levelOpen = folderOpen, tableOpen, levelOpen
	saved.sortKey, saved.sortDir = sortKey, sortDir
	if F then
		F:playcommand("Refresh")
	end
end

local function setOpen(v)
	if v == open then
		return
	end
	open = v
	if open then
		build()
		sortEntries()
		showCurrent()
		F:stoptweening():visible(true):diffusealpha(0):linear(0.1):diffusealpha(1)
	else
		F:stoptweening():linear(0.1):diffusealpha(0):queuecommand("Hide")
	end
	MESSAGEMAN:Broadcast("BMS16BrowserState", {open = open})
	refresh()
end

local function randomSong()
	if #entries == 0 then
		return
	end
	local e = entries[math.random(#entries)]
	local w = wheel()
	if w and w:SelectSong(e.song) then
		showCurrent()
		refresh()
	end
end
-- a random song from the folder open in the Folders / Tables tab, else from
-- the selected song's folder (the wheel's filters apply)
local function randomInFolder()
	local cur = GAMESTATE:GetCurrentSong()
	local group = folderOpen or levelOpen or (cur and cur:GetGroupName())
	local w = wheel()
	if not group or not w then
		return
	end
	local songs = {}
	for _, sg in ipairs(w:GetSongs()) do
		if sg:GetGroupName() == group then
			songs[#songs + 1] = sg
		end
	end
	if #songs == 0 then
		return
	end
	local pick = songs[math.random(#songs)]
	if #songs > 1 and pick == cur then
		pick = songs[math.random(#songs)]
	end
	if w:SelectSong(pick) then
		showCurrent()
		refresh()
	end
end
local function play()
	local top = SCREENMAN:GetTopScreen()
	if top and top.SelectCurrent and GAMESTATE:GetCurrentSong() then
		top:SelectCurrent()
	end
end
local BTNY, BTNH = WY + 742, 38
local buttons = {
	{label = "Random", x = WX + WW - 588, w = 136, act = randomSong},
	{label = "Random in folder", x = WX + WW - 444, w = 188, act = randomInFolder},
	{label = "Play", x = WX + WW - 152, w = 136, act = play, hot = true},
}

-- the mouse in the 1920x1080 space
local function mouse()
	return (INPUTFILTER:GetMouseX() - OFFX) / s, (INPUTFILTER:GetMouseY() - ecfnOY()) / s
end
local function inside(mx, my, x, y, w, h)
	return mx >= x and mx < x + w and my >= y and my < y + h
end
-- _mousewheelscroll.lua leaves the wheel alone while this is true
-- (the wheel is off screen: it never scrolls with the mouse now)
function BMS16BrowserOver()
	return open
end

local function covered()
	local i = getTabIndex()
	return previewOn or (i ~= 0 and i ~= 3)
end
local function uncover()
	if previewOn then
		MESSAGEMAN:Broadcast("ECFNTogglePreview")
	end
	local i = getTabIndex()
	if i ~= 0 and i ~= 3 then
		setTabIndex(0)
		MESSAGEMAN:Broadcast("TabChanged", {from = i, to = 0})
	end
end

local function click(mx, my)
	-- the close mark on the title strip
	-- a filter tab
	for i = 1, #filters do
		if inside(mx, my, FX + (i - 1) * 150, TABY, 146, 32) and filters[i].key == "recommend" then
			if previewOn then
				MESSAGEMAN:Broadcast("ECFNTogglePreview")
			end
			if filters[filterIndex].key ~= "recommend" then
				prevFilter = filterIndex
			end
			local from = getTabIndex()
			if from == REC_TAB then
				uncover() -- a second click closes it
			else
				filterIndex = i
				setTabIndex(REC_TAB)
				MESSAGEMAN:Broadcast("TabChanged", {from = from, to = REC_TAB})
			end
			refresh()
			return
		end
		if inside(mx, my, FX + (i - 1) * 150, TABY, 146, 32) then
			uncover()
			filterIndex = i
			folderOpen, tableOpen, levelOpen = nil, nil, nil
			if filters[i].key == "rivals" and rivalState == "error" then
				rivalState = nil
			end
			build()
			sortEntries()
			scroll = 0
			showCurrent()
			refresh()
			return
		end
	end
	if covered() then
		return
	end
	for _, b in ipairs(buttons) do
		if inside(mx, my, b.x, BTNY, b.w, BTNH) then
			b.act()
			return
		end
	end
	-- a column header
	if inside(mx, my, FX, HY, FW, 28) then
		for _, c in ipairs(cols) do
			if mx >= c.x - 6 and mx < c.x + c.w then
				if sortKey == c.key then
					sortDir = -sortDir
				else
					sortKey = c.key
					sortDir = (c.key == "title" or c.key == "artist" or c.key == "bp") and 1 or -1
				end
				sortEntries()
				showCurrent()
				refresh()
				return
			end
		end
		return
	end
	-- a row
	if inside(mx, my, FX, RY0, FW, ROWS * PITCH) then
		local e = entries[scroll + math.floor((my - RY0) / PITCH) + 1]
		if not e then
			return
		end
		if e.go then
			e.go()
			build()
			sortEntries()
			scroll = 0
			showCurrent()
			refresh()
			return
		elseif not e.song then
			return
		end
		local now = GetTimeSinceStart()
		local w = wheel()
		if lastClick.song == e.song and now - lastClick.t < 0.5 and GAMESTATE:GetCurrentSong() == e.song then
			lastClick.song = nil
			local top = SCREENMAN:GetTopScreen()
			if top and top.SelectCurrent then
				top:SelectCurrent()
			end
			return
		end
		lastClick.song, lastClick.t = e.song, now
		if w and not w:SelectSong(e.song) then
			SCREENMAN:SystemMessage("That song is filtered out of the wheel")
		end
		refresh()
	end
end

local nav = nil
local navKeys = {MenuLeft = -1, MenuUp = -1, MenuRight = 1, MenuDown = 1}
local function input(event)
	if open and not event.DeviceInput.is_mouse and navKeys[event.GameButton or ""] and
		(event.type == "InputEventType_FirstPress" or event.type == "InputEventType_Repeat") and
		not SCREENMAN:get_input_redirected(PLAYER_1) then
		-- the screen moves the hidden wheel (or changes the chart): just after
		-- it, if the song changed, the table's next song is picked instead
		local cur = GAMESTATE:GetCurrentSong()
		local idx
		for i, e in ipairs(entries) do
			if e.song == cur then
				idx = i
				break
			end
		end
		nav = {song = cur, idx = idx, dir = navKeys[event.GameButton]}
		F:stoptweening():diffusealpha(1):sleep(0.03):queuecommand("Nav")
		return false
	end
	if not open or not event.DeviceInput.is_mouse or BMS16MotdOpen then
		return false
	end
	local b = event.DeviceInput.button
	local mx, my = mouse()
	if not inside(mx, my, WX, WY, WW, WH) then
		return false
	end
	if event.type == "InputEventType_FirstPress" and b == "DeviceButton_left mouse button" then
		click(mx, my)
	elseif (event.type == "InputEventType_FirstPress" or event.type == "InputEventType_Repeat") and
		(b == "DeviceButton_mousewheel up" or b == "DeviceButton_mousewheel down") and not covered() then
		scroll = scroll + (b == "DeviceButton_mousewheel up" and -3 or 3)
		clampScroll()
		refresh()
	end
	return false
end

f = Def.ActorFrame {
	InitCommand = function(self)
		F = self
		self:xy(OFFX, ecfnOY()):zoom(s):visible(false)
		self:SetUpdateFunction(function(af)
			if calcJob and calcJob.i < #calcJob.songs then
				af:playcommand("CalcStep")
			end
		end)
	end,
	BeginCommand = function(self)
		SCREENMAN:GetTopScreen():AddInputCallback(input)
	end,
	HideCommand = function(self)
		if not open then
			self:visible(false)
		end
	end,
	NavCommand = function(self)
		local n = nav
		nav = nil
		if not n or GAMESTATE:GetCurrentSong() == n.song and n.song ~= nil then
			return -- the key changed the chart, not the song
		end
		local i = n.idx and (n.idx + n.dir) or 1
		-- skip the folder and back rows
		while entries[i] and not entries[i].song do
			i = i + n.dir
		end
		local e = entries[i]
		if not e and n.idx then
			e = entries[n.idx]
		end
		local w = wheel()
		if e and w then
			w:SelectSong(e.song)
			showCurrent()
			refresh()
		end
	end,
	OnCommand = function(self)
		self:sleep(0.05):queuecommand("OpenDefault")
	end,
	OpenDefaultCommand = function(self)
		setOpen(true)
		self:playcommand("Cover")
	end,
	-- the table's levels being worked out, a few charts a frame
	CalcStepCommand = function(self)
		local job = calcJob
		if not job or job.i >= #job.songs then
			return
		end
		local c = calcById[job.id]
		local t0 = GetTimeSinceStart()
		while job.i < #job.songs and GetTimeSinceStart() - t0 < 0.006 do
			job.i = job.i + 1
			local st = chartOf(job.songs[job.i])
			if st then
				calcLevel(c, st)
			end
		end
		if job.i % 200 < 40 or job.i >= #job.songs then
			build()
			sortEntries()
			refresh()
		end
	end,
	-- a tab window takes the screen: the browser makes way
	TabChangedMessageCommand = function(self)
		local i = getTabIndex()
		-- the Recommend window closed (Esc, a 1-5 key, a click): back to the tab before it
		if filters[filterIndex].key == "recommend" and i ~= REC_TAB then
			filterIndex = prevFilter or 2
			build()
			sortEntries()
			refresh()
		end
		-- a tab window opens in the Charts window: the table hides under it,
		-- the tabs stay
		self:playcommand("Cover")
	end,
	-- the chart preview (wifeTwirl.lua) shows where the table is: the table
	-- makes way while it is on
	ChartPreviewOnMessageCommand = function(self)
		previewOn = true
		self:playcommand("Cover")
	end,
	ChartPreviewOffMessageCommand = function(self)
		previewOn = false
		self:playcommand("Cover")
	end,
	CoverCommand = function(self)
		local c = self:GetChild("Content")
		if c then
			c:visible(not covered())
		end
	end,
	CurrentSongChangedMessageCommand = function(self)
		if open then
			showCurrent()
			refresh()
		end
	end,
	OffCommand = function(self)
		local w = wheel()
		if w then
			w:visible(true)
		end
	end,
	-- a new key mode, sort, search or rate: read the list again
	RXKeyModeChangedMessageCommand = function(self)
		self:queuecommand("Rebuild")
	end,
	SortOrderChangedMessageCommand = function(self)
		self:queuecommand("Rebuild")
	end,
	-- O2Jam / BMS rules change the level shown and the plays counted
	BMSOptionChangedMessageCommand = function(self, params)
		if params and params.kind == "PlayMode" then
			self:queuecommand("Rebuild")
		end
	end,
	CurrentRateChangedMessageCommand = function(self)
		self:queuecommand("Rebuild")
	end,
	BMS16BrowserRivalsMessageCommand = function(self)
		if filters[filterIndex].key == "rivals" then
			self:queuecommand("Rebuild")
		end
	end,
	RebuildCommand = function(self)
		if open then
			build()
			sortEntries()
			showCurrent()
			refresh()
		end
	end,
	vgField(FX, HY, FW, 30 + ROWS * PITCH + 6),
	vgEtchH(FX + 2, HY + 28, FW - 4),
	rxText(rxFont.normal, FX, BTNY + BTNH / 2, 15, 0, 640, function()
		local sortName = "wheel order"
		for _, c in ipairs(cols) do
			if c.key == sortKey then
				sortName = "sorted by " .. (c.label ~= "" and c.label or "lamp") .. (sortDir > 0 and " (up)" or " (down)")
			end
		end
		return string.format("%d charts   ·   %s   ·   click a row twice to play", #entries, sortName)
	end, rxColor("muted")),
}

-- the filter tabs: the picked one sunk in the selection color (they stay
-- over a tab window or the chart preview; the rest goes in "Content")
local keep = {}
for i, fl in ipairs(filters) do
	local x = FX + (i - 1) * 150
	keep[#keep + 1] = Def.ActorFrame {
		Def.ActorFrame {
			Name = "Up",
			vgButtonFace(x, TABY, 146, 32, false),
			RefreshCommand = function(self)
				self:visible(filterIndex ~= i)
			end,
		},
		Def.ActorFrame {
			Name = "Down",
			vgButtonFace(x, TABY, 146, 32, true),
			RefreshCommand = function(self)
				self:visible(filterIndex == i)
			end,
		},
		rxText(rxFont.semibold, x + 73, TABY + 16, 16, 0.5, 136, function() return fl.label end, function()
			return filterIndex == i and rxColor("accent") or rxColor("text")
		end),
	}
end
for _, b in ipairs(buttons) do
	f[#f + 1] = vgButtonFace(b.x, BTNY, b.w, BTNH, b.hot)
	f[#f + 1] = rxLabel(rxFont.semibold, b.x + b.w / 2, BTNY + BTNH / 2, 17, 0.5, b.label, b.hot and rxColor("accent") or rxColor("text"))
end

-- headers, with an arrow on the sorted one
for _, c in ipairs(cols) do
	f[#f + 1] = rxText(rxFont.normal, c.x, HY + 14, 15, 0, c.w, function()
		if c.key == sortKey then
			return colLabel(c) .. (sortDir > 0 and " ^" or " v")
		end
		return colLabel(c)
	end, function()
		return c.key == sortKey and rxColor("accent") or rxColor("muted")
	end)
end

for k = 1, ROWS do
	local y = RY0 + (k - 1) * PITCH
	local cy = y + PITCH / 2
	local function E()
		return entries[scroll + k]
	end
	local function cell(fn, songOnly)
		return function()
			local e = E()
			if not e or (songOnly and not e.song) then
				return ""
			end
			return fn(e) or ""
		end
	end
	local function textColor()
		local e = E()
		return e and e.song == GAMESTATE:GetCurrentSong() and rxColor("white") or rxColor("text")
	end
	f[#f + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(FX + 3, y + 1):zoomto(FW - 6, PITCH - 2)
		end,
		RefreshCommand = function(self)
			local e = E()
			if e and e.song == GAMESTATE:GetCurrentSong() then
				self:diffuse(rxColor("select")):visible(true)
			else
				self:diffuse(rxColor("white", k % 2 == 0 and 0.035 or 0)):visible(e ~= nil)
			end
		end,
	}
	f[#f + 1] = Def.Quad {
		InitCommand = function(self)
			self:xy(cols[1].x + 7, cy):zoomto(14, 14)
		end,
		RefreshCommand = function(self)
			local e = E()
			self:visible(e ~= nil and e.song ~= nil)
			if e and e.song then
				self:diffuse(rxLampColor(stats(e).lamp))
			end
		end,
	}
	f[#f + 1] = rxText(rxFont.normal, cols[2].x, cy, 16, 0, cols[2].w, cell(function(e) return e.title end), textColor)
	f[#f + 1] = rxText(rxFont.normal, cols[3].x, cy, 16, 0, cols[3].w, cell(function(e) return e.artist end), textColor)
	f[#f + 1] = rxText(rxFont.semibold, cols[4].x, cy, 16, 0, cols[4].w, cell(function(e)
		local o2 = o2Level(e)
		if o2 then
			return string.format("%.1f", o2)
		end
		local ge = geLevel(e)
		if ge then
			return string.format("\226\152\133%.2f", ge)
		end
		return e.lv and tostring(e.lv) or "?"
	end, true), function()
		local e = E()
		if e and o2Level(e) then
			return rxColor("easy")
		end
		if e and geLevel(e) then
			return rxColor("easy")
		end
		return e and rxLevelAccent and rxLevelAccent(e.lv, e.lvRow) or rxColor("text")
	end)
	f[#f + 1] = rxText(rxFont.normal, cols[5].x, cy, 16, 0, cols[5].w, cell(function(e) return tostring(stats(e).notes or "-") end, true), textColor)
	f[#f + 1] = rxText(rxFont.normal, cols[6].x, cy, 16, 0, cols[6].w, cell(function(e) return e.bpmText end, true), textColor)
	f[#f + 1] = rxText(rxFont.normal, cols[7].x, cy, 16, 0, cols[7].w, cell(function(e)
		local st = stats(e)
		if st.best < 0 then
			return "-"
		end
		local n = st.notes or 0
		return n > 0 and string.format("%d (%d%%)", st.best, math.floor(st.best * 50 / n)) or tostring(st.best)
	end, true), textColor)
	f[#f + 1] = rxText(rxFont.normal, cols[8].x, cy, 16, 0, cols[8].w, cell(function(e) return stats(e).bp and tostring(stats(e).bp) or "-" end, true), textColor)
	f[#f + 1] = rxText(rxFont.normal, cols[9].x, cy, 16, 0, cols[9].w, cell(function(e) return tostring(stats(e).plays) end, true), textColor)
end

-- the scroll position on the right edge of the list
f[#f + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(1):valign(0):x(FX + FW - 3)
	end,
	RefreshCommand = function(self)
		local n = #entries
		if n <= ROWS then
			self:visible(false)
			return
		end
		local h = ROWS * PITCH
		local bh = math.max(20, h * ROWS / n)
		self:visible(true):zoomto(5, bh):y(RY0 + (h - bh) * scroll / (n - ROWS)):diffuse(rxColor("line2"))
	end,
}
do
	local content = Def.ActorFrame {Name = "Content"}
	local n = #f
	for i = 1, n do
		content[#content + 1] = f[i]
		f[i] = nil
	end
	f[1] = content
	for _, k in ipairs(keep) do
		f[#f + 1] = k
	end
end
return f
