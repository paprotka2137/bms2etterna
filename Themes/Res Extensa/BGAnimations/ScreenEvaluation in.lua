-- 7k: the result screen comes out of the band the song ended on
-- (ScreenEvaluation decorations/poster.lua). While that runs this is still
-- fading in, so Enter doesn't leave the screen: it finishes the animation.
if not hideMSD() or not RXFlow or not RXFlow.run then
	local t = LoadActor("Screen in")
	return t
end
return Def.ActorFrame {
	StartTransitioningCommand = function(self)
		local fin = RXFlow.finish
		if fin and fin.result then
			self:GetChild("Wait"):sleep(6)
		else
			self:GetChild("Fade"):visible(true):diffusealpha(1):sleep(0.1):linear(0.1):diffusealpha(0)
		end
	end,
	RXResultShownMessageCommand = function(self)
		self:GetChild("Wait"):finishtweening()
	end,
	Def.Actor {Name = "Wait"},
	Def.Quad {
		Name = "Fade",
		InitCommand = function(self)
			self:FullScreen():diffuse(color("0,0,0,1")):visible(false)
		end,
	},
}
