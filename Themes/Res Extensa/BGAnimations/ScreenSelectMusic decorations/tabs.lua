local active = true
local numericinputactive = false
local whee

local function IgnoreTabInputs()
	local IgnoreTabInput = themeConfig:get_data().global.IgnoreTabInput
	if IgnoreTabInput == 3 then
		return true
	elseif IgnoreTabInput == 2 and getTabIndex() == 3 then
		return true
	else
		return false
	end
end

local tabNames = {"General", "MSD", "Scores", "Search", "Profile", "Filters", "Goals", "Playlists", "Packs", "Tags", "Ranking", "Dan", "Recommend", "Rivals"} -- this probably should be in tabmanager.
-- 7k (ECFN song select) works like beatoraja's option windows: General is
-- always up and holding 1 2 3 4 5 6 7 slides out Ranking, Profile, Goals, Playlists,
-- Dan, Recommend and Rivals until the key is let go. The bar shows those keys instead of tabs,
-- clicking one keeps its window open until it is clicked again. MSD, Search,
-- Filters and Packs are gone (search opens from the search box at the top).
local ecfn = hideMSD()
local ecfnDir = THEME:GetCurrentThemeDirectory()
if ecfnDir:sub(1, 1) ~= "/" then
	ecfnDir = "/" .. ecfnDir
end
-- Scripts are read when the game starts: a theme updated while it runs still
-- has the windows' old parts
if ecfn and not (ECFNWindow and ECFNWindow.stage) then
	dofile(ecfnDir .. "Scripts/ECFNWindow.lua")
end
ecfnDir = ecfnDir .. "BGAnimations/ScreenSelectMusic decorations/ecfn/"
local shownTabs = {}
if ecfn then
	-- Ranking (the BMS 7k ranking site, with the local scores) in place of
	-- Scores, no Tags; Recommend (charts to clear / hard clear) on key 6,
	-- Rivals (the site's rivals: who passed you, chart by chart) on key 7
	shownTabs = {11, 5, 7, 8, 12, 13, 14}
else
	for i = 1, #tabNames - 4 do
		shownTabs[#shownTabs + 1] = i
	end
end
local ecfnKeys = {"1", "2", "3", "4", "5", "6", "7"}
-- the last tab (key 8) opens the pack downloader. Not in multiplayer: leaving
-- that screen would leave the room (missing charts download from the room).
local DOWNLOAD_TAB = 99
local function inMultiplayer()
	local top = SCREENMAN:GetTopScreen()
	return top ~= nil and top:GetName() == "ScreenNetSelectMusic"
end
local function openDownloader()
	if not inMultiplayer() then
		SCREENMAN:SetNewScreen("ScreenPackDownloader")
	end
end
local function tabLabel(index)
	if index == DOWNLOAD_TAB then
		return THEME:GetString("ScreenTitleMenu", "PackDownloader")
	end
	return THEME:GetString("TabNames", tabNames[index])
end
if ecfn then
	shownTabs[#shownTabs + 1] = DOWNLOAD_TAB
	ecfnKeys[#ecfnKeys + 1] = "8"
end

local function switchTab(to)
	local tind = getTabIndex()
	setTabIndex(to)
	MESSAGEMAN:Broadcast("TabChanged", {from = tind, to = to})
end

local function ecfnInput(event)
	if not active or numericinputactive or SCREENMAN:get_input_redirected(PLAYER_1) then
		return false
	end
	if INPUTFILTER:IsControlPressed() or getTabIndex() == 3 then
		return false -- Ctrl+R and typing in the search
	end
	local top = SCREENMAN:GetTopScreen():GetName()
	if top ~= "ScreenSelectMusic" and top ~= "ScreenNetSelectMusic" then
		return false
	end
	for k, key in ipairs(ecfnKeys) do
		if event.DeviceInput.button == "DeviceButton_" .. key then
			if shownTabs[k] == DOWNLOAD_TAB then
				if event.type == "InputEventType_FirstPress" then
					openDownloader()
				end
				return false
			end
			local tab = shownTabs[k] - 1
			if event.type == "InputEventType_FirstPress" then
				switchTab(tab)
			elseif event.type == "InputEventType_Release" and getTabIndex() == tab then
				switchTab(0)
			end
		end
	end
	return false
end

local function input(event)
	if ecfn then
		return ecfnInput(event)
	end
	if event.type ~= "InputEventType_Release" and active then
		if numericinputactive == false then
			if
				not (INPUTFILTER:IsBeingPressed("left ctrl") or INPUTFILTER:IsBeingPressed("right ctrl") or
					(SCREENMAN:GetTopScreen():GetName() ~= "ScreenSelectMusic" and
					 SCREENMAN:GetTopScreen():GetName() ~= "ScreenNetSelectMusic"))
			 then
				if event.DeviceInput.button == "DeviceButton_0" and ecfn then
					-- nothing on 0 here
				elseif event.DeviceInput.button == "DeviceButton_0" then
					local tind = getTabIndex()
					-- if on the search tab dont let them press 0 if currently holding shift...
					-- prevents attempting to enter ')' causing page change
					-- (HACK) (HACK) (HACK) (HACK) (HACK) (HACK) (HACK) (HACK) (HACK) (HACK)
					if tind == 3 and (INPUTFILTER:IsBeingPressed("left shift") or INPUTFILTER:IsBeingPressed("right shift")) then
						return false
					end

					if not IgnoreTabInputs() then
						setTabIndex(9)
						MESSAGEMAN:Broadcast("TabChanged", {from = tind, to = 9})
					end
				else
					for k, i in ipairs(shownTabs) do
						local numpad = event.DeviceInput.button == "DeviceButton_KP "..event.char	-- explicitly ignore numpad inputs for tab swapping (doesn't care about numlock) -mina
						if not numpad and event.char and tonumber(event.char) and tonumber(event.char) == (ecfn and k or i) and not IgnoreTabInputs() then
							local tind = getTabIndex()
							setTabIndex(i - 1)
							MESSAGEMAN:Broadcast("TabChanged", {from = tind, to = i-1})
						end
					end
				end
			end
		end
	end
	return false
end
local t =
	Def.ActorFrame {
	BeginCommand = function(self)
		-- the Etterna chat overlay that defines MPinput is replaced by the BMS chat
		if MPinput then
			SCREENMAN:GetTopScreen():AddInputCallback(MPinput)
		end
		SCREENMAN:GetTopScreen():AddInputCallback(input)
		resetTabIndex()
	end,
	NumericInputActiveMessageCommand = function(self)
		numericinputactive = true
	end,
	NumericInputEndedMessageCommand = function(self)
		numericinputactive = false
	end,
	ReloadedScriptsMessageCommand = function(self)
		MESSAGEMAN:Broadcast("TabChanged", {from = 1, to = 1})
	end,
}

local frameWidth = capWideScale(get43size(450), 450) / (#tabNames - 5)
if ecfn then
	frameWidth = (SCREEN_WIDTH - 4) / #shownTabs
end
local frameX = frameWidth / 2 + 2
local frameY = SCREEN_HEIGHT - 70
-- r4: on the 7k song select the strip is the screen's bottom edge, the
-- profile moved under the wheel
if ecfn then
	frameY = SCREEN_HEIGHT - 18
end

local function tabs(index, pos)
	local t = Def.ActorFrame {
		Name = "Tab" .. index,
		InitCommand = function(self)
			self:xy(frameX + ((pos - 1) * frameWidth), frameY)
		end,
		BeginCommand = function(self)
			self:queuecommand("Set")
		end,
		SetCommand = function(self)
			self:finishtweening()
			self:smooth(0.1)
			--show tab if it's the currently selected one
			if getTabIndex() == index - 1 then
				self:diffusealpha(1):y(frameY - 1)
				if ecfn then
					self:GetChild("TabBG"):diffusecolor(color("#3f9fff")):diffusealpha(0.45)
				else
					self:GetChild("TabBG"):diffusecolor(Brightness(getMainColor("positive"),0.3)):diffusealpha(0.5)
				end
			else -- otherwise "Hide" them
				self:diffusealpha(0.7):y(frameY)
				if ecfn then
					self:GetChild("TabBG"):diffusecolor(color("#000000")):diffusealpha(0)
				else
					self:GetChild("TabBG"):diffusecolor(getMainColor("frames")):diffusealpha(0.7)
				end
			end
		end,
		TabChangedMessageCommand = function(self)
			self:queuecommand("Set")
		end
	}

	-- 7k: a gray ECFN key mode cell under each tab, the selected one lit blue
	if ecfn then
		t[#t + 1] = Def.Sprite {
			Texture = ecfnDir .. "cell_gray.png",
			InitCommand = function(self)
				self:y(2):valign(0):zoomto(frameWidth - 2, 20)
			end,
		}
	end
	t[#t + 1] = UIElements.QuadButton(1, 1) .. {
		Name = "TabBG",
		InitCommand = function(self)
			self:y(2):valign(0):zoomto(frameWidth, 20):diffusecolor(getMainColor("frames")):diffusealpha(0.7)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				local to = index - 1
				if ecfn and getTabIndex() == to then
					to = 0
				end
				switchTab(to)
			end
		end
	}

	t[#t + 1] = LoadFont("Common Normal") .. {
		Name = "TabText",
		InitCommand = function(self)
			self:y(4):valign(0):zoom(0.4):diffuse(getMainColor("positive")):maxwidth(frameWidth * 2)
		end,
		BeginCommand = function(self)
			self:queuecommand("Set")
		end,
		SetCommand = function(self)
			local name = THEME:GetString("TabNames", tabNames[index])
			if ecfn then
				name = string.upper(ecfnKeys[pos]) .. "   " .. string.upper(name)
			end
			self:settext(name)
			if isTabEnabled(index) then
				if index == 6 and FILTERMAN:AnyActiveFilter() then
					self:diffuse(color("#cc2929"))
				elseif ecfn then
					self:diffuse(color("#ffffff"))
				else
					self:diffuse(getMainColor("positive"))
				end
			else
				self:diffuse(color("#666666"))
			end
		end
	}
	return t
end

--Make tabs
-- 7k: the windows' names in a row like the res extensa site's tabs (held
-- 1-7 or clicked). The open one is black on a lime slab that comes up from the
-- screen's edge and slides along when another one is opened.
-- Poster: only under the left panels, the wheel runs down beside them
local STRIP_TOP, STRIP_MIDDLE, STRIP_BOTTOM = 1013, 1047, 1080
local function ecfnStrip()
	local W = ECFNWindow
	local font = rxFont.heavy
	local function edge()
		return W.edge()
	end
	local function isOpen(index)
		return index ~= DOWNLOAD_TAB and getTabIndex() == index - 1
	end
	-- the window's title on the bar (ECFNWindow.stage), nil for other tabs
	local function windowName(tab)
		for _, i in ipairs(shownTabs) do
			if i ~= DOWNLOAD_TAB and i - 1 == tab then
				return string.upper(tabLabel(i))
			end
		end
	end

	local strip = Def.ActorFrame {
		Name = "TabStrip",
		InitCommand = function(self)
			self:xy(ecfnOX(), ecfnOY()):zoom(ecfnScale())
		end,
		-- side by side over the whole strip, the room between them the same
		BeginCommand = function(self)
			local cells, words = {}, 0
			for pos, index in ipairs(shownTabs) do
				local cell = self:GetChild("Tab" .. index)
				local shown = index ~= DOWNLOAD_TAB or not inMultiplayer()
				cell:visible(shown)
				if shown then
					cell.w = 20 + cell:GetChild("Label"):GetWidth() * rxZoom(font, 22)
					words = words + cell.w
					cells[#cells + 1] = cell
				end
			end
			local room = (W.END - edge() - words) / #cells
			local x = edge()
			for _, cell in ipairs(cells) do
				cell.w = cell.w + room
				cell:x(x):playcommand("Place", {w = cell.w, pad = room / 2})
				x = x + cell.w
			end
			self:playcommand("Set")
		end,
		TabChangedMessageCommand = function(self)
			self:playcommand("Set")
		end,
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(edge(), STRIP_TOP):zoomto(W.END - edge(), STRIP_BOTTOM - STRIP_TOP):diffuse(rxColor("bg"))
			end,
		},
		Def.Quad {
			Name = "Slab",
			InitCommand = function(self)
				self:halign(0):valign(1):y(STRIP_BOTTOM):zoomto(100, 0):diffuse(rxColor("lime"))
			end,
			SetCommand = function(self)
				local cell
				for _, index in ipairs(shownTabs) do
					if isOpen(index) then
						cell = self:GetParent():GetChild("Tab" .. index)
					end
				end
				self:stoptweening()
				if not cell then
					self:accelerate(0.14):zoomto(self.w or 100, 0)
				elseif self.up then
					self:decelerate(0.16):x(cell:GetX()):zoomto(cell.w, STRIP_BOTTOM - STRIP_TOP)
				else
					self:x(cell:GetX()):zoomto(cell.w, 0):decelerate(0.16):zoomto(cell.w, STRIP_BOTTOM - STRIP_TOP)
				end
				self.up = cell ~= nil
				self.w = cell and cell.w or self.w
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(edge(), STRIP_TOP):zoomto(W.END - edge(), 2):diffuse(rxColor("white"))
			end,
		},
	}
	for pos, index in ipairs(shownTabs) do
		strip[#strip + 1] = Def.ActorFrame {
			Name = "Tab" .. index,
			LoadFont(font) .. {
				Name = "Key",
				InitCommand = function(self)
					self:halign(0):y(STRIP_MIDDLE - 3):zoom(rxZoom(font, 15)):settext(ecfnKeys[pos])
				end,
				PlaceCommand = function(self, params)
					self:x(params.pad)
				end,
				SetCommand = function(self)
					self:diffuse(isOpen(index) and color("#0a0a0a") or rxColor("dim"))
				end,
			},
			LoadFont(font) .. {
				Name = "Label",
				InitCommand = function(self)
					self:halign(0):y(STRIP_MIDDLE):zoom(rxZoom(font, 22)):settext(string.upper(tabLabel(index)))
				end,
				PlaceCommand = function(self, params)
					self:x(params.pad + 16)
				end,
				SetCommand = function(self)
					self:diffuse(isOpen(index) and color("#0a0a0a") or rxColor("muted"))
				end,
			},
			-- clicking keeps the window open until it is clicked again
			UIElements.QuadButton(1, 1) .. {
				InitCommand = function(self)
					self:halign(0):valign(0):y(STRIP_TOP):diffusealpha(0)
				end,
				PlaceCommand = function(self, params)
					self:zoomto(params.w, STRIP_BOTTOM - STRIP_TOP)
				end,
				MouseOverCommand = function(self)
					if not isOpen(index) then
						self:GetParent():GetChild("Label"):diffuse(rxColor("white"))
					end
				end,
				MouseOutCommand = function(self)
					self:GetParent():playcommand("Set")
				end,
				MouseDownCommand = function(self, params)
					if params.event == "DeviceButton_left mouse button" then
						if index == DOWNLOAD_TAB then
							openDownloader()
						else
							switchTab(isOpen(index) and 0 or index - 1)
						end
					end
				end,
			},
		}
	end
	-- the ground and the title bar of the windows, under the windows
	return W.stage(windowName), strip
end

if ecfn then
	local stage, strip = ecfnStrip()
	t[#t + 1] = stage
	t[#t + 1] = strip
else
	for pos, i in ipairs(shownTabs) do
		t[#t + 1] = tabs(i, pos)
	end
end

return t
