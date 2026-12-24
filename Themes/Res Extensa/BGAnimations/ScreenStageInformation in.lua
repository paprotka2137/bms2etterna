-- 7k: the decide screen shows up at once, without the black fade in every
-- other screen has (Screen in.lua). The gameplay screen is loaded when this
-- ends, which stops the game for a moment: _rxsongstart.lua says when nothing
-- on the screen moves (RXSongLoad).
if hideMSD() and RXFlow and RXFlow.run then
	return Def.Actor {
		StartTransitioningCommand = function(self)
			self:sleep(3)
		end,
		RXSongLoadMessageCommand = function(self)
			self:finishtweening()
		end,
	}
end
local t = LoadActor("Screen in")
return t
