-- 7k song select windows in the look of the Dan window (dan.lua): a
-- near-opaque dark blue backdrop under the top bar down to the window strip,
-- white text with gray column names, tight rows with the picked one in blue
-- and flat buttons. ECFNWindow.frame makes the window's frame (it slides in
-- and out with its tab like the Til Death ones); the other helpers make its
-- parts. Positions are from the window's left edge.
ECFNWindow = {
	x = 10,
	top = 45,
	-- as wide as fits left of the music wheel (ecfnX(1258) on a 1920x1080
	-- layout), 400 at least, 520 at most
	width = 520,
	rowH = 14,
	-- bms1.6: "blue" is the picked-row light, the mustard selection
	white = color("#dedfd6"),
	gray = color("#a9b49c"),
	blue = color("#c4b550"),
	green = color("#86e26a"),
	red = color("#e0553e"),
	gold = color("#f2d33a"),
}
local W = ECFNWindow
do
	local sh, sw = SCREEN_HEIGHT or 480, SCREEN_WIDTH or 854
	-- same fit as ecfnScale/ecfnX (Scripts/BMSRules.lua)
	local scale = math.min(sh / 1080, sw / 1920)
	local wheelX = (sw - 1920 * scale) / 2 + 1250 * scale
	W.width = math.floor(math.max(400, math.min(520, wheelX - W.x - 20)))
end

-- bms1.6 chart browser layout (user asked 2026-12-16): the windows open
-- inside the Charts window, under its tabs (which stay clickable): x 36 to
-- 1334 and y 172 to 896 on the 1920x1080 layout (the panel is 4 wider and 6
-- higher than the window)
do
	local sh, sw = SCREEN_HEIGHT or 480, SCREEN_WIDTH or 854
	-- same fit as ecfnScale/ecfnX (Scripts/BMSRules.lua)
	local scale = math.min(sh / 1080, sw / 1920)
	local ox = (sw - 1920 * scale) / 2
	W.x = ox + 36 * scale + 4
	W.width = math.floor(1298 * scale - 8)
	W.top = 172 * scale + 6
	W.bottomY = 878 * scale - 4 -- above the 1-8 tabs (y 884), the Charts window ends at 932
end

function ECFNWindow.bottom()
	return W.bottomY or (SCREEN_HEIGHT - 82)
end

-- tab: the tab index; onShow(self) runs each time the window opens
function ECFNWindow.frame(tab, name, onShow)
	local t = Def.ActorFrame {
		Name = name,
		BeginCommand = function(self)
			self.open = false
			self:visible(false):xy(-(W.x + W.width + 20), 0):diffusealpha(0)
		end,
		-- bms1.6: no slide, the window just shows and hides
		OffCommand = function(self)
			self:xy(-(W.x + W.width + 20), 0):diffusealpha(0):visible(false)
		end,
		InvisCommand = function(self)
			self:visible(false)
		end,
		OnCommand = function(self)
			self:xy(0, 0):diffusealpha(1)
		end,
		SetCommand = function(self)
			self:finishtweening()
			if getTabIndex() == tab then
				self.open = true
				if onShow then
					onShow(self)
				end
				self:visible(true):queuecommand("On")
				self:playcommand("Show")
			else
				if self.open then
					self:queuecommand("Off")
				end
				self.open = false
			end
		end,
		TabChangedMessageCommand = function(self)
			self:queuecommand("Set")
		end,
	}
	-- bms1.6: a raised olive window with its bevel
	t[#t + 1] = vgPanel(W.x - 4, W.top - 6, W.width + 8, W.bottom() - W.top + 10)
	return t
end

function ECFNWindow.text(x, y, zoom, align, init)
	return LoadFont("Common Normal") .. {
		InitCommand = function(self)
			self:xy(W.x + x, y):zoom(zoom):halign(align):diffuse(W.white)
			if init then
				init(self)
			end
		end,
	}
end

-- a flat button: label, its middle x, y, width, enabled() and lit() checks
-- (both optional) and what a left click does
function ECFNWindow.button(label, x, y, w, onClick, enabled, lit)
	return Def.ActorFrame {
		UIElements.QuadButton(1, 1) .. {
			InitCommand = function(self)
				self:xy(W.x + x, y):zoomto(w, 16)
			end,
			ShowCommand = function(self)
				local on = not enabled or enabled()
				if lit and lit() then
					self:diffuse(rxColor("select"))
				else
					self:diffuse(rxColor(on and "face" or "panel"))
				end
				local e = self:GetParent():GetChild("Edges")
				if e then
					e:playcommand("Lit", {lit = lit and lit() or false})
				end
			end,
			MouseOverCommand = function(self)
				self:GetParent():GetChild("Label"):diffuse(rxColor("accent"))
			end,
			MouseOutCommand = function(self)
				self:GetParent():GetChild("Label"):diffuse(W.white)
			end,
			MouseDownCommand = function(self, params)
				if params.event == "DeviceButton_left mouse button" and (not enabled or enabled()) then
					onClick()
				end
			end,
		},
		-- the bevel: raised, sunk while lit
		Def.ActorFrame {
			Name = "Edges",
			InitCommand = function(self)
				self:xy(W.x + x - w / 2, y - 8)
			end,
			Def.Quad {
				Name = "T",
				InitCommand = function(self)
					self:halign(0):valign(0):zoomto(w, 1)
				end,
			},
			Def.Quad {
				Name = "L",
				InitCommand = function(self)
					self:halign(0):valign(0):zoomto(1, 16)
				end,
			},
			Def.Quad {
				Name = "B",
				InitCommand = function(self)
					self:halign(0):valign(0):y(15):zoomto(w, 1)
				end,
			},
			Def.Quad {
				Name = "R",
				InitCommand = function(self)
					self:halign(0):valign(0):x(w - 1):zoomto(1, 16)
				end,
			},
			LitCommand = function(self, params)
				local lt, dk = rxColor("line2"), rxColor("line")
				if params and params.lit then
					lt, dk = dk, lt
				end
				self:GetChild("T"):diffuse(lt)
				self:GetChild("L"):diffuse(lt)
				self:GetChild("B"):diffuse(dk)
				self:GetChild("R"):diffuse(dk)
			end,
			BeginCommand = function(self)
				self:playcommand("Lit", {lit = false})
			end,
		},
		W.text(x, y, 0.34, 0.5, function(self)
			self:settext(label)
		end) .. {
			Name = "Label",
			ShowCommand = function(self)
				self:diffuse((not enabled or enabled()) and W.white or W.gray)
			end,
		},
	}
end

-- the clickable band of a row, lit blue when picked(i) is true
function ECFNWindow.rowBand(i, y, picked, onClick)
	return UIElements.QuadButton(1, 1) .. {
		InitCommand = function(self)
			self:xy(W.x + 4, y):halign(0):zoomto(W.width - 8, W.rowH - 2)
		end,
		ShowCommand = function(self)
			local on = picked and picked(i)
			-- bms1.6: the picked row in the mustard selection, the others plain
			self:diffuse(on and rxColor("select") or rxColor("white")):diffusealpha(on and 0.85 or 0.03)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				onClick(i)
			end
		end,
	}
end

-- moves the music wheel to a song (and to its chart, when steps are given).
-- A song the wheel doesn't show (a search, a filter or the sort hides it) is
-- brought back: the search and the filters are dropped, then the Group sort,
-- like the multiplayer lobby does. Returns whether the wheel got there.
function ECFNWindow.pickSong(song, steps)
	local top = SCREENMAN:GetTopScreen()
	if not (song and top and top.GetMusicWheel) then
		return false
	end
	local w = top:GetMusicWheel()
	-- a chart of another key mode than the picked one: the wheel only has the
	-- songs of that one, so its mode is picked first
	local mode = getPickedKeyMode()
	local stt = steps and steps:GetStepsType()
	if mode and stt and stt ~= mode and isBMSStepsType(stt) then
		FILTERMAN:SetKeyModeFilter(stt)
		w:ReloadSongList()
		MESSAGEMAN:Broadcast("RXKeyModeChanged")
	end
	if steps then
		-- the screen picks the chart closest to this difficulty
		GAMESTATE:SetPreferredDifficulty(PLAYER_1, steps:GetDifficulty())
	end
	if w:SelectSong(song) then
		return true
	end
	MESSAGEMAN:Broadcast("SetSearchString", {searchstring = ""})
	FILTERMAN:ResetAllFilters()
	if FILTERMAN:GetFilteringCommonPacks() then
		FILTERMAN:ToggleCommonPackFilter()
	end
	MESSAGEMAN:Broadcast("UpdateFilter")
	MESSAGEMAN:Broadcast("MaxFilterRateChanged")
	w:SongSearch("")
	if w:SelectSong(song) then
		return true
	end
	if GAMESTATE:GetSortOrder() ~= "SortOrder_Group" then
		w:ChangeSort("SortOrder_Group")
		return w:SelectSong(song)
	end
	return false
end
