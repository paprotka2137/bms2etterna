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
local function nextSort()
	local cur = GAMESTATE:GetSortOrder()
	local i = 0
	for k, v in ipairs(sorts) do
		if v == cur then
			i = k
		end
	end
	local wheel = SCREENMAN:GetTopScreen():GetMusicWheel()
	wheel:ChangeSort(sorts[i % #sorts + 1])
end

-- bms1.6: the search over the song list (as wide as the list's field), the
-- sort left of it and the options button left of the sort, like res extensa
local SX, SW = 1366, 534
local SOX = 1150 -- the sort
local OX = 1094 -- the options button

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
		self:xy((SCREEN_WIDTH - 1920 * s) / 2, 0):zoom(s)
	end,
	OnCommand = function(self)
		self:xy((SCREEN_WIDTH - 1920 * s) / 2, 0):zoom(s)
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
		SortCommand = function(self)
			local cur = GAMESTATE:GetSortOrder()
			if cur == nil then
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
}

return t
