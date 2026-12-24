-- Pack downloader: title and cancel buttons on top, the name search under
-- them, and the pack list (packlistDisplay.lua, with its source tabs) filling
-- the rest. EtternaOnline's tag filter panel is gone: the list is mostly our
-- own convert packs and osu! now, which have no tags.

local translated_info = {
	CancelCurrent = THEME:GetString("ScreenPackDownloader", "CancelCurrentDownload"),
	CancelAll = THEME:GetString("ScreenPackDownloader", "CancelAllDownloads"),
	SearchName = THEME:GetString("ScreenPackDownloader", "SearchingName"),
}

local margin = 10
local titley = 24
local searchy = 60
local searchh = 24
local buttonw = 120
local buttonh = 22
local fontScale = 0.5

-- r7 Poster: lime accents, ink top bar, white rule (the text is Inter
-- ExtraBold through the song select font swap, Scripts/BMSRules.lua)
local accent = hideMSD() and rxColor("lime") or getMainColor("positive")
local nameInput = ""
local inputting = false

local function search()
	MESSAGEMAN:Broadcast("InvokePackSearch", { name = nameInput, tags = {}, tagsMatchAny = true })
end

local o = Def.ActorFrame {
	Name = "MainFrame",
	InitCommand = function(self)
		self:GetChild("PacklistDisplay"):xy(PACKLIST_X or margin, PACKLIST_Y or 104)
	end,
	WheelUpSlowMessageCommand = function(self)
		self:queuecommand("PrevPage")
	end,
	WheelDownSlowMessageCommand = function(self)
		self:queuecommand("NextPage")
	end,
	MouseRightClickMessageCommand = function(self)
		-- right click on a tab refreshes it; anywhere else leaves the screen
		local list = self:GetChild("PacklistDisplay")
		for i = 1, 3 do
			local tab = list and list:GetChild("Tab" .. i)
			if tab and isOver(tab:GetChild("BG")) then return end
		end
		-- right click on an osu! filter steps it back
		for i = 1, #OsuPackList.Filters do
			local f = list and list:GetChild("Filter" .. i)
			if f and f:GetVisible() and isOver(f) then return end
		end
		SCREENMAN:GetTopScreen():Cancel()
	end,

	-- a dark backdrop for the top bar
	Def.Quad {
		Name = "TopBar",
		InitCommand = function(self)
			self:halign(0):valign(0)
			self:zoomto(SCREEN_WIDTH, searchy + searchh / 2 + 8)
			self:diffuse(color("#0a0a0a")):diffusealpha(0.95)
		end
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):y(searchy + searchh / 2 + 8):zoomto(SCREEN_WIDTH, math.max(1, 2 * SCREEN_HEIGHT / 1080)):diffuse(rxColor("white"))
		end
	},
	LoadFont("Common Large") .. {
		Name = "TitleText",
		InitCommand = function(self)
			self:xy(margin, titley)
			self:halign(0)
			self:zoom(0.45)
			self:settext(THEME:GetString("ScreenTitleMenu", "PackDownloader"))
		end
	},
	LoadFont("Common Normal") .. {
		Name = "DownloadStatus",
		InitCommand = function(self)
			self:xy(margin + 190, titley + 2)
			self:halign(0)
			self:zoom(0.4)
			self:diffuse(color("#AAAAAA"))
			self:maxwidth((SCREEN_WIDTH - margin * 2 - 190 - buttonw * 2 - 10) / 0.4)
		end,
		BeginCommand = function(self)
			-- a text actor has no SetUpdateFunction (only an ActorFrame does):
			-- the frame this text sits in runs the update for it
			local text = self
			self:GetParent():SetUpdateFunction(function()
				local self = text
				local dls = DLMAN:GetDownloadingPacks()
				local queued = #DLMAN:GetQueuedPacks()
				if #dls == 0 and queued == 0 then
					-- first run: nothing to play yet
					if SONGMAN:GetNumSongs() == 0 and SONGMAN:GetNumAdditionalSongs() == 0 then
						self:settext("No songs yet: download a table or a few folders, then press Esc and Start")
					else
						self:settext("")
					end
				elseif #dls > 0 then
					local dl = dls[1]:GetDownload()
					local progress = ""
					if dl then
						-- GetKBDownloaded / GetTotalKB give bytes despite their names
						local done = math.floor(dl:GetKBDownloaded() / 1024)
						local total = math.floor(dl:GetTotalKB() / 1024)
						progress = total > 0
							and string.format("  %d%%  %d / %d KB  %d KB/s", math.floor(done * 100 / total), done, total, dl:GetKBPerSecond())
							or string.format("  %d KB", done)
					end
					self:settextf("Downloading %s%s%s", dls[1]:GetName(), progress, queued > 0 and string.format("  (+%d queued)", queued) or "")
				else
					self:settextf("%d queued", queued)
				end
			end)
			self:GetParent():SetUpdateFunctionInterval(0.25)
		end
	},
}

local function cancelButton(i, label, onClick)
	return UIElements.TextButton(1, 1, "Common Normal") .. {
		Name = "CancelButton" .. i,
		InitCommand = function(self)
			self.txt = self:GetChild("Text")
			self.bg = self:GetChild("BG")
			self:xy(SCREEN_WIDTH - margin - i * buttonw - (i - 1) * 6, titley - buttonh / 2)
			self.bg:halign(0):valign(0)
			self.bg:zoomto(buttonw, buttonh)
			self.bg:diffuse(color("#333333"))
			self.txt:xy(buttonw / 2, buttonh / 2)
			self.txt:zoom(0.4)
			self.txt:maxwidth((buttonw - 8) / 0.4)
			self.txt:settext(label)
			self.bg:diffusealpha(0.7)
		end,
		RolloverUpdateCommand = function(self, params)
			self.bg:diffusealpha(params.update == "in" and 1 or 0.7)
			self.txt:diffuse(params.update == "in" and accent or color("#FFFFFF"))
		end,
		ClickCommand = function(self, params)
			if params.update == "OnMouseDown" and params.event == "DeviceButton_left mouse button" then
				onClick()
			end
		end,
	}
end

o[#o + 1] = cancelButton(1, translated_info["CancelAll"], function()
	local count = 0
	for _, p in ipairs(DLMAN:GetQueuedPacks()) do
		if p:RemoveFromQueue() then count = count + 1 end
	end
	for _, p in ipairs(DLMAN:GetDownloadingPacks()) do
		p:GetDownload():Stop()
		count = count + 1
	end
	if count > 0 then
		ms.ok("Stopped All Downloads: " .. count .. " Downloads")
	end
end)
o[#o + 1] = cancelButton(2, translated_info["CancelCurrent"], function()
	local dl = DLMAN:GetDownloads()[1]
	if dl then dl:Stop() end
end)

-- name search: click the box (or just type), Enter searches
local labelw = 60
local boxx = margin + labelw
local boxw = SCREEN_WIDTH - margin - boxx
o[#o + 1] = Def.ActorFrame {
	Name = "TextEntryFrame",
	InitCommand = function(self)
		self:xy(0, searchy)
	end,
	BeginCommand = function(self)
		SCREENMAN:GetTopScreen():AddInputCallback(function(event)
			if event.type == "InputEventType_Release" then return end
			local btn = event.DeviceInput.button
			local ctrl = INPUTFILTER:IsControlPressed()
			if btn == "DeviceButton_enter" or event.button == "Start" then
				search()
				return
			end
			local char = inputToCharacter(event)
			if btn == "DeviceButton_v" and ctrl then
				char = Arch.getClipboard()
			end
			if btn == "DeviceButton_backspace" then
				nameInput = nameInput:sub(1, -2)
			elseif btn == "DeviceButton_escape" then
				SCREENMAN:GetTopScreen():Cancel()
				return
			elseif btn == "DeviceButton_delete" then
				nameInput = ""
			elseif char then
				nameInput = nameInput .. char
			else
				return
			end
			inputting = true
			self:playcommand("Set")
		end)
		self:playcommand("Set")
	end,
	LoadFont("Common Normal") .. {
		Name = "SearchLabel",
		InitCommand = function(self)
			self:xy(margin, 0)
			self:halign(0)
			self:zoom(fontScale)
			self:settextf("%s:", translated_info["SearchName"])
		end,
	},
	UIElements.QuadButton(1, 1) .. {
		Name = "SearchBox",
		InitCommand = function(self)
			self:x(boxx)
			self:zoomto(boxw, searchh):halign(0)
			self:diffuse(color("#FFFFFF")):diffusealpha(0.08)
		end,
		SetCommand = function(self)
			self:diffusealpha((inputting or isOver(self)) and 0.16 or 0.08)
		end,
		MouseOverCommand = function(self) self:diffusealpha(0.16) end,
		MouseOutCommand = function(self) self:playcommand("Set") end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				inputting = true
				self:GetParent():playcommand("Set")
			end
		end,
	},
	-- underline in the theme's colour
	Def.Quad {
		Name = "SearchLine",
		InitCommand = function(self)
			self:xy(boxx, searchh / 2)
			self:halign(0):valign(1)
			self:zoomto(boxw, 1)
			self:diffuse(accent)
		end,
	},
	LoadFont("Common Normal") .. {
		Name = "UserInputText",
		InitCommand = function(self)
			self:x(boxx + 8):halign(0)
			self:zoom(fontScale)
			self:maxwidth((boxw - 16) / fontScale)
		end,
		SetCommand = function(self)
			if nameInput == "" then
				self:settext("type to search, Enter to apply")
				self:diffuse(color("#777777"))
			else
				self:settext(nameInput)
				self:diffuse(color("#FFFFFF"))
			end
		end,
	},
}

o[#o + 1] = LoadActor("packlistDisplay")

return o
