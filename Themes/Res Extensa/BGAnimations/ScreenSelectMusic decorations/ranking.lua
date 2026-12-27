-- 7k: the "Ranking" window (key 1, in place of the Scores tab). IR shows the
-- BMS 7k ranking site's board for the selected chart and logs in to the site,
-- LOCAL lists this profile's scores on it with the eval screen and replays.
-- Its look is Scripts/ECFNWindow.lua's.
local W = ECFNWindow
local R = BMSRanking
local tab = 10
local rowsShown = 15
local listY = 262
-- the two lines of buttons under the list
local BUTTONS_Y, UPLOAD_Y = 926, 974

local ck
local board
-- "ir" or "local", kept while the game runs
BMSRankingMode = BMSRankingMode or (R.loggedIn() and "ir" or "local")
local localRows = {}
local localPage = 0
local selected -- the local score the buttons act on
local netScreen = false
-- IR: the board row whose play is open over the list, and its details
-- from the site (nil while they load)
local opened
local detail

local function currentKey()
	local steps = GAMESTATE:GetCurrentSteps()
	if steps and getBMSSiteChartKey then
		return getBMSSiteChartKey(steps)
	end
	return steps and steps:GetChartKey() or nil
end

-- the window, and an actor that counts the moments it waits
local window, timer

local t = W.frame(tab, "BMSRanking", function(self)
	self:playcommand("Load")
end)
t.BeginCommand = function(self)
	window = self
end
local function load(params)
	if window.open then
		window:playcommand("Load", params)
	end
end
t.BMSOptionChangedMessageCommand = function(self, params)
	if self.open and params and params.kind == "PlayMode" then
		self:playcommand("Load")
	end
end
-- the local list and the site's (1.0x only) go by the rate picked now
t.CurrentRateChangedMessageCommand = function(self)
	if self.open then
		self:playcommand("Load")
	end
end
t.CurrentStepsChangedMessageCommand = function(self)
	if self.open then
		-- wait until the wheel stops before asking the site
		timer:stoptweening():sleep(0.25):queuecommand("DelayedLoad")
	end
end
t.LoadCommand = function(self, params)
	ck = currentKey()
	opened = nil
	detail = nil
	if BMSRankingMode == "ir" then
		board = R.chart(ck, params and params.force)
	else
		self:playcommand("LoadLocal")
	end
	self:playcommand("Show")
end
-- every local score on the chart (any rate), best EX first
t.LoadLocalCommand = function(self)
	localRows = {}
	localPage = 0
	selected = nil
	local steps = GAMESTATE:GetCurrentSteps()
	-- the chart's own key: the site's "O" key of an O2Jam mode play is
	-- not a local one
	local rates = steps and SCOREMAN:GetScoresByKey(steps:GetChartKey())
	if not steps or not rates then
		return
	end
	local notes = steps:GetRadarValues(PLAYER_1):GetValue("RadarCategory_Notes")
	local list = {}
	-- only the plays of the play mode (BMS / O2Jam) and rate picked now
	for _, hsl in pairs(rates) do
		for _, sc in ipairs(hsl:GetScores()) do
			if not bmsScoreInView or bmsScoreInView(sc, steps) then
				list[#list + 1] = sc
			end
		end
	end
	local tns = function(sc, x)
		return sc:GetTapNoteScore("TapNoteScore_" .. x)
	end
	for _, sc in ipairs(list) do
		local ex = tns(sc, "W1") * 2 + tns(sc, "W2")
		local rateText = notes > 0 and string.format("%.2f%%", ex / (2 * notes) * 100) or "-"
		-- O2Jam: the DMJam score in thousandths, like the site keeps it
		if isO2JamScore(sc) then
			local v = getO2JamScore(sc)
			ex = math.floor(v * 1000 + 0.5)
			rateText = string.format("%.3f %s", v, getO2JamGrade(v))
		end
		local label = sc:GetDate():sub(1, 16)
		if math.abs(sc:GetMusicRate() - 1) > 0.001 then
			label = label .. "  " .. getRateString(notShit.round(sc:GetMusicRate(), 3))
		end
		localRows[#localRows + 1] = {
			name = label,
			lamp = getBMSLampFromScore(sc),
			ex = ex,
			bp = getBMSMissCount(sc),
			lane = R.shortLane(R.laneOf(sc:GetModifiers())),
			laneOrder = R.laneOrderOf(sc),
			rateText = rateText,
			score = sc,
		}
	end
	table.sort(localRows, function(a, b)
		if a.ex ~= b.ex then
			return a.ex > b.ex
		end
		return a.score:GetDate() > b.score:GetDate()
	end)
	for i, r in ipairs(localRows) do
		r.rank = i
	end
	selected = localRows[1]
end
t.BMSBoardLoadedMessageCommand = function(self, params)
	if self.open and params.chartkey == ck then
		board = R.cache[ck] and R.cache[ck].board
		self:playcommand("Show")
	end
end
t.BMSScoreDetailLoadedMessageCommand = function(self, params)
	if self.open and opened and params.chartkey == ck and params.name == opened.name then
		detail = R.scoreDetail(ck, opened)
		self:playcommand("Show")
	end
end
t.BMSScoreUploadedMessageCommand = function(self, params)
	-- the answer can come after the result screen is gone
	if params.ok then
		R.sendUnrankedCalc(params.chartkey, params.response)
	end
	R.forget(params.chartkey)
	if self.open then
		self:playcommand("Load")
	end
end
t.BMSLoginChangedMessageCommand = function(self)
	R.forget()
	if self.open then
		self:playcommand("Load")
	end
end

t[#t + 1] = Def.Actor {
	InitCommand = function(self)
		timer = self
	end,
	DelayedLoadCommand = function(self)
		load()
	end,
	BMSLoginStep2Command = function(self)
		if R.step2 then
			local f = R.step2
			R.step2 = nil
			f()
		end
	end,
}

---------------------------------------------------------------------------
-- what the window shows
---------------------------------------------------------------------------

local function isIR()
	return BMSRankingMode == "ir"
end
local function refresh()
	window:playcommand("Show")
end
local function plural(n, word)
	return string.format("%d %s%s", n, word, n == 1 and "" or "s")
end

t[#t + 1] = W.info(function()
	if not isIR() then
		return #localRows > 0 and plural(#localRows, "local score") or ""
	elseif not board or board.err or #board.rows == 0 then
		return ""
	end
	local s = plural(board.players, "player")
	return board.me and s .. "   You are #" .. board.me.rank or s
end)

t[#t + 1] = W.drop(0, {
	W.switch {
		x = W.LEFT, y = W.CONTROLS, items = {{"ir", "IR"}, {"local", "LOCAL"}},
		get = function()
			return BMSRankingMode
		end,
		set = function(mode)
			if mode ~= BMSRankingMode then
				BMSRankingMode = mode
				load()
			end
		end,
	},
	-- who is logged in to the site
	W.text {x = 1020, y = W.CONTROLS, px = 21, font = rxFont.semibold, align = 1, w = 660, color = W.gray, get = function()
		if not R.available() then
			return "This build of the game has no ranking support"
		elseif R.loggedIn() then
			return R.name(), W.pale
		end
		return "Not logged in, your plays are not sent"
	end},
	W.button {
		x = W.RIGHT, y = W.CONTROLS, w = 150, align = 1,
		shown = R.available,
		label = function()
			return R.loggedIn() and "LOG OUT" or "LOG IN"
		end,
		click = function()
			if R.loggedIn() then
				R.logout()
				ms.ok("Ranking: logged out")
			else
				R.askLogin(timer)
			end
		end,
	},
})

---------------------------------------------------------------------------
-- the list
---------------------------------------------------------------------------

-- the last line shows you when you are below the shown places
local function rowFor(i)
	if not isIR() then
		return localRows[localPage * rowsShown + i]
	end
	if not board or board.err then
		return nil
	end
	if i == rowsShown and board.me and board.me.rank > rowsShown then
		return board.me
	end
	return board.rows[i]
end
local function listShown()
	return not (isIR() and opened)
end

-- RANDOM plays: hovering the lane shows the lane order it was played on, a
-- click takes that order as your own option (custom lanes) instead of opening
-- the line
local function laneCell(i, y)
	local z = rxZoom(rxFont.heavy, 18)
	return Def.ActorFrame {
		RowCommand = function(self, params)
			self.order = params.e.laneOrder
			self:GetChild("Text"):settext(params.e.lane or "-"):diffuse(params.on and W.ink or W.gray)
			self:GetChild("Area"):visible(self.order ~= nil)
		end,
		LoadFont(rxFont.heavy) .. {
			Name = "Text",
			InitCommand = function(self)
				self:xy(660, y):zoom(z):maxwidth(100 / z)
			end,
		},
		UIElements.QuadButton(2, 1) .. {
			Name = "Area",
			InitCommand = function(self)
				self:xy(660, y):zoomto(110, W.ROW - 2):diffusealpha(0)
			end,
			MouseOverCommand = function(self)
				local cell = self:GetParent()
				cell:GetParent():GetChild("Band"):playcommand("MouseOver")
				if cell.order and rowFor(i) then
					TOOLTIP:SetText("LANE ORDER  " .. cell.order .. "  (click to play it)")
					TOOLTIP:Show()
					self.tip = true
				end
			end,
			MouseOutCommand = function(self)
				self:GetParent():GetParent():GetChild("Band"):playcommand("MouseOut")
				if self.tip then
					TOOLTIP:Hide()
					self.tip = false
				end
			end,
			MouseDownCommand = function(self, params)
				if self.tip then
					TOOLTIP:Hide()
					self.tip = false
				end
				local order = self:GetParent().order
				if params.event == "DeviceButton_left mouse button" and order and setBMSLanes and setBMSLanes(order) then
					SCREENMAN:SystemMessage(THEME:GetString("GeneralInfo", "ProfileArrange") .. ": " .. getBMSArrangeText())
				end
			end,
		},
	}
end

local medals = {rxColor("gold"), rxColor("silver"), rxColor("bronze")}
t[#t + 1] = W.list {
	y = listY, rows = rowsShown,
	entry = rowFor,
	shown = listShown,
	id = function()
		return BMSRankingMode .. " " .. tostring(ck) .. " " .. localPage .. " " .. (isIR() and board and #board.rows or 0)
	end,
	-- you on the site's board, or the local score the buttons act on
	picked = function(row)
		if isIR() then
			return board ~= nil and board.me == row
		end
		return selected == row
	end,
	lamp = function(row)
		return rxSiteLampColor(row.lamp)
	end,
	click = function(row)
		if isIR() then
			opened = row
			detail = R.scoreDetail(ck, row)
		else
			selected = row
		end
		refresh()
	end,
	cols = {
		{x = 92, align = 1, head = "#", px = 27, w = 60, get = function(row)
			return tostring(row.rank), isIR() and medals[row.rank] or W.gray
		end},
		{
			x = 120, font = rxFont.bold, px = 24, w = 290,
			head = function()
				return isIR() and "PLAYER" or "DATE", W.gray
			end,
			get = function(row)
				return row.name, W.pale
			end,
		},
		W.lampCol(510, 134, function(row)
			return row.lamp
		end),
		{x = 660, align = 0.5, head = "LANES", make = laneCell},
		-- O2Jam: the score is in the RATE column
		{x = 830, align = 1, head = "EX", px = 23, get = function(row)
			return isO2JamPlay() and "" or tostring(row.ex), W.gray
		end},
		{x = 1040, align = 1, head = "RATE", px = 28, w = 200, get = function(row)
			return row.rateText or R.rate(board, row, R.chartNotes())
		end},
		{x = W.RIGHT, align = 1, head = "BP", px = 23, get = function(row)
			return tostring(row.bp), W.gray
		end},
	},
}

-- loading, errors, nothing to show
t[#t + 1] = W.empty(listY + 60, function()
	if not ck then
		return "No chart selected"
	elseif not isIR() then
		return #localRows == 0 and "No local scores on this chart" or ""
	elseif not board then
		return "Loading..."
	elseif board.err then
		return (board.err:gsub("^%l", string.upper)), W.red
	end
	return #board.rows == 0 and "No scores on this chart yet" or ""
end)

---------------------------------------------------------------------------
-- IR: one player's play in place of the list, like the site's score window
-- and the result screen: lamp, EX, rate, judgments, the gauge over the song,
-- lanes, judge and modifiers. The judgments come with the board, the rest from
-- the site once it answers.
---------------------------------------------------------------------------

local gaugeStyle = {
	EASY = {bg = {color("#004444cc"), color("#440000cc")}, line = {color("#00ffff"), color("#ff0000")}, border = 0.8},
	GROOVE = {bg = {color("#004400cc"), color("#440000cc")}, line = {color("#00ff00"), color("#ff0000")}, border = 0.8},
	HARD = {bg = {color("#440000cc")}, line = {color("#ff0000")}},
	EXHARD = {bg = {color("#444400cc")}, line = {color("#ffff00")}},
	DEATH = {bg = {color("#444444cc")}, line = {color("#cccccc")}},
}
gaugeStyle["O2JAM HARD"] = gaugeStyle.HARD
gaugeStyle["CLASS"] = gaugeStyle.HARD
gaugeStyle["EX CLASS"] = gaugeStyle.HARD
gaugeStyle["EX HARD CLASS"] = gaugeStyle.EXHARD

-- what the site said about the play, nil while it loads or when it failed
local function info()
	return detail and not detail.err and detail or nil
end
local function openGauge()
	return (info() and detail.gauge) or (opened and opened.gauge) or ""
end
-- the gauge the graph shows: the last one in use (with gauge auto shift a
-- failed play ends on a lower gauge than the one it is filed under)
local function openGraphGauge()
	if info() and detail.graph and type(detail.graph_gauge) == "string" and detail.graph_gauge ~= "" then
		return detail.graph_gauge
	end
	return openGauge()
end
local function openLamp()
	return info() and tonumber(detail.lamp) or opened and opened.lamp or 6
end
local function playDate(d)
	d = tostring(d or ""):gsub("T", " ")
	return d:sub(1, 16)
end
-- the copy of the play on this computer (your own plays), for the eval
-- screen and the replay
local function openLocal()
	if netScreen or not opened or not info() or not detail.score_key then
		return nil
	end
	return R.localScore(ck, detail.score_key)
end
-- the play's rate (0-1), nil when the chart's note count is not known
local function openRate()
	local n = R.chartNotes()
	if n <= 0 and board then
		n = board.notes or 0
	end
	return n > 0 and opened.ex / (2 * n) or nil
end

-- parts of the play, read when it is on screen
local function playText(o)
	local get = o.get
	o.get = function()
		if isIR() and opened then
			return get()
		end
		return ""
	end
	return W.text(o)
end

local BAND_Y, BAND_H = 246, 84
local GRAPH_Y, GRAPH_H, GRAPH_W = 566, 210, W.RIGHT - W.LEFT
local p = Def.ActorFrame {
	Name = "Play",
	InitCommand = function(self)
		self:visible(false)
	end,
	ShowCommand = function(self)
		local play = isIR() and opened or nil
		self:visible(play ~= nil)
		if play and play ~= self.play then
			self:playcommand("Arrive")
		end
		self.play = play
	end,
	-- closing: the next time it opens it comes in again
	HoldCommand = function(self)
		self.play = nil
	end,
}
-- the lamp's color runs in from the wheel's side with the player on it
p[#p + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(1):valign(0):xy(W.END, BAND_Y):zoomto(0, BAND_H)
	end,
	ArriveCommand = function(self)
		self:finishtweening():zoomto(0, BAND_H):decelerate(0.22):zoomto(W.END - W.edge(), BAND_H)
	end,
	ShowCommand = function(self)
		if opened then
			local c = rxSiteLampColor(openLamp())
			self:diffuse(c)
		end
	end,
}
local function onBand()
	return W.lampInk(openLamp())
end
p[#p + 1] = playText {x = W.LEFT, y = BAND_Y + BAND_H / 2, px = 44, w = 640, get = function()
	return string.format("#%d  %s", opened.rank, opened.name), onBand()
end}
p[#p + 1] = playText {x = W.RIGHT, y = BAND_Y + BAND_H / 2, px = 38, align = 1, w = 440, get = function()
	return W.lampName(openLamp()), onBand()
end}

-- the rest drops in under it
local under = {}
under[#under + 1] = playText {x = W.LEFT - 4, y = 396, px = 92, font = rxFont.black, w = 620, get = function()
	if isO2JamPlay() then
		return R.rate(board or {}, opened, R.chartNotes())
	end
	return openRate() and R.rate(board or {}, opened, R.chartNotes()) or "EX " .. opened.ex
end}
under[#under + 1] = playText {x = W.RIGHT, y = 396, px = 92, font = rxFont.black, align = 1, w = 300, get = function()
	return not isO2JamPlay() and openRate() and R.djLevel(openRate()) or "", W.lime
end}
under[#under + 1] = playText {x = 760, y = 385, px = 34, align = 0.5, w = 240, get = function()
	return not isO2JamPlay() and openRate() and tostring(opened.ex) or "", W.pale
end}
under[#under + 1] = playText {x = 760, y = 414, px = 14, align = 0.5, get = function()
	return not isO2JamPlay() and openRate() and "EX SCORE" or "", W.gray
end}
local judgeCols = {
	{"PGREAT", "COOL", "pg", rxColor("pg")},
	{"GREAT", nil, "gr", rxColor("gr")},
	{"GOOD", "GOOD", "gd", rxColor("gd")},
	{"BAD", "BAD", "bd", rxColor("bd")},
	{"POOR", "MISS", "pr", rxColor("pr")},
	{"COMBO", "COMBO", "combo", W.white},
	{"BP", nil, "bp", W.white},
}
for k, jc in ipairs(judgeCols) do
	local x = W.LEFT + (W.RIGHT - W.LEFT) / #judgeCols * (k - 1)
	local function label()
		return isO2JamPlay() and jc[2] or not isO2JamPlay() and jc[1] or nil
	end
	under[#under + 1] = playText {x = x, y = 474, px = 14, get = function()
		return label() or "", W.gray
	end}
	under[#under + 1] = playText {x = x, y = 502, px = 34, w = 150, get = function()
		return label() and tostring(opened[jc[3]] or 0) or "", jc[4]
	end}
end
under[#under + 1] = playText {x = W.LEFT, y = GRAPH_Y - 16, px = 14, get = function()
	return openGraphGauge() ~= "" and "GAUGE " .. openGraphGauge() or "GAUGE", W.gray
end}
under[#under + 1] = playText {x = W.RIGHT, y = GRAPH_Y - 16, px = 14, align = 1, get = function()
	local g = info() and detail.graph
	return g and string.format("ENDS AT %d%%", g[#g]) or "", W.gray
end}
under[#under + 1] = Def.ActorMultiVertex {
	InitCommand = function(self)
		self:xy(W.LEFT, GRAPH_Y)
	end,
	ShowCommand = function(self)
		if not (isIR() and opened) then
			return
		end
		local verts = {}
		local st = gaugeStyle[string.upper(openGraphGauge())] or gaugeStyle.GROOVE
		local border = st.border or 0
		local by = GRAPH_H * (1 - border)
		local g = info() and detail.graph
		if g then
			-- a gauge without a border has one color all over
			rxQuad(verts, 0, border > 0 and by or 0, GRAPH_W, GRAPH_H, st.bg[1])
			if border > 0 then
				rxQuad(verts, 0, 0, GRAPH_W, by, st.bg[2])
			end
		else
			rxQuad(verts, 0, 0, GRAPH_W, GRAPH_H, rxColor("white", 0.05))
		end
		for _, gl in ipairs({0.2, 0.4, 0.6, 0.8}) do
			local y = GRAPH_H * (1 - gl)
			rxQuad(verts, 0, y, GRAPH_W, y + 1, rxColor("white", 0.08))
		end
		if g then
			if border > 0 then
				rxQuad(verts, 0, by - 1, GRAPH_W, by + 1, color("#ff000088"))
			end
			local n = #g
			local prev
			for x = 0, GRAPH_W - 2, 2 do
				local i = math.floor(x / (GRAPH_W - 2) * (n - 1) + 0.5) + 1
				local l = math.max(0, math.min(1, (tonumber(g[i]) or 0) / 100))
				local y = math.max(2, math.min(GRAPH_H - 2, GRAPH_H * (1 - l)))
				local c = (border > 0 and l >= border) and st.line[2] or st.line[1]
				prev = prev or y
				rxQuad(verts, x, math.min(y, prev) - 2, x + 2, math.max(y, prev) + 2, c)
				prev = y
			end
		end
		self:SetVertices(verts)
		self:SetDrawState {Mode = "DrawMode_Quads", First = 1, Num = #verts}
	end,
}
-- what the graph's place says while there is no graph
under[#under + 1] = playText {
	x = W.LEFT + GRAPH_W / 2, y = GRAPH_Y + GRAPH_H / 2, px = 22, font = rxFont.semibold, align = 0.5, w = GRAPH_W - 40,
	get = function()
		if not detail then
			return "Loading the play from the site...", W.gray
		elseif detail.err then
			return "Gauge graph not available: " .. detail.err, W.red
		end
		return detail.graph and "" or "No gauge graph for this play (sent by an older game version or the upload script)", W.gray
	end,
}
local facts = {
	{"PLAYED", function()
		return playDate(info() and detail.played_at or opened.date)
	end},
	{"LANES", function()
		return info() and detail.lanes or opened.lane or "-"
	end},
	{"JUDGE", function()
		return info() and ((detail.judge and detail.judge ~= "") and detail.judge or "EASY") or ""
	end},
	{"GAUGE", function()
		return openGauge()
	end},
}
for k, fact in ipairs(facts) do
	local x = W.LEFT + (W.RIGHT - W.LEFT) / #facts * (k - 1)
	under[#under + 1] = playText {x = x, y = 808, px = 14, get = function()
		return fact[2]() ~= "" and fact[1] or "", W.gray
	end}
	under[#under + 1] = playText {x = x, y = 834, px = 24, w = 270, get = function()
		return tostring(fact[2]()), W.pale
	end}
end
under[#under + 1] = playText {x = W.LEFT, y = 874, px = 16, font = rxFont.semibold, w = 1150, get = function()
	local mods = info() and detail.modifiers
	return mods and "Modifiers: " .. tostring(mods) or "", W.gray
end}
under.ArriveCommand = function(self)
	self:finishtweening():y(-24):diffusealpha(0):sleep(0.08):decelerate(0.2):y(0):diffusealpha(1)
end
p[#p + 1] = Def.ActorFrame(under)
t[#t + 1] = p

---------------------------------------------------------------------------
-- the buttons under it
---------------------------------------------------------------------------

t[#t + 1] = Def.Actor {
	BeginCommand = function()
		netScreen = SCREENMAN:GetTopScreen():GetName() == "ScreenNetSelectMusic"
	end,
}

t[#t + 1] = W.pager {
	tab = tab, rows = rowsShown, y = BUTTONS_Y,
	shown = function()
		return not isIR()
	end,
	count = function()
		return #localRows
	end,
	get = function()
		return localPage
	end,
	set = function(to)
		localPage = to
		refresh()
	end,
}

-- the eval screen and the replay of the picked local score, or of your own
-- play opened on the site's board
local function buttonScore()
	local sc
	if isIR() then
		sc = openLocal()
	else
		sc = not netScreen and selected and selected.score
	end
	return sc and sc:HasReplayData() and sc or nil
end
local function hasButtons()
	return buttonScore() ~= nil
end
t[#t + 1] = W.drop(0.1, {
	W.button {
		x = W.LEFT, y = BUTTONS_Y, w = 190, h = 38, label = "BACK",
		shown = function()
			return not listShown()
		end,
		click = function()
			opened, detail = nil, nil
			refresh()
		end,
	},
	-- the game plays the replay frame by frame into Videos/: the full picture
	-- and a copy small enough for Discord (src: Singletons/ReplayRender.h)
	W.button {
		x = 552, y = BUTTONS_Y, w = 220, h = 38, label = "RENDER VIDEO",
		shown = function()
			return hasButtons() and ReplayRenderAvailable ~= nil and ReplayRenderAvailable()
		end,
		click = function()
			SCREENMAN:GetTopScreen():RenderReplay(buttonScore(), {discord = true})
		end,
	},
	W.button {x = 780, y = BUTTONS_Y, w = 190, h = 38, label = "VIEW EVAL", shown = hasButtons, click = function()
		SCREENMAN:GetTopScreen():ShowEvalScreenForScore(buttonScore())
	end},
	W.button {x = W.RIGHT, y = BUTTONS_Y, w = 220, h = 38, align = 1, label = "WATCH REPLAY", shown = hasButtons, click = function()
		SCREENMAN:GetTopScreen():PlayReplay(buttonScore())
	end},
	W.button {
		x = W.RIGHT, y = BUTTONS_Y, w = 150, h = 38, align = 1, label = "REFRESH",
		shown = function()
			return isIR() and listShown()
		end,
		click = function()
			if ck then
				R.forget(ck)
				load({force = true})
			end
		end,
	},
	W.text {x = W.LEFT, y = BUTTONS_Y, px = 17, font = rxFont.semibold, w = 900, color = W.gray, get = function()
		if not isIR() or not listShown() or not board or board.err or #board.rows == 0 then
			return ""
		elseif board.notes <= 0 and R.chartNotes() <= 0 then
			return "The rate shows once someone clears the chart."
		elseif R.loggedIn() and not board.me then
			return "You have not played this chart yet. Click a player to see the play."
		end
		return "Click a player to see the play."
	end},
	W.text {x = W.RIGHT, y = BUTTONS_Y, px = 17, font = rxFont.semibold, align = 1, color = W.gray, get = function()
		local there = not listShown() and info() and detail.has_replay and detail.has_replay ~= 0
		return there and not hasButtons() and "The replay is on the site." or ""
	end},
})

-- upload this profile's plays to the site: the selected chart, or every 7k
-- chart in the wheel folder it is in (the folder needs a second click)
local folderArm -- {name, cks, plays, at} after the first UPLOAD FOLDER click

local function wheelFolder()
	local top = SCREENMAN:GetTopScreen()
	local ok, wheel = pcall(function()
		return top:GetMusicWheel()
	end)
	local song = GAMESTATE:GetCurrentSong()
	local name = ok and wheel and wheel:GetSelectedSection() or ""
	local songs = {}
	if name ~= "" and ok and wheel then
		songs = wheel:GetSongsInGroup(name)
	end
	if #songs == 0 and song then
		name = song:GetGroupName()
		songs = SONGMAN:GetSongsInGroup(name)
	end
	if name == "" then
		return nil
	end
	return name, songs
end

local function canUpload()
	return R.available() and R.loggedIn()
end
local function uploadEnabled()
	return R.canUploadLocal() and not R.uploading()
end
local function folderArmed()
	return folderArm ~= nil and GetTimeSinceStart() - folderArm.at < 5 and not R.uploading()
end

local function startUpload(cks, label)
	folderArm = nil
	local ok, msg = R.uploadLocal(cks, label)
	if not ok then
		ms.ok("Ranking: " .. msg)
	end
end

local uploads = {
	W.button {
		x = W.LEFT, y = UPLOAD_Y, w = 190, h = 38, label = "UPLOAD CHART", shown = canUpload, enabled = uploadEnabled,
		click = function()
			if not ck then
				ms.ok("Ranking: no chart selected")
				return
			end
			local song = GAMESTATE:GetCurrentSong()
			local steps = GAMESTATE:GetCurrentSteps()
			local label = song and song:GetDisplayMainTitle() or "This chart"
			if steps then
				label = label .. " [" .. getDifficulty(steps:GetDifficulty()) .. "]"
			end
			startUpload({ck}, label)
			refresh()
		end,
	},
	W.button {
		x = W.LEFT + 200, y = UPLOAD_Y, w = 200, h = 38, shown = canUpload, enabled = uploadEnabled,
		label = function()
			return folderArmed() and "CLICK AGAIN" or "UPLOAD FOLDER"
		end,
		lit = folderArmed,
		click = function()
			local name, songs = wheelFolder()
			if not name then
				ms.ok("Ranking: no folder selected")
				return
			end
			-- a second click within a few seconds on the same folder sends it
			if folderArmed() and folderArm.name == name then
				startUpload(folderArm.cks, name)
			else
				local cks = R.chartKeysOfSongs(songs)
				folderArm = {name = name, cks = cks, plays = #R.localPlays(cks), at = GetTimeSinceStart()}
			end
			refresh()
		end,
	},
	-- what the upload is doing, or how the last one went
	LoadFont(rxFont.semibold) .. {
		InitCommand = function(self)
			local z = rxZoom(rxFont.semibold, 17)
			self:halign(0):xy(W.LEFT + 422, UPLOAD_Y):zoom(z):maxwidth((W.RIGHT - W.LEFT - 422) / z)
		end,
		ShowCommand = function(self)
			self:stoptweening():visible(canUpload())
			if folderArmed() then
				self:settext(string.format("sends your %s in %s", plural(folderArm.plays, "local play"), folderArm.name)):diffuse(W.gold)
				-- the hint goes away when the second click doesn't come
				self:sleep(5.1):queuecommand("Disarm")
				return
			end
			local u = R.upload
			local bad = u and not u.running and (u.err or u.rejected > 0 or u.failed > 0)
			self:settext(R.uploadText()):diffuse(bad and W.red or W.gray)
		end,
		DisarmCommand = function()
			folderArm = nil
			refresh()
		end,
	},
}
uploads.BMSLocalUploadMessageCommand = function(self, params)
	self:playcommand("Show")
	-- the boards of the charts that got plays were dropped: show the new one
	if params.phase == "done" then
		load()
	end
end
t[#t + 1] = W.drop(0.13, uploads)

return t
