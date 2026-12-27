-- 7k: no fade, the gameplay screen goes on from the same picture
-- ("ScreenGameplay in", _rxsongstart.lua)
if hideMSD() and RXFlow and RXFlow.run then
	return Def.ActorFrame {}
end
local t = LoadActor("Screen out")
return t
