local t = Def.ActorFrame {}

-- 7k: panels of the beatoraja ECFN skin, under the Til Death tabs
if ecfnSkin() then
	-- with the extension, "ecfn" alone loads the ecfn/ image folder
	t[#t + 1] = LoadActor("ecfn.lua")
end
t[#t + 1] = LoadActor("tabs")
t[#t + 1] = LoadActor("wifetwirl")
t[#t + 1] = LoadActor("msd")
t[#t + 1] = LoadActor("songsearch")
t[#t + 1] = LoadActor("score")
t[#t + 1] = LoadActor("filter")
t[#t + 1] = LoadActor("downloads")
if hideMSD() then
	-- 7k: Profile, Goals and Playlists in the Dan window's look, no Tags
	t[#t + 1] = LoadActor("ranking")
	t[#t + 1] = LoadActor("profile7k")
	t[#t + 1] = LoadActor("goals7k")
	t[#t + 1] = LoadActor("playlists7k")
	t[#t + 1] = LoadActor("dan")
	t[#t + 1] = LoadActor("recommend7k")
	t[#t + 1] = LoadActor("rivals7k")
	-- Enter in the lane picker: start the song with the picked lanes once the
	-- picker has closed (ecfn.lua does this in the ECFN look)
	if not ecfnSkin() then
		t[#t + 1] = Def.Actor {
			BMSLanesStartMessageCommand = function(self)
				self:stoptweening():sleep(0.1):queuecommand("BMSLanesGo")
			end,
			BMSLanesGoCommand = function(self)
				local top = SCREENMAN:GetTopScreen()
				if top and top:GetName() == "ScreenSelectMusic" and top.SelectCurrent then
					top:SelectCurrent()
				elseif top and top:GetName() == "ScreenBMSLanes" then
					self:sleep(0.05):queuecommand("BMSLanesGo")
				end
			end,
		}
	end
else
	t[#t + 1] = LoadActor("profile.lua")
	t[#t + 1] = LoadActor("goaltracker")
	t[#t + 1] = LoadActor("playlists.lua")
	t[#t + 1] = LoadActor("tags")
end
t[#t + 1] = LoadActor("stepsdisplay")

t[#t + 1] = LoadActor("../_mousewheelscroll")
collectgarbage()
return t
