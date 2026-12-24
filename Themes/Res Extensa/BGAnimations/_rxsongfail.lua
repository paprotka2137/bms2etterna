-- the song was failed: the way to the result screen (_rxsongend.lua) on 7k, the
-- plain fade on the other keymodes and the sync screen
local t
if hideMSD() and RXFlow and RXFlow.run and Var("LoadingScreen") ~= "ScreenGameplaySyncMachine" then
	t = LoadActor("_rxsongend", "failed")
else
	t = LoadActor("_fadeout")
end
return t
