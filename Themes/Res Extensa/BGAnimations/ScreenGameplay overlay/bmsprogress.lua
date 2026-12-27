-- 7k: BMS style song progress (Player Options, theme page: Progress Style =
-- BMS). It takes the place of the Etterna full and mini progress bars with
-- two elements of their own, each moved and sized in Customize Gameplay:
--   BMSSongInfo  the song title and the tables the chart is in (★12 sl5),
--                key [ moves it, key ] sizes it
--   BMSProgress  a thin vertical bar beside the notefield, LR2 / beatoraja
--                style: a slider goes down it as the song plays, with the
--                time left under it. Key - moves it, key = sizes it
--                (up/down: length, left/right: width)
-- Performance: the bar reads the song position 20 times a second and moves
-- the slider only when it lands on a new pixel; the time text changes once a
-- second and the info text only when the song or the table list changes.

local pcfg = playerConfig:get_data(pn_to_profile_slot(PLAYER_1))
if (pcfg.ProgressBarStyle or 0) ~= 1 then
	return Def.ActorFrame {}
end

local allowedCustomization = pcfg.CustomizeGameplay
-- r8 Poster: the tables and the progress slider in lime
local highlight = rxColor and rxColor("lime") or getMainColor("highlight")
local C_TRACK = color("0.03,0.03,0.05,0.65")
local C_EDGE = color("0.55,0.58,0.66,0.9")
local C_TEXT = color("0.92,0.93,0.96,1")
local C_TIME = color("0.75,0.8,0.9,1")

local INFO_W = 380 -- widest the text gets at size 1, in pixels
local KNOB_H = 6

local function mvals()
	return MovableValues or {}
end

-- centre x of the notefield and its width on screen (the same sums as
-- pacemaker.lua)
local function notefield()
	local mv = mvals()
	local cols = GAMESTATE:GetCurrentStyle():ColumnsPerPlayer()
	local scale = getNoteFieldScale and getNoteFieldScale(PLAYER_1) or 1
	local width = NotefieldLayout().total * scale
	local x = SCREEN_CENTER_X
	local screen = SCREENMAN:GetTopScreen()
	local player = screen and screen:GetChild("PlayerP1")
	if player then
		x = player:GetX() + (mv.NotefieldX or 0)
	end
	return x, width
end

-- a position from Customize Gameplay, or -1 for "next to the notefield"
-- (a fresh profile, or Backspace in Customize Gameplay)
local function placeAt(self, name, autoX, autoY)
	local mv = mvals()
	local px, py = mv[name .. "X"], mv[name .. "Y"]
	if px and py and px >= 0 and py >= 0 then
		self:xy(px, py)
		return
	end
	self:xy(autoX, autoY)
	if MovableValues then
		MovableValues[name .. "X"] = self:GetX()
		MovableValues[name .. "Y"] = self:GetY()
	end
end

local function bindMovable(self, keys, extra)
	if not (allowedCustomization and Movable) then
		return
	end
	for _, key in ipairs(keys) do
		if Movable[key] then
			Movable[key].element = self
			Movable[key].condition = true
			Movable[key].Border = self:GetChild("Border")
			if extra then
				extra(Movable[key])
			end
		end
	end
end

--[[ song info ]]

local function songTitle(song)
	local t = song:GetDisplayMainTitle() or ""
	local sub = song:GetDisplaySubTitle()
	if sub and sub ~= "" then
		t = t .. " " .. sub
	end
	return t
end

-- every table of the chart (Scripts/RXTableLabels.lua), else its own level
local function tablesText(song, steps)
	if not steps then
		return ""
	end
	local text
	if rxTablesLabel then
		local ok, r = pcall(rxTablesLabel, steps:GetChartKey(), steps, song, nil, nil)
		if ok then
			text = r
		end
	end
	if not text or text == "" then
		local ok, d = pcall(getDifficulty, steps:GetDifficulty())
		text = ((ok and d) and (d .. " ") or "") .. "Lv" .. steps:GetMeter()
	end
	return text
end

local shownTitle, shownTables

local function infoPlace(self)
	local x = notefield()
	placeAt(self, "BMSSongInfo", x, 24)
end

local function fitBorder(self)
	if not allowedCustomization then
		return
	end
	local border = self:GetChild("Border")
	local title = self:GetChild("Title")
	local tables = self:GetChild("Tables")
	if not (border and title and tables) then
		return
	end
	local z = self:GetZoom()
	if z == 0 then
		z = 1
	end
	local w = math.max(title:GetZoomedWidth(), tables:GetZoomedWidth(), 40) + 8
	local h = 32
	-- the border keeps 1px lines: it undoes the frame's zoom (as
	-- setBorderToText does) and takes the zoomed size
	border:zoom(1 / z)
	border:playcommand("ChangeWidth", {val = w * z})
	border:playcommand("ChangeHeight", {val = h * z})
end

local function infoRefresh(self)
	local song = GAMESTATE:GetCurrentSong()
	local steps = GAMESTATE:GetCurrentSteps()
	if not song then
		return
	end
	local title = songTitle(song)
	local tables = tablesText(song, steps)
	if title == shownTitle and tables == shownTables then
		return
	end
	shownTitle, shownTables = title, tables
	self:GetChild("Title"):settext(title)
	self:GetChild("Tables"):settext(tables)
	fitBorder(self)
end

local info = Def.ActorFrame {
	Name = "BMSSongInfo",
	InitCommand = function(self)
		bindMovable(self, {"DeviceButton_[", "DeviceButton_]"}, function(m)
			m.autoPlace = infoPlace
		end)
	end,
	OnCommand = function(self)
		infoPlace(self)
		self:zoom(mvals().BMSSongInfoZoom or 1)
		self:visible(MovableIsOn("BMSSongInfo"))
		infoRefresh(self)
	end,
	DoneLoadingNextSongMessageCommand = function(self)
		infoRefresh(self)
	end,
	PracticeModeReloadMessageCommand = function(self)
		infoRefresh(self)
	end,
	-- the site's table list arrived (Scripts/RXTables.lua)
	BMSChartTablesMessageCommand = function(self)
		shownTables = nil
		infoRefresh(self)
	end,
	-- r8: the Poster theme's ExtraBold (em 48, so half the zoom of before)
	LoadFont("RX Heavy") .. {
		Name = "Title",
		InitCommand = function(self)
			self:y(-7):zoom(0.25):maxwidth(INFO_W / 0.25):diffuse(C_TEXT):shadowlength(1)
		end
	},
	LoadFont("RX Heavy") .. {
		Name = "Tables",
		InitCommand = function(self)
			self:y(8):zoom(0.2):maxwidth(INFO_W / 0.2):diffuse(highlight):shadowlength(1)
		end
	},
	MovableBorder(INFO_W, 32, 1, 0, 0)
}

--[[ progress bar ]]

local barW, barH
local first, last, rate = 0, 1, 1
local shownPx, shownLeft
local track, edgeL, edgeR, capT, capB, fill, knob, timeText

local function bounds()
	local steps = GAMESTATE:GetCurrentSteps()
	if steps then
		first, last = steps:GetFirstSecond(), steps:GetLastSecond()
	end
	if not last or not first or last <= first then
		first, last = 0, 1
	end
	rate = getCurRateValue and getCurRateValue() or 1
	if not rate or rate <= 0 then
		rate = 1
	end
	shownPx, shownLeft = nil, nil
end

local function layout(w, h)
	barW = math.max(2, w or 8)
	barH = math.max(40, h or 300)
	track:zoomto(barW, barH)
	edgeL:x(-barW / 2):zoomto(1, barH)
	edgeR:x(barW / 2):zoomto(1, barH)
	capT:y(-barH / 2):zoomto(barW + 1, 1)
	capB:y(barH / 2):zoomto(barW + 1, 1)
	fill:y(-barH / 2):zoomx(math.max(1, barW - 2))
	knob:zoomto(barW + 4, KNOB_H)
	timeText:y(barH / 2 + 9)
	shownPx = nil
end

local function update(self)
	local now = GAMESTATE:GetSongPosition():GetMusicSeconds()
	local p = (now - first) / (last - first)
	if p < 0 then
		p = 0
	elseif p > 1 then
		p = 1
	end
	local px = math.floor(p * barH + 0.5)
	if px ~= shownPx then
		shownPx = px
		fill:zoomy(px)
		knob:y(math.min(barH / 2 - KNOB_H / 2, math.max(-barH / 2 + KNOB_H / 2, -barH / 2 + px)))
	end
	local left = math.max(0, math.ceil((last - now) / rate))
	if left ~= shownLeft then
		shownLeft = left
		timeText:settext(SecondsToMMSS(left))
	end
end

local function barPlace(self)
	local x, width = notefield()
	local half = (barW or 8) / 2
	local bx = x - width / 2 - 14 - half
	if bx - half < 0 then
		bx = x + width / 2 + 14 + half
	end
	placeAt(self, "BMSProgress", bx, SCREEN_CENTER_Y)
end

local bar = Def.ActorFrame {
	Name = "BMSProgress",
	InitCommand = function(self)
		local frame = self
		bindMovable(self, {"DeviceButton_-", "DeviceButton_="}, function(m)
			m.autoPlace = barPlace
			-- the size key sets the bar's pixels, not a zoom, so the slider
			-- and the lines keep their thickness
			if m.properties and m.properties[1] == "Width" then
				local function setW(v)
					layout(v, barH)
					update(frame)
				end
				local function setH(v)
					layout(barW, v)
					update(frame)
				end
				m.DeviceButton_left.arbitraryFunction = setW
				m.DeviceButton_right.arbitraryFunction = setW
				m.DeviceButton_up.arbitraryFunction = setH
				m.DeviceButton_down.arbitraryFunction = setH
			end
		end)
	end,
	OnCommand = function(self)
		track = self:GetChild("Track")
		edgeL = self:GetChild("EdgeL")
		edgeR = self:GetChild("EdgeR")
		capT = self:GetChild("CapT")
		capB = self:GetChild("CapB")
		fill = self:GetChild("Fill")
		knob = self:GetChild("Knob")
		timeText = self:GetChild("Time")
		local mv = mvals()
		layout(mv.BMSProgressWidth, mv.BMSProgressHeight)
		barPlace(self)
		self:visible(MovableIsOn("BMSProgress"))
		local border = self:GetChild("Border")
		if border then
			border:playcommand("ChangeWidth", {val = barW})
			border:playcommand("ChangeHeight", {val = barH})
		end
		bounds()
		update(self)
		self:SetUpdateFunction(update)
		self:SetUpdateFunctionInterval(0.05)
	end,
	DoneLoadingNextSongMessageCommand = function(self)
		bounds()
	end,
	CurrentRateChangedMessageCommand = function(self)
		bounds()
	end,
	PracticeModeReloadMessageCommand = function(self)
		bounds()
	end,
	Def.Quad {Name = "Track", InitCommand = function(self) self:diffuse(C_TRACK) end},
	Def.Quad {
		Name = "Fill",
		InitCommand = function(self)
			self:valign(0):zoomy(0):diffuse(highlight):diffusealpha(0.3)
		end
	},
	Def.Quad {Name = "EdgeL", InitCommand = function(self) self:diffuse(C_EDGE) end},
	Def.Quad {Name = "EdgeR", InitCommand = function(self) self:diffuse(C_EDGE) end},
	Def.Quad {Name = "CapT", InitCommand = function(self) self:diffuse(C_EDGE) end},
	Def.Quad {Name = "CapB", InitCommand = function(self) self:diffuse(C_EDGE) end},
	Def.Quad {
		Name = "Knob",
		InitCommand = function(self)
			self:diffuse(highlight)
		end
	},
	LoadFont("Common Normal") .. {
		Name = "Time",
		InitCommand = function(self)
			self:zoom(0.33):diffuse(C_TIME):shadowlength(1)
		end
	},
	MovableBorder(8, 300, 1, 0, 0)
}

return Def.ActorFrame {
	Name = "BMSSongProgress",
	info,
	bar
}
