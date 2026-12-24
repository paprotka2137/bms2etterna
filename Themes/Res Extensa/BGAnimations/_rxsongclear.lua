-- the song is over: the way to the result screen (_rxsongend.lua) on 7k, the
-- plain fade on the other keymodes and the sync screen
local t
if hideMSD() and RXFlow and RXFlow.run and Var("LoadingScreen") ~= "ScreenGameplaySyncMachine" then
	t = LoadActor("_rxsongend", "out")
else
	t = LoadActor("_fadelong")
end
return t
