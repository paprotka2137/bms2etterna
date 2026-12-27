local searchstring = ""
local frameX = 10
local frameY = 300
local active = false
local whee
local lastsearchstring = ""
local instantSearch = themeConfig:get_data().global.InstantSearch
local IgnoreTabInput = themeConfig:get_data().global.IgnoreTabInput

-- the search as you type runs a moment after the last key: it goes through
-- every song, and doing that for each letter froze the screen while typing
local SEARCH_DELAY = 0.2
local searchTimer -- the actor that waits
local searchWaiting = false
local function searchNow()
	searchWaiting = false
	searchTimer:stoptweening()
	whee:SongSearch(searchstring)
end
local function searchSoon()
	searchWaiting = true
	searchTimer:stoptweening():sleep(SEARCH_DELAY):queuecommand("RunSearch")
end

local function searchInput(event)
	if event.type ~= "InputEventType_Release" and active == true then
		-- 7k: a right click leaves the search box and keeps the results, like Start
		if hideMSD() and event.type == "InputEventType_FirstPress" and event.DeviceInput.button == "DeviceButton_right mouse button" then
			local tind = getTabIndex()
			resetTabIndex(0)
			if not instantSearch or searchWaiting then
				searchNow()
			end
			MESSAGEMAN:Broadcast("EndingSearch")
			MESSAGEMAN:Broadcast("TabChanged", {from = tind, to = 0})
			return false
		end
		if event.button == "Back" then
			local tind = getTabIndex()
			searchstring = ""
			searchNow()
			resetTabIndex(0)
			MESSAGEMAN:Broadcast("TabChanged", {from = tind, to = 0})
			MESSAGEMAN:Broadcast("EndingSearch")
		elseif event.button == "Start" then
			local tind = getTabIndex()
			resetTabIndex(0)
			if not instantSearch or searchWaiting then
				searchNow()
			end
			MESSAGEMAN:Broadcast("EndingSearch")
			MESSAGEMAN:Broadcast("TabChanged", {from = tind, to = 0})
		elseif event.DeviceInput.button == "DeviceButton_space" then -- add space to the string
			searchstring = searchstring .. " "
		elseif event.DeviceInput.button == "DeviceButton_backspace" then
			-- remove the last character, a whole one when it is UTF-8 (ö, ä)
			searchstring = searchstring:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
		elseif event.DeviceInput.button == "DeviceButton_delete" then
			searchstring = ""
		else
			local CtrlPressed = INPUTFILTER:IsControlPressed()
			if event.DeviceInput.button == "DeviceButton_v" and CtrlPressed then
				searchstring = searchstring .. Arch.getClipboard()
			elseif
			--if not nil and (not a number or (ctrl pressed and not online))
				event.char and (event.char:match('[%%%+%-%!%@%#%$%^%&%*%(%)%=%_%.%,%:%;%\'%"%>%<%?%/%~%|%w%[%]%{%}%`%\\]') or
					event.char:match("^[\194-\244][\128-\191]+$")) and
					(not tonumber(event.char) or CtrlPressed or IgnoreTabInput > 1)
			 then
				searchstring = searchstring .. event.char
			end
		end
		if lastsearchstring ~= searchstring then
			MESSAGEMAN:Broadcast("UpdateString", {searchstring = searchstring})
			-- (Back has already searched)
			if instantSearch and event.button ~= "Back" then
				searchSoon()
			end
			lastsearchstring = searchstring
		end
	end
end

local translated_info = {
	Active = THEME:GetString("TabSearch", "Active"),
	Complete = THEME:GetString("TabSearch", "Complete"),
	ExplainStart = THEME:GetString("TabSearch", "ExplainStart"),
	ExplainBack = THEME:GetString("TabSearch", "ExplainBack"),
	ExplainDel = THEME:GetString("TabSearch", "ExplainDelete"),
	ExplainLimit = THEME:GetString("TabSearch", "ExplainLimitation"),
	ExplainNumInput = THEME:GetString("TabSearch", "ExplainNumInput"),
	ExplainSuperSearch = THEME:GetString("TabSearch","ExplainSuperSearch"),
}

local t = Def.ActorFrame {
	BeginCommand = function(self)
		self:visible(false)
		self:queuecommand("Set")
		whee = SCREENMAN:GetTopScreen():GetMusicWheel()
		SCREENMAN:GetTopScreen():AddInputCallback(searchInput)
	end,
	OffCommand = function(self)
		self:bouncebegin(0.2):xy(-500, 0):diffusealpha(0)
		self:sleep(0.04):queuecommand("Invis")
	end,
	InvisCommand= function(self)
		self:visible(false)
	end,
	OnCommand = function(self)
		-- 7k types into the ECFN search box at the top (overlay/ecfnsearch.lua),
		-- this panel only does the work there
		self:bouncebegin(0.2):xy(0, 0):diffusealpha(hideMSD() and 0 or 1)
	end,
	SetCommand = function(self)
		self:finishtweening()
		if getTabIndex() == 3 then
			MESSAGEMAN:Broadcast("BeginningSearch")
			self:visible(true)
			self:queuecommand("On")
			active = true
			whee:Move(0)
			SCREENMAN:set_input_redirected(PLAYER_1, true)
			MESSAGEMAN:Broadcast("RefreshSearchResults")
		else
			self:queuecommand("Off")
			active = false
			SCREENMAN:set_input_redirected(PLAYER_1, false)
		end
	end,
	TabChangedMessageCommand = function(self)
		self:queuecommand("Set")
	end,
	Def.Actor {
		InitCommand = function(self)
			searchTimer = self
		end,
		RunSearchCommand = function(self)
			if searchWaiting then
				searchNow()
			end
		end,
	},
	LoadFont("Common Large") .. {
		InitCommand = function(self)
			self:xy(frameX + 250 - capWideScale(get43size(95), 10), frameY - 93):zoom(0.7):halign(0.5):maxwidth(470)
		end,
		SetCommand = function(self)
			if active then
				self:settextf("%s:", translated_info["Active"])
				self:diffuse(getGradeColor("Grade_Tier10"))
			elseif not active and searchstring ~= "" then
				self:settext(translated_info["Complete"])
				self:diffuse(getGradeColor("Grade_Tier04"))
			else
				self:settext("")
			end
		end,
		UpdateStringMessageCommand = function(self)
			self:queuecommand("Set")
		end,
		SetSearchStringMessageCommand = function(self, params)
			if params.searchstring then
				searchstring = params.searchstring
				lastsearchstring = searchstring --i dont like this
				MESSAGEMAN:Broadcast("UpdateString", {searchstring = searchstring})
			end
		end
	},
	Def.Quad {
		InitCommand = function(self)
			self:xy(frameX - capWideScale(3.5,-3.5), frameY - 46):zoomto(capWideScale(362.5,472), 44):align(0,0.5):diffuse(getMainColor("tabs"))
		end,
	},
	LoadFont("Common Large") .. {
		InitCommand = function(self)
			self:xy(frameX + 250 - capWideScale(get43size(95), 10), frameY - 50):zoom(0.7)
			self:halign(0.5):maxwidth(capWideScale(500,650))
		end,
		SetCommand = function(self)
			self:settext(searchstring)
		end,
		UpdateStringMessageCommand = function(self)
			self:queuecommand("Set")
		end
	},
	LoadFont("Common Large") .. {
		InitCommand = function(self)
			self:xy(frameX + 20, frameY - 200):zoom(0.4):halign(0)
			self:settext(translated_info["ExplainStart"])
		end
	},
	LoadFont("Common Large") .. {
		InitCommand = function(self)
			self:xy(frameX + 20, frameY - 175):zoom(0.4):halign(0)
			self:settext(translated_info["ExplainBack"])
		end
	},
	LoadFont("Common Large") .. {
		InitCommand = function(self)
			self:xy(frameX + 20, frameY - 150):zoom(0.4):halign(0)
			self:settext(translated_info["ExplainDel"])
		end
	},
	LoadFont("Common Normal") .. {
		InitCommand = function(self)
			self:xy(frameX + 20, frameY):zoom(0.5):halign(0)
			local framexoffset = 20 - capWideScale(3.5,-3.5)
			self:maxwidth((capWideScale(362.5,472) - framexoffset) / 0.5)
			self:settext(translated_info["ExplainLimit"])
		end
	},
	LoadFont("Common Normal") .. {
		InitCommand = function(self)
			self:xy(frameX + 20, frameY + 15):zoom(0.5):align(0,0)
			local framexoffset = 20 - capWideScale(3.5,-3.5)
			self:maxwidth((capWideScale(362.5,472) - framexoffset) / 0.5)
			self:settext(translated_info["ExplainNumInput"])
		end
	},
	LoadFont("Common Normal") .. {
		InitCommand = function(self)
			self:xy(frameX + 20, frameY + 50):zoom(0.5):align(0,0)
			local framexoffset = 20 - capWideScale(3.5,-3.5)
			self:maxwidth((capWideScale(362.5,472) - framexoffset) / 0.5)
			self:settext(translated_info["ExplainSuperSearch"])
		end
	}
}

return t
