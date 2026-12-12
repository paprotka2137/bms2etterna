-- Res Extensa receptor: a hollow 1-unit frame on the judgment line.
-- Pressing the key fills it and throws a short key beam toward the notes.
-- Everything is quads, so it stays sharp at any resolution.
local W, H = 64, 22
-- DP scratch lanes are wider (metrics.ini ScratchWidth)
if Var "Button" == "scratch" then
	local ok, w = pcall(function()
		return NOTESKIN:GetMetricF("NoteDisplay", "ScratchWidth")
	end)
	if ok and type(w) == "number" and w > 0 then
		W = w
	end
end
local BEAM = 150

local function reverse()
	local ok, rev = pcall(function()
		local ps = GAMESTATE:GetPlayerState()
		return ps:GetPlayerOptions("ModsLevel_Preferred"):UsingReverse()
			or ps:GetCurrentPlayerOptions():UsingReverse()
	end)
	return ok and rev == true
end

local function frame(c)
	return Def.ActorFrame {
		Def.Quad { InitCommand = function(self) self:zoomto(W, 1):y(-H / 2 + 0.5):diffuse(c) end },
		Def.Quad { InitCommand = function(self) self:zoomto(W, 1):y(H / 2 - 0.5):diffuse(c) end },
		Def.Quad { InitCommand = function(self) self:zoomto(1, H):x(-W / 2 + 0.5):diffuse(c) end },
		Def.Quad { InitCommand = function(self) self:zoomto(1, H):x(W / 2 - 0.5):diffuse(c) end }
	}
end

return Def.ActorFrame {
	-- key beam
	Def.Quad {
		InitCommand = function(self)
			local rev = reverse()
			self:zoomto(W, BEAM):blend("BlendMode_Add"):diffuse(color("#ffffff"))
			if rev then
				self:valign(1):y(-H / 2):diffusetopedge(color("#ffffff00"))
			else
				self:valign(0):y(H / 2):diffusebottomedge(color("#ffffff00"))
			end
			self:diffusealpha(0)
		end,
		PressCommand = function(self)
			self:finishtweening():diffusealpha(0.10)
		end,
		LiftCommand = function(self)
			self:finishtweening():linear(0.08):diffusealpha(0)
		end
	},
	-- fill while held
	Def.Quad {
		InitCommand = function(self)
			self:zoomto(W - 2, H - 2):diffuse(color("#1a1a1a")):diffusealpha(0.85)
		end,
		PressCommand = function(self)
			self:finishtweening():diffuse(color("#5a5a5a")):diffusealpha(0.9)
		end,
		LiftCommand = function(self)
			self:finishtweening():linear(0.08):diffuse(color("#1a1a1a")):diffusealpha(0.85)
		end
	},
	frame(color("#5a5a5a")),
	-- white frame on press
	frame(color("#ededed")) .. {
		InitCommand = function(self) self:diffusealpha(0) end,
		PressCommand = function(self) self:finishtweening():diffusealpha(1) end,
		LiftCommand = function(self) self:finishtweening():linear(0.08):diffusealpha(0) end
	}
}
