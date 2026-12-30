local showVisualizer = themeConfig:get_data().global.ShowVisualizer

local function input(event)
	-- mouse click events left here to let anything in selectmusic react to them
	if event.DeviceInput.button == "DeviceButton_left mouse button" then 
		if event.type == "InputEventType_Release" then
			MESSAGEMAN:Broadcast("MouseLeftClick")
			MESSAGEMAN:Broadcast("MouseUp", {event = event})
		elseif event.type == "InputEventType_FirstPress" then
			MESSAGEMAN:Broadcast("MouseDown", {event = event})
		end
	elseif event.DeviceInput.button == "DeviceButton_right mouse button" then
		if event.type == "InputEventType_Release" then
			MESSAGEMAN:Broadcast("MouseRightClick")
			MESSAGEMAN:Broadcast("MouseUp", {event = event})
		elseif event.type == "InputEventType_FirstPress" then
			MESSAGEMAN:Broadcast("MouseDown", {event = event})
		end
	end
	return false
end

local hoverAlpha = 0.6

local t = Def.ActorFrame {
	BeginCommand = function(self)
		local s = SCREENMAN:GetTopScreen()
		s:AddInputCallback(input)
		setenv("NewOptions","Main")
	end
}

t[#t + 1] = Def.Actor {
	CodeMessageCommand = function(self, params)
		if params.Name == "AvatarShow" and getTabIndex() == 0 and not SCREENMAN:get_input_redirected(PLAYER_1) then
			SCREENMAN:SetNewScreen("ScreenAssetSettings")
		end
	end,
	OnCommand = function(self)
		inScreenSelectMusic = true
	end,
	EndCommand = function(self)
		inScreenSelectMusic = nil
	end,
}

-- 7k has the ECFN top bar (ecfnsearch.lua) instead of the title, visualizer and sort
local ecfn = hideMSD()
-- r5: the profile is in the top bar (below), the bottom bar is gone
t[#t + 1] = LoadActorWithParams("../_frame", {ecfn = ecfn, header = ecfn})
t[#t + 1] = LoadActorWithParams("../_PlayerInfo", {ecfn = ecfn, header = ecfn})

if showVisualizer and not ecfn then
	local vis = audioVisualizer:new {
		x = 175,
		y = 30,
		maxHeight = 30,
		freqIntervals = audioVisualizer.multiplyIntervals(audioVisualizer.defaultIntervals, 5),
		color = getMainColor("positive"),
		onBarUpdate = function(self)
			--[
			self:diffusetopedge(getMainColor("frames"))
			self:diffusebottomedge(getMainColor("positive"))
			--]]
			--[[
			self:diffuselowerleft()
			self:diffuseupperleft()
			self:diffuselowerright()
			self:diffuseupperright()
			--]]
		end
	}
	t[#t + 1] = vis
end


if ecfn then
	t[#t + 1] = LoadActor("ecfnsearch")
else
	t[#t + 1] = LoadActor("currentsort")
end
t[#t + 1] = UIElements.TextToolTip(1, 1, "Common Large") .. {
	Name="rando",
	InitCommand = function(self)
		self:xy(5, 32):halign(0):valign(1):zoom(0.55):diffuse(getMainColor("positive"))
		self:settextf("%s:", THEME:GetString("ScreenSelectMusic", "Title"))
		if ecfn then
			-- invisible over the ECFN ":SELECT A MUSIC", clicking it still picks a random song
			self:xy(ecfnX(48), 50 * ecfnScale()):settext("res extensa 0.0.0"):zoom(0.5 * ecfnScale()):diffusealpha(0)
		end
		self.randex = 0
		self.randlist = {}
	end,
	MouseOverCommand = function(self)
		if not ecfn then
			self:diffusealpha(hoverAlpha)
		end
	end,
	MouseOutCommand = function(self)
		if not ecfn then
			self:diffusealpha(1)
		end
	end,
	MouseDownCommand = function(self, params)
		local w = SCREENMAN:GetTopScreen():GetMusicWheel()

		local function newrandsong()
			local t = w:GetSongs()
			if #t == 0 then return nil end
			local random_song = t[math.random(#t)]
			return random_song
		end

		if params.event == "DeviceButton_left mouse button" then
			
			if INPUTFILTER:IsShiftPressed() then
				self.randex = self.randex - 1
				if self.randex < 1 then
					self.randex = 1
					table.insert(self.randlist, 1, newrandsong())
				end
				local randsong = self.randlist[self.randex]

				-- if the last random song wasnt filtered out, we can select it
				-- so end early after jumping to it
				if w:SelectSong(randsong) then
					return
				end
				-- otherwise, just pick a new random song
			end

			self.randex = self.randex + 1
			if self.randex > #self.randlist then
				self.randex = #self.randlist + 1
				table.insert(self.randlist, newrandsong())
			end
			local randsong = self.randlist[self.randex]
			w:SelectSong(randsong)
		end
	end
}

-- 7k: ":RANDOM IN FOLDER" next to ":SELECT A MUSIC", picks a random song from
-- the folder that is open (or under the cursor) on the wheel, with the wheel's
-- filters. Shift+click goes back to the previous pick, like the other one.
if ecfn then
	-- a picture in the same font as the skin's header, made for it
	local dir = THEME:GetCurrentThemeDirectory()
	if dir:sub(1, 1) ~= "/" then
		dir = "/" .. dir
	end
	-- r5: a die in the top bar, next to the version (white, lime under the
	-- mouse), the five face
	do
		local s = ecfnScale()
		local DX, DY, D = 300, 18, 36
		local die = Def.ActorFrame {
			Name = "randoFolderLabel",
			InitCommand = function(self)
				self:xy(ecfnX(DX), DY * s)
			end,
			RandoHoverMessageCommand = function(self, params)
				self:GetChild("Face"):diffuse(params.on and rxColor("lime") or rxColor("white"))
			end,
			Def.Quad {
				Name = "Face",
				InitCommand = function(self)
					self:halign(0):valign(0):zoomto(D * s, D * s):diffuse(rxColor("white"))
				end,
			},
		}
		for _, p in ipairs({{0.25, 0.25}, {0.75, 0.25}, {0.5, 0.5}, {0.25, 0.75}, {0.75, 0.75}}) do
			die[#die + 1] = Def.Quad {
				InitCommand = function(self)
					self:xy(p[1] * D * s, p[2] * D * s):zoomto(7 * s, 7 * s):diffuse(color("#0a0a0a"))
				end,
			}
		end
		t[#t + 1] = die
	end

	-- r5: the profile beside the die: a small avatar, the name, the rating
	-- and the number of plays
	do
		local s = ecfnScale()
		local PX = 360
		t[#t + 1] = Def.Sprite {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(ecfnX(PX), 16 * s)
			end,
			BeginCommand = function(self)
				self:Load(getAvatarPath(PLAYER_1)):zoomto(40 * s, 40 * s)
			end,
		}
		t[#t + 1] = LoadFont(rxFont.heavy) .. {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(ecfnX(PX + 52), 27 * s):zoom(rxZoom(rxFont.heavy, 20 * s))
				self:maxwidth(280 * s / rxZoom(rxFont.heavy, 20 * s)):diffuse(rxColor("white"))
			end,
			BeginCommand = function(self)
				local pr = GetPlayerOrMachineProfile(PLAYER_1)
				self:settext(pr and pr:GetDisplayName() or "")
			end,
		}
		t[#t + 1] = LoadFont(rxFont.heavy) .. {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(ecfnX(PX + 52), 49 * s):zoom(rxZoom(rxFont.heavy, 14 * s)):diffuse(rxColor("lime"))
			end,
			BeginCommand = function(self)
				self:sleep(0.1):queuecommand("Set")
			end,
			BMSSiteRatingLoadedMessageCommand = function(self)
				self:queuecommand("Set")
			end,
			PlayerRatingUpdatedMessageCommand = function(self)
				self:queuecommand("Set")
			end,
			SetCommand = function(self)
				local r = "-"
				if BMSSiteRating and BMSSiteRating.text then
					local ok, v = pcall(BMSSiteRating.text)
					if ok and v and v ~= "" then
						r = v
					end
				end
				self:settextf("%s   %d PLAYS", r, SCOREMAN:GetTotalNumberOfScores())
			end,
		}
	end
	t[#t + 1] = UIElements.QuadButton(1, 1) .. {
		Name = "randoFolder",
		InitCommand = function(self)
			local s = ecfnScale()
			self:halign(0):valign(0):xy(ecfnX(296), 14 * s):zoomto(44 * s, 44 * s):diffusealpha(0)
			self.randex = 0
			self.randlist = {}
			self.group = nil
		end,
		MouseOverCommand = function(self)
			MESSAGEMAN:Broadcast("RandoHover", {on = true})
		end,
		MouseOutCommand = function(self)
			MESSAGEMAN:Broadcast("RandoHover", {on = false})
		end,
		MouseDownCommand = function(self, params)
			if params.event ~= "DeviceButton_left mouse button" then
				return
			end
			local w = SCREENMAN:GetTopScreen():GetMusicWheel()
			local group = w:GetSelectedSection()
			local cur = GAMESTATE:GetCurrentSong()
			if (group == nil or group == "") and cur then
				group = cur:GetGroupName()
			end
			if group == nil or group == "" then
				return
			end
			-- a new folder starts a new history
			if group ~= self.group then
				self.group = group
				self.randex = 0
				self.randlist = {}
			end

			local function newrandsong()
				local songs = w:GetSongsInGroup(group)
				if #songs == 0 then
					-- other sorts name their sections differently, fall back to the pack
					songs = {}
					for _, sg in ipairs(w:GetSongs()) do
						if sg:GetGroupName() == group then
							songs[#songs + 1] = sg
						end
					end
				end
				if #songs == 0 then
					return nil
				end
				local pick = songs[math.random(#songs)]
				if #songs > 1 and pick == cur then
					pick = songs[math.random(#songs)]
				end
				return pick
			end

			if INPUTFILTER:IsShiftPressed() and self.randex > 1 then
				self.randex = self.randex - 1
				if w:SelectSong(self.randlist[self.randex]) then
					return
				end
			end

			local song = newrandsong()
			if song == nil then
				return
			end
			self.randex = #self.randlist + 1
			self.randlist[self.randex] = song
			w:SelectSong(song)
		end,
	}
end

-- clear calc debug view (F5), over everything but the cursor
if ecfn then
	t[#t + 1] = LoadActor("calcdebug")
	-- the DP calc's debug view, F5 on a DP chart
	t[#t + 1] = LoadActor(THEME:GetPathB("", "_dpcalcdebug"))
end
-- the game's settings without leaving the screen (Ctrl+O)
t[#t + 1] = LoadActor("settings")
t[#t + 1] = LoadActor("../_cursor")
t[#t + 1] = LoadActor("../_halppls")

updateNowPlaying()

return t
