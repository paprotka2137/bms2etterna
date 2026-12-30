-- all the preview stuff should be var'd and used consistently -mina
local prevZoom = 0.65
local musicratio = 1

local wodth = capWideScale(280, 300)
local hidth = 40
local yeet
local cd
local calcinfo

local yPos = Var("yPos")
local yPosReverse = Var("yPosReverse")
if not yPos then yPos = 55 end
if not yPosReverse then yPosReverse = 60 end

-- res extensa (7K, 9K, 10K, DP): the preview takes the song select's left
-- side while it is up (mono.lua hides its panels). Laid out on the song
-- select's 1920x1080 frame: the density graph across the side under the top
-- bar, the notes in a panel on the left, what's playing on the right of it.
-- The frame's origin is the left margin (wifeTwirl puts it at
-- rxPreviewOriginX(), yPos); the field keeps the size and receptor line it
-- has always had.
local rx = hideMSD() and ecfnScale ~= nil
local RX = {
	L = 48, R = 1200,        -- the left side's text margins (mono.lua L, RR)
	graphTop = 118, graphBottom = 184,
	panelTop = 214,
	fieldW = 48 * 7,         -- the panel's width in screen units, every key mode
	panelBottom = 402,       -- screen units, under the receptors
}
function rxPreviewOriginX()
	return ecfnX(RX.L)
end
local fieldCX = wodth / 2
if rx then
	RX.sc = ecfnScale()
	-- above the tabs on 16:10 and 4:3 too
	RX.panelBottom = math.min(RX.panelBottom, ecfnY(1000))
	wodth = (RX.R - RX.L) * RX.sc
	hidth = (RX.graphBottom - RX.graphTop) * RX.sc
	fieldCX = RX.fieldW / 2
end
-- a 1920x1080 frame y as a y in this frame (whose origin is at yPos)
local function rxY(fy)
	return ecfnY(fy) - yPos
end
local function rxGraphMid()
	return rxY((RX.graphTop + RX.graphBottom) / 2)
end

local translated_info = {
	Paused = THEME:GetString("ChartPreview", "Paused"),
	NPS = THEME:GetString("ChordDensityGraph", "NPS"),
	BPM = THEME:GetString("ChordDensityGraph", "BPM"),
}

-- res extensa: wider key modes (9K, 10K, DP 16 lanes) are shrunk to the
-- width a 7K field takes, so they stay inside the preview panel. The draw
-- distance grows by the same factor so the notes still reach the top, and
-- the field moves so the receptors stay on the same line.
local baseDrawBefore = hideMSD() and 390 or 600
local wideCols = {
	StepsType_Kb7_Double14 = 16,
	StepsType_Kb7_Double10 = 10,
	StepsType_Kb7_Nine = 9,
	-- the style may still be the last chart's when this is read
	StepsType_Kb7_Single = 7,
}
-- res extensa: the notes reach the top of the panel (or its bottom, without
-- reverse), whatever the screen's shape
local function rxDrawBefore()
	if not rx then
		return baseDrawBefore
	end
	local po = GAMESTATE:GetPlayerState():GetCurrentPlayerOptions()
	if po:Split() ~= 0 or po:Alternate() ~= 0 or po:Cross() ~= 0 or po:Centered() ~= 0 then
		return baseDrawBefore
	end
	local rev = po:UsingReverse()
	local ry = rev and THEME:GetMetric("Player", "ReceptorArrowsYReverse")
		or THEME:GetMetric("Player", "ReceptorArrowsYStandard")
	local recY = yPos + yPos * 2.85 + (rev and yPosReverse or 0) + ry * prevZoom
	local span = rev and (recY - ecfnY(RX.panelTop)) or (RX.panelBottom - recY)
	-- a note's half height and a little air
	return math.max(150, math.floor(span / prevZoom - 40))
end

local function previewCols(steps)
	if steps ~= nil then
		local n = wideCols[steps:GetStepsType()]
		if n then return n end
	end
	local style = GAMESTATE:GetCurrentStyle()
	return style and style:ColumnsPerPlayer() or 7
end
-- the receptor size shrinks the field like in gameplay, so the notes scroll
-- as fast as they look there (Scripts/KeyModeSettings.lua in _fallback)
local function previewZoom(cols)
	local rs = PreviewReceptorScale and PreviewReceptorScale() or 1
	if cols > 7 then
		return prevZoom * 7 / cols * rs
	end
	return prevZoom * rs
end

-- DP: the columns move like in gameplay (Scripts/02 CustomizeGameplay.lua,
-- NotefieldLayout): the scratch lanes are the noteskin's scratch width
-- (96, wider than the 64 the engine spaces them by, so they covered the
-- keys next to them) and the 1P and 2P sides are the saved gap apart.
-- Returns each column's x shift and how many pixels wider the field gets.
local dpGapKeyMode = {StepsType_Kb7_Double14 = "16K", StepsType_Kb7_Double10 = "10K"}
local function previewShifts(steps, cols)
	local shift = {}
	for i = 1, cols do
		shift[i] = 0
	end
	local st = steps ~= nil and steps:GetStepsType() or nil
	local km = st and dpGapKeyMode[st]
	if km == nil then
		return shift, 0
	end
	local extra = 0
	if st == "StepsType_Kb7_Double14" and cols == 16 then
		local sw = NotefieldScratchWidth and NotefieldScratchWidth() or 64
		local d = sw - 64
		if d ~= 0 then
			shift[1] = shift[1] - d / 2
			shift[16] = shift[16] + d / 2
			extra = extra + d
		end
	end
	local gap = 0
	pcall(function()
		local sizes = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[km]
		-- gameplay zooms the lanes by the Width but not the gap: the same share here
		gap = math.max(0, sizes.NotefieldGap or 0) / math.max(0.1, (sizes.NotefieldWidth or 1) * (sizes.NotefieldNoteWidth or 1))
	end)
	if gap > 0 then
		local h = math.floor(cols / 2)
		for i = 1, cols do
			shift[i] = shift[i] + (i <= h and -gap / 2 or gap / 2)
		end
		extra = extra + gap
	end
	return shift, extra
end
-- the field's y as the screen sets it, then moved by the zoom difference
local function fitPreviewY(nf)
	local z = nf.rxZoom or prevZoom
	local pOptions = GAMESTATE:GetPlayerState():GetCurrentPlayerOptions()
	local usingreverse = pOptions:UsingReverse()
	local usingscrollmod = pOptions:Split() ~= 0 or pOptions:Alternate() ~= 0 or pOptions:Cross() ~= 0 or pOptions:Centered() ~= 0
	local y = yPos * 2.85
	if usingscrollmod then
		y = yPos * 3.55
	elseif usingreverse then
		y = yPos * 2.85 + yPosReverse
	end
	if not usingscrollmod then
		local ry = usingreverse and THEME:GetMetric("Player", "ReceptorArrowsYReverse")
			or THEME:GetMetric("Player", "ReceptorArrowsYStandard")
		y = y + ry * (prevZoom - z)
	end
	nf:y(y)
end

local function UpdatePreviewPos(self)
	if not self:IsVisible() then return end
	local scrnm = SCREENMAN:GetTopScreen():GetName()
	local allowedScreens = {
		ScreenSelectMusic = true,
		ScreenNetSelectMusic = true,
	}

	if allowedScreens[scrnm] == true then
		local pos = SCREENMAN:GetTopScreen():GetSampleMusicPosition() / musicratio
		self:GetChild("Pos"):zoomto(math.min(pos,wodth), hidth)
		if rx then
			self:GetChild("RXHead"):x(math.min(pos, wodth))
		end
		self:queuecommand("Highlight")

		-- calcdisplay position indicator (not the best place to put this but it works)
		local calcgraphpos = SCREENMAN:GetTopScreen():GetSampleMusicPosition() / musicratio
		local badorp = self:GetDescendant("notChordDensityGraph", "GraphPos")
		badorp:zoomto(math.min(calcgraphpos * capWideScale(300,450) / capWideScale(280,300), capWideScale(300,450)), hidth * 3):halign(0)
	end
end

local function updateCalcInfoDisplays(actor)
	if not calcinfo:GetVisible() then return end
	mx = INPUTFILTER:GetMouseX()
	px = actor:GetParent():GetTrueX()
	sl1 = actor:GetParent():GetDescendant("notChordDensityGraph", "Seek1"):playcommand("UpdatePosition", {pos = mx, w = wodth, px=px})
	st1 = actor:GetParent():GetDescendant("notChordDensityGraph", "Seektext1"):playcommand("UpdatePosition", {pos = mx, w = wodth, px=px})
	st1:settextf("%0.2f", actor:GetParent():GetChild("Seek"):GetX() * musicratio /  getCurRateValue())
	sl1:visible(true)
	st1:visible(true)
end

local t = Def.ActorFrame {
	Name = "ChartPreview",
	InitCommand=function(self)
		self:visible(false)
        self:SetUpdateFunction(UpdatePreviewPos)
		calcinfo = self:GetChild("notChordDensityGraph"):visible(false):draworder(1000) -- actor for calcinfo
		cd = self:GetChild("ChordDensityGraph"):visible(false):draworder(1000)
	end,
	CurrentSongChangedMessageCommand=function(self)
		self:GetChild("pausetext"):settext("")
	end,
	CurrentStepsChangedMessageCommand = function(self)
		if GAMESTATE:GetCurrentSong() then
            musicratio = (GAMESTATE:GetCurrentSteps():GetFirstSecond() / getCurRateValue() + GAMESTATE:GetCurrentSteps():GetLengthSeconds()) / wodth * getCurRateValue()
		end
	end,
    SetupNoteFieldCommand=function(self)
		self:playcommand("NoteFieldVisible")
	end,
	ChartPreviewOffMessageCommand=function(self)
		self:SetUpdateFunction(nil)
	end,
	ChartPreviewOnMessageCommand=function(self)
		self:SetUpdateFunction(UpdatePreviewPos)
		self:GetChild("NoteField"):playcommand("LoadNoteData", {steps = GAMESTATE:GetCurrentSteps()})
	end,
	NoteFieldVisibleMessageCommand = function(self)
		self:visible(true)
		self:SetUpdateFunction(UpdatePreviewPos)
		cd:visible(true):y(rx and rxY(RX.graphBottom) or 20)				-- need to control this manually -mina
		cd:GetChild("cdbg"):diffusealpha(0)	-- we want to use our position background for draw order stuff -mina
		cd:queuecommand("GraphUpdate")		-- first graph will be empty if we dont force this on initial creation
	end,
	OptionsScreenClosedMessageCommand = function(self)
		local pOptions = GAMESTATE:GetPlayerState():GetCurrentPlayerOptions()
		local usingscrollmod = false
		local usingreverse = pOptions:UsingReverse()
		local nf = self:GetChild("NoteField")
		if not nf then return end
		if pOptions:Split() ~= 0 or pOptions:Alternate() ~= 0 or pOptions:Cross() ~= 0 or pOptions:Centered() ~= 0 then
			usingscrollmod = true
		end

		nf:y(yPos * 2.85)
		if usingscrollmod then
			nf:y(yPos * 3.55)
		elseif usingreverse then
			nf:y(yPos * 2.85 + yPosReverse)
		end
		nf:playcommand("RXFitY")
		-- the receptor size may have changed: size the field again
		if self:GetVisible() and nf.rxSteps then
			nf:playcommand("LoadNoteData", {steps = GAMESTATE:GetCurrentSteps()})
		end
	end,

	Def.NoteFieldPreview {
		Name = "NoteField",
		-- 7k: notes stop under the density graph instead of running into the top bar
		DrawDistanceBeforeTargetsPixels = rx and 440 or baseDrawBefore,
		DrawDistanceAfterTargetsPixels = 0,
		--YReverseOffsetPixels = 100,

		BeginCommand = function(self)
			self:zoom(prevZoom):draworder(90)
			self:x(fieldCX)
			self:GetParent():SortByDrawOrder()
		end,
		-- only load new notedata if the preview is visible. A new difficulty of
		-- the same song loads at once; another song's notes wait until the
		-- wheel stops (DelayedChartUpdate): loading them for every song the
		-- wheel passed froze the game for 5-100 ms each time. They're hidden
		-- until the song's music starts anyway (wifeTwirl.lua).
		CurrentStepsChangedMessageCommand = function(self, params)
			local steps = params.ptr
			if not self:GetParent():GetVisible() then
				return
			end
			if steps == self.rxSteps then
				self.rxPending = false
			elseif steps and self.rxSteps and steps:GetChartKey() ~= "" and
				GAMESTATE:GetCurrentSong() == self.rxSong then
				self.rxPending = false
				self:playcommand("LoadNoteData", {steps = steps})
			else
				self.rxPending = true
			end
		end,
		DelayedChartUpdateMessageCommand = function(self)
			if self.rxPending and self:GetParent():GetVisible() then
				self.rxPending = false
				self:playcommand("LoadNoteData", {steps = GAMESTATE:GetCurrentSteps()})
			end
		end,
		LoadNoteDataCommand = function(self, params)
			local steps = params.steps
			self.rxSteps = steps
			self.rxSong = GAMESTATE:GetCurrentSong()
			self.rxPending = false
			-- size for the chart's key mode before loading: the draw distance
			-- is taken when the notes load
			local cols = previewCols(steps)
			local shift, extra = previewShifts(steps, cols)
			local z = previewZoom(cols + extra / 64)
			self.rxZoom = z
			local drawBefore = rxDrawBefore()
			if PreviewDrawDistance then
				self:UpdateDrawDistance(0, PreviewDrawDistance(drawBefore, prevZoom, z))
			else
				self:UpdateDrawDistance(0, math.floor(drawBefore * prevZoom / z + 0.5))
			end
			if steps ~= nil then
				self:LoadNoteData(steps)
			else
				self:LoadDummyNoteData()
			end
			self:zoom(z)
			-- DP scratch width and gap; the column actors are kept between
			-- charts, so every column is set, not moved
			local columns = self:get_column_actors()
			for i, col in ipairs(columns) do
				col:x(#columns == cols and shift[i] or 0)
			end
			self:playcommand("RXFitY")
			self:GetParent():GetChild("BG"):playcommand("Size")
		end,
		RXFitYCommand = function(self)
			fitPreviewY(self)
		end,
		CalcInfoOnMessageCommand = function(self)
			self:show_interval_bars(true)
		end,
		CalcInfoOffMessageCommand = function(self)
			self:show_interval_bars(false)
		end,
	},

	Def.Quad {
		Name = "BG",
		InitCommand = function(self)
			self:xy(fieldCX, SCREEN_HEIGHT/2)
			self:diffuse(color("0.05,0.05,0.05,1"))
			self:playcommand("Size")
		end,
		CurrentStyleChangedMessageCommand=function(self)
			self:playcommand("Size")
		end,
		SizeCommand = function(self)
			if rx then
				-- every key mode is shrunk to a 7K field's width (see previewZoom)
				local top, bottom = ecfnY(RX.panelTop), RX.panelBottom
				self:zoomto(RX.fieldW, bottom - top):y((top + bottom) / 2 - yPos)
				self:diffuse(rxColor("bg", 0.86))
				return
			end
			local style = GAMESTATE:GetCurrentStyle()
			if not style then
				return
			end
			-- wide key modes are shrunk to a 7K field's width (see previewZoom)
			local cols = math.min(style:ColumnsPerPlayer(), 7)
			if hideMSD() then
				-- 7k (ECFN song select): only between the top bar and the tabs,
				-- see-through like the ECFN panels
				local top, bottom = 44, 402
				self:zoomto(48 * cols, bottom - top):y((top + bottom) / 2 - yPos)
				self:diffuse(color("0,0,0,0.8"))
			else
				self:zoomto(48 * cols, SCREEN_HEIGHT)
			end
		end
	},
	LoadFont("Common Large") .. {
		Name = "pausetext",
		InitCommand = function(self)
			self:xy(fieldCX, SCREEN_HEIGHT/2):draworder(900):zoom(0.5)
			self:settext(""):diffuse(color("0.8,0,0"))
			self:shadowlength(1):shadowcolor(0,0,0,1)
			if rx then
				-- the theme's look: big white letters, the accent under them
				self:zoom(rxZoom("Common Large", 40 * RX.sc)):diffuse(rxColor("white"))
				self:shadowlength(0)
			end
		end,
		NoteFieldVisibleMessageCommand = function(self)
			self:settext("")
		end,
		PreviewMusicStartedMessageCommand = function(self)
			self:playcommand("Set")
		end,
		SetCommand = function(self)
			if SCREENMAN:GetTopScreen():IsSampleMusicPaused() then
				self:settext(rx and translated_info["Paused"]:upper() or translated_info["Paused"])
			else
				self:settext("")
			end
		end,
		MusicPauseToggledMessageCommand = function(self)
			self:playcommand("Set")
		end,
	},
	Def.Quad {
		Name = "PosBG",
		InitCommand = function(self)
			--self:zoomto(wodth, hidth):halign(0):diffuse(color(".1,.1,.1,1")):draworder(900) -- alt bg for calc info
			self:zoomto(wodth, hidth):halign(0):diffuse(color("1,1,1,1")):draworder(900) -- cdgraph bg
			if rx then
				-- no background, it only finds the mouse over the graph
				self:y(rxGraphMid()):diffuse(color("0,0,0,0.01"))
			end
		end,
		HighlightCommand = function(self)	-- use the bg for detection but move the seek pointer -mina
			if isOver(self) and GAMESTATE:GetCurrentSteps() ~= nil then
				local seek = self:GetParent():GetChild("Seek")
				local seektext = self:GetParent():GetChild("Seektext")
				local cdg = self:GetParent():GetChild("ChordDensityGraph")

				seek:visible(true)
				seektext:visible(true)
				seek:x(INPUTFILTER:GetMouseX() - self:GetParent():GetTrueX())
				seektext:x(INPUTFILTER:GetMouseX() - self:GetParent():GetTrueX() - 4)	-- todo: refactor this lmao -mina
				seektext:y(INPUTFILTER:GetMouseY() - self:GetParent():GetTrueY())
				if cdg.npsVector ~= nil and #cdg.npsVector > 0 then
					local percent = clamp((INPUTFILTER:GetMouseX() - self:GetParent():GetTrueX()) / wodth, 0, 1)
					local xtime = seek:GetX() * musicratio / getCurRateValue()
					local hoveredindex = clamp(math.ceil(cdg.finalNPSVectorIndex * percent), math.min(1, cdg.finalNPSVectorIndex), cdg.finalNPSVectorIndex)
					local hoverednps = cdg.npsVector[hoveredindex]
					local td = GAMESTATE:GetCurrentSteps():GetTimingData()
					local bpm = td:GetBPMAtBeat(td:GetBeatFromElapsedTime(seek:GetX() * musicratio)) * getCurRateValue()
					seektext:settextf("%0.2f\n%d %s\n%d %s", xtime, hoverednps, translated_info["NPS"], bpm, translated_info["BPM"])
				else
					seektext:settextf("%0.2f", seek:GetX() * musicratio / getCurRateValue())
				end

				updateCalcInfoDisplays(self)
			else
				self:GetParent():GetChild("Seektext"):visible(false)
				self:GetParent():GetChild("Seek"):visible(false)
				self:GetParent():GetDescendant("notChordDensityGraph", "Seektext1"):visible(false)
				self:GetParent():GetDescendant("notChordDensityGraph", "Seek1"):visible(false)
			end
		end
	},
	Def.Quad {
		Name = "Pos",
		InitCommand = function(self)
			self:zoomto(0, hidth):diffuse(color("0,1,0,.5")):halign(0):draworder(900)
			if rx then
				-- what has played: a lime wash up to a lime line
				self:y(rxGraphMid()):diffuse(rxColor("lime", 0.14)):draworder(1001)
			end
		end
	}
}
if rx then
	t[#t + 1] = Def.Quad {
		Name = "RXHead",
		InitCommand = function(self)
			self:halign(0.5):zoomto(math.max(1, 2 * RX.sc), hidth):y(rxGraphMid())
			self:diffuse(rxColor("lime")):draworder(1002)
		end,
	}
end

if rx then
	t[#t + 1] = LoadActorWithParams("_chorddensitygraph.lua", {width = wodth, height = hidth, rx = true})
else
	t[#t + 1] = LoadActor("_chorddensitygraph.lua")
end
t[#t + 1] = LoadActor("_calcdisplay.lua")

-- more draw order shenanigans
t[#t + 1] = LoadFont("Common Normal") .. {
	Name = "Seektext",
	InitCommand = function(self)
		self:y(8):valign(0):halign(1):draworder(1100):diffuse(color("0.8,0,0")):zoom(0.4)
		if rx then
			self:diffuse(rxColor("white")):shadowlength(1):shadowcolor(0, 0, 0, 1)
		end
	end
}

t[#t + 1] = UIElements.QuadButton(1, 1) .. {
	Name = "Seek",
	InitCommand = function(self)
		self:zoomto(2, hidth):diffuse(color("1,.2,.5,1")):halign(0.5):draworder(1100)
		if rx then
			self:y(rxGraphMid()):zoomto(math.max(1, 2 * RX.sc), hidth):diffuse(rxColor("white", 0.9))
		end
	end,
	MouseDownCommand = function(self, params)
		if params.event == "DeviceButton_left mouse button" then
			SCREENMAN:GetTopScreen():SetSampleMusicPosition( self:GetX() * musicratio )
		end
	end
}

-- res extensa: the words around the preview, on the 1920x1080 frame
if rx then
	local sc = RX.sc
	local panelR = RX.L + RX.fieldW / sc
	local IX = panelR + 48
	local IW = RX.R - IX
	local keyModeName = {
		StepsType_Kb7_Single = "7K",
		StepsType_Kb7_Nine = "9K",
		StepsType_Kb7_Double10 = "10K",
		StepsType_Kb7_Double14 = "DP",
	}
	local function cdg(self)
		return self:GetParent():GetChild("ChordDensityGraph")
	end
	local function clock(sec)
		sec = math.max(0, math.floor(sec + 0.5))
		return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
	end
	-- the live values, worked out a few times a second
	local live = {}
	local function readLive(self)
		live = {}
		local scr = SCREENMAN:GetTopScreen()
		local steps = GAMESTATE:GetCurrentSteps()
		if not scr or not scr.GetSampleMusicPosition or not steps then
			return
		end
		local rate = getCurRateValue()
		local musicPos = scr:GetSampleMusicPosition()
		live.time = musicPos / rate
		live.total = musicratio * wodth / rate
		local g = cdg(self)
		if g and g.npsVector and #g.npsVector > 0 and g.finalNPSVectorIndex then
			local f = math.max(0, math.min(1, musicPos / musicratio / wodth))
			local n = g.finalNPSVectorIndex
			live.nps = g.npsVector[math.max(1, math.min(n, math.ceil(n * f)))] or 0
			live.peak = g.rxPeak
		end
		local td = steps:GetTimingData()
		if td then
			live.bpm = td:GetBPMAtBeat(td:GetBeatFromElapsedTime(musicPos)) * rate
		end
	end

	local c = Def.ActorFrame {
		Name = "RXChrome",
		InitCommand = function(self)
			-- the frame's own origin is at (rxPreviewOriginX(), yPos)
			self:xy(ecfnOX() - rxPreviewOriginX(), ecfnOY() - yPos):zoom(sc):draworder(1200)
			self:SetUpdateFunction(function(af)
				if not af:GetParent():GetVisible() then
					return
				end
				readLive(af)
				af:playcommand("Live")
			end)
			self:SetUpdateFunctionInterval(0.1)
		end,
		NoteFieldVisibleMessageCommand = function(self)
			self:playcommand("Chart")
		end,
		ChartPreviewOnMessageCommand = function(self)
			self:playcommand("Chart")
		end,
		CurrentStepsChangedMessageCommand = function(self)
			self:playcommand("Chart")
		end,
		CurrentRateChangedMessageCommand = function(self)
			self:playcommand("Chart")
		end,
	}
	local function text(font, x, y, px, align, maxw, col, cmd, fn)
		local z = rxZoom(font, px)
		local a = LoadFont(font) .. {
			InitCommand = function(self)
				self:xy(x, y):halign(align):valign(0.5):zoom(z):diffuse(col)
				if maxw then
					self:maxwidth(maxw / z)
				end
				self:settext("")
			end,
		}
		a[cmd .. "Command"] = fn
		return a
	end

	-- over the graph: its peak on the left, how far the song is on the right
	c[#c + 1] = text(rxFont.heavy, RX.L, RX.graphTop - 16, 13, 0, nil, rxColor("muted"), "Live", function(self)
		self:settext(live.peak and string.format("DENSITY   PEAK %d NPS", math.floor(live.peak + 0.5)) or "DENSITY")
	end)
	c[#c + 1] = text(rxFont.heavy, RX.R, RX.graphTop - 16, 13, 1, nil, rxColor("muted"), "Live", function(self)
		self:settext(live.total and "CLICK TO SEEK" or "")
	end)

	-- Where the gauges of a saved play (of the picked mode and rate) ran out,
	-- replayed from its replay: with fail off the play went on after it.
	-- O2Jam: the latest failed play, a red line with its time over the graph.
	-- BMS: the latest play, a line per gauge that emptied with its name and
	-- time under the graph. EASY and GROOVE never empty, they fail at the end
	-- under 80%: what they ended with stands at the end of the graph.
	local HARD = 3 -- the only one an O2Jam play has
	local gauges = {
		{name = "EASY", color = rxColor("easy"), border = 0.8},
		{name = "GROOVE", color = rxColor("clear"), border = 0.8},
		{name = "HARD", color = rxColor("hard")},
		{name = "EX HARD", color = rxColor("exhard")},
		{name = "DEATH", color = rxColor("muted")},
	}
	-- {[gauge] = {fail = second it emptied at or nil, left = 0-1 at the end,
	-- last = second of the last judgment}} by score key, false without a replay
	local gaugeCache = {}
	local function gaugesOf(score, o2)
		local key = score:GetScoreKey()
		if gaugeCache[key] == nil then
			local r = {}
			for g = o2 and HARD or 1, o2 and HARD or #gauges do
				local fail, left, last = score:GetBMSGaugeFail(g - 1)
				if left == nil then
					r = false
					break
				end
				r[g] = {fail = fail, left = left, last = last}
			end
			gaugeCache[key] = r
		end
		return gaugeCache[key]
	end
	-- the gauges of the latest play that has a replay (O2Jam: of the failed ones)
	local function latestGauges(steps, o2)
		local plays = {}
		for _, hsl in pairs(SCOREMAN:GetScoresByKey(steps:GetChartKey()) or {}) do
			for _, s in ipairs(hsl:GetScores()) do
				if s.GetBMSGaugeFail and bmsScoreInView(s, steps) and (not o2 or s:GetWifeGrade() == "Grade_Failed") then
					plays[#plays + 1] = s
				end
			end
		end
		table.sort(plays, function(x, y) return x:GetDate() > y:GetDate() end)
		for _, s in ipairs(plays) do
			local r = gaugesOf(s, o2)
			if r and o2 and not r[HARD].fail and not string.lower(s:GetModifiers()):find("failoff", 1, true) then
				-- without fail off the play stopped where it failed
				r[HARD].fail = r[HARD].last
			end
			if r and (not o2 or r[HARD].fail) then
				return r
			end
		end
		return nil
	end
	local marks = Def.ActorFrame {
		Name = "FailPoints",
		ChartCommand = function(self)
			for g = 1, #gauges do
				self:GetChild("Line" .. g):visible(false)
				self:GetChild("Text" .. g):visible(false)
				self:GetChild("Back" .. g):visible(false)
			end
			local steps = GAMESTATE:GetCurrentSteps()
			-- also runs with the preview closed, on every chart of the wheel
			if not steps or not self:GetParent():GetParent():GetVisible() then
				return
			end
			local o2 = isO2JamPlayOf(steps)
			local r = latestGauges(steps, o2)
			if not r then
				return
			end
			local rate = getCurRateValue()
			local total = steps:GetFirstSecond() / rate + steps:GetLengthSeconds()
			local function xOf(sec)
				return RX.L + math.min(1, sec / total) * (RX.R - RX.L)
			end
			local h = RX.graphBottom - RX.graphTop
			if o2 then
				local sec = r[HARD].fail
				self:GetChild("Line" .. HARD):visible(true):xy(xOf(sec), RX.graphTop - 6)
					:zoomto(3, h + 6):diffuse(rxColor("failed"))
				-- between the words at both ends of the row
				self:GetChild("Text" .. HARD):visible(true):halign(0.5):diffuse(rxColor("failed"))
					:settext("FAILED  " .. clock(sec))
					:xy(math.max(RX.L + 290, math.min(RX.R - 190, xOf(sec))), RX.graphTop - 16)
				return
			end
			local names = {}
			for g, info in ipairs(gauges) do
				local line, text = self:GetChild("Line" .. g), self:GetChild("Text" .. g)
				if r[g].fail then
					line:visible(true):xy(xOf(r[g].fail), RX.graphTop - 4):zoomto(3, h + 4):diffuse(info.color)
					text:visible(true):halign(0.5):diffuse(info.color):settext(info.name .. "  " .. clock(r[g].fail))
					names[#names + 1] = {actor = text, x = xOf(r[g].fail), w = text:GetZoomedWidth()}
				elseif info.border and r[g].left < info.border and r[g].last > steps:GetLastSecond() / rate - 3 then
					-- (a play that stopped on the way has no end to tell of)
					local y = RX.graphTop + (g - 1) * h / 2
					line:visible(true):xy(RX.R - 1.5, y + 1):zoomto(3, h / 2 - 2):diffuse(info.color)
					text:visible(true):halign(1):diffuse(info.color):xy(RX.R - 10, y + h / 4)
						:settext(string.format("%s %d%%", info.name, math.floor(r[g].left * 100)))
					-- dark behind it: it stands over the bars
					self:GetChild("Back" .. g):visible(true):xy(RX.R - 4, y + 1)
						:zoomto(text:GetZoomedWidth() + 12, h / 2 - 2)
				end
			end
			-- the names next to each other when their lines are close: each right
			-- of the one before, then back from the right edge
			table.sort(names, function(a, b) return a.x < b.x end)
			local gap = 16
			local edge = RX.L
			for _, n in ipairs(names) do
				n.x = math.max(n.x, edge + n.w / 2)
				edge = n.x + n.w / 2 + gap
			end
			edge = RX.R
			for i = #names, 1, -1 do
				local n = names[i]
				n.x = math.min(n.x, edge - n.w / 2)
				edge = n.x - n.w / 2 - gap
				n.actor:xy(n.x, RX.graphBottom + 12)
			end
		end,
	}
	for g = 1, #gauges do
		marks[#marks + 1] = Def.Quad {
			Name = "Line" .. g,
			InitCommand = function(self)
				self:valign(0):visible(false)
			end,
		}
	end
	for g = 1, #gauges do
		marks[#marks + 1] = Def.Quad {
			Name = "Back" .. g,
			InitCommand = function(self)
				self:halign(1):valign(0):diffuse(0, 0, 0, 0.75):visible(false)
			end,
		}
	end
	for g = 1, #gauges do
		marks[#marks + 1] = LoadFont(rxFont.heavy) .. {
			Name = "Text" .. g,
			InitCommand = function(self)
				self:zoom(rxZoom(rxFont.heavy, 13)):shadowlength(1):shadowcolor(0, 0, 0, 1):visible(false)
			end,
		}
	end
	c[#c + 1] = marks

	-- the panel: 1px sides and a white rule on top, like the poster's
	c[#c + 1] = rxBox(RX.L, RX.panelTop - 2, panelR - RX.L, 2, rxColor("white", 0.9))
	c[#c + 1] = rxVLine(RX.L, RX.panelTop, (RX.panelBottom - ecfnY(RX.panelTop)) / sc, rxColor("white", 0.12))
	c[#c + 1] = rxVLine(panelR - 1, RX.panelTop, (RX.panelBottom - ecfnY(RX.panelTop)) / sc, rxColor("white", 0.12))

	-- right of the panel: the chart, then what is playing now. Only when the
	-- screen is wide enough to leave room for it (not on 4:3).
	if IW >= 220 then
		local info = Def.ActorFrame {}
		c[#c + 1] = info
		-- key mode chip, lime like the ALL chip of the wheel
		info[#info + 1] = Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(IX, RX.panelTop):zoomto(64, 30):diffuse(rxColor("lime"))
			end,
			ChartCommand = function(self)
				local steps = GAMESTATE:GetCurrentSteps()
				local name = steps and keyModeName[steps:GetStepsType()] or "7K"
				self:zoomto(name == "10K" and 76 or 64, 30)
			end,
		}
		info[#info + 1] = text(rxFont.heavy, IX + 32, RX.panelTop + 15, 18, 0.5, nil, color("0,0,0,1"), "Chart", function(self)
			local steps = GAMESTATE:GetCurrentSteps()
			local name = steps and keyModeName[steps:GetStepsType()] or "7K"
			self:settext(name):x(IX + (name == "10K" and 38 or 32))
		end)
		info[#info + 1] = text(rxFont.heavy, IX + 92, RX.panelTop + 15, 18, 0, IW - 92, rxColor("muted"), "Chart", function(self)
			local rate = getCurRateValue()
			self:settext(math.abs(rate - 1) > 0.001 and string.format("%.2fx", rate) or "PREVIEW")
		end)
		info[#info + 1] = text(rxFont.heavy, IX, RX.panelTop + 76, 34, 0, IW, rxColor("white"), "Chart", function(self)
			local song = GAMESTATE:GetCurrentSong()
			self:settext(song and song:GetDisplayMainTitle() or "")
		end)
		info[#info + 1] = text(rxFont.semibold, IX, RX.panelTop + 112, 18, 0, IW, rxColor("text"), "Chart", function(self)
			local song = GAMESTATE:GetCurrentSong()
			self:settext(song and song:GetDisplayArtist() or "")
		end)
		info[#info + 1] = rxHLine(IX, RX.panelTop + 138, IW, rxColor("white", 0.25))

		-- big number, small label under it (the poster's stat cells)
		local function stat(y, value, label)
			info[#info + 1] = text(rxFont.heavy, IX, y, 44, 0, IW, rxColor("white"), "Live", function(self)
				self:settext(value() or "-")
			end)
			info[#info + 1] = text(rxFont.heavy, IX, y + 34, 13, 0, IW, rxColor("muted"), "Live", function(self)
				self:settext(label())
			end)
		end
		local y0 = RX.panelTop + 196
		stat(y0, function()
			return live.time and clock(math.min(live.time, live.total or live.time)) or nil
		end, function()
			return live.total and ("TIME  OF " .. clock(live.total)) or "TIME"
		end)
		stat(y0 + 104, function()
			return live.nps and tostring(math.floor(live.nps + 0.5)) or nil
		end, function()
			return "NPS NOW"
		end)
		stat(y0 + 208, function()
			return live.bpm and tostring(math.floor(live.bpm + 0.5)) or nil
		end, function()
			return "BPM"
		end)

		-- the keys, at the bottom of the panel
		local keys = {{"SPACE", "close the preview"}, {"CLICK", "the graph to jump there"}}
		if getBMSClearDebug then
			keys[#keys + 1] = {"F7", "notes in pattern colours"}
			keys[#keys + 1] = {"F8", "pattern lanes"}
		end
		local bottom = (RX.panelBottom - ecfnOY()) / sc
		local chipW = 0
		for _, k in ipairs(keys) do
			chipW = math.max(chipW, 18 + #k[1] * 11)
		end
		for i, k in ipairs(keys) do
			local y = bottom - 18 - (#keys - i) * 40
			local w = chipW
			info[#info + 1] = rxBox(IX, y - 14, w, 28, rxColor("white", 0.5))
			info[#info + 1] = rxBox(IX + 1, y - 13, w - 2, 26, rxColor("bg", 1))
			info[#info + 1] = rxLabel(rxFont.heavy, IX + w / 2, y, 13, 0.5, k[1], rxColor("white"))
			info[#info + 1] = rxLabel(rxFont.semibold, IX + w + 14, y, 16, 0, k[2], rxColor("muted"), IW - w - 14)
		end
	end
	t[#t + 1] = c
end


-- 7k: the patterns the clear calc finds (Scripts/BMSClearCalc.lua) on the
-- chart preview, scrolling with its notes.
--   F7  note colours: every note in the colour of its pattern, then one
--       pattern at a time (its notes coloured, the rest grey), then off
--   F8  pattern lanes and names right of the notes on / off
-- The preview can't recolour its own notes, so the colours are drawn over
-- them.
if hideMSD() and getBMSClearDebug then
	local MAXLABELS = 14
	local laneW, laneGap = 5, 2
	local kinds = BMSCalcPatterns
	local nKinds = #kinds
	-- a note's own colour in the "all" mode: the first of these it has
	local priority = {"chordjack", "technical", "delay", "trill", "chordstream", "stream", "chord", "spike", "bpm"}
	local state = {key = nil}
	-- the 7k preview background spans skin y 44..402 (see "BG" above)
	local clipTop, clipBottom = 44 - yPos, 402 - yPos
	if rx then
		clipTop, clipBottom = rxY(RX.panelTop), RX.panelBottom - yPos
	end
	-- note colouring: 0 off, -1 every pattern, k only pattern k
	BMSPreviewNoteMode = BMSPreviewNoteMode or 0

	local function loadChart()
		local steps = GAMESTATE:GetCurrentSteps()
		local key = steps and steps:GetChartKey() or nil
		if key == state.key then
			return
		end
		state = {key = key}
		if not steps then
			return
		end
		-- chart time (rate 1): the preview scrolls by the chart's beats
		local ok, d = pcall(getBMSClearDebug, steps, 1)
		if not ok or not d then
			return
		end
		local td = steps:GetTimingData()
		local ranges = {}
		for k, pk in ipairs(kinds) do
			for _, r in ipairs(d.patterns[pk.key] or {}) do
				ranges[#ranges + 1] = {
					kind = k,
					b1 = td:GetBeatFromElapsedTime(r[1]),
					-- a single moment still gets a short mark
					b2 = td:GetBeatFromElapsedTime(math.max(r[2], r[1] + 0.12)),
				}
			end
		end
		local beats = {}
		for i, time in ipairs(d.t) do
			beats[i] = td:GetBeatFromElapsedTime(time)
		end
		state.ranges = ranges
		state.beats = beats
		state.col = d.col
		state.noteKinds = d.noteKinds or {}
	end

	local kindIndex = {}
	for k, pk in ipairs(kinds) do
		kindIndex[pk.key] = k
	end

	-- first note at or after this beat
	local function firstNote(beats, beat)
		local lo, hi = 1, #beats + 1
		while lo < hi do
			local mid = math.floor((lo + hi) / 2)
			if beats[mid] < beat then lo = mid + 1 else hi = mid end
		end
		return lo
	end

	local function quad(v, x1, y1, x2, y2, c)
		v[#v + 1] = {{x1, y1, 0}, c}
		v[#v + 1] = {{x2, y1, 0}, c}
		v[#v + 1] = {{x2, y2, 0}, c}
		v[#v + 1] = {{x1, y2, 0}, c}
	end

	local labels = {}
	local modeText
	local f = Def.ActorFrame {
		Name = "PatternMarks",
		InitCommand = function(self)
			self:draworder(95)
		end,
		BeginCommand = function(self)
			SCREENMAN:GetTopScreen():AddInputCallback(function(event)
				if event.type ~= "InputEventType_FirstPress" then
					return false
				end
				local b = event.DeviceInput.button
				if b == "DeviceButton_F8" then
					BMSPreviewPatterns = not BMSPreviewPatterns
					SCREENMAN:SystemMessage("Chart preview pattern lanes: " .. (BMSPreviewPatterns and "on" or "off"))
					return true
				elseif b == "DeviceButton_F7" and self:GetParent():GetVisible() then
					-- off -> all -> each pattern -> off
					local m = BMSPreviewNoteMode
					if m == 0 then
						m = -1
					elseif m == -1 then
						m = 1
					elseif m < nKinds then
						m = m + 1
					else
						m = 0
					end
					BMSPreviewNoteMode = m
					return true
				end
				return false
			end)
			self:SetUpdateFunction(function(a)
				if not a:GetParent():GetVisible() then
					return
				end
				a:GetChild("Draw"):playcommand("Place")
			end)
		end,
		CurrentStepsChangedMessageCommand = function(self)
			state = {key = nil}
		end,
		Def.ActorMultiVertex {
			Name = "Draw",
			PlaceCommand = function(self)
				local lanes = BMSPreviewPatterns == true
				local mode = BMSPreviewNoteMode or 0
				local verts = {}
				local used = 0
				if lanes or mode ~= 0 then
					loadChart()
				end
				local nf = self:GetParent():GetParent():GetChild("NoteField")
				local ps = GAMESTATE:GetPlayerState()
				if (lanes or mode ~= 0) and state.ranges and nf and ps then
					local z = nf:GetZoom()
					local nx, ny = nf:GetX(), nf:GetY()
					local function yAt(beat)
						local off = ArrowEffects.GetYOffset(ps, 1, beat)
						return ny + ArrowEffects.GetYPos(ps, 1, off) * z, off
					end

					-- the notes: coloured, or grey when not the picked pattern
					if mode ~= 0 then
						local beats, cols, nk = state.beats, state.col, state.noteKinds
						local x1 = ArrowEffects.GetXPos(ps, 1, 0)
						local x2 = ArrowEffects.GetXPos(ps, 2, 0)
						local w = math.abs(x2 - x1) * z
						if w <= 0 then w = 40 end
						local h = w * 0.5
						local grey = color("0.25,0.25,0.28,0.85")
						local now = GAMESTATE:GetSongPosition():GetSongBeatVisible()
						local i = firstNote(beats, now - 2)
						local outside = 0
						while i <= #beats and outside < 24 do
							local y, off = yAt(beats[i])
							if y < clipTop - h or y > clipBottom + h then
								-- count the notes past the far end of the field
								if off > 0 then outside = outside + 1 end
							else
								outside = 0
								local c
								local k = nk[i] or {}
								if mode == -1 then
									for _, key in ipairs(priority) do
										if k[key] then
											c = color(kinds[kindIndex[key]].color)
											c[4] = 0.8
											break
										end
									end
								elseif k[kinds[mode].key] then
									c = color(kinds[mode].color)
									c[4] = 0.85
								else
									c = grey
								end
								if c then
									local x = nx + ArrowEffects.GetXPos(ps, cols[i] + 1, off) * z
									quad(verts, x - w / 2, y - h / 2, x + w / 2, y + h / 2, c)
								end
							end
							i = i + 1
						end
					end

					-- one lane per pattern right of the field, names where they start
					if lanes then
						local x0 = nx + 24 * 7 + 3
						local placed = {}
						for _, r in ipairs(state.ranges) do
							local y1, y2 = yAt(r.b1), yAt(r.b2)
							local startY = y1
							if y1 > y2 then
								y1, y2 = y2, y1
							end
							if y2 >= clipTop and y1 <= clipBottom then
								local c = color(kinds[r.kind].color)
								c[4] = (mode > 0 and mode ~= r.kind) and 0.3 or 0.85
								local x = x0 + (r.kind - 1) * (laneW + laneGap)
								quad(verts, x, math.max(y1, clipTop), x + laneW, math.min(y2, clipBottom), c)
								local free = startY >= clipTop and startY <= clipBottom and used < MAXLABELS
								for _, py in ipairs(placed) do
									if math.abs(py - startY) < 7 then
										free = false
									end
								end
								if free then
									placed[#placed + 1] = startY
									used = used + 1
									local l = labels[used]
									l:visible(true):xy(x0 + nKinds * (laneW + laneGap) + 4, startY)
									l:settext(kinds[r.kind].name):diffuse(color(kinds[r.kind].color))
								end
							end
						end
					end
				end
				for i = used + 1, MAXLABELS do
					labels[i]:visible(false)
				end
				-- which colouring is on
				if mode == 0 then
					modeText:visible(false)
				else
					modeText:visible(true)
					if mode == -1 then
						modeText:settext("F7: ALL PATTERNS"):diffuse(color("1,1,1,1"))
					else
						modeText:settext("F7: " .. kinds[mode].name):diffuse(color(kinds[mode].color))
					end
				end
				if #verts == 0 then
					self:visible(false)
				else
					self:visible(true):SetVertices(verts)
					self:SetDrawState {Mode = "DrawMode_Quads", First = 1, Num = #verts}
				end
			end,
		},
		LoadFont("Common Normal") .. {
			InitCommand = function(self)
				modeText = self
				self:halign(0):valign(0):xy(fieldCX - 24 * 7 + 4, clipTop + 4):zoom(0.4):visible(false)
				self:shadowlength(1):shadowcolor(0, 0, 0, 1)
			end,
		},
	}
	for i = 1, MAXLABELS do
		f[#f + 1] = LoadFont("Common Normal") .. {
			InitCommand = function(self)
				labels[i] = self
				self:halign(0):valign(0.5):zoom(0.32):visible(false)
				self:shadowlength(1):shadowcolor(0, 0, 0, 1)
			end,
		}
	end
	t[#t + 1] = f
end

-- 7k: SV (Scripts/BMSScrollSV.lua) in the preview too, while it is up; the
-- player's own speed is back as soon as it goes. Not in multiplayer rooms:
-- the room is told the speed the player has picked.
if applyBMSSV then
	local svUp, svUsed = false, false
	local function svTick(self)
		local top = SCREENMAN:GetTopScreen()
		local net = top and top:GetName() == "ScreenNetSelectMusic"
		if svUp and not net and self:GetParent():GetVisible() then
			svUsed = applyBMSSV(GAMESTATE:GetCurrentSteps(), getCurRateValue(), "ModsLevel_Preferred") or svUsed
		elseif svUsed then
			restoreBMSSV("ModsLevel_Preferred")
			svUsed = false
		end
	end
	t[#t + 1] = Def.ActorFrame {
		Name = "SVPreview",
		BeginCommand = function(self)
			self:SetUpdateFunction(svTick)
			self:SetUpdateFunctionInterval(0.1)
		end,
		ChartPreviewOnMessageCommand = function(self)
			svUp = true
		end,
		ChartPreviewOffMessageCommand = function(self)
			svUp = false
			svTick(self)
		end,
		BMSOptionChangedMessageCommand = function(self)
			svTick(self)
		end,
		OffCommand = function(self)
			svUp = false
			svTick(self)
		end,
	}
end

return t
