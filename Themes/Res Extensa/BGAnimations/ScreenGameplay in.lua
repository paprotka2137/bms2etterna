-- 7k: the decide screen turns into the playfield (_rxsongstart.lua). When
-- the song starts without a decide screen before it, and on other keymodes,
-- the plain fade every screen has.
if not hideMSD() or not RXFlow or not RXFlow.run then
	local t = LoadActor("Screen in")
	return t
end
return Def.ActorFrame {
	StartTransitioningCommand = function(self)
		-- the scene says when it is over; it never stays longer than this
		self:GetChild("Wait"):sleep(3):queuecommand("Late")
		self:GetChild("RXSongStart"):playcommand("Start")
	end,
	PlainCommand = function(self)
		self:GetChild("Wait"):finishtweening()
		self:GetChild("Fade"):visible(true):diffusealpha(1):sleep(0.1):linear(0.1):diffusealpha(0)
	end,
	DoneCommand = function(self)
		self:GetChild("Wait"):finishtweening()
	end,
	Def.Actor {
		Name = "Wait",
		LateCommand = function(self)
			self:GetParent():GetChild("RXSongStart"):visible(false)
		end,
	},
	Def.Quad {
		Name = "Fade",
		InitCommand = function(self)
			self:FullScreen():diffuse(color("0,0,0,1")):visible(false)
		end,
	},
	LoadActor("_rxsongstart", "play"),
}
