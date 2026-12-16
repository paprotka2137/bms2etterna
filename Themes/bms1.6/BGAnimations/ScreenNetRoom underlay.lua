local t = Def.ActorFrame {}

-- 7k: the near black page of the mono song select, no Til Death frame
if hideMSD() then
	local dir = THEME:GetCurrentThemeDirectory()
	if dir:sub(1, 1) ~= "/" then
		dir = "/" .. dir
	end
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT):diffuse(rxColor("bg"))
		end,
		BeginCommand = function(self)
			-- the Etterna chat overlay that defines MPinput is replaced by the BMS chat
			if MPinput then
				SCREENMAN:GetTopScreen():AddInputCallback(MPinput)
			end
		end,
	}
	-- bms1.6: the olive desktop the windows sit on, like song select
	t[#t + 1] = vgGround()
	return t
end

--bg
t[#t + 1] = LoadActor(THEME:GetPathG("", "_OptionsScreen")) ..  {
	OnCommand = function(self)
		self:FullScreen():zoom(1):diffusealpha(1)
	end
}

--black dim behind songwheel text
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:xy(SCREEN_WIDTH, 0):halign(1):valign(0):zoomto(capWideScale(get43size(350), 350), SCREEN_HEIGHT)
		self:diffuse(0.1,0.1,0.1,0.4)
	end,
	BeginCommand= function(self)
		-- the Etterna chat overlay that defines MPinput is replaced by the BMS chat
		if MPinput then
			SCREENMAN:GetTopScreen():AddInputCallback(MPinput)
		end
	end
}
--vertical bar left of songwheel
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:xy(SCREEN_WIDTH - capWideScale(get43size(350), 350), 0):halign(0):valign(0):zoomto(4, SCREEN_HEIGHT)
		self:diffuse(getMainColor("highlight")):diffusealpha(0.5)
	end
}

return t
