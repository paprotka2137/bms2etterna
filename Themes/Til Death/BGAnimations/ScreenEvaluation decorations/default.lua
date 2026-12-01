-- 7k gets the beatoraja ECFN result layout, everything else keeps the Til Death one
-- (no "return LoadActor(...)": a tail call drops this file from the stack and
-- LoadActor can't find the folder to resolve the relative path from)
local t
if ecfnSkin() then
	t = BMSResultViews("ecfn.lua") -- every judge rank, see BMSRules.lua
else
	t = LoadActor("td.lua")
end
-- result of a dan course on top
if hideMSD() then
	t = Def.ActorFrame {t, LoadActor("dancourse.lua")}
end
return t
