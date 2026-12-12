-- LN held: the hit-flash frame keeps bursting on the judgment line for as long
-- as the LN is held (the engine shows this actor only while holding).
-- Two flashes take turns so the bursts overlap smoothly.
local TEX = "Fallback Tap Explosion Bright (res 72x34).png"
-- DP scratch lanes are wider: their own, wider flash
if Var "Button" == "scratch" then
	TEX = "Scratch Tap Explosion Bright (res 104x34).png"
end
local PERIOD = 0.16

local function burst(delay)
	return Def.Sprite {
		Texture = TEX,
		InitCommand = function(self)
			self:blend("BlendMode_Add"):diffusealpha(0)
			self:sleep(delay):queuecommand("Loop")
		end,
		LoopCommand = function(self)
			self:diffuse(color("#ededed")):diffusealpha(0.9):zoom(1)
				:decelerate(PERIOD * 2):zoomx(1.1):zoomy(1.4):diffusealpha(0)
				:queuecommand("Loop")
		end
	}
end

return Def.ActorFrame {
	burst(0),
	burst(PERIOD)
}
