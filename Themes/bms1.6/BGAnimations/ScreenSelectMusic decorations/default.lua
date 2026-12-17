local t = Def.ActorFrame {}

-- 7k: panels of the beatoraja ECFN skin, under the Til Death tabs
if hideMSD() then
	-- with the extension, "ecfn" alone loads the ecfn/ image folder
	t[#t + 1] = LoadActor("browserwin.lua")
	t[#t + 1] = LoadActor("mono.lua")
end
t[#t + 1] = LoadActor("tabs.lua")
t[#t + 1] = LoadActor("previewbg.lua")
t[#t + 1] = LoadActor("wifeTwirl.lua")
t[#t + 1] = LoadActor("msd.lua")
t[#t + 1] = LoadActor("songsearch.lua")
t[#t + 1] = LoadActor("score.lua")
t[#t + 1] = LoadActor("filter")
t[#t + 1] = LoadActor("downloads.lua")
if hideMSD() then
	-- 7k: Profile, Goals and Playlists in the Dan window's look, no Tags
	t[#t + 1] = LoadActor("ranking.lua")
	t[#t + 1] = LoadActor("profile7k.lua")
	t[#t + 1] = LoadActor("goals7k.lua")
	t[#t + 1] = LoadActor("playlists7k.lua")
	t[#t + 1] = LoadActor("dan.lua")
	t[#t + 1] = LoadActor("recommend7k.lua")
	t[#t + 1] = LoadActor("rivals7k.lua")
else
	t[#t + 1] = LoadActor("profile.lua")
	t[#t + 1] = LoadActor("goaltracker.lua")
	t[#t + 1] = LoadActor("playlists.lua")
	t[#t + 1] = LoadActor("tags.lua")
end
-- bms1.6: 7k gets its own chart list in the theme's list box look
t[#t + 1] = LoadActor(hideMSD() and "stepsdisplay7k.lua" or "stepsdisplay")

-- bms1.6 addon: the message of the day, once per game start
if hideMSD() then
	t[#t + 1] = LoadActor("browser.lua")
	t[#t + 1] = LoadActor("rightcol.lua")
	t[#t + 1] = LoadActor("tabstrip.lua")
	t[#t + 1] = LoadActor("console.lua")
end

t[#t + 1] = LoadActor("../_mousewheelscroll.lua")
collectgarbage()
return t
