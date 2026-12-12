-- lr2skin: kb7 noteskin built from the LR2beta3 default play skin
-- (LR2files/Theme/LR2/Play, "LR2 default" frame/bomb textures by cyclia).
--
-- Every res extensa keymode follows the matching LR2 play skin:
--  * 7K  (7keys):  keys 1,3,5,7 white, 2,4,6 blue
--  * 10K (10keys): per side keys 1,3,5 white, 2,4 blue
--  * DP  (14keys): per side as 7K, plus LR2's red scratch note on the outer lanes
--  * 9K  (9keys, NOTES = POP): taps white yellow green blue red blue green yellow white;
--    LNs, mines and key beams alternate white/blue, as LR2 draws them
-- Every element that is not colour specific lives in a "Fallback <Element>" file.

local ret = ... or {}

-- LN, mine and key beam colour of each column (also the tap colour outside 9K)
ret.ColumnColor = {
	Key1 = "White",
	Key2 = "Blue",
	Key3 = "White",
	Key4 = "Blue",
	Key5 = "White",
	Key6 = "Blue",
	Key7 = "White",
	Key8 = "Blue",
	Key9 = "White",
	scratch = "Scratch"
}

-- 9K tap notes: LR2 9KEYS "POP" colours
ret.NineTapColor = {
	Key1 = "White",
	Key2 = "PopYellow",
	Key3 = "PopGreen",
	Key4 = "Blue",
	Key5 = "PopRed",
	Key6 = "Blue",
	Key7 = "PopGreen",
	Key8 = "PopYellow",
	Key9 = "White"
}

-- LR2 has no separate roll graphics, no lift/fake notes and a single LN look
ret.ElementRedir = {
	["Tap Lift"] = "Tap Note",
	["Tap Fake"] = "Tap Note",
	["Hold Head Inactive"] = "Hold Head Active",
	["Hold Tail Inactive"] = "Hold Tail Active",
	["Roll Head Active"] = "Hold Head Active",
	["Roll Head Inactive"] = "Hold Head Active",
	["Roll Tail Active"] = "Hold Tail Active",
	["Roll Tail Inactive"] = "Hold Tail Active",
	["Roll Body Active"] = "Hold Body Active",
	["Roll Body Inactive"] = "Hold Body Inactive"
}

-- the LN is drawn as head + body + tail; caps are not used.
-- The game asks for "Hold Topcap Active" / "Hold Bottomcap Inactive" (lower-case c),
-- so match caps case-insensitively, or common's blue cap shows on every LN end.
ret.Blank = {}
for _, ht in ipairs({"hold", "roll"}) do
	for _, cap in ipairs({"topcap", "bottomcap"}) do
		for _, at in ipairs({"active", "inactive"}) do
			ret.Blank[ht .. " " .. cap .. " " .. at] = true
		end
	end
end

-- true while a 9K chart is being played (style "nine")
function ret.IsNine()
	local ok, name = pcall(function()
		return GAMESTATE:GetCurrentStyle():GetName()
	end)
	return ok and name == "nine"
end

-- colour used for this column's LN, mine and key beam
function ret.LaneColor(sButton)
	return ret.ColumnColor[sButton] or "White"
end

ret.Redir = function(sButton, sElement)
	sElement = ret.ElementRedir[sElement] or sElement
	if sElement == "Tap Note" and ret.IsNine() then
		return ret.NineTapColor[sButton] or "White", sElement
	end
	return ret.LaneColor(sButton), sElement
end

local function func()
	local sButton = Var "Button"
	local sElement = Var "Element"

	if ret.Blank[sElement:lower()] then
		local t
		if Var "SpriteOnly" then
			t = LoadActor("_blank")
		else
			t = Def.Actor {}
		end
		return t .. {
			InitCommand = function(self)
				self:visible(false)
			end
		}
	end

	local sButtonToLoad, sElementToLoad = ret.Redir(sButton, sElement)
	return LoadActor(NOTESKIN:GetPath(sButtonToLoad, sElementToLoad))
end

ret.Load = func
ret.CommonLoad = func

return ret
