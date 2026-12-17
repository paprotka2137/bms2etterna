local t = LoadActor("ScreenSelectMusic overlay/default.lua")
t[#t+1] = LoadActor("_userlist")
-- 7k: the room view (osu! style), over the song select until Enter opens it
if hideMSD() then
	t[#t+1] = LoadActor("_netroom")
end
-- the room picked a chart this player is missing: offer a download
t[#t+1] = LoadActor("_multiMissingChart")
return t
