local t = Def.ActorFrame {}
if not NSMAN:IsETTP() then
	t[#t + 1] = LoadActor("../_chatbox")
end

if hideMSD() then
	-- 7k: the ECFN lobby panel instead of the Til Death tabs and room search
	t[#t + 1] = LoadActor("rooms.lua")
else
	t[#t + 1] = LoadActor("../ScreenSelectMusic decorations/profile")
	t[#t + 1] = LoadActor("roomsearch")
	t[#t + 1] = LoadActor("tabs")
end

local g =
	Def.ActorFrame {
	BeginCommand = function(self)
		local top = SCREENMAN:GetTopScreen()
		if getTabIndex() == 0 and not NSMAN:IsETTP() then
			top:ChatboxVisible(true)
			top:ChatboxInput(true)
			top:InfoSetVisible(not hideMSD())
		else
			top:ChatboxVisible(false)
			top:ChatboxInput(false)
			top:InfoSetVisible(false)
		end
		if hideMSD() then
			-- bms1.6: the room browser shows the room, not the engine's info box
			top:InfoSetVisible(false)
		end
	end,
	TabChangedMessageCommand = function(self)
		local top = SCREENMAN:GetTopScreen()
		if getTabIndex() == 0 and not NSMAN:IsETTP() then
			top:ChatboxVisible(true)
			top:ChatboxInput(true)
			top:InfoSetVisible(true)
		else
			top:ChatboxVisible(false)
			top:ChatboxInput(false)
			top:InfoSetVisible(false)
		end
	end
}

t[#t + 1] = g

return t
