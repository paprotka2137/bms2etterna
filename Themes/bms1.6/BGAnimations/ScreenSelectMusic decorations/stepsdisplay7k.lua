-- bms1.6 (7k): the charts of a song with more than one, as a small list box
-- in the top right corner of the song's picture. Each row: a strip in the
-- difficulty's color, the difficulty, the level; the picked chart in the
-- mustard selection. Left click picks a chart. 1920x1080 layout units.
local W = 1920
local X, Y = 1100, 72 -- the list's top left
local RW, RH = 230, 34 -- a row
local SHOWN = 7

local names = {
	Difficulty_Beginner = "BEGINNER",
	Difficulty_Easy = "NORMAL",
	Difficulty_Medium = "HYPER",
	Difficulty_Hard = "ANOTHER",
	Difficulty_Challenge = "INSANE",
	Difficulty_Edit = "EDIT",
}

local charts = {}
local cur = 1 -- index of the picked chart in charts
local offset = 0 -- charts scrolled off the top
local preview = false

local function shown()
	return #charts > 1 and getTabIndex() == 0 and not preview
end

local function readCharts()
	local song = GAMESTATE:GetCurrentSong()
	charts = song and song:GetChartsMatchingFilter() or {}
	local steps = GAMESTATE:GetCurrentSteps()
	cur = 1
	for i, st in ipairs(charts) do
		if st == steps then
			cur = i
		end
	end
	offset = math.max(0, math.min(cur - math.ceil(SHOWN / 2), #charts - SHOWN))
end

local t = Def.ActorFrame {
	Name = "StepsDisplay",
	InitCommand = function(self)
		local s = ecfnScale()
		self:xy((SCREEN_WIDTH - W * s) / 2, 0):zoom(s)
	end,
	-- the chart browser layout: the list goes on the picture in the right column
	BMS16BrowserStateMessageCommand = function(self, params)
		local s = ecfnScale()
		self:xy((SCREEN_WIDTH - W * s) / 2 + (params.open and 558 * s or 0), params.open and 30 * s or 0)
	end,
	BeginCommand = function(self)
		readCharts()
		self:playcommand("Update")
	end,
	CurrentSongChangedMessageCommand = function(self)
		readCharts()
		self:playcommand("Update")
	end,
	CurrentStepsChangedMessageCommand = function(self)
		readCharts()
		self:playcommand("Update")
	end,
	TabChangedMessageCommand = function(self)
		self:playcommand("Update")
	end,
	ChartPreviewOnMessageCommand = function(self)
		preview = true
		self:playcommand("Update")
	end,
	ChartPreviewOffMessageCommand = function(self)
		preview = false
		self:playcommand("Update")
	end,
	UpdateCommand = function(self)
		self:visible(shown())
	end,
}

-- the frame around the rows, sized to how many there are
local function edge(name)
	return Def.Quad {
		Name = name,
		InitCommand = function(self)
			self:halign(0):valign(0)
		end,
	}
end
t[#t + 1] = Def.ActorFrame {
	edge("Fill"),
	edge("T"),
	edge("L"),
	edge("B"),
	edge("R"),
	edge("Shadow"),
	UpdateCommand = function(self)
		local n = math.min(#charts, SHOWN)
		local x, y, w, h = X - 4, Y - 4, RW + 8, n * RH + 8
		self:GetChild("Fill"):xy(x, y):zoomto(w, h):diffuse(rxColor("bg", 0.92))
		self:GetChild("T"):xy(x, y):zoomto(w, 1):diffuse(rxColor("line2"))
		self:GetChild("L"):xy(x, y):zoomto(1, h):diffuse(rxColor("line2"))
		self:GetChild("B"):xy(x, y + h - 1):zoomto(w, 1):diffuse(rxColor("line"))
		self:GetChild("R"):xy(x + w - 1, y):zoomto(1, h):diffuse(rxColor("line"))
		self:GetChild("Shadow"):xy(x + 1, y + h):zoomto(w, 1):diffuse(rxColor("shadow", 0.6))
	end,
}

local function row(i)
	local y = Y + (i - 1) * RH
	local function chart()
		return charts[i + offset]
	end
	local function picked()
		return i + offset == cur
	end
	return Def.ActorFrame {
		UpdateCommand = function(self)
			self:visible(chart() ~= nil)
		end,
		-- the row: sunken list fill, or the selection
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(X, y):zoomto(RW, RH - 1)
			end,
			UpdateCommand = function(self)
				self:diffuse(picked() and rxColor("select", 0.6) or rxColor("panel"))
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(X, y + RH - 1):zoomto(RW, 1):diffuse(rxColor("line", 0.7))
			end,
		},
		-- the selection's 1px lines, like the wheel's
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(X, y):zoomto(RW, 1):diffuse(rxColor("accent"))
			end,
			UpdateCommand = function(self)
				self:visible(picked())
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(X, y + RH - 2):zoomto(RW, 1):diffuse(rxColor("accent"))
			end,
			UpdateCommand = function(self)
				self:visible(picked())
			end,
		},
		-- the difficulty's color
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(X + 6, y + 8):zoomto(6, RH - 17)
			end,
			UpdateCommand = function(self)
				local st = chart()
				if st then
					self:diffuse(byDifficulty(st:GetDifficulty()))
				end
			end,
		},
		rxText(rxFont.semibold, X + 22, y + RH / 2, 15, 0, 150, function()
			local st = chart()
			if not st then
				return nil
			end
			local name = names[st:GetDifficulty()] or getShortDifficulty(st:GetDifficulty())
			if st:GetStepsType() ~= "StepsType_Kb7_Single" then
				name = name .. "  " .. THEME:GetString("StepsDisplay StepsType", ToEnumShortString(st:GetStepsType()))
			end
			return name
		end, function()
			return picked() and rxColor("white") or rxColor("text")
		end) .. {
			UpdateCommand = function(self)
				self:playcommand("Refresh")
			end,
		},
		rxText(rxFont.bold, X + RW - 12, y + RH / 2, 20, 1, 60, function()
			local st = chart()
			return st and tostring(st:GetMeter()) or nil
		end, function()
			return picked() and rxColor("accent") or rxColor("white")
		end) .. {
			UpdateCommand = function(self)
				self:playcommand("Refresh")
			end,
		},
		rxClick(X, y, RW, RH, function(event)
			if event ~= "DeviceButton_left mouse button" or not chart() or picked() then
				return
			end
			local top = SCREENMAN:GetTopScreen()
			if top and top.ChangeSteps then
				top:ChangeSteps(i + offset - cur)
			end
		end, function()
			return not shown()
		end),
	}
end
for i = 1, SHOWN do
	t[#t + 1] = row(i)
end

return t
