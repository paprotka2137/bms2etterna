-- 7k result screen laid out like the beatoraja ECFN skin (RESULT/result.lua).
-- Everything is placed in the skin's 1920x1080 space and the whole frame is
-- scaled to the screen. The skin counts y from the bottom, top() converts it.

-- the theme directory comes without the leading slash, and a path without it
-- is taken as relative to this file
local dir = THEME:GetCurrentThemeDirectory()
if dir:sub(1, 1) ~= "/" then
	dir = "/" .. dir
end
dir = dir .. "BGAnimations/ScreenEvaluation decorations/ecfn/"
local W, H = 1920, 1080
local scale = ecfnScale()

local function top(y, h)
	return H - y - h
end

---------------------------------------------------------------------------
-- score data
---------------------------------------------------------------------------

local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats()
-- the play just finished is on the stage stats, the most recent score is the
-- fallback for replays and old score views
local score = pss:GetHighScore()
if score == nil or score:GetScoreKey() == "" then
	score = SCOREMAN:GetMostRecentScore() or SCOREMAN:GetTempReplayScore()
end
local song = GAMESTATE:GetCurrentSong()
local steps = GAMESTATE:GetCurrentSteps()
local isCurrentPlay = pss:GetHighScore() ~= nil and score:GetScoreKey() == pss:GetHighScore():GetScoreKey()

-- The judge rank the result is shown on: the one played, or another one
-- picked with [ / ] or a click on the play options; it opens on the chart's own (default.lua builds this
-- file once per judge rank). Scores are judged again from their replays
-- (HighScore::RejudgeBMS); the gauge and the clear it gave stay the play's,
-- they went by the chart's own #RANK.
local playedRank = getBMSJudgeRankIndexFromScore(score)
local chartRank = getBMSChartJudgeRank(steps)
BMSResultView = BMSResultView or {}
local rebuilt = BMSResultView.rebuilt == true
local canRejudge = score.GetBMSRejudge ~= nil and not isO2JamScore(score) and
	not string.lower(score:GetModifiers() or ""):find("classgauge", 1, true)
if not rebuilt then
	-- a score without a replay can only be shown as it was played
	if canRejudge then
		canRejudge = score:GetBMSRejudge(playedRank == 1 and 2 or 1) ~= nil
	end
	BMSResultView.played = playedRank
	BMSResultView.chart = chartRank
	BMSResultView.enabled = canRejudge
end
local viewRank = playedRank
if canRejudge then
	viewRank = BMSResultView.rank or chartRank or playedRank
end
BMSResultView.current = viewRank

local rejudged = {}
-- a score's judgments on the shown rank, nil when they are its own
local function viewTNS(s)
	if not canRejudge or isO2JamScore(s) or getBMSJudgeRankIndexFromScore(s) == viewRank then
		return nil
	end
	local k = s:GetScoreKey()
	if rejudged[k] == nil then
		rejudged[k] = s:GetBMSRejudge(viewRank) or false
	end
	return rejudged[k] or nil
end

local function tns(s, x)
	local r = viewTNS(s)
	if r then
		return r["TapNoteScore_" .. x] or 0
	end
	return s:GetTapNoteScore("TapNoteScore_" .. x)
end

local function maxCombo(s)
	local r = viewTNS(s)
	return r and r.MaxCombo or s:GetMaxCombo()
end

-- LR2 judgments of a score: PGREAT GREAT GOOD BAD POOR
local function judgeCounts(s)
	return {tns(s, "W1"), tns(s, "W2"), tns(s, "W3"), tns(s, "W4") + tns(s, "W5"), tns(s, "Miss")}
end

-- O2Jam scores are compared by their DMJam score, kept in thousandths
local function exScore(s)
	if isO2JamScore(s) then
		return math.floor(getO2JamScore(s) * 1000 + 0.5)
	end
	local c = judgeCounts(s)
	return c[1] * 2 + c[2]
end

local function missCount(s)
	-- the judged notes stay the same, only BADs come and go
	local r = viewTNS(s)
	if r then
		return getBMSMissCount(s) + r.TapNoteScore_W4 - s:GetTapNoteScore("TapNoteScore_W4")
	end
	return getBMSMissCount(s)
end

-- O2Jam charts play by O2Jam rules: COOL GOOD BAD MISS, DMJam score and
-- O2Jam grade, a long note is judged twice (head and tail)
local o2jam = isO2JamScore(score)

local counts = judgeCounts(score)
-- the score keeps its empty POORs; a score opened again from the list has a
-- player stage stats rebuilt from the replay, which has none of them
local emptyPoors = score:GetEmptyPoorCount()
if isCurrentPlay then
	emptyPoors = math.max(emptyPoors, pss:GetEmptyPoorCount())
end
local notes = counts[1] + counts[2] + counts[3] + counts[4] + counts[5]
do
	local possible = pss:GetRadarPossible():GetValue("RadarCategory_Notes")
	if o2jam and possible then
		possible = possible + (pss:GetRadarPossible():GetValue("RadarCategory_Holds") or 0)
	end
	if possible and possible > notes then
		notes = possible
	end
end
local maxEx = math.max(notes * 2, 1)
local curEx = exScore(score)
local curMiss = missCount(score)

-- DJ levels are ninths of the max EX score: index 1 AAA .. 8 F
local function djLevel(ex)
	local r = ex / maxEx
	for i = 1, 7 do
		if r >= (9 - i) / 9 then
			return i
		end
	end
	return 8
end
local function djBorder(i)
	return math.ceil(maxEx * (9 - i) / 9)
end

local function scoreGaugeName(s)
	local mods = string.lower(s:GetModifiers() or "")
	-- the O2Jam hard gauge is drawn as a survival gauge
	if mods:find("o2jamhard", 1, true) then
		return "Hard"
	end
	-- a dan course song (course gauge) is drawn as the nearest survival
	-- gauge; the course result panel shows the real course gauge
	if mods:find("exhardclassgauge", 1, true) then
		return "ExHard"
	elseif mods:find("classgauge", 1, true) then
		return "Hard"
	elseif mods:find("deathgauge", 1, true) then
		return "Death"
	elseif mods:find("exhardgauge", 1, true) then
		return "ExHard"
	elseif mods:find("hardgauge", 1, true) then
		return "Hard"
	elseif mods:find("easygauge", 1, true) then
		return "Easy"
	end
	return "Groove"
end

-- frame of the ECFN clear lamp sheet:
-- 0 NO PLAY 1 FAILED 4 E-CLEAR 5 CLEAR 6 H-CLEAR 7 EXH-CLEAR 8 F-COMBO 9 PERFECT 10 MAX
-- a replay's result: the engine marks the replay's own score failed (a
-- replay counts as autoplay), its lamp is the one of the score replayed
local function replayedScore(s)
	if s == nil or REPLAYS == nil or
		GAMESTATE:GetPlayerState():GetPlayerController() ~= "PlayerController_Replay" then
		return s
	end
	local cur = STATSMAN:GetCurStageStats():GetPlayerStageStats():GetHighScore()
	if cur == nil or cur:GetScoreKey() ~= s:GetScoreKey() then
		return s
	end
	local r = REPLAYS:GetActiveReplay()
	local key, ck = r and r:GetScoreKey(), r and r:GetChartKey()
	for _, t in pairs(key and ck and SCOREMAN:GetScoresByKey(ck) or {}) do
		for _, o in ipairs(t:GetScores()) do
			if o:GetScoreKey() == key then
				return o
			end
		end
	end
	return s
end

local function lampFrame(s)
	if s == nil then
		return 0
	end
	local lamp = getBMSLampFromScore(replayedScore(s))
	-- a full combo comes and goes with the judge rank, the clear doesn't
	local r = viewTNS(s)
	if r and lamp ~= 6 then
		local breaks = r.TapNoteScore_W4 + r.TapNoteScore_W5 + r.TapNoteScore_Miss +
			s:GetHoldNoteScore("HoldNoteScore_LetGo") + s:GetHoldNoteScore("HoldNoteScore_MissedHold")
		if breaks == 0 then
			lamp = 1
		elseif lamp == 1 then
			lamp = getBMSGaugeLamp(s)
		end
	end
	if lamp == 6 then
		return 1
	elseif lamp == 1 then
		local c = judgeCounts(s)
		if c[3] + c[4] + c[5] == 0 then
			return c[2] == 0 and 10 or 9
		end
		return 8
	elseif lamp == 2 then
		return 7
	elseif lamp == 3 then
		return 6
	elseif lamp == 4 then
		return 5
	end
	return 4
end

-- the previous best on this chart, from every other score at 1.0x or faster
local best = {ex = nil, miss = nil, lamp = 0, score = nil}
local localScores = {}
do
	local rates = SCOREMAN:GetScoresByKey(steps:GetChartKey())
	-- the plays compared with this one: the same rules (BMS / O2Jam) and the
	-- same rate as it
	local myRate, myO2 = score:GetMusicRate(), isO2JamScore(score)
	if rates then
		for _, hsl in pairs(rates) do
			for _, s in ipairs(hsl:GetScores()) do
				local same = not bmsScoreInView or bmsScoreInView(s, steps, myRate, myO2)
				if same then
					localScores[#localScores + 1] = s
				end
				if same and s:GetScoreKey() ~= score:GetScoreKey() then
					local ex = exScore(s)
					if best.ex == nil or ex > best.ex then
						best.ex = ex
						best.score = s
					end
					local m = missCount(s)
					if lampFrame(s) > 1 and (best.miss == nil or m < best.miss) then
						best.miss = m
					end
					best.lamp = math.max(best.lamp, lampFrame(s))
				end
			end
		end
	end
	local found = false
	local replayed = replayedScore(score)
	for i, s in ipairs(localScores) do
		if s:GetScoreKey() == score:GetScoreKey() then
			found = true
		elseif replayed ~= score and s:GetScoreKey() == replayed:GetScoreKey() then
			-- a replay's result takes the place of the score replayed, it
			-- is not a score of its own
			localScores[i] = score
			found = true
		end
	end
	if not found then
		localScores[#localScores + 1] = score
	end
	table.sort(localScores, function(a, b)
		local ea, eb = exScore(a), exScore(b)
		if ea ~= eb then
			return ea > eb
		end
		return a:GetDate() < b:GetDate()
	end)
end

local curLamp = lampFrame(score)
local cleared = curLamp ~= 1
local curRank = djLevel(curEx)
if o2jam then
	-- O2Jam grade on the DJ level scale, for the background pictures
	local g = getO2JamGrade(getO2JamScore(score))
	curRank = ({P = 1, SS = 1, S = 2, A = 3, B = 4, C = 5, D = 6})[g] or 8
end
local bestRank = best.ex and djLevel(best.ex) or nil
-- target: the AAA border, or MAX once AAA is reached
local targetEx = curRank == 1 and maxEx or djBorder(1)

-- LR2 windows the score was judged on, and fast/slow per judgment from the replay
local judgeRank = viewRank
local windows = getBMSWindowsMs(judgeRank)
-- the gauge went by the chart's own #RANK (the picked one for a chart
-- without one). Another judge rank shows the gauge as it would have gone on
-- that rank: the play replayed from its replay with the notes judged there.
local gaugeRank = chartRank or playedRank
local gaugeOnPlayedRank = not canRejudge or viewRank == gaugeRank
local gaugeViewRank = gaugeOnPlayedRank and gaugeRank or viewRank
local gaugeWindows = getBMSWindowsMs(gaugeViewRank)
local finalSecond = math.max(steps:GetLastSecond(), 1)
local td = steps:GetTimingData()
-- O2Jam windows follow the bpm: each note by its own, the graphs by the
-- chart's starting bpm
local function o2jamWindowsAt(beat)
	return getO2JamWindowsMs(td:GetBPMAtBeat(beat or 0), score:GetMusicRate())
end
if o2jam then
	windows = o2jamWindowsAt(0)
end
local taps = {} -- {time, offset, judgment 1-5, judgment for the gauge 1-5}
local fast = {0, 0, 0, 0, 0, 0}
local slow = {0, 0, 0, 0, 0, 0}
local function offsetJudgment(o, w)
	local a = math.abs(o)
	w = w or windows
	for i = 1, 4 do
		if a <= w[i] then
			return i
		end
	end
	return 5
end
do
	local replay = score:GetReplay()
	replay:LoadAllData()
	local dvt = replay:GetOffsetVector() or {}
	local nrt = replay:GetNoteRowVector() or {}
	local types = replay:GetTapNoteTypeVector() or {}
	for i, o in ipairs(dvt) do
		local ty = types[i]
		if ty == nil or ty == "TapNoteType_Tap" or ty == "TapNoteType_HoldHead" or ty == "TapNoteType_Lift" then
			local j = offsetJudgment(o, o2jam and nrt[i] and o2jamWindowsAt(nrt[i] / 48) or nil)
			local t = nrt[i] and td:GetElapsedTimeFromNoteRow(nrt[i]) or 0
			taps[#taps + 1] = {t, o, j, o2jam and j or offsetJudgment(o, gaugeWindows), ty == "TapNoteType_HoldHead"}
			-- missed notes went by, beatoraja counts them as late
			if j == 5 or o > 0 then
				slow[j] = slow[j] + 1
			elseif o < 0 then
				fast[j] = fast[j] + 1
			end
		end
	end
	-- LR2: a long note let go before its end is one BAD whatever its head
	-- got (Player.cpp; the totals count it so): it moves from its head's
	-- judgment to a FAST BAD, let go early. O2Jam judges its tails apart.
	if not o2jam then
		local trk = replay:GetTrackVector() or {}
		local heads = {}
		for i in ipairs(dvt) do
			if types[i] == "TapNoteType_HoldHead" and trk[i] and nrt[i] then
				heads[trk[i]] = heads[trk[i]] or {}
				table.insert(heads[trk[i]], i)
			end
		end
		for _, h in pairs(heads) do
			table.sort(h, function(a, b) return nrt[a] < nrt[b] end)
		end
		local moved = {}
		for _, d in ipairs(replay:GetHoldNoteVector() or {}) do
			local head
			for _, i in ipairs(heads[d.track] or {}) do
				if nrt[i] > d.row then
					break
				end
				head = i
			end
			if head and not moved[head] then
				moved[head] = true
				local o = dvt[head]
				local j = offsetJudgment(o, nil)
				if j <= 3 then
					if o > 0 then
						slow[j] = slow[j] - 1
					elseif o < 0 then
						fast[j] = fast[j] - 1
					end
					fast[4] = fast[4] + 1
				end
			end
		end
	end
	-- empty POORs are presses before the note
	fast[6] = emptyPoors
end

---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Res Extensa mono result screen. The score data above is the ECFN one
-- (ecfn.lua); everything below draws it in the res extensa website's look,
-- in the same 1920x1080 space scaled to the screen height.
---------------------------------------------------------------------------

-- A play that just ended comes in from the band the gameplay screen ended on
-- (_rxsongend.lua): the band thins into the rule, the graph is played once
-- and the numbers count with it, then the lamp is stamped. fin is that band,
-- nil for a score opened later; q is the seconds since this screen came up.
-- All these times are at RXFlow.SPEED 1 (_rxsongresult.lua speeds them up).
local fin = not rebuilt and RXFlow and RXFlow.run and RXFlow.takeFinish(song) or nil
local RUN, RUN_LENGTH = 0.62, 1.15 -- the graph is played
local END = RUN + RUN_LENGTH
local STAMP = END + 0.12
local q = 0
-- actors the animation moves or writes to, by name
local live = {}
local function keep(name)
	return {
		InitCommand = function(self)
			live[name] = self
		end,
	}
end
-- a delay in ms: this one normally, that one in the animation
local function at(delay, animated)
	return fin and animated or delay
end
-- Enter during the animation: every fade is over at once
local function skip(self)
	self:finishtweening()
end
local skippable = {RXResultSkipMessageCommand = skip}

local function fadeIn(self, delay, len)
	self:diffusealpha(0):sleep((delay or 0) / 1000):linear((len or 200) / 1000):diffusealpha(1)
end

-- fixed text, faded in after delay ms
local function Text(font, x, y, px, align, maxw, text, c, delay)
	font = rxFontFor(font, text)
	local z = rxZoom(font, px)
	return LoadFont(font) .. {
		InitCommand = function(self)
			self:xy(x, y):halign(align or 0):valign(0.5):zoom(z):diffuse(c or rxColor("text"))
			if maxw then
				self:maxwidth(maxw / z)
			end
			self:settext(text or "")
		end,
		OnCommand = function(self)
			if delay then
				local a = (c and c[4]) or 1
				self:diffusealpha(0):sleep(delay / 1000):linear(0.15):diffusealpha(a)
			end
		end,
		RXResultSkipMessageCommand = skip,
	}
end

local function Box(x, y, w, h, c)
	return rxBox(x, y, w, h, c)
end

local quad = rxQuad

-- quads built once by build(verts)
local function Quads(x, y, build, delay, len)
	return Def.ActorMultiVertex {
		InitCommand = function(self)
			self:xy(x, y)
			local verts = {}
			build(verts)
			if #verts == 0 then
				self:visible(false)
				return
			end
			self:SetVertices(verts)
			self:SetDrawState {Mode = "DrawMode_Quads", First = 1, Num = #verts}
		end,
		OnCommand = function(self)
			fadeIn(self, delay or 100, len or 200)
		end,
	} .. skippable
end

local function signed(v)
	if v > 0 then
		return "+" .. v
	elseif v < 0 then
		return "−" .. -v
	end
	return "±0"
end
local function pct(ex)
	return string.format("%.2f%%", math.max(ex, 0) / maxEx * 100)
end

local judgeColors = {rxColor("pg"), rxColor("gr"), rxColor("gd"), rxColor("bd"), rxColor("pr")}
local djNames = {"AAA", "AA", "A", "B", "C", "D", "E", "F"}

---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Res Extensa "Poster" result screen: the title as a headline, the DJ level
-- huge and outlined, the lamp stamped beside it, one lime accent. The score
-- data above is the mono one (mono.lua); the 1920x1080 frame is scaled to
-- the screen height.
---------------------------------------------------------------------------

local lime = rxColor("lime")
local ink = color("#0a0a0a")
local RX0, RX1 = 1400, 1860 -- ranking
local side = math.max(0, (SCREEN_WIDTH / scale - W) / 2)
local vside = math.max(0, (SCREEN_HEIGHT / scale - H) / 2)

local t = Def.ActorFrame {
	Name = "RXResult",
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(scale)
	end,
	OnCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(scale)
	end,
}

---------------------------------------------------------------------------
-- ground: near black, the song's picture over all of it, dimmed
---------------------------------------------------------------------------

t[#t + 1] = Box(-side, -vside, W + side * 2, H + vside * 2, ink)
do
	local pic = song:GetBackgroundPath() or song:GetJacketPath() or song:GetBannerPath()
	-- r5: the picture behind the whole screen (it was the top right only)
	local bx, bw, bh = -side, W + side * 2, H + vside * 2
	if pic then
		t[#t + 1] = Def.Sprite {
			InitCommand = function(self)
				self:LoadBackground(pic)
				local w, h = self:GetTexture():GetSourceWidth(), self:GetTexture():GetSourceHeight()
				w, h = math.max(w, 1), math.max(h, 1)
				local z = math.max(bw / w, bh / h)
				local cx = (w * z - bw) / (w * z) / 2
				local cy = (h * z - bh) / (h * z) / 2
				self:xy(bx + bw / 2, bh / 2 - vside):zoomto(w * z, h * z)
				self:cropleft(cx):cropright(cx):croptop(cy):cropbottom(cy)
			end,
			OnCommand = function(self)
				self:diffusealpha(0):linear(0.5):diffusealpha(0.4)
			end,
		}
	end
	-- darker on the left where the numbers are, and under the graph
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(-side, -vside):zoomto(side + 1200, H + vside * 2)
			self:diffuseleftedge(color("0.04,0.04,0.04,0.6")):diffuserightedge(color("0.04,0.04,0.04,0"))
		end,
	}
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(-side, 620):zoomto(W + side * 2, H - 620 + vside)
			self:diffusetopedge(color("0.04,0.04,0.04,0.2")):diffusebottomedge(color("0.04,0.04,0.04,0.75"))
		end,
	}
end

-- the title, the headline of the screen
t[#t + 1] = Text(rxFont.black, 46, 92, 112, 0, 1830, (song:GetDisplayMainTitle():gsub("[\r\n]+", " ")), rxColor("white")) .. {
	OnCommand = function(self)
		if fin then
			-- the title from the band flies here
			self:visible(false)
			return
		end
		self:diffusealpha(0):addx(-40):decelerate(0.3):addx(40):diffusealpha(1)
	end,
	InitCommand = keep("title").InitCommand,
}

-- lane option and gauge
local arrangeNames = {BMSMirror = "MIRROR", BMSRandom = "RANDOM", BMSRRandom = "R-RANDOM", BMSSRandom = "S-RANDOM", BMSHRandom = "H-RANDOM"}
local arrangeFrames = {BMSMirror = 1, BMSRandom = 2, BMSRRandom = 3, BMSSRandom = 4, BMSHRandom = 6}
local arrange = 0
local arrangeText = "NORMAL"
local customLanes
local colorRandom = false
do
	local mods = score:GetModifiers() or ""
	for k, v in pairs(arrangeFrames) do
		for word in mods:gmatch("[^,%s]+") do
			if word == k then
				arrange = v
				arrangeText = arrangeNames[k]
			end
		end
	end
	customLanes = mods:match("Lanes(%d%d%d%d%d%d%d)")
	colorRandom = mods:lower():find("bmscrandom", 1, true) ~= nil
	if customLanes then
		arrangeText = "LANES " .. customLanes
	elseif colorRandom then
		arrangeText = "RANDOM (COLORS)"
	end
end

---------------------------------------------------------------------------
-- gauge graph
---------------------------------------------------------------------------

local gaugeName = scoreGaugeName(score)

local gaugeOrder = {"Easy", "Groove", "Hard", "ExHard", "Death"}
local gaugeIndex = {Easy = 1, Groove = 2, Hard = 3, ExHard = 4, Death = 5}
local usedGAS = string.lower(score:GetModifiers() or ""):find("gas", 1, true) ~= nil

-- with gauge auto shift the graph shows the gauge the play ended on: the
-- cleared one, or EASY when every gauge failed
local shownGauge = gaugeName
if usedGAS and not cleared then
	shownGauge = "Easy"
	-- it falls back to its minimum gauge (EASY unless one was set): the
	-- lowest gauge that ran
	if isCurrentPlay and pss.GetBMSGaugeRecord then
		for i, g in ipairs({"Easy", "Groove", "Hard", "ExHard", "Death"}) do
			if pss:GetBMSGaugeRecord(i - 1, 1, 1) then
				shownGauge = g
				break
			end
		end
	end
end

-- LR2 gauge tables (same as LifeMeterBar.cpp BMS_GAUGES):
-- survival, min, init, border, death, change PG GR GD BD PR, guts below/scale
local gaugeProps = {
	Easy = {false, 2, 20, 80, 0, {1.2, 1.2, 0.6, -3.2, -4.8}, 0, 1},
	Groove = {false, 2, 20, 80, 0, {1.0, 1.0, 0.5, -4.0, -6.0}, 0, 1},
	Hard = {true, 0, 100, 0, 2, {0.1, 0.1, 0.05, -6.0, -10.0}, 32, 0.6},
	ExHard = {true, 0, 100, 0, 2, {0.1, 0.1, 0.05, -12.0, -20.0}, 0, 1},
	Death = {true, 0, 100, 0, 2, {0.15, 0.06, 0, -100.0, -100.0}, 0, 1},
}
if o2jam then
	gaugeProps.Hard = {true, 0, 100, 0, 0, {0.1, 0.1, 0, -0.5, -3}, 0, 1}
end

local function lr2DamageScale(total, n)
	local fix1 = 10 / math.min(10, math.max(1, math.floor(total / 16) - 5))
	local fix2
	if n <= 20 then
		fix2 = 10
	elseif n < 30 then
		fix2 = 8 + 0.2 * (30 - n)
	elseif n < 60 then
		fix2 = 5 + 0.2 * (60 - n) / 3
	elseif n < 125 then
		fix2 = 4 + (125 - n) / 65
	elseif n < 250 then
		fix2 = 3 + 0.008 * (250 - n)
	elseif n < 500 then
		fix2 = 2 + 0.004 * (500 - n)
	elseif n < 1000 then
		fix2 = 1 + 0.002 * (1000 - n)
	else
		fix2 = 1
	end
	return math.max(fix1, fix2)
end

-- replays a gauge over the judgments of the replay, returns samples 0..1
local function simulateGauge(name, samples)
	local p = gaugeProps[name]
	local total = steps:GetBMSTotal() or 0
	if total <= 0 then
		total = 160 + (notes + math.max(0, math.min(200, notes - 400))) * 0.16
	end
	local change = {}
	for j = 1, 5 do
		local f = p[6][j]
		if f > 0 and not p[1] then
			f = f * total / notes
		elseif f < 0 and (name == "Hard" or name == "ExHard") and not o2jam then
			f = f * lr2DamageScale(total, notes)
		end
		change[j] = f
	end
	local order = {}
	for i, tp in ipairs(taps) do
		order[i] = tp
	end
	table.sort(order, function(x, y) return x[1] < y[1] end)
	local out = {}
	local value = p[3]
	local k = 1
	-- O2Jam pills (Player::O2JamPill): 15 COOLs in a row give one, 5 at most;
	-- a BAD uses one up and counts as a COOL, anything but a COOL starts over
	local pills, streak = 0, 0
	for i = 1, samples do
		local tEnd = (i / samples) * finalSecond
		while k <= #order and order[k][1] <= tEnd do
			local jg = order[k][4]
			if o2jam then
				if jg == 4 and pills > 0 then
					pills, streak, jg = pills - 1, 0, 1
				elseif jg <= 2 then
					streak = streak + 1
					if streak >= 15 then
						streak, pills = 0, math.min(pills + 1, 5)
					end
				else
					streak = 0
				end
			end
			if value > 0 or not p[1] then
				local inc = change[jg]
				if inc < 0 and value < p[7] then
					inc = inc * p[8]
				end
				value = math.max(p[2], math.min(100, value + inc))
				if p[1] and value < p[5] then
					value = 0
				end
			end
			k = k + 1
		end
		out[i] = value / 100
	end
	return out
end

-- line colors below / above the clear border
local gaugeLine = {
	Easy = {rxColor("easy"), rxColor("pr")},
	Groove = {rxColor("clear"), rxColor("pr")},
	Hard = {rxColor("hard"), rxColor("hard")},
	ExHard = {rxColor("exhard"), rxColor("exhard")},
	Death = {rxColor("muted"), rxColor("muted")},
}
local viewGauges = {}
if o2jam then
	viewGauges = {"Hard"}
else
	-- with auto shift too: the gauges that didn't run are replayed
	viewGauges = gaugeOrder
end
local viewIndex = 1
for i, name in ipairs(viewGauges) do
	if name == shownGauge then
		viewIndex = i
	end
end

local lifeCache = {}
local function gaugeLife(name, samples)
	-- by gauge and sample count: callers ask for different widths
	local cacheKey = name .. ":" .. tostring(samples)
	if lifeCache[cacheKey] then
		return lifeCache[cacheKey]
	end
	local life
	local lastSecond = finalSecond / math.max(score:GetMusicRate(), 0.01)
	local rec = gaugeOnPlayedRank and isCurrentPlay and pss.GetBMSGaugeRecord and
		pss:GetBMSGaugeRecord(gaugeIndex[name] - 1, lastSecond, samples)
	-- a score opened again, a gauge that didn't run or another judge rank:
	-- the engine plays the gauge again from the replay, by the game's own
	-- rules (a long note counts when it ends, a BAD when let go; empty POORs
	-- are not in replays)
	if not rec and not o2jam and score.GetBMSGaugeGraph then
		rec = score:GetBMSGaugeGraph(gaugeIndex[name] - 1, gaugeViewRank, lastSecond, samples)
	end
	if rec then
		life = rec
	-- the life record is only the gauge on an engine without gauge records:
	-- a score opened from song select is rebuilt from its replay, has no
	-- gauge record, and its life record is Etterna's own life bar (it
	-- empties and refills on its own rules), so the gauge is replayed then
	elseif not usedGAS and name == gaugeName and isCurrentPlay and gaugeOnPlayedRank and not pss.GetBMSGaugeRecord then
		local rate = score:GetMusicRate()
		rate = rate > 0 and rate or 1
		life = pss:GetLifeRecord(finalSecond / rate, samples)
		local firstTap = finalSecond
		for _, tp in ipairs(taps) do
			firstTap = math.min(firstTap, tp[1])
		end
		local firstSample = math.min(samples, math.floor(firstTap / finalSecond * (samples - 1)) + 2)
		for i = 1, firstSample - 1 do
			life[i] = life[firstSample]
		end
	else
		life = simulateGauge(name, samples)
	end
	lifeCache[cacheKey] = life
	return life
end

---------------------------------------------------------------------------
-- the line under the title: tables and rating, the lanes played, gauge,
-- judge and rate, chart facts. Laid out left to right once the texts are set.
---------------------------------------------------------------------------

-- the lane order the play had as numbers: 1234567 untouched, 7654321 mirror,
-- the real order of a RANDOM; S-RANDOM and H-RANDOM have none, they keep their name
local laneText
do
	if customLanes then
		laneText = customLanes
	else
		local order = score.GetBMSLaneOrder and score:GetBMSLaneOrder() or nil
		if (order == nil or order == "") and BMSRanking and BMSRanking.laneOrderOf then
			order = BMSRanking.laneOrderOf(score)
		end
		if order and order ~= "" then
			laneText = order
		elseif arrange == 0 and not colorRandom then
			laneText = "1234567"
		elseif arrange == 1 then
			laneText = "7654321"
		end
	end
end

-- what the lanes cell says: the option's name (a lane order the player
-- picked is RANDOM too, like on the site); the order shows on mouse over
local laneLabel = arrangeText
if customLanes then
	laneLabel = customLanes == "1234567" and "OFF" or "RANDOM"
elseif arrange == 0 and not colorRandom then
	laneLabel = "OFF"
end

local gaugeNames = {Easy = "EASY", Groove = "GROOVE", Hard = "HARD", ExHard = "EX HARD", Death = "DEATH"}

local tablesText, rating, ratingText
-- r5: an O2Jam chart shows its own level (difficulty and the file's level,
-- like HX 64) and the O2Jam level calc at the played rate
if o2jam then
	local names = {Difficulty_Beginner = "EX", Difficulty_Easy = "EX", Difficulty_Medium = "NX", Difficulty_Hard = "HX", Difficulty_Challenge = "HX", Difficulty_Edit = "HX"}
	local d = names[steps:GetDifficulty()]
	local m = steps:GetMeter()
	if m and m > 0 then
		tablesText = (d and (d .. " ") or "Lv.") .. m
	end
	if getO2JamCalcLevel then
		local ok, v = pcall(getO2JamCalcLevel, steps, score:GetMusicRate() or 1)
		if ok and v then
			ratingText = string.format("O2 %.2f", v)
		end
	end
end
if not o2jam then
	local ck = steps:GetChartKey()
	local gr = BMSGoodRatingFile and BMSGoodRatingFile[ck]
	if not gr and getBMSClearDifficulty then
		local was = BMSClearScale
		BMSClearScale = "insane"
		local ok, e, _, h = pcall(getBMSClearDifficulty, steps, 1)
		BMSClearScale = was
		if ok and e and h then
			gr = {e, h}
		end
	end
	if gr and curLamp >= 4 and curLamp <= 5 then
		rating = gr[1]
	elseif gr and curLamp >= 6 then
		rating = gr[2]
	end
	if rxChartTablesText then
		if rxRequestChartTables then
			pcall(rxRequestChartTables, steps)
		end
		local ok, txt = pcall(rxChartTablesText, steps, song)
		if ok and txt and txt ~= "" then
			tablesText = txt
		end
	end
end

local optsText
do
	local parts = {}
	if o2jam then
		parts[#parts + 1] = "O2JAM HARD GAUGE"
		parts[#parts + 1] = "O2JAM JUDGE"
	else
		parts[#parts + 1] = gaugeNames[gaugeName] .. (usedGAS and " GAUGE (GAS)" or " GAUGE")
		local j = string.upper(getBMSOptionName("JudgeRank", viewRank)) .. " JUDGE"
		local notes = {}
		if chartRank == viewRank then
			notes[#notes + 1] = "CHART"
		end
		if playedRank ~= viewRank then
			notes[#notes + 1] = "PLAYED " .. string.upper(getBMSOptionName("JudgeRank", playedRank))
		end
		if #notes > 0 then
			j = j .. " (" .. table.concat(notes, ", ") .. ")"
		end
		if canRejudge then
			j = j .. "  [ ]"
		end
		parts[#parts + 1] = j
	end
	local rate = score:GetMusicRate()
	if math.abs(rate - 1) > 0.001 then
		parts[#parts + 1] = getRateString(notShit.round(rate, 3))
	end
	optsText = table.concat(parts, "  ·  ")
end

local factsText
do
	local bpms = steps:GetDisplayBpms()
	local lo, hi = math.floor(bpms[1] + 0.5), math.floor(bpms[2] + 0.5)
	local len = steps:GetLengthSeconds()
	if not len or len <= 0 then
		len = song:MusicLengthSeconds()
	end
	len = math.floor(len)
	local total = steps:GetBMSTotal()
	factsText = (lo ~= hi and (lo .. "–" .. hi) or tostring(hi)) .. " BPM  ·  " ..
		string.format("%d:%02d", math.floor(len / 60), len % 60) ..
		((total and total > 0) and ("  ·  TOTAL " .. math.floor(total + 0.5)) or "")
end

do
	local y = 178
	local f = Def.ActorFrame {
		Name = "InfoLine",
		OnCommand = function(self)
			self:diffusealpha(0):sleep(at(150, 420) / 1000):linear(0.2):diffusealpha(1)
		end,
		BeginCommand = function(self)
			-- each part after the one before it
			local x = 56
			local function place(name, gap)
				local c = self:GetChild(name)
				if c then
					c:x(x)
					x = x + c:GetZoomedWidth() + gap
				end
			end
			local rt = ratingText or (rating and BMSStarText(rating, "%.2f"))
			local head = (tablesText or "") .. (rt and ((tablesText and "  ·  " or "") .. rt) or "")
			if head ~= "" then
				self:GetChild("Tables"):settext(head)
				place("Tables", 40)
			else
				self:GetChild("Tables"):visible(false)
			end
			if laneText then
				place("LanesLabel", 12)
				local d = self:GetChild("LanesDigits")
				-- wide enough for the name and the order it turns into
				d:settext(laneText)
				local w = d:GetZoomedWidth()
				d:settext(laneLabel)
				w = math.max(w, d:GetZoomedWidth()) + 24
				self:GetChild("LanesBox"):x(x):zoomto(w, 40)
				self:GetChild("LanesHover"):x(x):zoomto(w, 40)
				d:x(x + 12)
				x = x + w + 40
			else
				self:GetChild("LanesLabel"):visible(false)
				self:GetChild("LanesBox"):visible(false)
				self:GetChild("LanesDigits"):visible(false)
			end
			local o = self:GetChild("Opts")
			o:x(x)
			self:GetChild("OptsClick"):x(x - 8):zoomto(o:GetZoomedWidth() + 16, 40)
			x = x + o:GetZoomedWidth() + 40
			place("Facts", 0)
		end,
	} .. skippable
	local function part(name, font, px, text, c)
		local z = rxZoom(font, px)
		return LoadFont(font) .. {
			Name = name,
			InitCommand = function(self)
				self:halign(0):valign(0.5):y(y):zoom(z):settext(text or ""):diffuse(c)
			end,
		}
	end
	f[#f + 1] = part("Tables", rxFont.heavy, 26, "", lime)
	f[#f + 1] = part("LanesLabel", rxFont.heavy, 22, "LANES", rxColor("white"))
	f[#f + 1] = Def.Quad {
		Name = "LanesBox",
		InitCommand = function(self)
			self:halign(0):valign(0.5):y(y):zoomto(10, 40):diffuse(rxColor("white"))
		end,
	}
	f[#f + 1] = part("LanesDigits", rxFont.black, 30, laneLabel or "", ink)
	-- the mouse over the lanes cell shows the order played
	f[#f + 1] = UIElements.QuadButton(1, 1) .. {
		Name = "LanesHover",
		InitCommand = function(self)
			self:halign(0):valign(0.5):y(y):zoomto(10, 40):diffusealpha(0)
			self:visible(laneText ~= nil)
		end,
		MouseOverCommand = function(self)
			self:GetParent():GetChild("LanesDigits"):settext(laneText or laneLabel or "")
		end,
		MouseOutCommand = function(self)
			self:GetParent():GetChild("LanesDigits"):settext(laneLabel or "")
		end,
	}
	f[#f + 1] = part("Opts", rxFont.semibold, 20, optsText, rxColor("text"))
	f[#f + 1] = part("Facts", rxFont.normal, 20, factsText, rxColor("muted"))
	-- a click on the gauge / judge text shows the result on the next judge rank
	f[#f + 1] = UIElements.QuadButton(1, 1) .. {
		Name = "OptsClick",
		InitCommand = function(self)
			self:halign(0):valign(0.5):y(y):zoomto(10, 40):diffusealpha(0)
		end,
		MouseDownCommand = function(self, params)
			if not canRejudge or not BMSResultView.step then
				return
			end
			if params.event == "DeviceButton_left mouse button" then
				BMSResultView.step(1)
			elseif params.event == "DeviceButton_right mouse button" then
				BMSResultView.step(-1)
			end
		end,
	}
	t[#t + 1] = f
end

---------------------------------------------------------------------------
-- the DJ level huge and hollow, the lamp stamped over it, the rate and EX
-- score big beside it
---------------------------------------------------------------------------

local lampText = rxLampLabel(curLamp)
if curLamp == 5 then
	-- the normal (groove) gauge's lamp is "CLEAR": stamped as GROOVE CLEAR
	lampText = "GROOVE CLEAR"
elseif curLamp >= 4 and curLamp <= 7 then
	lampText = lampText .. " CLEAR"
end
-- a song of a dan course has no clear of its own: passed or failed
if curLamp == 1 and fin and not fin.failed then
	lampText = "PASSED"
end
local newLamp = curLamp > best.lamp and curLamp >= 2
local newRank = bestRank and curRank < bestRank
local newEx = best.ex and curEx > best.ex
local newMiss = best.miss and cleared and curMiss < best.miss

do
	local g, c
	if o2jam then
		g = getO2JamGrade(getO2JamScore(score))
		c = getO2JamGradeColor(g)
	else
		g, c = djNames[curRank], rxColor("white")
	end
	t[#t + 1] = LoadFont(rxFont.outline) .. {
		Name = "DJLevel",
		InitCommand = function(self)
			-- r5: centered on the stamp's middle (a narrow D sat off to the side)
			self:halign(0.5):valign(0.5):xy(330, 430):zoom(rxZoom(rxFont.outline, 310)):settext(g):diffuse(c)
			self:maxwidth(600 / rxZoom(rxFont.outline, 310))
		end,
		OnCommand = function(self)
			if fin then
				-- it goes up with the score, see the clock at the end
				live.level, live.levelText, live.levelColor = self, g, c
				self:diffusealpha(0):addx(-80):sleep(0.5):decelerate(0.35):addx(80):diffusealpha(1)
				return
			end
			self:diffusealpha(0):addx(-80):sleep(0.2):decelerate(0.35):addx(80):diffusealpha(1)
			if newRank then
				self:sleep(0.1):glow(color("1,1,1,0.8")):linear(0.5):glow(color("1,1,1,0"))
			end
		end,
		RXResultSkipMessageCommand = skip,
	}
end

-- the lamp, stamped at an angle over the top of the DJ level
do
	local lc = lampText == "PASSED" and rxColor("white") or rxLampColor(curLamp)
	local stamp = Def.ActorFrame {
		InitCommand = function(self)
			self:xy(310, 262):rotationz(-7)
		end,
		BeginCommand = function(self)
			-- r4: in the middle of the DJ level (the stamp and NEW RECORD
			-- under it together centered on it)
			local w = self:GetChild("Word"):GetZoomedWidth() + 56
			local dj = self:GetParent():GetChild("DJLevel")
			if dj then
				local hasNew = self:GetChild("New") ~= nil
				-- a narrow grade (O2Jam's D, a single A) would push a wide
				-- stamp off the left edge: keep the whole stamp on screen
				self:xy(math.max(330, w / 2 + 40), 430 - (hasNew and 30 or 0))
				dj:x(math.max(330, w / 2 + 40))
			end
			local h = 100
			self:GetChild("Fill"):zoomto(w, h)
			self:GetChild("T"):zoomto(w, 6):y(-h / 2)
			self:GetChild("B"):zoomto(w, 6):y(h / 2)
			self:GetChild("L"):zoomto(6, h + 6):x(-w / 2)
			self:GetChild("R"):zoomto(6, h + 6):x(w / 2)
		end,
		OnCommand = function(self)
			if fin then
				-- stamped once the numbers stand
				self:diffusealpha(0):zoom(1.7):rotationz(-14):sleep(STAMP):accelerate(0.13):zoom(1):rotationz(-7):diffusealpha(1)
			elseif newLamp then
				self:diffusealpha(0):zoom(1.6):sleep(0.45):decelerate(0.16):zoom(0.95):diffusealpha(1)
				self:bounceend(0.12):zoom(1)
			else
				self:diffusealpha(0):sleep(0.3):linear(0.25):diffusealpha(1)
			end
		end,
	} .. skippable
	-- the stamp is solid so the DJ level under it doesn't show through
	stamp[#stamp + 1] = Def.Quad {
		Name = "Fill",
		InitCommand = function(self)
			self:diffuse(ink)
		end,
	}
	for _, n in ipairs({"T", "B", "L", "R"}) do
		stamp[#stamp + 1] = Def.Quad {
			Name = n,
			InitCommand = function(self)
				self:diffuse(lc)
			end,
		}
	end
	stamp[#stamp + 1] = LoadFont(rxFont.black) .. {
		Name = "Word",
		InitCommand = function(self)
			self:zoom(rxZoom(rxFont.black, 66)):settext(lampText):diffuse(lc)
			self:maxwidth(500 / rxZoom(rxFont.black, 66))
		end,
		BeginCommand = function(self)
			if curLamp >= 9 then
				self:diffuseshift():effectcolor1(lc):effectcolor2(color("#ffffff")):effectperiod(1)
			end
		end,
	}
	if newEx or newLamp or newRank then
		stamp[#stamp + 1] = Def.ActorFrame {
			Name = "New",
			InitCommand = function(self)
				self:xy(0, 78)
			end,
			OnCommand = function(self)
				self:diffusealpha(0):sleep(at(700, (STAMP + 0.18) * 1000) / 1000):linear(0.1):diffusealpha(1)
			end,
			Box(-107, -18, 214, 36, lime),
			Text(rxFont.heavy, 0, 0, 22, 0.5, 200, "NEW RECORD", ink),
		} .. skippable
	end
	t[#t + 1] = stamp
end

-- the previous bests, under the DJ level
do
	local b = "best  " .. (best.lamp > 0 and rxLampLabel(best.lamp) or "—")
	if not o2jam then
		b = b .. "  ·  " .. (bestRank and djNames[bestRank] or "—")
		if best.ex then
			b = b .. "  ·  " .. pct(best.ex)
		end
	end
	t[#t + 1] = Text(rxFont.semibold, 56, 590, 19, 0, 560, b, rxColor("muted"), at(400, (END + 0.4) * 1000))
end

-- rate and EX score big, the rest on one small line under them
do
	local X = 660
	local green, red, muted = rxColor("gd"), rxColor("pr"), rxColor("muted")
	local function big(y, value, label, diff, diffColor, isNew, delay, name)
		t[#t + 1] = Text(rxFont.heavy, X, y, 104, 0, 700, value, rxColor("white"), delay) .. keep(name)
		local lab = Def.ActorFrame {
			InitCommand = function(self)
				self:xy(X + 4, y + 64)
			end,
			BeginCommand = function(self)
				local l = self:GetChild("L")
				local x = l:GetZoomedWidth() + 18
				local d = self:GetChild("D")
				if d then
					d:x(x)
					x = x + d:GetZoomedWidth() + 14
				end
				local n = self:GetChild("N")
				if n then
					n:x(x)
				end
			end,
			OnCommand = function(self)
				fadeIn(self, (delay or 0) + 100, 150)
			end,
		} .. skippable
		-- in the animation what changed shows once the numbers stand
		local function late(self)
			if fin then
				fadeIn(self, END * 1000, 150)
			end
		end
		lab[#lab + 1] = LoadFont(rxFont.semibold) .. {
			Name = "L",
			InitCommand = function(self)
				self:halign(0):zoom(rxZoom(rxFont.semibold, 17)):settext(label):diffuse(muted)
			end,
		}
		if diff then
			lab[#lab + 1] = LoadFont(rxFont.heavy) .. {
				Name = "D",
				InitCommand = function(self)
					self:halign(0):zoom(rxZoom(rxFont.heavy, 22)):settext(diff):diffuse(diffColor)
				end,
				OnCommand = late,
				RXResultSkipMessageCommand = skip,
			}
		end
		if isNew then
			lab[#lab + 1] = Def.ActorFrame {
				Name = "N",
				OnCommand = late,
				Box(0, -12, 60, 24, lime),
				Text(rxFont.heavy, 30, 0, 15, 0.5, 56, "NEW", ink),
			} .. skippable
		end
		t[#t + 1] = lab
	end
	local small = {}
	if o2jam then
		local dm = getO2JamScore(score)
		local bestDm
		for _, s in ipairs(localScores) do
			if s:GetScoreKey() ~= score:GetScoreKey() and s:GetMusicRate() > 0.999 then
				local v = getO2JamScore(s)
				if bestDm == nil or v > bestDm then
					bestDm = v
				end
			end
		end
		local d = bestDm and (dm - bestDm) or nil
		big(300, string.format("%.3f", dm), "O2JAM SCORE", d and string.format("%+.3f", d) or nil,
			d and (d >= 0 and green or red) or muted, bestDm and dm > bestDm, at(200, 420), "rate")
		big(452, tostring(maxCombo(score)), "MAX COMBO", nil, nil, false, at(260, 500), "ex")
		small[#small + 1] = "NOTES " .. notes .. " (LN = 2)"
	else
		big(300, pct(curEx), "RATE", best.ex and string.format("%+.2f", (curEx - best.ex) / maxEx * 100) or nil,
			(best.ex and curEx >= best.ex) and green or red, false, at(200, 420), "rate")
		local d = curEx - (best.ex or 0)
		big(452, tostring(curEx), "EX SCORE / " .. maxEx, best.ex and signed(d) or nil, d >= 0 and green or red, newEx, at(260, 500), "ex")
		local targetName = curRank == 1 and "MAX" or "AAA"
		small[#small + 1] = "TO " .. targetName .. " " .. signed(curEx - targetEx)
		if curRank > 2 then
			small[#small + 1] = djNames[curRank - 1] .. " " .. signed(curEx - djBorder(curRank - 1))
		end
		small[#small + 1] = "MAX COMBO " .. maxCombo(score)
		local miss = "MISS " .. curMiss
		if best.miss and cleared then
			miss = miss .. " (" .. signed(curMiss - best.miss) .. ")"
		end
		small[#small + 1] = miss
	end
	t[#t + 1] = Text(rxFont.semibold, X + 4, 568, 21, 0, 720, table.concat(small, "   ·   "), rxColor("text"), at(420, 580)) .. keep("small")
end
t[#t + 1] = Box(56, 630, 1808, 2, rxColor("white")) .. keep("rule")

---------------------------------------------------------------------------
-- judgments with FAST and SLOW
---------------------------------------------------------------------------

do
	local y0 = 702
	local xName, xCount, xFast, xSlow = 56, 360, 470, 580
	t[#t + 1] = Text(rxFont.semibold, xCount, 664, 15, 1, 100, "TOTAL", rxColor("muted"))
	t[#t + 1] = Text(rxFont.semibold, xFast, 664, 15, 1, 80, "FAST", rxColor("fast"))
	t[#t + 1] = Text(rxFont.semibold, xSlow, 664, 15, 1, 80, "SLOW", rxColor("slow"))
	local names = {"PGREAT", "GREAT", "GOOD", "BAD", "POOR", "EMPTY POOR"}
	local cols = {rxColor("pg"), rxColor("gr"), rxColor("gd"), rxColor("bd"), rxColor("pr"), rxColor("pr")}
	if o2jam then
		names = {"COOL", "–", "GOOD", "BAD", "MISS", "–"}
	end
	local rows = {counts[1], counts[2], counts[3], counts[4], counts[5], emptyPoors}
	local fastC, slowC = color("#9cc8ff"), color("#ffb27a")
	for k = 1, 6 do
		local y = y0 + 52 * (k - 1)
		local d = at(300 + 40 * k, 340 + 45 * k)
		t[#t + 1] = Text(rxFont.heavy, xName, y, 23, 0, 200, names[k], names[k] == "–" and rxColor("dim") or cols[k], d)
		t[#t + 1] = Text(rxFont.heavy, xCount, y, 32, 1, 120, tostring(rows[k]), rxColor("white"), d) .. keep("count" .. k)
		t[#t + 1] = Text(rxFont.heavy, xFast, y, 25, 1, 90, k == 1 and "" or tostring(fast[k]), fastC, d) .. keep("fast" .. k)
		t[#t + 1] = Text(rxFont.heavy, xSlow, y, 25, 1, 90, (k == 1 or k == 6) and "" or tostring(slow[k]), slowC, d) .. keep("slow" .. k)
		t[#t + 1] = Box(xName, y + 26, xSlow - xName, 1, color("#1e1e1e"))
	end
	local totalFast, totalSlow = 0, 0
	for k = 2, 6 do
		totalFast = totalFast + fast[k]
		totalSlow = totalSlow + slow[k]
	end
	t[#t + 1] = Text(rxFont.semibold, xName, 1036, 17, 0, 560,
		string.format("FAST %d  ·  SLOW %d  ·  COMBO BREAK %d  ·  NOTES %d", totalFast, totalSlow, counts[4] + counts[5], notes),
		rxColor("muted"), fin and (END + 0.1) * 1000)
end

---------------------------------------------------------------------------
-- one graph: every note's offset over the song (misses as red lines), the
-- gauge drawn over it with its clear border in lime. + / − shows another
-- gauge; the mouse over it shows the note and the gauge at that moment.
---------------------------------------------------------------------------

local GX, GY, GW, GH = 660, 690, 1200, 350
local gw = GW
local range = math.floor(windows[3] * 1.25)
local gaugeSamples = math.floor(GW / 3)

t[#t + 1] = Quads(GX, GY, function(v)
	quad(v, 0, 0, GW, GH, color("#141414"))
	-- the PGREAT, GREAT and GOOD windows, faint
	for i = 1, 3 do
		local d = windows[i] / range * GH / 2
		quad(v, 0, GH / 2 - d, GW, GH / 2 - d + 1, color("#202020"))
		quad(v, 0, GH / 2 + d, GW, GH / 2 + d + 1, color("#202020"))
	end
	quad(v, 0, GH / 2, GW, GH / 2 + 1, rxColor("white", 0.3))
	for _, tp in ipairs(taps) do
		local x = math.max(0, math.min(GW - 2, tp[1] / finalSecond * GW))
		if tp[3] == 5 then
			quad(v, x, 0, x + 2, GH, rxColor("pr", 0.45))
		end
	end
	for _, tp in ipairs(taps) do
		if tp[3] < 5 then
			local x = math.max(0, math.min(GW - 4, tp[1] / finalSecond * GW))
			local y = GH / 2 + math.max(-1, math.min(1, tp[2] / range)) * (GH / 2 - 3)
			quad(v, x, y - 2, x + 4, y + 2, judgeColors[tp[3]])
		end
	end
	-- the animation has it under an empty panel until it is played
end, at(300, RUN * 1000 - 50), at(200, 10))

local function buildGaugeLine(v, name)
	local border = (name == "Easy" or name == "Groove") and 0.8 or 0
	local samples = gaugeSamples
	local sw = GW / samples
	local function lifeY(l)
		l = math.max(0, math.min(1, l or 0))
		return math.max(3, math.min(GH - 3, GH * (1 - l))), l
	end
	local life = gaugeLife(name, samples)
	for i = 1, samples do
		local y = lifeY(life[i])
		quad(v, (i - 1) * sw, y, i * sw, GH, rxColor("white", 0.06))
	end
	if border > 0 then
		local by = GH * (1 - border)
		local x = 0
		while x < GW do
			quad(v, x, by, math.min(GW, x + 14), by + 2, lime)
			x = x + 24
		end
	end
	local lc = gaugeLine[name]
	for pass = 1, 2 do
		local wd = pass == 1 and 4 or 2
		for i = 1, samples do
			local y, l = lifeY(life[i])
			local prev = i > 1 and lifeY(life[i - 1]) or y
			local c = pass == 1 and ink or (l >= border and border > 0 and lc[2] or lc[1])
			quad(v, (i - 1) * sw, math.min(y, prev) - wd, i * sw, math.max(y, prev) + wd, c)
		end
	end
end

local plusKeys = {["DeviceButton_="] = 1, ["DeviceButton_KP +"] = 1, ["DeviceButton_-"] = -1, ["DeviceButton_KP -"] = -1}
t[#t + 1] = Def.ActorMultiVertex {
	InitCommand = function(self)
		self:xy(GX, GY)
		self:playcommand("Redraw")
	end,
	OnCommand = function(self)
		fadeIn(self, at(450, RUN * 1000 - 50), at(250, 10))
		if #viewGauges > 1 then
			SCREENMAN:GetTopScreen():AddInputCallback(function(event)
				if event.type ~= "InputEventType_FirstPress" then
					return
				end
				local d = plusKeys[event.DeviceInput.button]
				if d then
					viewIndex = (viewIndex - 1 + d) % #viewGauges + 1
					MESSAGEMAN:Broadcast("ECFNGaugeView")
				end
			end)
		end
	end,
	RedrawCommand = function(self)
		local verts = {}
		buildGaugeLine(verts, viewGauges[viewIndex])
		self:SetVertices(verts)
		self:SetDrawState {Mode = "DrawMode_Quads", First = 1, Num = #verts}
	end,
	ECFNGaugeViewMessageCommand = function(self)
		self:playcommand("Redraw")
	end,
} .. skippable
if fin then
	-- the part of the graph that wasn't played yet
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			live.cover = self
			self:halign(1):valign(0):xy(GX + GW, GY):zoomto(GW, GH):diffuse(color("#141414"))
		end,
		OnCommand = function(self)
			fadeIn(self, 350, 200)
		end,
	} .. skippable
end

do
	local function label()
		local view = viewGauges[viewIndex]
		local s = "TIMING + GAUGE  —  " .. (o2jam and "O2JAM HARD" or gaugeNames[view])
		if view ~= gaugeName then
			s = s .. "  (played " .. gaugeNames[gaugeName] .. ")"
		end
		if not o2jam and not gaugeOnPlayedRank then
			s = s .. "  ON " .. string.upper(getBMSOptionName("JudgeRank", viewRank)) .. " JUDGE"
		end
		return s
	end
	t[#t + 1] = Text(rxFont.semibold, GX, 664, 15, 0, 600, label(), rxColor("muted")) .. {
		ECFNGaugeViewMessageCommand = function(self)
			self:settext(label())
		end,
	}
	local offs = {}
	for _, tp in ipairs(taps) do
		if tp[3] < 5 then
			offs[#offs + 1] = tp[2]
		end
	end
	local r = {}
	if #offs > 0 then
		r[#r + 1] = string.format("mean %+.1f ms  ·  sd %.1f ms", wifeMean(offs), wifeSd(offs))
	end
	if #viewGauges > 1 then
		r[#r + 1] = "+ / −  other gauges"
	end
	t[#t + 1] = Text(rxFont.semibold, GX + GW, 664, 15, 1, 600, table.concat(r, "  ·  "), rxColor("muted"), fin and (END + 0.1) * 1000)
	t[#t + 1] = Text(rxFont.semibold, GX + 8, GY + 14, 13, 0, 200, "−" .. range .. " ms early", rxColor("dim"), 500)
	t[#t + 1] = Text(rxFont.semibold, GX + 8, GY + GH - 14, 13, 0, 200, "+" .. range .. " ms late", rxColor("dim"), 500)
end

-- the mouse over the graph: a line at that moment and a card with the time,
-- the gauge there and the nearest note's judgment and offset
do
	local sorted = {}
	for i, tp in ipairs(taps) do
		sorted[i] = tp
	end
	table.sort(sorted, function(a, b) return a[1] < b[1] end)
	local jNames = o2jam and {"COOL", "COOL", "GOOD", "BAD", "MISS"} or {"PGREAT", "GREAT", "GOOD", "BAD", "POOR"}
	local function nearest(sec)
		local lo, hi = 1, #sorted
		if hi == 0 then
			return nil
		end
		while hi - lo > 1 do
			local mid = math.floor((lo + hi) / 2)
			if sorted[mid][1] < sec then
				lo = mid
			else
				hi = mid
			end
		end
		local a, b = sorted[lo], sorted[hi]
		if math.abs(a[1] - sec) <= math.abs(b[1] - sec) then
			return a
		end
		return b
	end
	-- judgments up to that moment
	-- O2Jam judges a long note twice, the replay only has the heads: what
	-- the score has beyond the replay's judgments (the tails, BADs a pill
	-- turned into COOLs) is spread over the song by the long notes reached,
	-- so the card ends on the score's own counts
	local o2Extra, o2Holds = {0, 0, 0, 0, 0}, 0
	if o2jam then
		local fromReplay = {0, 0, 0, 0, 0}
		for _, tp in ipairs(sorted) do
			fromReplay[tp[3]] = fromReplay[tp[3]] + 1
			if tp[5] then
				o2Holds = o2Holds + 1
			end
		end
		for k = 1, 5 do
			o2Extra[k] = counts[k] - fromReplay[k]
		end
	end
	local function countsTo(sec)
		local c = {0, 0, 0, 0, 0}
		local holds, reached = 0, 0
		for _, tp in ipairs(sorted) do
			if tp[1] > sec then
				break
			end
			c[tp[3]] = c[tp[3]] + 1
			reached = reached + 1
			if tp[5] then
				holds = holds + 1
			end
		end
		if o2jam then
			local frac = o2Holds > 0 and holds / o2Holds or (#sorted > 0 and reached / #sorted or 0)
			for k = 1, 5 do
				c[k] = math.max(0, c[k] + o2Extra[k] * frac)
			end
		end
		return c
	end
	local CW, CH = 300, 160
	local hover = Def.ActorFrame {
		Name = "GraphHover",
		InitCommand = function(self)
			self:visible(false)
		end,
		Def.Quad {
			Name = "Line",
			InitCommand = function(self)
				self:valign(0):zoomto(2, GH):y(GY):diffuse(rxColor("white", 0.8))
			end,
		},
		Def.ActorFrame {
			Name = "Card",
			Def.Quad {
				InitCommand = function(self)
					self:halign(0):valign(0):zoomto(CW, CH):diffuse(color("0.04,0.04,0.04,0.94"))
				end,
			},
			Def.Quad {
				InitCommand = function(self)
					self:halign(0):valign(0):zoomto(4, CH):diffuse(lime)
				end,
			},
			LoadFont(rxFont.heavy) .. {
				Name = "Time",
				InitCommand = function(self)
					self:halign(0):xy(18, 22):zoom(rxZoom(rxFont.heavy, 20)):diffuse(rxColor("white"))
				end,
			},
			-- the accuracy up to that moment, big, with the DJ level it is on
			LoadFont(rxFont.heavy) .. {
				Name = "Acc",
				InitCommand = function(self)
					self:halign(0):xy(18, 56):zoom(rxZoom(rxFont.heavy, 26)):diffuse(rxColor("white"))
					self:maxwidth((CW - 30) / rxZoom(rxFont.heavy, 26))
				end,
			},
			LoadFont(rxFont.semibold) .. {
				Name = "Note",
				InitCommand = function(self)
					self:halign(0):xy(18, 88):zoom(rxZoom(rxFont.semibold, 16))
				end,
			},
			LoadFont(rxFont.semibold) .. {
				Name = "Counts",
				InitCommand = function(self)
					self:halign(0):xy(18, 114):zoom(rxZoom(rxFont.semibold, 15)):diffuse(rxColor("muted"))
					self:maxwidth((CW - 30) / rxZoom(rxFont.semibold, 15))
				end,
			},
			LoadFont(rxFont.semibold) .. {
				Name = "Gauge",
				InitCommand = function(self)
					self:halign(0):xy(18, 140):zoom(rxZoom(rxFont.semibold, 16)):diffuse(lime)
				end,
			},
		},
	}
	local lastX
	t[#t + 1] = Def.ActorFrame {
		InitCommand = function(self)
			self:SetUpdateFunction(function(af)
				local h = af:GetChild("GraphHover")
				local mx = (INPUTFILTER:GetMouseX() - ecfnOX()) / scale - GX
				local my = (INPUTFILTER:GetMouseY() - ecfnOY()) / scale - GY
				if mx < 0 or mx > GW or my < 0 or my > GH then
					h:visible(false)
					lastX = nil
					return
				end
				h:visible(true)
				local x = math.floor(mx)
				if x == lastX then
					return
				end
				lastX = x
				-- the last screen pixel is the end of the chart, so the card
				-- there shows the whole score (the mouse never gets to x = GW)
				local sec = math.min(1, x / math.max(1, GW - 1 / scale - 1)) * finalSecond
				h:GetChild("Line"):x(GX + x)
				local card = h:GetChild("Card")
				card:xy(GX + x + (x > GW - CW - 20 and -(CW + 12) or 12), GY + 10)
				card:GetChild("Time"):settext(string.format("%d:%02d", math.floor(sec / 60), math.floor(sec) % 60))
				local n = nearest(sec)
				local note = card:GetChild("Note")
				if n then
					if n[3] == 5 then
						note:settext(jNames[5]):diffuse(judgeColors[5])
					else
						note:settext(string.format("%s  %+.1f ms", jNames[n[3]], n[2])):diffuse(judgeColors[n[3]])
					end
				else
					note:settext("")
				end
				local c = countsTo(sec)
				-- accuracy so far: EX score over the most it could be for the
				-- notes judged up to here (O2Jam: COOL 2, GOOD 1 the same way)
				local judged = c[1] + c[2] + c[3] + c[4] + c[5]
				local acc = card:GetChild("Acc")
				if judged > 0 and o2jam then
					-- O2Jam: the DMJam score of the notes judged so far and its
					-- grade, as the result's own (not an EX rate)
					local v = getO2JamScoreOf(c[1] + c[2], c[3], judged, judged)
					acc:settext(string.format("%.2f%%  %s", v, getO2JamGrade(v)))
				elseif judged > 0 then
					local ex = c[1] * 2 + c[2]
					local rate = ex / (judged * 2)
					local level = ""
					if not o2jam then
						-- DJ level by ninths, as the result's own
						local names = {"F", "F", "E", "D", "C", "B", "A", "AA", "AAA"}
						level = "  " .. names[math.max(1, math.min(9, math.floor(rate * 9) + 1))]
					end
					acc:settext(string.format("%.2f%%%s", rate * 100, level))
				else
					acc:settext("")
				end
				if o2jam then
					local r = function(x) return math.floor(x + 0.5) end
					card:GetChild("Counts"):settext(string.format("%d / %d / %d / %d so far", r(c[1] + c[2]), r(c[3]), r(c[4]), r(c[5])))
				else
					card:GetChild("Counts"):settext(string.format("%d / %d / %d / %d / %d so far", c[1], c[2], c[3], c[4], c[5]))
				end
				local view = viewGauges[viewIndex]
				local life = gaugeLife(view, gaugeSamples)
				local k = math.max(1, math.min(#life, math.floor(x / GW * gaugeSamples) + 1))
				card:GetChild("Gauge"):settext(string.format("%s GAUGE  %.1f%%", gaugeNames[view] or "", (life[k] or 0) * 100))
			end)
		end,
		hover,
	}
end

---------------------------------------------------------------------------
-- ranking: the multiplayer room, online and local
---------------------------------------------------------------------------

-- the result of a multiplayer round: the room's scores get a tab of their own
if not rebuilt then
	BMSResultView.inRoom = Var("LoadingScreen") == "ScreenNetEvaluation"
end
local inRoom = BMSResultView.inRoom == true
local summaryW = inRoom and 180 or 330 -- three tabs leave less room beside them

local RY = 226 -- ranking header
local rowY0, rowH = 272, 40

-- a ranking row's parts at row k
local function rowY(k)
	return rowY0 + rowH * (k - 1)
end

-- local ranking: every local score on this chart by EX score
do
	local outer = t
	local t = Def.ActorFrame {Name = "LocalRanking"}
	outer[#outer + 1] = t
	local curPos, bestPos
	for i, s in ipairs(localScores) do
		if s:GetScoreKey() == score:GetScoreKey() then
			curPos = i
		end
		if best.score and s:GetScoreKey() == best.score:GetScoreKey() then
			bestPos = i
		end
	end
	if bestPos and curPos and curPos <= bestPos then
		bestPos = bestPos + 1
	end
	local summary = "now #" .. (curPos or "?") .. " of " .. #localScores
	if bestPos then
		summary = "best #" .. bestPos .. "   ·   " .. summary
	end
	t[#t + 1] = Text(rxFont.normal, RX1, RY, 14, 1, summaryW, summary, rxColor("muted"))

	for k = 1, math.min(7, #localScores) do
		local s = localScores[k]
		local y = rowY(k)
		local mine = s:GetScoreKey() == score:GetScoreKey()
		local row = Def.ActorFrame {
			OnCommand = function(self)
				if fin and mine then
					-- this play takes its place once the score stands
					self:diffusealpha(0):addx(60):sleep(END + 0.5):decelerate(0.35):addx(-60):diffusealpha(1)
					return
				end
				fadeIn(self, at(100 + 20 * k, 400 + 30 * k), 100)
			end,
		} .. skippable
		if mine then
			row[#row + 1] = Box(RX0, y - rowH / 2 + 2, RX1 - RX0, rowH - 4, rxColor("white", 0.08))
		end
		row[#row + 1] = Box(RX0, y + rowH / 2 - 1, RX1 - RX0, 1, rxColor("white", 0.06))
		row[#row + 1] = Text(rxFont.semibold, RX0 + 30, y, 17, 1, 40, tostring(k),
			k == 1 and rxColor("gold") or k == 2 and rxColor("silver") or k == 3 and rxColor("bronze") or rxColor("muted"))
		row[#row + 1] = Box(RX0 + 42, y - 12, 6, 24, rxSiteLampColor(getBMSLampFromScore(s)))
		local label = s:GetDate():sub(1, 16)
		if math.abs(s:GetMusicRate() - 1) > 0.001 then
			label = label .. "  " .. getRateString(notShit.round(s:GetMusicRate(), 3))
		end
		if o2jam then
			local v = getO2JamScore(s)
			label = label .. string.format("   %.3f  %s", v, getO2JamGrade(v))
		end
		row[#row + 1] = Text(rxFont.normal, RX0 + 64, y, 16, 0, 270, label, mine and rxColor("white") or rxColor("text"))
		if not o2jam then
			row[#row + 1] = Text(rxFont.semibold, RX1 - 80, y, 18, 1, 90, tostring(exScore(s)), rxColor("white"))
			local gap = exScore(s) - exScore(localScores[1])
			row[#row + 1] = Text(rxFont.normal, RX1, y, 14, 1, 70, k == 1 and "" or signed(gap), rxColor("muted"))
		end
		-- a click on another score opens its result (needs a game that can)
		if not mine then
			row[#row + 1] = UIElements.QuadButton(1, 1) .. {
				InitCommand = function(self)
					self:halign(0):valign(0.5):xy(RX0, y):zoomto(RX1 - RX0, rowH - 4):diffuse(rxColor("white")):diffusealpha(0)
				end,
				MouseOverCommand = function(self)
					self:diffusealpha(0.05)
				end,
				MouseOutCommand = function(self)
					self:diffusealpha(0)
				end,
				MouseDownCommand = function(self, params)
					if params.event ~= "DeviceButton_left mouse button" then
						return
					end
					local scr = SCREENMAN:GetTopScreen()
					if not scr or not scr.ShowEvalScreenForScore then
						return
					end
					if not scr:ShowEvalScreenForScore(s) then
						SCREENMAN:SystemMessage("This score can't be opened (no replay)")
					end
				end,
			}
		end
		t[#t + 1] = row
	end
end

-- the header: IR / LOCAL like the site's tabs
local function RankTab(label, x, isOn)
	-- r3 Poster: heavy caps, the picked one lime with a lime rule under it
	return Def.ActorFrame {
		LoadFont(rxFont.heavy) .. {
			Name = "Label",
			InitCommand = function(self)
				self:halign(0):xy(x, RY):zoom(rxZoom(rxFont.heavy, 18)):settext(label)
			end,
			SwitchMessageCommand = function(self, p)
				self:diffuse(isOn(p.view) and rxColor("lime") or rxColor("muted"))
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(x, RY + 14):zoomto(1, 3):diffuse(rxColor("lime"))
			end,
			SwitchMessageCommand = function(self, p)
				local w = self:GetParent():GetChild("Label"):GetZoomedWidth()
				self:zoomto(w, 3):visible(isOn(p.view))
			end,
		},
	}
end

-- the BMS 7k ranking site when logged in from the game; the header switches
-- between it and the local ranking, the site first
local hasIR = BMSRanking and BMSRanking.loggedIn()
if hasIR then
	local R = BMSRanking
	-- the site keeps O2Jam mode plays of a BMS chart on an "O" key: the
	-- board of the rules this score was played by
	local ck = steps:GetChartKey()
	if o2jam and isO2JamSteps and not isO2JamSteps(steps) then
		ck = "O" .. ck:sub(2)
	end
	local board

	local ir = Def.ActorFrame {
		Name = "IRRanking",
		BeginCommand = function(self)
			-- another judge rank of the same result: the board is loaded already
			if rebuilt and R.cache[ck] and R.cache[ck].board then
				board = R.cache[ck].board
			else
				R.forget(ck)
				board = R.chart(ck)
			end
			self:playcommand("Show")
		end,
		BMSBoardLoadedMessageCommand = function(self, params)
			if params.chartkey == ck then
				board = R.cache[ck] and R.cache[ck].board
				self:playcommand("Show")
			end
		end,
		BMSScoreUploadedMessageCommand = function(self, params)
			-- once, by the result built first
			if params.ok and not rebuilt then
				R.sendUnrankedCalc(params.chartkey, params.response)
			end
			-- the game names the chart by its own key, the board may be the "O" one
			if params.chartkey == ck or params.chartkey == steps:GetChartKey() then
				R.forget(ck)
				board = R.chart(ck)
				self:playcommand("Show")
			end
		end,
	}

	-- this play's place: how many players have more EX, plus one
	local function playPlace()
		if not board or board.err then
			return nil
		end
		local above = 0
		for _, r in ipairs(board.rows) do
			if r.ex > curEx and not (board.me == r) then
				above = above + 1
			end
		end
		return above + 1
	end

	ir[#ir + 1] = LoadFont(rxFont.normal) .. {
		InitCommand = function(self)
			self:halign(1):xy(RX1, RY):zoom(rxZoom(rxFont.normal, 14)):maxwidth(summaryW / rxZoom(rxFont.normal, 14)):diffuse(rxColor("muted"))
		end,
		ShowCommand = function(self)
			if not board or board.err then
				self:settext("")
				return
			end
			local parts = {}
			if board.me then
				parts[#parts + 1] = "best #" .. board.me.rank
			end
			local p = playPlace()
			if p then
				parts[#parts + 1] = "now #" .. p
			end
			parts[#parts + 1] = (board.players or 0) .. " players"
			self:settext(table.concat(parts, "   ·   "))
		end,
	}
	ir[#ir + 1] = LoadFont(rxFont.normal) .. {
		InitCommand = function(self)
			self:xy((RX0 + RX1) / 2, rowY(2)):zoom(rxZoom(rxFont.normal, 16)):maxwidth((RX1 - RX0) / rxZoom(rxFont.normal, 16)):diffuse(rxColor("muted"))
		end,
		ShowCommand = function(self)
			if not board then
				self:settext("Loading…")
			elseif board.err then
				self:settext(board.err)
			elseif #board.rows == 0 then
				self:settext("No scores yet, sending yours…")
			else
				self:settext("")
			end
		end,
	}

	-- ten places; the last one is you when you are further down
	local function rowFor(k)
		if not board or board.err then
			return nil
		end
		if k == 7 and board.me and board.me.rank > 7 then
			return board.me
		end
		return board.rows[k]
	end
	local function gapToTop(r)
		local top = board.rows[1]
		return r.ex - (top and top.ex or r.ex)
	end
	for k = 1, 7 do
		local y = rowY(k)
		local row = Def.ActorFrame {
			ShowCommand = function(self)
				local r = rowFor(k)
				self:visible(r ~= nil)
				if r then
					self:playcommand("Row", {row = r})
				end
				if fin and r and r == board.me and r.ex == curEx and not live.placed then
					-- the site has this play: it takes its place
					live.placed = true
					self:finishtweening():diffusealpha(0):addx(60)
					self:sleep(math.max(0, END + 0.5 - q) / RXFlow.SPEED):decelerate(0.35):addx(-60):diffusealpha(1)
				end
			end,
			OnCommand = function(self)
				if live.placed and rowFor(k) == board.me then
					return
				end
				fadeIn(self, at(100 + 20 * k, 400 + 30 * k), 100)
			end,
		} .. skippable
		row[#row + 1] = Box(RX0, y - rowH / 2 + 2, RX1 - RX0, rowH - 4, rxColor("white", 0.08)) .. {
			RowCommand = function(self, p)
				self:visible(board.me == p.row)
			end,
		}
		row[#row + 1] = Box(RX0, y + rowH / 2 - 1, RX1 - RX0, 1, rxColor("white", 0.06))
		row[#row + 1] = Text(rxFont.semibold, RX0 + 30, y, 17, 1, 40, "") .. {
			RowCommand = function(self, p)
				local r = p.row.rank
				self:settext(tostring(r))
				self:diffuse(r == 1 and rxColor("gold") or r == 2 and rxColor("silver") or r == 3 and rxColor("bronze") or rxColor("muted"))
			end,
		}
		row[#row + 1] = Box(RX0 + 42, y - 12, 6, 24, rxColor("noplay")) .. {
			RowCommand = function(self, p)
				self:diffuse(rxSiteLampColor(p.row.lamp))
			end,
		}
		row[#row + 1] = Text(rxFont.normal, RX0 + 64, y, 16, 0, 270, "") .. {
			RowCommand = function(self, p)
				self:settext(p.row.name .. "   " .. R.rate(board, p.row, notes))
				self:diffuse(board.me == p.row and rxColor("white") or rxColor("text"))
			end,
		}
		row[#row + 1] = Text(rxFont.semibold, RX1 - 80, y, 18, 1, 90, "", rxColor("white")) .. {
			RowCommand = function(self, p)
				self:settext(not o2jam and tostring(p.row.ex) or "")
			end,
		}
		row[#row + 1] = Text(rxFont.normal, RX1, y, 14, 1, 70, "", rxColor("muted")) .. {
			RowCommand = function(self, p)
				local d = gapToTop(p.row)
				self:settext((not o2jam and d ~= 0) and signed(d) or "")
			end,
		}
		ir[#ir + 1] = row
	end
	t[#t + 1] = ir
end

-- multiplayer: everyone's score of this round, best first. The scores come
-- from the server one by one as the players finish (NSMAN:GetEvalScores).
-- Scores stay on the judge rank each player had. BP is BAD + POOR (O2Jam:
-- BAD + MISS), the empty POORs are not sent.
if inRoom then
	local ROOM_ROWS = 8
	local myName = NSMAN:GetLoggedInUsername() or ""
	local list = {}

	local function entryOf(name, s, me)
		local function n(x)
			return s:GetTapNoteScore("TapNoteScore_" .. x)
		end
		local e = {
			name = name,
			me = me,
			o2 = isO2JamScore(s),
			bp = n("W4") + n("W5") + n("Miss"),
			lamp = getBMSLampFromScore(s),
			speed = s:GetMusicRate(),
		}
		local judged = n("W1") + n("W2") + n("W3") + e.bp
		-- a failed play counts the notes it did not reach
		local total = math.max(e.lamp == 6 and math.max(judged, notes) or judged, 1)
		if e.o2 then
			local v = getO2JamScoreOf(n("W1") + n("W2"), n("W3"), judged, total)
			e.ex = math.floor(v * 1000 + 0.5)
			e.rate = v / 100
			e.grade = getO2JamGrade(v)
		else
			e.ex = n("W1") * 2 + n("W2")
			e.rate = e.ex / (total * 2)
			e.grade = djNames[8]
			for i = 1, 7 do
				if e.rate >= (9 - i) / 9 then
					e.grade = djNames[i]
					break
				end
			end
		end
		return e
	end

	-- the HighScores live in the game's own list, which moves when a score
	-- comes in: read what is needed right away, never keep them
	local function readScores()
		list = {}
		local found = false
		local mixed = false
		for _, m in ipairs(NSMAN:GetEvalScores() or {}) do
			local me = m.user:lower() == myName:lower()
			found = found or me
			list[#list + 1] = entryOf(m.user, m.highscore, me)
		end
		if not found then
			list[#list + 1] = entryOf(myName ~= "" and myName or "You", score, true)
		end
		for _, e in ipairs(list) do
			mixed = mixed or e.o2 ~= list[1].o2
		end
		list.mixed = mixed
		table.sort(list, function(a, b)
			-- BMS and O2Jam scores in one room only compare by rate
			local va, vb = mixed and a.rate or a.ex, mixed and b.rate or b.ex
			if va ~= vb then
				return va > vb
			elseif a.bp ~= b.bp then
				return a.bp < b.bp
			end
			return a.name:lower() < b.name:lower()
		end)
		for i, e in ipairs(list) do
			e.place = i
		end
	end

	-- the last row is you when you are further down
	local function rowFor(k)
		if k == ROOM_ROWS then
			for i = k + 1, #list do
				if list[i].me then
					return list[i]
				end
			end
		end
		return list[k]
	end

	local room = Def.ActorFrame {
		Name = "RoomRanking",
		BeginCommand = function(self)
			self:playcommand("Show")
		end,
		NewMultiScoreMessageCommand = function(self)
			self:playcommand("Show")
		end,
		ShowCommand = function(self)
			readScores()
			-- the winner goes into the room view's history (_netroom.lua)
			if not rebuilt and #list > 1 and BMSNetRoomResult then
				local winners = {}
				for i, e in ipairs(list) do
					winners[i] = {user = e.name}
				end
				BMSNetRoomResult(winners)
			end
			self:playcommand("Rows")
		end,
	}
	room[#room + 1] = Text(rxFont.normal, RX1, RY, 14, 1, summaryW, "", rxColor("muted")) .. {
		RowsCommand = function(self)
			local place
			for i, e in ipairs(list) do
				if e.me then
					place = i
				end
			end
			local text = string.format("#%d of %d", place or 0, #list)
			if viewRank ~= playedRank then
				text = text .. "   ·   as played"
			end
			self:settext(text)
		end,
	}
	for k = 1, ROOM_ROWS do
		local y = rowY(k)
		local row = Def.ActorFrame {
			RowsCommand = function(self)
				local e = rowFor(k)
				self:visible(e ~= nil)
				if e then
					self:playcommand("Row", {row = e})
				end
			end,
			OnCommand = function(self)
				fadeIn(self, at(100 + 20 * k, 400 + 30 * k), 100)
			end,
		} .. skippable
		row[#row + 1] = Box(RX0, y - rowH / 2 + 2, RX1 - RX0, rowH - 4, rxColor("white", 0.08)) .. {
			RowCommand = function(self, p)
				self:visible(p.row.me)
			end,
		}
		row[#row + 1] = Box(RX0, y + rowH / 2 - 1, RX1 - RX0, 1, rxColor("white", 0.06))
		row[#row + 1] = Text(rxFont.semibold, RX0 + 30, y, 17, 1, 40, "") .. {
			RowCommand = function(self, p)
				local r = p.row.place
				self:settext(tostring(r))
				self:diffuse(r == 1 and rxColor("gold") or r == 2 and rxColor("silver") or r == 3 and rxColor("bronze") or rxColor("muted"))
			end,
		}
		row[#row + 1] = Box(RX0 + 42, y - 12, 6, 24, rxColor("noplay")) .. {
			RowCommand = function(self, p)
				self:diffuse(rxSiteLampColor(p.row.lamp))
			end,
		}
		row[#row + 1] = Text(rxFont.normal, RX0 + 64, y, 16, 0, 140, "") .. {
			RowCommand = function(self, p)
				local e = p.row
				local name = e.name
				if math.abs(e.speed - score:GetMusicRate()) > 0.001 then
					name = name .. "  " .. getRateString(notShit.round(e.speed, 3))
				end
				self:settext(name):diffuse(e.me and rxColor("white") or rxColor("text"))
			end,
		}
		row[#row + 1] = Text(rxFont.normal, RX0 + 262, y, 14, 1, 52, "", rxColor("muted")) .. {
			RowCommand = function(self, p)
				self:settext("BP " .. p.row.bp)
			end,
		}
		row[#row + 1] = Text(rxFont.normal, RX0 + 336, y, 14, 1, 68, "") .. {
			RowCommand = function(self, p)
				local e = p.row
				self:settext(e.o2 and e.grade or string.format("%.2f%% %s", e.rate * 100, e.grade))
			end,
		}
		row[#row + 1] = Text(rxFont.semibold, RX0 + 402, y, 18, 1, 62, "", rxColor("white")) .. {
			RowCommand = function(self, p)
				local e = p.row
				self:settext(e.o2 and string.format("%.3f", e.ex / 1000) or tostring(e.ex))
			end,
		}
		-- behind the first
		row[#row + 1] = Text(rxFont.normal, RX1, y, 14, 1, 52, "", rxColor("muted")) .. {
			RowCommand = function(self, p)
				local e = p.row
				local d = list[1].ex - e.ex
				if e.place == 1 or list.mixed or d == 0 then
					self:settext("")
				elseif e.o2 then
					self:settext(string.format("−%.3f", d / 1000))
				else
					self:settext(signed(-d))
				end
			end,
		}
		room[#room + 1] = row
	end
	t[#t + 1] = room
end

-- the tabs: {view, label, x}; the room first in multiplayer
local rankTabs = {}
if inRoom then
	rankTabs = {{"room", "ROOM", RX0}, {"ir", "ONLINE", RX0 + 85}, {"local", "LOCAL", RX0 + 190}}
else
	rankTabs = {{"ir", "ONLINE", RX0}, {"local", "LOCAL", RX0 + 110}}
end
t[#t + 1] = Box(RX0, RY + 22, RX1 - RX0, 1, rxColor("line"))
for _, tab in ipairs(rankTabs) do
	t[#t + 1] = RankTab(tab[2], tab[3], function(view) return view == tab[1] end)
end
do
	local showView = inRoom and "room" or hasIR and "ir" or "local"
	-- the picked tab stays when the result is built on another judge rank
	if rebuilt and BMSResultView.tab then
		showView = BMSResultView.tab
	end
	t[#t + 1] = Def.ActorFrame {
		BeginCommand = function(self)
			MESSAGEMAN:Broadcast("Switch", {view = showView})
		end,
		SwitchMessageCommand = function(self, p)
			showView = p.view
			BMSResultView.tab = p.view
			local f = self:GetParent()
			for name, view in pairs({RoomRanking = "room", IRRanking = "ir", LocalRanking = "local"}) do
				local c = f:GetChild(name)
				if c then
					c:visible(view == showView)
				end
			end
		end,
	}
	for i, tab in ipairs(rankTabs) do
		local x1 = tab[3] - 8
		local x2 = rankTabs[i + 1] and rankTabs[i + 1][3] - 8 or tab[3] + 92
		t[#t + 1] = UIElements.QuadButton(1, 1) .. {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(x1, RY - 20):zoomto(x2 - x1, 40):diffusealpha(0)
			end,
			MouseDownCommand = function(self, params)
				if params.event ~= "DeviceButton_left mouse button" then
					return
				end
				local view = tab[1]
				if not inRoom then
					-- two tabs: a click anywhere on them switches
					view = showView == "ir" and "local" or "ir"
				end
				if view == showView or (view == "ir" and not hasIR) then
					return
				end
				MESSAGEMAN:Broadcast("Switch", {view = view})
			end,
		}
	end
end

---------------------------------------------------------------------------
-- CLEAR / FAILED: a huge word over the screen that drops away
---------------------------------------------------------------------------

if fin then
	t[#t + 1] = LoadActor("../_rxsongresult", {
		fin = fin,
		live = live,
		time = function(v)
			q = v
		end,
		run = RUN, runLength = RUN_LENGTH, stamp = STAMP,
		title = {x = 46, y = 92, px = 112, w = 1830, text = (song:GetDisplayMainTitle():gsub("[\r\n]+", " "))},
		level = {x = 56, y = 178, px = 26, w = 1000, stays = tablesText == fin.levelText},
		graph = {x = GX, y = GY, w = GW, h = GH, line = gaugeLife(viewGauges[viewIndex], gaugeSamples)},
		taps = taps,
		seconds = finalSecond,
		counts = {counts[1], counts[2], counts[3], counts[4], counts[5], emptyPoors},
		fast = fast,
		slow = slow,
		maxCombo = maxCombo(score),
		-- the texts for a score so far
		rate = function(c, part)
			if o2jam then
				return string.format("%.3f", getO2JamScore(score) * part)
			end
			return pct(c[1] * 2 + c[2])
		end,
		big = function(c, combo)
			return tostring(o2jam and combo or c[1] * 2 + c[2])
		end,
		grade = function(c, part)
			if o2jam then
				local g = getO2JamGrade(getO2JamScore(score) * part)
				return g, getO2JamGradeColor(g)
			end
			return djNames[djLevel(c[1] * 2 + c[2])], rxColor("white")
		end,
		small = not o2jam and function(c, combo)
			local ex = c[1] * 2 + c[2]
			local i = djLevel(ex)
			local parts = {"TO " .. (i == 1 and "MAX" or "AAA") .. " " .. signed(ex - (i == 1 and maxEx or djBorder(1)))}
			if i > 2 then
				parts[#parts + 1] = djNames[i - 1] .. " " .. signed(ex - djBorder(i - 1))
			end
			parts[#parts + 1] = "MAX COMBO " .. combo
			parts[#parts + 1] = "MISS " .. (c[4] + c[5] + c[6])
			return table.concat(parts, "   ·   ")
		end or nil,
	})
end

t[#t + 1] = not fin and Def.ActorFrame {
	InitCommand = function(self)
		self:xy(W / 2, H / 2)
	end,
	Def.Quad {
		InitCommand = function(self)
			self:zoomto(W + side * 2, 300):diffuse(cleared and color("0.83,1,0.23,0") or color("0.9,0.12,0.15,0"))
		end,
		OnCommand = function(self)
			if rebuilt then
				return
			end
			self:linear(0.12):diffusealpha(1):sleep(0.75):linear(0.25):diffusealpha(0)
		end,
	},
	LoadFont(rxFont.black) .. {
		InitCommand = function(self)
			self:zoom(rxZoom(rxFont.black, 220)):settext(cleared and "CLEAR" or "FAILED")
			self:diffuse(ink):diffusealpha(0)
		end,
		OnCommand = function(self)
			if rebuilt then
				return
			end
			self:linear(0.15):diffusealpha(1):sleep(0.72):accelerate(0.25):addy(60):diffusealpha(0)
		end,
	},
} or Def.ActorFrame {}

---------------------------------------------------------------------------
-- a song of a dan course: hand this song over for the COURSE RESULT screen
---------------------------------------------------------------------------

if BMSDan and BMSDan.addCourseSong and isCurrentPlay and not o2jam and not rebuilt then
	local life = {}
	local full = gaugeLife(gaugeName, math.floor(gw / 2)) or {}
	local n = 200
	for i = 1, n do
		local k = math.max(1, math.min(#full, math.floor((i - 0.5) / n * #full) + 1))
		life[i] = full[k] or 0
	end
	BMSDan.addCourseSong {
		key = score:GetScoreKey(),
		notes = notes,
		counts = {counts[1], counts[2], counts[3], counts[4], counts[5]},
		emptyPoors = emptyPoors,
		fast = {fast[1], fast[2], fast[3], fast[4], fast[5], fast[6]},
		slow = {slow[1], slow[2], slow[3], slow[4], slow[5], slow[6]},
		miss = curMiss,
		maxCombo = maxCombo(score),
		arrange = arrange,
		life = life,
	}
end

return Def.ActorFrame {Name = "RXView" .. viewRank, t}
