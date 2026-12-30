-- Res Extensa mono song select (7k). The chart reading is the ECFN one (ecfn.lua),
-- the drawing is the res extensa website's look.
-- is taken as relative to this file
local dir = THEME:GetCurrentThemeDirectory()
if dir:sub(1, 1) ~= "/" then
	dir = "/" .. dir
end
dir = dir .. "BGAnimations/ScreenSelectMusic decorations/ecfn/"
local W, H = 1920, 1080
local scale = ecfnScale()
-- the skin's top 200px are its title bar, the panels move up under the Til
-- Death top bar so the bottom windows end above the tabs
local shiftY = -123

-- lamps of the wheel bars, filled by the wheel items
ecfnLampCache = {}
-- level and LN label of the wheel bars, filled by the wheel items
ecfnBarCache = {}

-- the heavy reads (densities, FAST/SLOW from the replay) kept while the
-- screen is up, so going back to a chart does not read it again
local densityCache = {}
local replayCache = {}

---------------------------------------------------------------------------
-- chart and score data
---------------------------------------------------------------------------

local data = {}

local function tns(s, x)
	return s:GetTapNoteScore("TapNoteScore_" .. x)
end

-- LR2 judgments of a score: PGREAT GREAT GOOD BAD POOR
local function judgeCounts(s)
	return {tns(s, "W1"), tns(s, "W2"), tns(s, "W3"), tns(s, "W4") + tns(s, "W5"), tns(s, "Miss")}
end

-- O2Jam scores are compared by their DMJam score, kept in thousandths
local function exScore(s)
	if data.o2jam then
		return math.floor(getO2JamScore(s) * 1000 + 0.5)
	end
	return tns(s, "W1") * 2 + tns(s, "W2")
end

local function missCount(s)
	return getBMSMissCount(s)
end

local function comboBreaks(s)
	-- a long note let go early is already one of the BADs
	return tns(s, "W4") + tns(s, "W5") + tns(s, "Miss")
end

local function currentRate()
	return GAMESTATE:GetSongOptionsObject("ModsLevel_Preferred"):MusicRate()
end

-- DJ levels are ninths of the max EX score: index 1 AAA .. 8 F
local function djLevel(ex, maxEx)
	local r = ex / maxEx
	for i = 1, 7 do
		if r >= (9 - i) / 9 then
			return i
		end
	end
	return 8
end

local function djBorder(i, maxEx)
	return math.ceil(maxEx * (9 - i) / 9)
end

-- everything shown for the chart that does not need the replays
local function readChart()
	local mark = rxProfMarks and rxProfMarks("readChart") or function() end
	local song = GAMESTATE:GetCurrentSong()
	local steps = GAMESTATE:GetCurrentSteps()
	data = {song = song, steps = steps}
	if not song then
		return
	end
	data.level, data.levelRow = getBMSLevelDisplay(song, steps)
	mark("level")
	data.bga = song:HasBGChanges()
	data.txt = song:HasLyrics()
	if not steps then
		return
	end

	local rate = currentRate()
	data.rate = rate
	local rv = steps:GetRadarValues(PLAYER_1)
	local notes = rv:GetValue("RadarCategory_Notes")
	local longs = rv:GetValue("RadarCategory_Holds") + rv:GetValue("RadarCategory_Rolls")
	data.notes = notes
	data.longs = longs
	data.taps = math.max(0, notes - longs)
	data.mines = rv:GetValue("RadarCategory_Mines")
	data.maxEx = math.max(notes * 2, 1)
	mark("radar")
	local total = steps:GetBMSTotal()
	mark("total")
	data.total = (total and total > 0) and total or nil
	-- O2Jam charts: a long note is judged twice, the score is the DMJam
	-- score (100.000 at most, kept in thousandths) and there is no TOTAL
	data.o2jam = isO2JamPlayOf(steps)
	data.judged = notes
	if data.o2jam then
		data.judged = notes + rv:GetValue("RadarCategory_Holds")
		data.maxEx = 100000
		data.total = nil
	end
	local len = steps:GetLengthSeconds()
	if not len or len <= 0 then
		len = song:MusicLengthSeconds()
	end
	data.length = math.floor(len / rate)
	local bpms = steps:GetDisplayBpms()
	-- the display BPMs already have the music rate in them
	data.minBpm = math.floor(bpms[1] + 0.5)
	data.maxBpm = math.floor(bpms[2] + 0.5)
	mark("length")

	-- scores: lamps and best values from plays at 1.0x or faster like the
	-- result screen, play counts and the local ranking from every play
	-- only the plays of the play mode (BMS / O2Jam) and rate picked now
	local all = {}
	local rates = SCOREMAN:GetScoresByKey(steps:GetChartKey())
	if rates then
		for _, hsl in pairs(rates) do
			for _, s in ipairs(hsl:GetScores()) do
				if not bmsScoreInView or bmsScoreInView(s, steps) then
					all[#all + 1] = s
				end
			end
		end
	end
	mark("scores " .. #all)
	data.plays = #all
	data.clears = 0
	data.lamp = 0
	for _, s in ipairs(all) do
		if s:GetWifeGrade() ~= "Grade_Failed" then
			data.clears = data.clears + 1
		end
		-- the list holds only the picked rate's plays already
		if bmsScoreInView or s:GetMusicRate() > 0.999 then
			local ex = exScore(s)
			if data.best == nil or ex > data.bestEx then
				data.best = s
				data.bestEx = ex
			end
			local m = missCount(s)
			if data.minMiss == nil or m < data.minMiss then
				data.minMiss = m
				data.minCB = comboBreaks(s)
			end
			data.maxCombo = math.max(data.maxCombo or 0, s:GetMaxCombo())
			data.lamp = math.max(data.lamp, getBMSLampFrame(s))
		end
	end
	if data.best and data.o2jam then
		data.bestCounts = judgeCounts(data.best)
		data.grade = getO2JamGrade(data.bestEx / 1000)
	elseif data.best then
		data.bestCounts = judgeCounts(data.best)
		data.dj = djLevel(data.bestEx, data.maxEx)
		data.nextEx = data.dj == 1 and data.maxEx or djBorder(data.dj - 1, data.maxEx)
	end

	mark("best")
	table.sort(all, function(a, b)
		local ea, eb = exScore(a), exScore(b)
		if ea ~= eb then
			return ea > eb
		end
		return a:GetDate() < b:GetDate()
	end)
	data.ranking = all
	local latest, latestPos
	for i, s in ipairs(all) do
		if latest == nil or s:GetDate() > latest:GetDate() then
			latest = s
			latestPos = i
		end
	end
	data.latestPos = latestPos
	mark("sort")
end

-- FAST/SLOW of the best play from its replay, on the LR2 windows it was
-- played on. Missed notes count as slow like beatoraja, PGREATs not at all.
local function readReplay()
	data.fast, data.slow = nil, nil
	local s = data.best
	if not s then
		return
	end
	local key = s:GetScoreKey()
	local hit = key and replayCache[key]
	if hit then
		data.fast, data.slow = hit.fast, hit.slow
		return
	end
	-- a play without replay data is remembered too
	if key then
		replayCache[key] = {}
	end
	local replay = s:GetReplay()
	if not replay then
		return
	end
	replay:LoadAllData()
	local offsets = replay:GetOffsetVector()
	if not offsets or #offsets == 0 then
		return
	end
	local types = replay:GetTapNoteTypeVector() or {}
	local windows = getBMSWindowsMs(getBMSJudgeRankIndexFromScore(s))
	-- O2Jam windows follow the bpm of each note
	local rows, td
	if data.o2jam and data.steps then
		rows = replay:GetNoteRowVector() or {}
		td = data.steps:GetTimingData()
	end
	local fast, slow = 0, 0
	for i, o in ipairs(offsets) do
		local ty = types[i]
		if rows and rows[i] then
			windows = getO2JamWindowsMs(td:GetBPMAtBeat(rows[i] / 48), s:GetMusicRate())
		end
		if ty == nil or ty == "TapNoteType_Tap" or ty == "TapNoteType_HoldHead" or ty == "TapNoteType_Lift" then
			local a = math.abs(o)
			if a > windows[1] then
				if a > windows[4] or o > 0 then
					slow = slow + 1
				else
					fast = fast + 1
				end
			end
		end
	end
	data.fast, data.slow = fast, slow
	if key then
		replayCache[key] = {fast = fast, slow = slow}
	end
end

-- notes per second for the graph and the densities, the BPM at every second
local function readDensity()
	data.density = nil
	data.bpmLine = nil
	local steps = data.steps
	if not steps then
		return
	end
	local rate = data.rate or 1
	local key = steps:GetChartKey() .. "@" .. string.format("%.3f", rate)
	local hit = densityCache[key]
	if hit then
		if hit.density then
			data.density = hit.density
			data.peak, data.average, data.endDensity = hit.peak, hit.average, hit.endDensity
			data.mainBpm, data.bpmLine = hit.mainBpm, hit.bpmLine
		end
		return
	end
	densityCache[key] = {}
	-- one pass over the notes for all three (the game's own GetCDGraphVectors
	-- copied them three times)
	local nps, longs, mines
	if steps.GetCDGraphDensity then
		local all = steps:GetCDGraphDensity(rate)
		if not all or not all[1] or #all[1] == 0 then
			return
		end
		nps, longs, mines = all[1], all[2] or {}, all[3] or {}
	else
		local all = steps:GetCDGraphVectors(rate)
		if not all or not all[1] or #all[1] == 0 then
			return
		end
		nps = all[1]
		longs = steps:GetCDGraphVectors(rate, "TapNoteType_HoldHead") or {}
		mines = steps:GetCDGraphVectors(rate, "TapNoteType_Mine") or {}
	end
	local n = #nps
	local peak, sum = 0, 0
	for i = 1, n do
		peak = math.max(peak, nps[i])
		sum = sum + nps[i]
	end
	-- the chart's first second with notes to its end
	local first = 1
	while first < n and nps[first] == 0 do
		first = first + 1
	end
	local seconds = math.max(n - first + 1, 1)
	local endLen = math.max(math.floor(seconds / 10), math.min(5, seconds))
	local endSum = 0
	for i = n - endLen + 1, n do
		endSum = endSum + nps[i]
	end
	data.density = {nps = nps, longs = longs, mines = mines, first = first}
	data.peak = peak
	data.average = sum / seconds
	data.endDensity = endSum / endLen

	-- main BPM: the one the chart spends the most time at
	local td = steps:GetTimingData()
	local time = {}
	local line = {}
	for i = 1, n do
		local t = (i - 0.5) * rate
		local bpm = td:GetBPMAtBeat(td:GetBeatFromElapsedTime(t)) * rate
		line[i] = bpm
		local b = math.floor(bpm + 0.5)
		if i >= first then
			time[b] = (time[b] or 0) + 1
		end
	end
	local mainBpm, most = nil, -1
	for b, c in pairs(time) do
		if c > most then
			mainBpm, most = b, c
		end
	end
	data.mainBpm = mainBpm
	data.bpmLine = line
	densityCache[key] = {
		density = data.density, peak = data.peak, average = data.average,
		endDensity = data.endDensity, mainBpm = mainBpm, bpmLine = line,
	}
end

-- how hard the chart is to EASY clear and HARD clear, on the scale of the
-- chart's table: sl, st, oj or insane ★ (Scripts/BMSClearCalc.lua). Waits for the wheel like the densities.
local function readClearDifficulty()
	data.easyClear, data.hardClear, data.clearPrefix, data.hardPrefix = nil, nil, nil, nil
	-- O2Jam play: the O2Jam level calc instead (Scripts/O2JamCalc.lua)
	data.o2Level = nil
	if data.steps and data.o2jam and getO2JamCalcLevel then
		data.o2Level = getO2JamCalcLevel(data.steps, data.rate or 1)
	end
	data.skillsets = nil
	if not data.steps or data.o2jam or not getBMSClearDifficulty then
		return
	end
	-- the chart's main skillset (Scripts/BMSClearCalc.lua), under the graph
	if getBMSMainSkillsets then
		local okS, sk = pcall(rxProfWrap and rxProfWrap("getBMSMainSkillsets", getBMSMainSkillsets) or getBMSMainSkillsets, data.steps, data.rate or 1)
		if okS then
			data.skillsets = sk
		end
	end
	local ok, e, _, h, pe, ph = pcall(rxProfWrap and rxProfWrap("getBMSClearDifficulty", getBMSClearDifficulty) or getBMSClearDifficulty, data.steps, data.rate or 1)
	if ok then
		data.easyClear, data.hardClear, data.clearPrefix, data.hardPrefix = e, h, pe, ph or pe
	end
end

if rxProfWrap then
	readChart = rxProfWrap("readChart", readChart)
	readReplay = rxProfWrap("readReplay", readReplay)
	readDensity = rxProfWrap("readDensity", readDensity)
	readClearDifficulty = rxProfWrap("readClearDifficulty", readClearDifficulty)
end

---------------------------------------------------------------------------
-- Res Extensa mono layout, in the same 1920x1080 space as the ECFN one
-- (scaled to the screen height and centered). The left panel runs from x 48
-- to 1200, the wheel from 1244 to the right edge (metrics.ini).
---------------------------------------------------------------------------

local L, RR = 48, 1200
local HW = RR - L

-- the chart under the wheel as a string (song folder and chart key)
local function currentChartId()
	local song = GAMESTATE:GetCurrentSong()
	local steps = GAMESTATE:GetCurrentSteps()
	return (song and song:GetSongDir() or "") .. "|" .. (steps and steps:GetChartKey() or "")
end

-- a wheel move changes the song and the steps, both messages come in the
-- same frame: the chart is read once for them
local function queueChart(self)
	if not self.chartQueued then
		self.chartQueued = true
		self:queuecommand("Chart")
	end
end

-- the steps of HeavyCommand, one a frame; each stops if the wheel moved on
local heavySteps = {
	function(self)
		readChart()
		if rxRequestChartTables then
			rxRequestChartTables(data.steps)
		end
		readClearDifficulty()
		self:playcommand("Refresh")
	end,
	function(self)
		readDensity()
		self:playcommand("Graph")
		self:playcommand("Refresh")
	end,
	function(self)
		readReplay()
		self:playcommand("Refresh")
		self:playcommand("Picture")
	end,
}
local function heavyStep(self)
	if self.heavyId ~= currentChartId() then
		return
	end
	local step = heavySteps[self.heavyStep]
	if not step then
		return
	end
	self.heavyStep = self.heavyStep + 1
	step(self)
	if heavySteps[self.heavyStep] then
		self:queuecommand("HeavyStep")
	end
end

local function songOnly(get)
	return function()
		if data.song then
			return get()
		end
		return nil
	end
end
local function stepsOnly(get)
	return function()
		if data.steps then
			return get()
		end
		return nil
	end
end
local function noTab()
	return getTabIndex() ~= 0
end
local function fmtInt(v)
	if v == nil then
		return nil
	end
	return tostring(math.floor(v + 0.5))
end

local t = Def.ActorFrame {
	Name = "RXSelect",
	BeginCommand = function(self)
		queueChart(self)
		self:queuecommand("Picture")
		self:GetChild("HeavyTimer"):playcommand("Wait")
	end,
	CurrentSongChangedMessageCommand = function(self)
		queueChart(self)
	end,
	CurrentStepsChangedMessageCommand = function(self)
		queueChart(self)
	end,
	CurrentRateChangedMessageCommand = function(self)
		self:queuecommand("Heavy")
		self:queuecommand("WheelLamps")
	end,
	-- lamps go by the play mode and rate picked now: the bars draw them again
	WheelLampsCommand = function(self)
		local top = SCREENMAN:GetTopScreen()
		local wheel = top and top.GetMusicWheel and top:GetMusicWheel()
		if wheel and wheel.RebuildWheelItems then
			wheel:RebuildWheelItems()
		end
	end,
	DelayedChartUpdateMessageCommand = function(self)
		self:GetChild("HeavyTimer"):playcommand("Wait")
	end,
	BMSChartTablesMessageCommand = function(self)
		self:playcommand("Refresh")
	end,
	BMSOptionChangedMessageCommand = function(self, params)
		-- another mode reads the chart again (rules, scores)
		if params and params.kind == "PlayMode" then
			self:playcommand("Heavy")
			self:queuecommand("WheelLamps")
			return
		end
		self:playcommand("Refresh")
	end,
	BMSClearScaleChangedMessageCommand = function(self)
		readClearDifficulty()
		self:playcommand("Refresh")
	end,
	ChartCommand = function(self)
		self.chartQueued = false
		readChart()
		data.density = nil
		local p = rxProf or function(_, f, ...) return f(...) end
		p("Chart.Refresh", self.playcommand, self, "Refresh")
		p("Chart.Graph", self.playcommand, self, "Graph")
	end,
	-- the wheel stopped on a chart: the slow reads (notes, replay, clear
	-- levels) one per frame, so no single frame waits for all of them
	HeavyCommand = function(self)
		self.heavyId = currentChartId()
		self.heavyStep = 1
		heavyStep(self)
	end,
	HeavyStepCommand = function(self)
		heavyStep(self)
	end,
	Def.Actor {
		Name = "HeavyTimer",
		WaitCommand = function(self)
			self.chart = currentChartId()
			self:stoptweening():sleep(0.08):queuecommand("Go")
		end,
		GoCommand = function(self)
			if currentChartId() ~= self.chart then
				return
			end
			self:GetParent():playcommand("Heavy")
		end,
	},
}

-- the O2Jam levels the wheel's rows wait for (Scripts/RXWheelO2.lua)
-- (a game that was already running when this script came doesn't have it)
if rxO2Wait == nil then
	dofile(THEME:GetCurrentThemeDirectory() .. "Scripts/RXWheelO2.lua")
end
t[#t + 1] = Def.ActorFrame {
	Name = "WheelO2",
	InitCommand = function(self)
		rxO2Clear()
		self:SetUpdateFunction(rxO2Work)
	end,
}

-- the wheel's scroll position: a 1px rail at the right edge and its thumb
do
	local top, h = 80, 820
	-- only an ActorFrame has an update function: the frame moves its thumb
	local f = Def.ActorFrame {
		InitCommand = function(self)
			self:xy(ecfnOX(), ecfnOY()):zoom(scale)
			self:SetUpdateFunction(function(af, delta)
				local scr = SCREENMAN:GetTopScreen()
				local wheel = scr and scr.GetMusicWheel and scr:GetMusicWheel()
				local thumb = af:GetChild("Thumb")
				if not wheel or not thumb then
					return
				end
				local n = wheel:GetNumItems()
				local pos = n > 1 and wheel:GetCurrentIndex() / (n - 1) or 0
				local want = top + (h - 48) * math.max(0, math.min(1, pos))
				-- glides to the wheel's place every frame instead of jumping
				-- there 20 times a second
				local y = af.thumbY or want
				local d = want - y
				if math.abs(d) < 0.5 then
					y = want
				else
					y = y + d * math.min(1, (delta or 0.016) * 18)
				end
				af.thumbY = y
				thumb:y(y)
			end)
		end,
	}
	f[#f + 1] = rxVLine(1912, top, h, rxColor("white", 0.1))
	f[#f + 1] = Def.Quad {
		Name = "Thumb",
		InitCommand = function(self)
			self:halign(0):valign(0):xy(1911, top):zoomto(3, 48):diffuse(rxColor("muted"))
		end,
	}
	t[#t + 1] = f
end

-- the chart preview is up
local previewUp = false
-- the panels: gone while the preview, a tab window or the options are up
local p = Def.ActorFrame {
	Name = "Panels",
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(scale)
	end,
	BeginCommand = function(self)
		previewUp = false
		self.options, self.lanes, self.away = false, false, false
		self:playcommand("ShowPanels")
	end,
	ChartPreviewOnMessageCommand = function(self)
		previewUp = true
		self:playcommand("ShowPanels")
	end,
	ChartPreviewOffMessageCommand = function(self)
		previewUp = false
		self:playcommand("ShowPanels")
	end,
	ShowPanelsCommand = function(self)
		self:visible(not previewUp and not (self.away and self.gone))
	end,
	-- the options (shiftoptions.lua), the lane window (ScreenBMSLanes) and the
	-- tab windows (Profile, Goals, Ranking...) take the place of the panels; the
	-- search tab types in the top bar
	RXOptionsMessageCommand = function(self, params)
		self.options = params.open
		self:playcommand("MakeRoom")
	end,
	RXLanesMessageCommand = function(self, params)
		self.lanes = params.open
		self:playcommand("MakeRoom")
	end,
	TabChangedMessageCommand = function(self)
		self:playcommand("MakeRoom")
	end,
	MakeRoomCommand = function(self)
		local tab = getTabIndex()
		local away = self.options or self.lanes or (tab ~= 0 and tab ~= 3)
		if away == self.away then
			return
		end
		self.away = away
		self:stoptweening()
		if away then
			self:decelerate(0.2):x(ecfnOX() - 60 * scale):diffusealpha(0):queuecommand("PanelsGone")
			return
		end
		self.gone = false
		self:playcommand("ShowPanels")
		self:sleep(0.06):decelerate(0.24):x(ecfnOX()):diffusealpha(1)
	end,
	PanelsGoneCommand = function(self)
		self.gone = true
		self:playcommand("ShowPanels")
	end,
}
t[#t + 1] = p

-- Poster: no boxes, a white rule under the headline and everything about the
-- chart on four columns below it, over the song's picture (the underlay draws
-- it). The play options are not here: they come up while Shift is held
-- (shiftoptions.lua), one quiet line at the bottom says what is picked.
local COL_W = 288
local COL = {L, L + COL_W, L + 2 * COL_W, L + 3 * COL_W}
local TEXT_W = COL_W - 16
-- one size step per kind
local BIG, SMALL, LABEL = 64, 32, 13

p[#p + 1] = rxBox(L - 20, 292, HW + 40, 2, rxColor("white", 0.9))

---------------------------------------------------------------------------
-- header: level and genre, the title big, subtitle, artist (the folder is in
-- the wheel). The song's picture is the screen's background; a click here
-- still opens the chart preview.
---------------------------------------------------------------------------

-- the music rate, only when it is not 1.0x
local function rateText()
	if data.rate and math.abs(data.rate - 1) > 0.001 then
		return getRateString(notShit.round(data.rate, 3))
	end
	return nil
end
p[#p + 1] = rxText(rxFont.heavy, RR, 101, 24, 1, 160, rateText, rxColor("slow"))
-- every table the chart is in (Scripts/RXTables.lua)
p[#p + 1] = rxText(rxFont.heavy, L, 100, 50, 0, HW - 400, stepsOnly(function()
	return rxChartTablesText and rxChartTablesText(data.steps, data.song) or nil
end), rxColor("lime"))
-- the genre at the right end, left of the rate when there is one
local genre = rxText(rxFont.semibold, RR, 102, 17, 1, 360, songOnly(function()
	return string.upper(data.song:GetGenre() or "")
end), rxColor("muted"))
do
	local refresh = genre.RefreshCommand
	genre.RefreshCommand = function(self)
		refresh(self)
		self:x(rateText() and RR - 120 or RR)
	end
end
p[#p + 1] = genre
p[#p + 1] = rxText(rxFont.black, L - 5, 192, 112, 0, HW, songOnly(function()
	return (data.song:GetDisplayMainTitle():gsub("[\r\n]+", " "))
end), rxColor("white"))
-- r9: the song's charts as a row of chips on the right of the artist line
-- (only when it has more than one): difficulty and meter, the picked one a
-- lime block. A click picks that chart.
local CHIP_W, CHIP_H, CHIP_GAP, CHIP_MAX = 66, 30, 4, 7
local function chartChips()
	local song = data.song
	if not song then
		return {}, 0
	end
	local all = song:GetChartsMatchingFilter() or {}
	if #all <= 1 then
		return {}, 0
	end
	local cur = 1
	for i, st in ipairs(all) do
		if st == data.steps then
			cur = i
		end
	end
	-- a window of CHIP_MAX around the picked one
	local first = math.max(1, math.min(cur - math.floor(CHIP_MAX / 2), #all - CHIP_MAX + 1))
	local shown = {}
	for i = first, math.min(#all, first + CHIP_MAX - 1) do
		shown[#shown + 1] = {steps = all[i], delta = i - cur}
	end
	return shown, #shown
end
local chipsWidth = 0
local chipRow = Def.ActorFrame {
	RefreshCommand = function(self)
		local shown, n = chartChips()
		chipsWidth = n > 0 and n * (CHIP_W + CHIP_GAP) or 0
		for i = 1, CHIP_MAX do
			local c = self:GetChild("Chip" .. i)
			local e = shown[i]
			if e then
				local x = RR - (n - i + 1) * (CHIP_W + CHIP_GAP) + CHIP_GAP
				c:visible(true):x(x)
				c:playcommand("Chip", e)
			else
				c:visible(false)
			end
		end
	end,
}
for i = 1, CHIP_MAX do
	local delta = 0
	chipRow[#chipRow + 1] = Def.ActorFrame {
		Name = "Chip" .. i,
		InitCommand = function(self)
			self:y(264 - CHIP_H / 2):visible(false)
		end,
		UIElements.QuadButton(1, 1) .. {
			InitCommand = function(self)
				self:halign(0):valign(0):zoomto(CHIP_W, CHIP_H)
			end,
			ChipCommand = function(self, e)
				delta = e.delta
				if e.delta == 0 then
					self:diffuse(rxColor("lime"))
				else
					self:diffuse(color("#0a0a0a")):diffusealpha(0.85)
				end
			end,
			MouseDownCommand = function(self, params)
				if params.event ~= "DeviceButton_left mouse button" or noTab() or delta == 0 then
					return
				end
				SCREENMAN:GetTopScreen():ChangeSteps(delta)
			end,
		},
		-- the difficulty's color as a bar along the bottom
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(1):y(CHIP_H):zoomto(CHIP_W, 3)
			end,
			ChipCommand = function(self, e)
				self:diffuse(byDifficulty(e.steps:GetDifficulty())):visible(e.delta ~= 0)
			end,
		},
		LoadFont("RX Heavy") .. {
			InitCommand = function(self)
				self:halign(0):xy(7, CHIP_H / 2):zoom(rxZoom("RX Heavy", 14)):maxwidth(26 / rxZoom("RX Heavy", 14))
			end,
			ChipCommand = function(self, e)
				local d = e.steps:GetDifficulty()
				self:settext(getShortDifficulty(d))
				self:diffuse(e.delta == 0 and color("#0a0a0a") or byDifficulty(d))
			end,
		},
		LoadFont("RX Heavy") .. {
			InitCommand = function(self)
				self:halign(1):xy(CHIP_W - 7, CHIP_H / 2):zoom(rxZoom("RX Heavy", 22)):maxwidth(32 / rxZoom("RX Heavy", 22))
			end,
			ChipCommand = function(self, e)
				self:settext(tostring(e.steps:GetMeter()))
				self:diffuse(e.delta == 0 and color("#0a0a0a") or rxColor("white"))
			end,
		},
	}
end
-- the artist line gives way to the chips
p[#p + 1] = LoadFont("RX SemiBold") .. {
	InitCommand = function(self)
		local z = rxZoom("RX SemiBold", 22)
		self:xy(L, 264):halign(0):valign(0.5):zoom(z):diffuse(rxColor("text")):maxwidth(HW / z)
	end,
	RefreshCommand = function(self)
		if not data.song then
			self:settext("")
			return
		end
		local a = data.song:GetDisplayArtist() or ""
		local sub = data.song:GetDisplaySubTitle() or ""
		if sub ~= "" then
			a = a .. "    " .. sub
		end
		-- O2Jam charts: who made the chart (the OJN header's noter field)
		if data.steps and isO2JamSteps and isO2JamSteps(data.steps) then
			local who = data.steps:GetAuthorCredit() or ""
			if who == "" then
				who = data.song:GetOrTryAtLeastToGetSimfileAuthor() or ""
				if who == "Author Unknown" then
					who = ""
				end
			end
			if who ~= "" then
				a = a .. "    chart by " .. who
			end
		end
		local z = rxZoom("RX SemiBold", 22)
		local _, n = chartChips()
		local room = n > 0 and HW - n * (CHIP_W + CHIP_GAP) - 24 or HW
		self:maxwidth(room / z):settext(a)
	end,
}
p[#p + 1] = chipRow

-- a click on the title types it into the search (overlay/ecfnsearch.lua shows it)
local function searchTitle()
	local song = GAMESTATE:GetCurrentSong()
	if not song then
		return
	end
	local title = (song:GetDisplayMainTitle():gsub("[\r\n]+", " "))
	MESSAGEMAN:Broadcast("SetSearchString", {searchstring = title})
	local top = SCREENMAN:GetTopScreen()
	local wheel = top and top.GetMusicWheel and top:GetMusicWheel()
	if wheel then
		wheel:SongSearch(title)
	end
end
local function togglePreview(event)
	if event == "DeviceButton_left mouse button" then
		MESSAGEMAN:Broadcast("ECFNTogglePreview")
	end
end
-- genre and subtitle/artist rows toggle the preview, the title row searches
p[#p + 1] = rxClick(L, 76, HW, 66, togglePreview, noTab)
p[#p + 1] = rxClick(L, 142, HW, 98, function(event)
	if event == "DeviceButton_left mouse button" then
		searchTitle()
	end
end, noTab)
p[#p + 1] = rxClick(L, 240, HW, 44, togglePreview, noTab)

---------------------------------------------------------------------------
-- facts: BPM, notes, length, total
---------------------------------------------------------------------------

do
	local facts = {
		{"BPM", stepsOnly(function()
			if data.minBpm and data.minBpm ~= data.maxBpm then
				return data.minBpm .. "–" .. data.maxBpm
			end
			return fmtInt(data.maxBpm)
		end)},
		{"NOTES", stepsOnly(function() return fmtInt(data.judged) end)},
		{"TIME", stepsOnly(function()
			return data.length and string.format("%d:%02d", math.floor(data.length / 60), data.length % 60)
		end)},
		{"TOTAL", stepsOnly(function() return data.total and fmtInt(data.total) or "–" end)},
	}
	for i, f in ipairs(facts) do
		p[#p + 1] = rxText(rxFont.heavy, COL[i], 328, SMALL, 0, TEXT_W, f[2], rxColor("white"))
		p[#p + 1] = rxText(rxFont.heavy, COL[i], 356, LABEL, 0, TEXT_W, stepsOnly(function() return f[1] end), rxColor("muted"))
	end
	p[#p + 1] = rxHLine(L, 380, HW, rxColor("white", 0.08)) .. {
		RefreshCommand = function(self)
			self:visible(data.steps ~= nil)
		end,
	}
end

---------------------------------------------------------------------------
-- the ranking site's board of the chart under the wheel: your place, who is
-- next, and the best play for a chart you have not played
---------------------------------------------------------------------------

-- the Rivals window's data (rivals7k.lua), its list is shared
BMSRivals = BMSRivals or {mode = "passed", vsSide = "ahead"}

local site = {}
do
	local RK = BMSRanking

	local function online()
		return RK ~= nil and RK.available ~= nil and RK.available()
	end

	-- the rows, nil while the site answers, when it can't, and while the
	-- wheel moves
	function site.board()
		local b = site.loaded
		if not b or b.err or not data.steps or site.steps ~= data.steps or #b.rows == 0 then
			return nil
		end
		return b
	end

	function site.rate(row)
		return RK.rate(site.board(), row, RK.chartNotes())
	end

	-- "25 EX", on O2Jam the difference of the DMJam scores
	local function gap(a, b)
		local d = math.abs(a.ex - b.ex)
		if d == 0 then
			return "TIED", "WITH "
		end
		return data.o2jam and string.format("%.3f", d / 1000) or d .. " EX"
	end

	-- the two cells under the score: {value, label} each, or nil
	function site.place()
		local b = site.board()
		if not b then
			return nil
		end
		local players = math.max(b.players or 0, #b.rows)
		if b.me then
			return {"#" .. b.me.rank .. " of " .. players, "ON THE SITE"}
		end
		return {players .. (players == 1 and " player" or " players"), "ON THE SITE"}
	end
	function site.next()
		local b = site.board()
		if not b then
			return nil
		end
		if not b.me then
			-- without a score of yours the best one is up in its place
			return data.bestEx and {site.rate(b.rows[1]), "BEST, " .. b.rows[1].name} or nil
		end
		local ahead = b.rows[b.me.rank - 1]
		local other = ahead or b.rows[b.me.rank + 1]
		if not other then
			return nil
		end
		local text, with = gap(b.me, other)
		return {text, (with or (ahead and "BEHIND " or "AHEAD OF ")) .. other.name}
	end

	p[#p + 1] = Def.Actor {
		-- the wheel stopped on a chart (it is read by then). A board that was
		-- here already comes at once, the site is only asked once the wheel
		-- has rested for a moment.
		HeavyCommand = function(self)
			self:stoptweening()
			site.steps, site.loaded = data.steps, nil
			site.key = getBMSSiteChartKey(data.steps)
			if not site.key or not online() then
				return
			end
			if RK.cache[site.key] then
				self:playcommand("Ask")
			else
				self:sleep(0.5):queuecommand("Ask")
			end
		end,
		AskCommand = function(self)
			if site.steps ~= data.steps or not site.key then
				return
			end
			site.loaded = RK.chart(site.key)
			if site.loaded then
				self:GetParent():playcommand("Refresh")
			end
		end,
		BMSBoardLoadedMessageCommand = function(self, params)
			if params and params.chartkey == site.key and RK.cache[site.key] then
				site.loaded = RK.cache[site.key].board
				self:GetParent():playcommand("Refresh")
			end
		end,
		BMSLoginChangedMessageCommand = function(self)
			self:playcommand("Heavy")
		end,
		BMSScoreUploadedMessageCommand = function(self)
			self:playcommand("Heavy")
		end,
	}
end

---------------------------------------------------------------------------
-- the four big ones: how hard the chart is to EASY and to HARD clear, your
-- best score, your lamp
---------------------------------------------------------------------------

do
	local y = 428
	local labelY = 472

	-- good enough rating: on the scale of the chart's table, or the one
	-- picked with a click
	local function stars(v, prefix)
		if v == nil then
			return "–"
		end
		return BMSLevelText(v, prefix)
	end
	p[#p + 1] = rxText(rxFont.heavy, COL[1], y, BIG, 0, TEXT_W, stepsOnly(function()
		if data.o2jam then
			return data.o2Level and string.format("%.1f", data.o2Level) or nil
		end
		return stars(data.easyClear, data.clearPrefix)
	end), rxColor("easy"))
	p[#p + 1] = rxText(rxFont.heavy, COL[1], labelY, LABEL, 0, TEXT_W, stepsOnly(function()
		if data.o2jam then
			return data.o2Level and "O2JAM LEVEL" or nil
		end
		return "EASY CLEAR"
	end), rxColor("muted"))
	p[#p + 1] = rxText(rxFont.heavy, COL[2], y, BIG, 0, TEXT_W, stepsOnly(function()
		if data.o2jam then
			return nil
		end
		return stars(data.hardClear, data.hardPrefix)
	end), rxColor("#ff4545"))
	p[#p + 1] = rxText(rxFont.heavy, COL[2], labelY, LABEL, 0, TEXT_W, stepsOnly(function()
		return not data.o2jam and "HARD CLEAR" or nil
	end), rxColor("muted"))
	-- a click gives another table's scale: left forward, right back
	local scaleNames = {insane = "insane (sp)", satellite = "Satellite (sl)", stella = "Stella (st)", overjoy = "Overjoy (oj)"}
	p[#p + 1] = rxClick(L, 390, 2 * COL_W - 16, 94, function(event)
		local dir
		if event == "DeviceButton_left mouse button" then
			dir = 1
		elseif event == "DeviceButton_right mouse button" then
			dir = -1
		end
		if not dir or not cycleBMSClearScale or not data.steps or data.o2jam then
			return
		end
		local s = cycleBMSClearScale(dir)
		SCREENMAN:SystemMessage("Clear ratings on " .. (s and scaleNames[s] or "the chart's own table") .. " scale")
		MESSAGEMAN:Broadcast("BMSClearScaleChanged")
	end, noTab)

	-- the best score as a rate (DMJam score on O2Jam). A chart you have not
	-- played shows a dash (the site's best used to stand here, it read as yours).
	p[#p + 1] = rxText(rxFont.heavy, COL[3], y, BIG, 0, TEXT_W, stepsOnly(function()
		if data.bestEx then
			if data.o2jam then
				return string.format("%.3f", data.bestEx / 1000)
			end
			return string.format("%.2f%%", math.max(data.bestEx, 0) / data.maxEx * 100)
		end
		return "–"
	end), function()
		return data.bestEx and rxColor("white") or rxColor("#7a7a7a")
	end)
	-- the DJ level and the way to the next one, the O2Jam grade
	local djNames = {"AAA", "AA", "A", "B", "C", "D", "E", "F"}
	p[#p + 1] = rxText(rxFont.heavy, COL[3], labelY, LABEL, 0, TEXT_W, stepsOnly(function()
		if not data.bestEx then
			return "NO SCORE YET"
		end
		if data.o2jam then
			return "GRADE " .. (data.grade or "")
		end
		return string.format("%s   %s %+d", djNames[data.dj], data.dj == 1 and "MAX" or djNames[data.dj - 1], data.bestEx - data.nextEx)
	end), rxColor("muted"))

	-- the lamp as a block of its color
	local LAMP_H = 48
	p[#p + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):xy(COL[4], y):zoomto(COL_W, LAMP_H)
		end,
		RefreshCommand = function(self)
			local lamp = data.lamp or 0
			self:visible(data.steps ~= nil):diffuse(rxLampColor(lamp))
			-- PERFECT and MAX shimmer like on LR2
			if lamp >= 9 then
				self:diffuseshift():effectcolor1(rxLampColor(lamp)):effectcolor2(color("#ffffff")):effectperiod(1)
			else
				self:stopeffect()
			end
		end,
	}
	p[#p + 1] = rxText(rxFont.black, COL[4] + COL_W / 2, y, 38, 0.5, COL_W - 24, stepsOnly(function()
		return rxLampLabel(data.lamp)
	end), function()
		return rxLampTextColor(data.lamp or 0)
	end)

	-- a click on the score or the lamp opens the result screen of the best
	-- score (only when the game kept its replay data, that screen needs it),
	-- the whole board on a chart you have not played
	local function canView()
		return data.best ~= nil and data.best.HasReplayData ~= nil and data.best:HasReplayData()
	end
	local over = false
	local viewText = rxText(rxFont.heavy, COL[4], labelY, LABEL, 0, TEXT_W, stepsOnly(function()
		return canView() and "VIEW RESULT" or "LAMP"
	end), function()
		return over and canView() and rxColor("lime") or rxColor("muted")
	end)
	viewText.RXResultHoverMessageCommand = function(self)
		self:playcommand("Refresh")
	end
	p[#p + 1] = viewText
	p[#p + 1] = rxClick(COL[3], 390, 2 * COL_W, 94, function(event)
		if event ~= "DeviceButton_left mouse button" then
			return
		end
		if canView() then
			SCREENMAN:GetTopScreen():ShowEvalScreenForScore(data.best)
		elseif not data.best then
			site.open()
		end
	end, noTab) .. {
		MouseOverCommand = function()
			over = true
			MESSAGEMAN:Broadcast("RXResultHover")
		end,
		MouseOutCommand = function()
			over = false
			MESSAGEMAN:Broadcast("RXResultHover")
		end,
	}
end

-- the Ranking window with the whole board of the chart
function site.open()
	if not site.board() then
		return
	end
	local from = getTabIndex()
	BMSRankingMode = "ir"
	setTabIndex(10)
	MESSAGEMAN:Broadcast("TabChanged", {from = from, to = 10})
end

---------------------------------------------------------------------------
-- notes per second (long notes and mines stacked, the BPM line)
---------------------------------------------------------------------------

do
	local gx, gy, gw, gh = L, 498, HW, 72
	p[#p + 1] = rxHLine(gx, gy + gh, gw, rxColor("line2")) .. {
		RefreshCommand = function(self)
			self:visible(data.steps ~= nil)
		end,
	}
	local noteColor = rxColor("text", 0.7)
	local longColor = rxColor("dim")
	local mineColor = rxColor("pr")
	local bpmColor = rxColor("exhard")
	local graph = rxQuads(gx, gy, "Graph", function(v)
		local d = data.density
		if not d then
			return
		end
		local n = #d.nps
		local bars = math.min(n, 240)
		local bw = gw / bars
		local sums, cnt = {}, {}
		for i = 1, bars do
			sums[i] = {0, 0, 0}
			cnt[i] = 0
		end
		for i = 1, n do
			local b = math.min(bars, math.floor((i - 1) / n * bars) + 1)
			local long = d.longs[i] or 0
			sums[b][1] = sums[b][1] + d.nps[i] - long
			sums[b][2] = sums[b][2] + long
			sums[b][3] = sums[b][3] + (d.mines[i] or 0)
			cnt[b] = cnt[b] + 1
		end
		local top = math.max(data.peak, 10)
		local cols = {noteColor, longColor, mineColor}
		for i = 1, bars do
			local y = gh
			for j = 1, 3 do
				local h = sums[i][j] / math.max(cnt[i], 1) / top * gh
				if h > 0 then
					rxQuad(v, (i - 1) * bw, y - h, i * bw - 1, y, cols[j])
					y = y - h
				end
			end
		end
		local line = data.bpmLine
		if line and data.minBpm and data.maxBpm and data.maxBpm > data.minBpm then
			local lo, hi = math.huge, -math.huge
			for i = 1, n do
				lo = math.min(lo, line[i])
				hi = math.max(hi, line[i])
			end
			if hi > lo then
				for i = 1, n do
					local r = (line[i] - lo) / (hi - lo)
					local y = gh * (0.9 - 0.8 * r)
					rxQuad(v, (i - 1) / n * gw, y - 1, i / n * gw, y + 1, bpmColor)
				end
			end
		end
	end)
	graph.RefreshCommand = function(self)
		if not data.density then
			self:visible(false)
		end
	end
	p[#p + 1] = graph
end

---------------------------------------------------------------------------
-- under the graph: the pattern most of the chart's hard notes are in (and a
-- second one when it is close), your place on the site and who is next
---------------------------------------------------------------------------

do
	local y, labelY = 608, 636
	local function skillset(i)
		return not data.o2jam and data.skillsets and data.skillsets[i] or nil
	end
	for i = 1, 2 do
		p[#p + 1] = rxText(rxFont.heavy, COL[i], y, SMALL, 0, TEXT_W, stepsOnly(function()
			local s = skillset(i)
			return s and string.format("%s %d%%", s.name, math.floor(s.share * 100 + 0.5)) or nil
		end), function()
			local s = skillset(i)
			return s and getBMSPatternColor and rxColor(getBMSPatternColor(s.key)) or rxColor("text")
		end)
	end
	p[#p + 1] = rxText(rxFont.heavy, COL[1], labelY, LABEL, 0, TEXT_W, stepsOnly(function()
		return skillset(1) and "MAIN SKILLSET" or nil
	end), rxColor("muted"))
	for i, get in ipairs({site.place, site.next}) do
		p[#p + 1] = rxText(rxFont.heavy, COL[i + 2], y, SMALL, 0, TEXT_W, stepsOnly(function()
			local cell = get()
			return cell and cell[1] or nil
		end), rxColor("white"))
		p[#p + 1] = rxText(rxFont.heavy, COL[i + 2], labelY, LABEL, 0, TEXT_W, stepsOnly(function()
			local cell = get()
			return cell and cell[2] or nil
		end), rxColor("muted"))
	end
	p[#p + 1] = rxClick(COL[3], 586, 2 * COL_W, 62, function(event)
		if event == "DeviceButton_left mouse button" then
			site.open()
		end
	end, noTab)
end

---------------------------------------------------------------------------
-- the picked options in one line. Holding Shift, or a click on the line,
-- brings them up (shiftoptions.lua); what was changed there lights up here.
---------------------------------------------------------------------------

local function twoSides()
	return hasBMSArrange2P() and isBMSDoubleStyle(GAMESTATE:GetCurrentStyle())
end

do
	local y = 978
	-- {the option's kind, text}, left to right
	local function parts()
		local out = {}
		local function add(kind, text)
			out[#out + 1] = {kind, text}
		end
		local lanes = getBMSArrangeText()
		if getBMSOption("Arrange") == 1 then
			lanes = "Lanes off"
		end
		if data.o2jam then
			add("Arrange", lanes)
			add("LNMod", "LN " .. getBMSOptionName("LNMod"))
			if getBMSLNValue() then
				add("LNValue", getBMSLNValueText())
			end
			add("JudgeRank", "Judge O2Jam")
		else
			if twoSides() then
				add("Arrange", "1P " .. getBMSArrangeText())
				add("Arrange2P", "2P " .. getBMSArrange2PText())
				if getBMSFlip() then
					add("Flip", "Flip")
				end
			else
				add("Arrange", lanes)
			end
			add("Gauge", getBMSOptionName("Gauge"))
			if not getBMSAutoShift() then
				add("AutoShift", "No auto shift")
			elseif getBMSMinGauge() > 1 then
				add("AutoShift", "Auto shift, min " .. getBMSOptionName("Gauge", getBMSMinGauge()))
			else
				add("AutoShift", "Auto shift")
			end
			add("JudgeRank", "Judge " .. getBMSJudgeRankName())
		end
		add("PlayMode", "Mode " .. getBMSPlayModeText(data.steps))
		-- SV only when on (Scripts/BMSScrollSV.lua)
		if getBMSSV and getBMSSV() then
			add("SV", "SV")
		end
		return out
	end

	local MAX_PARTS = 8
	-- up to the keys on the right (play options, settings)
	local ROOM = 740
	local textColor = color("#d8d8d8")
	local kinds = {}
	local line = Def.ActorFrame {
		InitCommand = function(self)
			self:xy(L, y)
		end,
		RefreshCommand = function(self)
			local list = parts()
			local z = rxZoom(rxFont.semibold, 19)
			local x = 0
			for i = 1, MAX_PARTS do
				local f = self:GetChild("Part" .. i)
				local part = list[i]
				kinds[i] = part and part[1]
				f:visible(part ~= nil)
				if part then
					local text = f:GetChild("Text")
					text:settext(part[2])
					local w = text:GetWidth() * z
					f:x(x):GetChild("Glow"):zoomto(w + 16, 30)
					x = x + w + 34
				end
			end
			-- two sides have more to say
			self:zoom(math.min(1, ROOM / math.max(x, 1)))
		end,
		RXOptionsMessageCommand = function(self, params)
			if params.open then
				return
			end
			for i = 1, MAX_PARTS do
				if kinds[i] and params.changed and params.changed[kinds[i]] then
					self:GetChild("Part" .. i):playcommand("Light")
				end
			end
		end,
	}
	for i = 1, MAX_PARTS do
		line[#line + 1] = Def.ActorFrame {
			Name = "Part" .. i,
			Def.Quad {
				Name = "Glow",
				InitCommand = function(self)
					self:halign(0):x(-8):diffuse(rxColor("lime", 0))
				end,
				LightCommand = function(self)
					self:stoptweening():diffusealpha(1):sleep(0.7):linear(0.4):diffusealpha(0)
				end,
			},
			LoadFont(rxFont.semibold) .. {
				Name = "Text",
				InitCommand = function(self)
					self:halign(0):zoom(rxZoom(rxFont.semibold, 19)):diffuse(textColor)
				end,
				LightCommand = function(self)
					self:stoptweening():diffuse(color("#0a0a0a")):sleep(0.7):linear(0.4):diffuse(textColor)
				end,
			},
		}
	end
	p[#p + 1] = line

	-- a key, an outline with its name in it
	local function key(kx, kw, name)
		local ky, kh = y - 14, 28
		local edge = rxColor("dim")
		p[#p + 1] = rxBox(kx, ky, kw, 1.5, edge)
		p[#p + 1] = rxBox(kx, ky + kh - 1.5, kw, 1.5, edge)
		p[#p + 1] = rxBox(kx, ky, 1.5, kh, edge)
		p[#p + 1] = rxBox(kx + kw - 1.5, ky, 1.5, kh, edge)
		p[#p + 1] = rxLabel(rxFont.heavy, kx + kw / 2, y, 14, 0.5, name, color("#b8b8b8"))
	end
	p[#p + 1] = rxLabel(rxFont.normal, 926, y, 16, 1, "hold for options", rxColor("muted"))
	key(940, 70, "SHIFT")
	-- the game's settings (ScreenSelectMusic overlay/settings.lua)
	p[#p + 1] = rxLabel(rxFont.normal, 1102, y, 16, 1, "settings", rxColor("muted"))
	key(1116, 84, "CTRL+O")
	p[#p + 1] = rxClick(L - 20, y - 24, 1030 - L, 48, function(event)
		if event == "DeviceButton_left mouse button" then
			MESSAGEMAN:Broadcast("RXOptionsToggle")
		end
	end, noTab)
	p[#p + 1] = rxClick(1030, y - 24, RR + 20 - 1030, 48, function(event)
		if event == "DeviceButton_left mouse button" then
			MESSAGEMAN:Broadcast("RXSettingsToggle")
		end
	end, noTab)
end

-- the options themselves, over the panels
t[#t + 1] = LoadActor("shiftoptions.lua", {
	data = function()
		return data
	end,
	dp = twoSides,
	preview = function()
		return previewUp
	end,
})

-- Enter in the lane picker: start the song with the picked lanes once the
-- picker has closed
t[#t + 1] = Def.Actor {
	BMSLanesStartMessageCommand = function(self)
		self:stoptweening():sleep(0.1):queuecommand("BMSLanesGo")
	end,
	BMSLanesGoCommand = function(self)
		local top = SCREENMAN:GetTopScreen()
		if top and top:GetName() == "ScreenSelectMusic" and top.SelectCurrent then
			top:SelectCurrent()
		elseif top and top:GetName() == "ScreenBMSLanes" then
			self:sleep(0.05):queuecommand("BMSLanesGo")
		end
	end,
}

return t
