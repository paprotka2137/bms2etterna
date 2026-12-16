local t = LoadActor("ScreenSelectMusic overlay/default.lua")
t[#t+1] = LoadActor("_userlist")
-- the room picked a chart this player is missing: offer a download
t[#t+1] = LoadActor("_multiMissingChart")
return t
