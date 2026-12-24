-- 7k: the res extensa top bar in place of the Til Death title and sort
-- display: "res extensa <version>" on the left (clicking it picks a random
-- song, see default.lua), the options button, the sort and the search box
-- over the song list. 1920x1080 space.
local s = ecfnScale()
local H = 72

local function setTab(i)
	local tind = getTabIndex()
	setTabIndex(i)
	MESSAGEMAN:Broadcast("TabChanged", {from = tind, to = i})
end

-- a text link: muted, white under the mouse
local function Link(label, x, y, px, align, onClick)
	local z = rxZoom(rxFont.normal, px)
	return Def.ActorFrame {
		LoadFont(rxFont.normal) .. {
			Name = "Label",
			InitCommand = function(self)
				self:xy(x, y):halign(align):zoom(z):settext(label):diffuse(rxColor("muted"))
			end,
		},
		UIElements.QuadButton(1, 1) .. {
			InitCommand = function(self)
				local w = self:GetParent():GetChild("Label"):GetZoomedWidth() + 16
				local qx = align == 1 and (x - w + 8) or (x - 8)
				self:xy(qx, y):halign(0):zoomto(w, 40):diffusealpha(0)
			end,
			MouseOverCommand = function(self)
				self:GetParent():GetChild("Label"):diffuse(rxColor("white"))
			end,
			MouseOutCommand = function(self)
				self:GetParent():GetChild("Label"):diffuse(rxColor("muted"))
			end,
			MouseDownCommand = function(self, params)
				if params.event == "DeviceButton_left mouse button" then
					onClick()
				end
			end,
		},
	}
end

local sorts = {"SortOrder_Group", "SortOrder_Title", "SortOrder_Artist", "SortOrder_BPM", "SortOrder_Length"}
-- Res Extensa r4: then by difficulty: the good enough rating EASY / HARD and
-- the O2Jam level, which are table files in the folder sort
-- (Scripts/RXDiffTables.lua)
for _, d in ipairs(RXDiffTables or {}) do
	sorts[#sorts + 1] = d
end
local function wheelOf()
	local top = SCREENMAN:GetTopScreen()
	return top and top.GetMusicWheel and top:GetMusicWheel()
end
-- the difficulty "sort" being shown: the folder sort inside one of its tables
local function diffSort()
	local wheel = wheelOf()
	if not wheel or not wheel.GetBrowsePath or GAMESTATE:GetSortOrder() ~= "SortOrder_Group" then
		return nil
	end
	local path = wheel:GetBrowsePath()
	if path[1] ~= "Tables" then
		return nil
	end
	for _, d in ipairs(RXDiffTables or {}) do
		if d.id == path[2] then
			return d
		end
	end
	return nil
end
local function nextSort()
	local cur = diffSort() or GAMESTATE:GetSortOrder()
	local i = 0
	for k, v in ipairs(sorts) do
		if v == cur then
			i = k
		end
	end
	local wheel = wheelOf()
	local to = sorts[i % #sorts + 1]
	if type(to) == "table" then
		if not wheel.SetBrowsePath then
			return
		end
		if GAMESTATE:GetSortOrder() ~= "SortOrder_Group" then
			wheel:ChangeSort("SortOrder_Group")
		end
		wheel:SetBrowsePath({"Tables", to.id})
	else
		if to == "SortOrder_Group" and wheel.SetBrowsePath then
			-- back from a difficulty table: the packs
			wheel:SetBrowsePath({"Songs"})
		end
		wheel:ChangeSort(to)
	end
end

-- the key mode shown in the wheel, picked with the key mode button (like Res
-- Extensa): 7K, 9K, 10K, DP (14K), every mode. FILTERMAN:SetKeyModeFilter is
-- the engine side (Song charts and the wheel's song list follow it).
local keyModes = {
	{st = "StepsType_Kb7_Single", label = "7 KEYS"},
	{st = "StepsType_Kb7_Nine", label = "9 KEYS"},
	{st = "StepsType_Kb7_Double10", label = "10 KEYS"},
	{st = "StepsType_Kb7_Double14", label = "14 KEYS"},
	{st = nil, label = "ALL KEYS"},
}
local function keyModeIndex()
	local cur = FILTERMAN.GetKeyModeFilter and FILTERMAN:GetKeyModeFilter() or nil
	for i, m in ipairs(keyModes) do
		if m.st == cur then
			return i
		end
	end
	return #keyModes
end
local function nextKeyMode(dir)
	if not FILTERMAN.SetKeyModeFilter then
		return
	end
	local i = (keyModeIndex() - 1 + (dir or 1)) % #keyModes + 1
	FILTERMAN:SetKeyModeFilter(keyModes[i].st)
	-- kept for the next game start (ScreenTitleMenu underlay.lua)
	themeConfig:get_data().global.LastKeyMode = keyModes[i].st or "ALL"
	themeConfig:set_dirty()
	themeConfig:save()
	local wheel = wheelOf()
	if wheel then
		wheel:ReloadSongList()
	end
	MESSAGEMAN:Broadcast("RXKeyModeChanged")
end

-- bms1.6: the search over the song list (as wide as the list's field), the
-- sort left of it and the options button left of the sort, like res extensa
local SX, SW = 1366, 534
local SOX = 1150 -- the sort
local OX = 1094 -- the options button
local KX, KW = 986, 100 -- the key mode button

-- a small gear for the options button: four bars make eight teeth, two
-- squares turned 45 degrees make the wheel, two smaller ones its hole
local function gear(cx, cy)
	local f = Def.ActorFrame {
		InitCommand = function(self)
			self:xy(cx, cy)
		end,
	}
	local function sq(w, h, rot, c)
		return Def.Quad {
			InitCommand = function(self)
				self:zoomto(w, h):rotationz(rot):diffuse(c)
			end,
		}
	end
	for _, r in ipairs({0, 45, 90, 135}) do
		f[#f + 1] = sq(24, 6, r, rxColor("text"))
	end
	f[#f + 1] = sq(16, 16, 0, rxColor("text"))
	f[#f + 1] = sq(16, 16, 45, rxColor("text"))
	f[#f + 1] = sq(7, 7, 0, rxColor("face"))
	f[#f + 1] = sq(7, 7, 45, rxColor("face"))
	return f
end

local t = Def.ActorFrame {
	InitCommand = function(self)
		self:xy(ecfnOX(), 0):zoom(s)
	end,
	OnCommand = function(self)
		self:xy(ecfnOX(), 0):zoom(s)
	end,
	-- the bar across the whole screen (wider than 16:9 too)
	Def.Quad {
		InitCommand = function(self)
			local left = -(SCREEN_WIDTH - 1920 * s) / 2 / s
			self:halign(0):valign(0):xy(left, 0):zoomto(SCREEN_WIDTH / s, H):diffuse(rxColor("title"))
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			local left = -(SCREEN_WIDTH - 1920 * s) / 2 / s
			self:halign(0):valign(0):xy(left, H - 1):zoomto(SCREEN_WIDTH / s, 1):diffuse(rxColor("line"))
		end,
	},
	-- bms1.6: the light bevel along the top of the caption bar, and the mark
	Def.Quad {
		InitCommand = function(self)
			local left = -(SCREEN_WIDTH - 1920 * s) / 2 / s
			self:halign(0):valign(0):xy(left, 0):zoomto(SCREEN_WIDTH / s, 1):diffuse(rxColor("line2"))
		end,
	},
	vgMark(14, H / 2 - 12, 24),
	LoadFont(rxFont.semibold) .. {
		Name = "Brand",
		InitCommand = function(self)
			self:halign(0):xy(48, H / 2):zoom(rxZoom(rxFont.semibold, 24)):settext("bms1.6"):diffuse(rxColor("white"))
		end,
	},
	LoadFont(rxFont.normal) .. {
		InitCommand = function(self)
			self:halign(0):xy(48, H / 2):zoom(rxZoom(rxFont.normal, 24)):settext(getThemeVersion()):diffuse(rxColor("muted"))
		end,
		OnCommand = function(self)
			self:x(48 + self:GetParent():GetChild("Brand"):GetZoomedWidth() + 8)
		end,
	},

	-- search box, it shows the search of the Search tab and opens that tab
	Def.Quad {
		Name = "SearchBox",
		InitCommand = function(self)
			self:halign(0):valign(0):xy(SX, 16):zoomto(SW, 40):diffuse(rxColor("line"))
		end,
		TabChangedMessageCommand = function(self)
			self:diffuse(getTabIndex() == 3 and rxColor("accent") or rxColor("line"))
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(SX + 1, 17):zoomto(SW - 2, 38):diffuse(rxColor("panel"))
		end,
	},
	LoadFont(rxFont.normal) .. {
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(SX + 14, 36)
			self.z = rxZoom(rxFont.normal, 18)
			self:zoom(self.z):maxwidth((SW - 28) / self.z)
			self.str = ""
			self.caret = true
			self:playcommand("Show")
			self:queuecommand("Blink")
		end,
		ShowCommand = function(self)
			if getTabIndex() == 3 then
				self:settext(self.str .. (self.caret and "_" or " ")):diffuse(rxColor("white"))
			elseif self.str == "" then
				self:settext("Search"):diffuse(rxColor("muted"))
			else
				self:settext(self.str):diffuse(rxColor("text"))
			end
		end,
		BlinkCommand = function(self)
			self.caret = not self.caret
			self:playcommand("Show")
			self:sleep(0.4):queuecommand("Blink")
		end,
		TabChangedMessageCommand = function(self)
			self:playcommand("Show")
		end,
		UpdateStringMessageCommand = function(self, params)
			local str = params and params.searchstring
			if str == nil then
				return
			end
			self.str = str
			self:playcommand("Show")
		end,
	},
	UIElements.QuadButton(1, 1) .. {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(SX, 16):zoomto(SW, 40):diffusealpha(0)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				setTab(3)
			end
		end,
	},

	-- the sort: label and value, a click goes to the next one
	LoadFont(rxFont.normal) .. {
		InitCommand = function(self)
			self:halign(0):xy(SOX + 8, 36):zoom(rxZoom(rxFont.normal, 13)):settext("SORT"):diffuse(rxColor("muted"))
		end,
	},
	LoadFont(rxFont.semibold) .. {
		InitCommand = function(self)
			self:halign(0):xy(SOX + 56, 36):zoom(rxZoom(rxFont.semibold, 18)):maxwidth(140 / rxZoom(rxFont.semibold, 18))
		end,
		BeginCommand = function(self)
			self:queuecommand("Sort")
		end,
		SortOrderChangedMessageCommand = function(self)
			self:queuecommand("Sort")
		end,
		BrowsePathChangedMessageCommand = function(self)
			self:queuecommand("Sort")
		end,
		SortCommand = function(self)
			local cur = GAMESTATE:GetSortOrder()
			local d = diffSort()
			if d then
				self:settext(d.label)
			elseif cur == nil then
				self:settext("")
			elseif cur == "SortOrder_Group" then
				self:settext("Folder")
			else
				self:settext(THEME:GetString("SortOrder", ToEnumShortString(cur)))
			end
		end,
	},
	UIElements.QuadButton(1, 1) .. {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(SOX, 16):zoomto(200, 40):diffusealpha(0)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				nextSort()
			end
		end,
	},

	-- the options button: a raised square with a gear, lit under the mouse
	Def.ActorFrame {
		Name = "OptionsButton",
		vgButtonFace(OX, 16, 40, 40),
		Def.Quad {
			Name = "Hover",
			InitCommand = function(self)
				self:halign(0):valign(0):xy(OX + 1, 17):zoomto(38, 38):diffuse(rxColor("faceHi")):visible(false)
			end,
		},
		gear(OX + 20, 36),
		UIElements.QuadButton(1, 1) .. {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(OX, 16):zoomto(40, 40):diffusealpha(0)
			end,
			MouseOverCommand = function(self)
				self:GetParent():GetChild("Hover"):visible(true)
			end,
			MouseOutCommand = function(self)
				self:GetParent():GetChild("Hover"):visible(false)
			end,
			MouseDownCommand = function(self, params)
				if params.event == "DeviceButton_left mouse button" then
					SCREENMAN:GetTopScreen():OpenOptions()
				end
			end,
		},
	},

	-- the key mode button left of the options button (like Res Extensa): a
	-- click picks the next key mode shown in the song list, right click the
	-- one before
	Def.ActorFrame {
		Name = "KeyModeButton",
		vgButtonFace(KX, 16, KW, 40),
		Def.Quad {
			Name = "Hover",
			InitCommand = function(self)
				self:halign(0):valign(0):xy(KX + 1, 17):zoomto(KW - 2, 38):diffuse(rxColor("faceHi")):visible(false)
			end,
		},
		LoadFont(rxFont.semibold) .. {
			InitCommand = function(self)
				local z = rxZoom(rxFont.semibold, 18)
				self:xy(KX + KW / 2, 36):zoom(z):maxwidth((KW - 12) / z):diffuse(rxColor("text"))
			end,
			BeginCommand = function(self)
				self:playcommand("RXKeyModeChanged")
			end,
			RXKeyModeChangedMessageCommand = function(self)
				self:settext(keyModes[keyModeIndex()].label)
			end,
		},
		UIElements.QuadButton(1, 1) .. {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(KX, 16):zoomto(KW, 40):diffusealpha(0)
			end,
			MouseOverCommand = function(self)
				self:GetParent():GetChild("Hover"):visible(true)
			end,
			MouseOutCommand = function(self)
				self:GetParent():GetChild("Hover"):visible(false)
			end,
			MouseDownCommand = function(self, params)
				if params.event == "DeviceButton_left mouse button" then
					nextKeyMode(1)
				elseif params.event == "DeviceButton_right mouse button" then
					nextKeyMode(-1)
				end
			end,
		},
	},
}

return t
