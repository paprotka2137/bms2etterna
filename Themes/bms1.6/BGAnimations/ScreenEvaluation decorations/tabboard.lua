-- bms1.6 addon: the scoreboard (user asked 2026-12-16). Hold TAB on the 7k
-- result screen, like the scoreboard of the old team shooters: one table with
-- this play, your best before it and the best plays of your rivals and the top
-- players on the ranking site, by EX score. Under it this play's judgments and
-- a line on what changed. Release TAB and it is gone.
local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats()
local score = pss:GetHighScore()
if score == nil or score:GetScoreKey() == "" then
	score = SCOREMAN:GetMostRecentScore() or SCOREMAN:GetTempReplayScore()
end
local song = GAMESTATE:GetCurrentSong()
local steps = GAMESTATE:GetCurrentSteps()
if not score or not song or not steps then
	return Def.ActorFrame {}
end

local s = ecfnScale()
local WX, WY, WW, WH = 260, 120, 1400, 760
local TX, TY, TW, TH = 280, 230, 1360, 440
local ROWS, PITCH = 8, 50
local cols = {name = 292, lamp = 652, ex = 832, rate = 992, grade = 1122, bp = 1232, combo = 1322, date = 1442}

-- O2Jam plays: ex is the O2Jam score in thousandths, like on the site, which
-- keeps O2Jam mode plays of a BMS chart on an "O" key
local o2jam = isO2JamScore(score)
local siteKey = steps:GetChartKey()
local ck = siteKey
if o2jam and not isO2JamSteps(steps) then
	siteKey = "O" .. ck:sub(2)
end
local function tns(sc, x)
	return sc:GetTapNoteScore("TapNoteScore_" .. x)
end
local function exOf(sc)
	if o2jam then
		return math.floor(getO2JamScore(sc) * 1000 + 0.5)
	end
	return tns(sc, "W1") * 2 + tns(sc, "W2")
end
local function bpOf(sc)
	return tns(sc, "W4") + tns(sc, "W5") + tns(sc, "Miss")
end
local notes = 0
for _, j in ipairs({"W1", "W2", "W3", "W4", "W5", "Miss"}) do
	notes = notes + tns(score, j)
end

local function rateOf(ex, n)
	if o2jam then
		return ex / 100000
	end
	n = (n and n > 0) and n or notes
	if n <= 0 then
		return 0
	end
	return ex / (n * 2)
end
local function grade(r)
	if o2jam then
		return getO2JamGrade(r * 100)
	end
	local levels = {"F", "F", "E", "D", "C", "B", "A", "AA", "AAA"}
	return levels[math.max(1, math.min(9, math.floor(r * 9) + 1))]
end

-- a score or a difference of two, as shown
local function exText(v)
	return o2jam and string.format("%.3f", v / 1000) or tostring(v)
end
local unit = o2jam and "points" or "EX"

local function fromScore(sc, label, kind, date)
	return {
		name = label, kind = kind, lamp = getBMSLampFromScore(sc), ex = exOf(sc), bp = bpOf(sc),
		combo = sc:GetMaxCombo(), date = date or sc:GetDate():sub(1, 10),
	}
end

-- this play and the best local play before it, at the same rate and rules
local mine = fromScore(score, "YOU  (this play)", "now", "now")
local before
do
	local rates = SCOREMAN:GetScoresByKey(ck)
	local myRate, myO2 = score:GetMusicRate(), isO2JamScore and isO2JamScore(score)
	if rates then
		for _, hsl in pairs(rates) do
			for _, sc in ipairs(hsl:GetScores()) do
				local same = not bmsScoreInView or bmsScoreInView(sc, steps, myRate, myO2)
				if same and sc:GetScoreKey() ~= score:GetScoreKey() and (before == nil or exOf(sc) > before.ex) then
					before = fromScore(sc, "YOU  (best before)", "before")
					before.sc = sc
				end
			end
		end
	end
	-- the best lamp before: the lowest site lamp number of the other plays
	if before and rates then
		for _, hsl in pairs(rates) do
			for _, sc in ipairs(hsl:GetScores()) do
				if sc:GetScoreKey() ~= score:GetScoreKey() then
					before.bestLamp = math.min(before.bestLamp or 6, getBMSLampFromScore(sc))
				end
			end
		end
	end
end

local rivalSet = {}
if getPacemakerRivalNames then
	for _, n in ipairs(getPacemakerRivalNames()) do
		rivalSet[string.lower(n)] = true
	end
end

local rows, summary = {}, ""
local board

local function rebuild()
	rows = {mine}
	if before then
		rows[#rows + 1] = before
	end
	local online = {}
	if board and not board.err then
		local me = BMSRanking.name and string.lower(BMSRanking.name()) or ""
		-- rivals first, then the top of the board, until the table is full
		for pass = 1, 2 do
			for _, r in ipairs(board.rows) do
				local lower = string.lower(r.name)
				local isRival = rivalSet[lower] == true
				if lower ~= me and ((pass == 1 and isRival) or (pass == 2 and not isRival)) and #rows + #online < ROWS then
					online[#online + 1] = {
						name = r.name .. (isRival and "  (rival)" or ""), kind = isRival and "rival" or "site",
						lamp = r.lamp, ex = r.ex, bp = r.bp, combo = r.combo, date = (r.date or ""):sub(1, 10),
						n = board.notes, rival = isRival, plain = r.name,
					}
				end
			end
		end
	end
	for _, r in ipairs(online) do
		rows[#rows + 1] = r
	end
	table.sort(rows, function(a, b)
		if a.ex ~= b.ex then
			return a.ex > b.ex
		end
		return a.kind == "now"
	end)

	-- what changed
	local parts = {}
	if before then
		local d = mine.ex - before.ex
		parts[#parts + 1] = d > 0 and string.format("+%s %s over your best", exText(d), unit) or d == 0 and "the same score as your best" or string.format("%s %s under your best", exText(d), unit)
		if before.bestLamp and mine.lamp < before.bestLamp then
			parts[#parts + 1] = "new lamp: " .. getBMSLampInfo(mine.lamp, 0)
		end
	else
		parts[#parts + 1] = "your first play of this chart"
	end
	local ahead
	for _, r in ipairs(online) do
		if r.rival and r.ex > mine.ex and (ahead == nil or r.ex < ahead.ex) then
			ahead = r
		end
	end
	if ahead then
		parts[#parts + 1] = string.format("rival %s is %s %s ahead", ahead.plain, exText(ahead.ex - mine.ex), unit)
	elseif next(rivalSet) and #online > 0 then
		parts[#parts + 1] = "ahead of every rival here"
	end
	if board == nil and BMSRanking and BMSRanking.loggedIn and BMSRanking.loggedIn() then
		parts[#parts + 1] = "loading the ranking site..."
	end
	summary = table.concat(parts, "   ·   ")
	MESSAGEMAN:Broadcast("BMS16Board")
end

local shown = false
local f = Def.ActorFrame {
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(s):visible(false)
	end,
	OnCommand = function(self)
		local R = BMSRanking
		if R and R.loggedIn and R.loggedIn() then
			board = R.cache and R.cache[siteKey] and R.cache[siteKey].board or nil
			if not board then
				board = R.chart(siteKey)
			end
		end
		rebuild()
		SCREENMAN:GetTopScreen():AddInputCallback(function(event)
			if event.DeviceInput.button ~= "DeviceButton_tab" then
				return false
			end
			if event.type == "InputEventType_FirstPress" and not shown then
				shown = true
				self:stoptweening():visible(true):diffusealpha(0):linear(0.08):diffusealpha(1)
			elseif event.type == "InputEventType_Release" and shown then
				shown = false
				self:stoptweening():linear(0.08):diffusealpha(0):queuecommand("Hide")
			end
			return false
		end)
	end,
	BMS16BoardMessageCommand = function(self)
		self:playcommand("Refresh")
	end,
	HideCommand = function(self)
		if not shown then
			self:visible(false)
		end
	end,
	BMSBoardLoadedMessageCommand = function(self, params)
		if params.chartkey == siteKey and BMSRanking and BMSRanking.cache[siteKey] then
			board = BMSRanking.cache[siteKey].board
			rebuild()
		end
	end,
	Def.Quad {
		InitCommand = function(self)
			self:xy(960, 540):zoomto(1920 * 2, 1080):diffuse(color("0,0,0,0.5"))
		end,
	},
	vgWindow(WX, WY, WW, WH, song:GetDisplayMainTitle() .. "  —  scoreboard", 30, 16),
	vgField(TX, TY, TW, TH),
	-- the play's clear and gauge
	LoadFont(rxFont.bold) .. {
		InitCommand = function(self)
			local cleared = mine.lamp < 6
			self:halign(0):valign(0.5):xy(WX + 30, WY + 68):zoom(rxZoom(rxFont.bold, 30))
			self:settext(cleared and "CLEARED" or "FAILED"):diffuse(rxSiteLampColor(cleared and math.min(mine.lamp, 5) or 6))
		end,
	},
	LoadFont(rxFont.normal) .. {
		InitCommand = function(self)
			local z = rxZoom(rxFont.normal, 20)
			self:halign(1):valign(0.5):xy(WX + WW - 30, WY + 68):zoom(z):maxwidth(800 / z):diffuse(rxColor("text"))
			local t = getBMSLampInfo(mine.lamp, 0) or ""
			local r = score:GetMusicRate()
			if math.abs(r - 1) > 0.001 then
				t = t .. "   ·   " .. getRateString(r)
			end
			self:settext(t)
		end,
	},
}
-- the table's header
local heads = {{"name", "Player"}, {"lamp", "Lamp"}, {"ex", o2jam and "Score" or "EX"}, {"rate", "Rate"}, {"grade", "Grade"}, {"bp", "BP"}, {"combo", "Combo"}, {"date", "Date"}}
for _, h in ipairs(heads) do
	f[#f + 1] = rxLabel(rxFont.normal, cols[h[1]], TY + 17, 15, 0, h[2], rxColor("muted"))
end
f[#f + 1] = vgEtchH(TX + 4, TY + 34, TW - 8)

for k = 1, ROWS do
	local y = TY + 36 + PITCH * (k - 1) + PITCH / 2
	local function get(fn)
		return function()
			local r = rows[k]
			return r and fn(r) or ""
		end
	end
	local row = Def.ActorFrame {
		BMS16BoardMessageCommand = function(self)
			self:visible(rows[k] ~= nil)
		end,
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):xy(TX + 3, y):zoomto(TW - 6, PITCH - 4)
			end,
			BMS16BoardMessageCommand = function(self)
				local r = rows[k]
				if r and r.kind == "now" then
					self:diffuse(rxColor("select"))
				else
					self:diffuse(rxColor("white", k % 2 == 0 and 0.04 or 0))
				end
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):xy(cols.lamp, y):zoomto(150, 28)
			end,
			BMS16BoardMessageCommand = function(self)
				local r = rows[k]
				self:diffuse(rxSiteLampColor(r and r.lamp or 0))
			end,
		},
		LoadFont(rxFont.bold) .. {
			InitCommand = function(self)
				local z = rxZoom(rxFont.bold, 13)
				self:xy(cols.lamp + 75, y):zoom(z):maxwidth(140 / z):diffuse(color("#1d2119"))
			end,
			BMS16BoardMessageCommand = function(self)
				local r = rows[k]
				self:settext(r and string.upper(getBMSLampInfo(r.lamp, 0) or "") or "")
			end,
		},
		LoadFont(rxFont.semibold) .. {
			InitCommand = function(self)
				local z = rxZoom(rxFont.semibold, 20)
				self:halign(0):xy(cols.name, y):zoom(z):maxwidth(340 / z)
			end,
			BMS16BoardMessageCommand = function(self)
				local r = rows[k]
				self:settext(r and r.name or "")
				self:diffuse(r and r.kind == "now" and rxColor("white") or r and r.rival and rxColor("accent") or rxColor("text"))
			end,
		},
		rxText(rxFont.semibold, cols.ex, y, 20, 0, 140, get(function(r) return exText(r.ex) end), rxColor("white")),
		rxText(rxFont.normal, cols.rate, y, 17, 0, 120, get(function(r) return string.format("%.2f%%", math.floor(rateOf(r.ex, r.n) * 10000) / 100) end), rxColor("text")),
		rxText(rxFont.normal, cols.grade, y, 17, 0, 100, get(function(r) return grade(rateOf(r.ex, r.n)) end), rxColor("text")),
		rxText(rxFont.normal, cols.bp, y, 17, 0, 80, get(function(r) return tostring(r.bp or "-") end), rxColor("text")),
		rxText(rxFont.normal, cols.combo, y, 17, 0, 110, get(function(r) return tostring(r.combo or "-") end), rxColor("text")),
		rxText(rxFont.normal, cols.date, y, 17, 0, 180, get(function(r) return r.date end), rxColor("text")),
	}
	f[#f + 1] = row
end

-- this play's judgments
local judges = o2jam and {{"COOL", "W1", "pg"}, {"GOOD", "W3", "gd"}, {"BAD", "W4", "bd"}, {"MISS", "Miss", "pr"}} or
	{{"PGREAT", "W1", "pg"}, {"GREAT", "W2", "gr"}, {"GOOD", "W3", "gd"}, {"BAD", "W4", "bd"}, {"POOR", "Miss", "pr"}}
for i, j in ipairs(judges) do
	local x = 300 + (i - 1) * 220
	local n = tns(score, j[2])
	if j[2] == "W4" then
		n = n + tns(score, "W5")
	end
	f[#f + 1] = rxLabel(rxFont.normal, x, 700, 15, 0, j[1], rxColor("muted"))
	f[#f + 1] = rxLabel(rxFont.bold, x, 734, 30, 0, tostring(n), rxColor(j[3]))
end
f[#f + 1] = rxLabel(rxFont.normal, 1400, 700, 15, 0, "MAX COMBO", rxColor("muted"))
f[#f + 1] = rxLabel(rxFont.bold, 1400, 734, 30, 0, tostring(score:GetMaxCombo()), rxColor("white"))
f[#f + 1] = rxText(rxFont.normal, 300, 790, 18, 0, 1320, function() return summary end, rxColor("accent"))
f[#f + 1] = rxLabel(rxFont.normal, WX + WW - 30, WY + WH - 26, 14, 1, "release TAB to close", rxColor("dim"))
return f
