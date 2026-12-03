-- No tap hit bursts (the osu! skin's lighting is empty).
-- LN held: the Res Extensa hold bomb, a square frame that keeps bursting on the
-- hint line for as long as the LN is held. Drawn with quads, no textures.
local W, H = 72, 44          -- frame around a 64 x 32 note
local PERIOD = 0.16
local NOTE_HEIGHT = 32       -- notes are timed on their front edge (see Noteskin.lua)

local function reverse()
	local ok, rev = pcall(function()
		local ps = GAMESTATE:GetPlayerState()
		return ps:GetPlayerOptions("ModsLevel_Preferred"):UsingReverse()
			or ps:GetCurrentPlayerOptions():UsingReverse()
	end)
	return ok and rev == true
end

local function frame()
	local function q(w, h, x, y, a)
		return Def.Quad {
			InitCommand = function(self)
				self:zoomto(w, h):xy(x, y):blend("BlendMode_Add"):diffuse(color("1,1,1," .. a))
			end
		}
	end
	return Def.ActorFrame {
		q(W - 8, H - 8, 0, 0, 0.12),
		q(W, 2, 0, -H / 2 + 1, 1),
		q(W, 2, 0, H / 2 - 1, 1),
		q(2, H, -W / 2 + 1, 0, 1),
		q(2, H, W / 2 - 1, 0, 1)
	}
end

local function burst(delay)
	return frame() .. {
		InitCommand = function(self)
			self:diffusealpha(0)
			self:sleep(delay):queuecommand("Loop")
		end,
		LoopCommand = function(self)
			self:diffusealpha(0.9):zoom(1)
				:decelerate(PERIOD * 2):zoomx(1.1):zoomy(1.4):diffusealpha(0)
				:queuecommand("Loop")
		end
	}
end

-- the engine sends HoldingOn/Off (and RollOn/Off) to the explosion actor
local function show(self) self:visible(true) end
local function hide(self) self:visible(false) end

return Def.ActorFrame {
	InitCommand = function(self)
		-- sit on the note as it is hit (front-edge timing)
		self:y(reverse() and -NOTE_HEIGHT / 2 or NOTE_HEIGHT / 2):visible(false)
	end,
	HoldingOnCommand = show,
	HoldingOffCommand = hide,
	RollOnCommand = show,
	RollOffCommand = hide,
	burst(0),
	burst(PERIOD)
}
