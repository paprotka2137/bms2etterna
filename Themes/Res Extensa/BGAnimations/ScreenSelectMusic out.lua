-- 7k: a picked song goes into the decide screen as one animation
-- (_rxsongstart.lua); a saved score's result just comes up. (RXFlow, here and
-- in the other files: missing until the game is restarted with Scripts/RXFlow.lua,
-- without RXFlow.run while an older one is loaded)
if hideMSD() and RXFlow and RXFlow.run then
	return Def.ActorFrame {
		StartTransitioningCommand = function(self)
			local top = SCREENMAN:GetTopScreen()
			local to = top and top:GetNextScreenName() or ""
			if not GAMESTATE:GetCurrentSong() or not GAMESTATE:GetCurrentSteps() or not to:find("StageInformation", 1, true) then
				return
			end
			-- the scene is made now, for the song that was picked
			if self:GetChild("RXSongStart") then
				self:RemoveChild("RXSongStart")
			end
			local scene = self:AddChildFromPath(THEME:GetPathB("", "_rxsongselect"))
			if scene then
				scene:playcommand("Start")
				self:GetChild("Wait"):sleep(RXFlow.SELECT / RXFlow.SPEED)
			end
		end,
		Def.Actor {Name = "Wait"},
	}
end

local t = Def.ActorFrame {}

local translated_info = {
	PressStart = THEME:GetString("ScreenSelectMusic","PressStartForOptions"),
	EnteringOptions = THEME:GetString("ScreenSelectMusic","EnteringOptions"),
}

--black fade
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT)
	end,
	OnCommand = function(self)
		-- 7k goes straight into the ECFN decide screen, no fade
		if hideMSD() then
			self:diffuse(color("0,0,0,0"))
			return
		end
		self:diffuse(color("0,0,0,0")):sleep(0.1):linear(0.1):diffusealpha(1)
	end
}

-- skip showing the prompt
if not themeConfig:get_data().global.ShowPlayerOptionsHint then return t end


--enter options prompt
t[#t + 1] = Def.ActorFrame {
	InitCommand = function(self)
		self:diffusealpha(0):Center()
	end,
	ShowPressStartForOptionsCommand=function(self)
		self:zoom(0.9):smooth(0.2):diffusealpha(1):zoom(1)
	end,
	ShowEnteringOptionsCommand=function(self)
		--go read the comment below
	end,
	HidePressStartForOptionsCommand=function(self)
		self:decelerate(0.15):diffusealpha(0)
	end,
	Def.Quad {
		InitCommand = function(self)
			self:zoomto(SCREEN_WIDTH,80)
			-- 7k panels have see-through "tabs", the transition keeps a solid navy
			local c = hideMSD() and color("#0b1626ff") or getMainColor("tabs")
			self:diffusetopedge(Brightness(c, 0.45))
			self:diffusebottomedge(Brightness(c, 0.15))
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:zoomto(SCREEN_WIDTH-10,70)
			self:diffusetopedge(Saturation(getMainColor("highlight"), 0.5))
			self:diffusebottomedge(Saturation(getMainColor("positive"), 0.6))
		end,
	},
}
t[#t + 1] = LoadFont("Common Large") ..  {
	InitCommand=function(self)
		self:Center():diffusebottomedge(0.7,0.7,0.7,1):shadowlength(1.5):align(0.5,0.5)
	end,
	ShowPressStartForOptionsCommand=function(self)
		self:settext(translated_info["PressStart"]):diffusealpha(0):zoom(0.15)
		self:decelerate(0.2):zoom(0.55):diffusealpha(1)
	end,
	ShowEnteringOptionsCommand=function(self)
		self:finishtweening():settext(translated_info["EnteringOptions"])
		--for some reason, any tweens triggered by this command will get frozen after the first frame
		--unless you enter twice fast, that is
		--why? :shrug: Figure that out before putting a tween back in here -ulti_fd

		--self:zoom(0.65):accelerate(0.2):zoom(0.55)
	end,
	HidePressStartForOptionsCommand=function(self)
		-- do we even need this? AllowOptionsMenu() always returns true
		-- we may as well hard code it in the c++ if we're gonna do that tbh
		self:decelerate(0.15):diffusealpha(0)
	end
}


return t
