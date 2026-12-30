-- mongolskin (kb7), converted from the osu!mania skin "#마지막 스킨 [Stellium Skin]"
-- by Applemango, [Mania] Keys: 7 section of Skin.ini.
--
-- osu! 7K setup: taps and LN heads use mania-note1 / note2 / noteS (white, blue, gold),
-- the LN is Notes4K/LN.png (grey bar), keys are mania/arrows/key1b.
-- The LN end images are empty, so the bar just stops at the LN's end.
--
-- 2026-12-24 LN fix (same as the arfukskin fix of 2026-12-16):
--  * the up/downscroll swap of the LN head and tail is done by the engine at draw
--    time (FlipHeadAndTailWhenReverse=1 in metrics.ini) instead of being guessed
--    once when the skin loads. That guess depended on when the scroll option was
--    applied, so on some setups it came out wrong and the LN head (the note) was
--    drawn on the far end of the LN, with nothing on the end that reaches the keys.
--  * the half-note "front edge" offset is re-checked while playing, for the same reason

local ret = ... or {}

-- osu! default 7K column order: note1, note2, note1, noteS, note1, note2, note1
ret.ColumnColor = {
	Key1 = "White", Key2 = "Blue", Key3 = "White", Key4 = "Gold",
	Key5 = "White", Key6 = "Blue", Key7 = "White"
}

ret.ElementRedir = {
	["Tap Lift"] = "Tap Note",
	["Tap Fake"] = "Tap Note",
	["Hold Head Inactive"] = "Hold Head Active",
	["Roll Head Active"] = "Hold Head Active",
	["Roll Head Inactive"] = "Hold Head Active",
	["Hold Tail Inactive"] = "Hold Tail Active",
	["Roll Tail Active"] = "Hold Tail Active",
	["Roll Tail Inactive"] = "Hold Tail Active",
	["Roll Body Active"] = "Hold Body Active",
	["Roll Body Inactive"] = "Hold Body Inactive"
}

-- the LN bar (and its empty end) is the same in every column
ret.Shared = {
	["Hold Body Active"] = true,
	["Hold Body Inactive"] = true,
	["Hold Tail Active"] = true
}

ret.Blank = {
	["Hold TopCap Active"] = true,
	["Hold TopCap Inactive"] = true,
	["Hold BottomCap Active"] = true,
	["Hold BottomCap Inactive"] = true,
	["Roll TopCap Active"] = true,
	["Roll TopCap Inactive"] = true,
	["Roll BottomCap Active"] = true,
	["Roll BottomCap Inactive"] = true
}

-- height of the note images; osu! times a note on its front edge, so notes are
-- drawn half a note back from the timing point (away from the keys)
local NOTE_HEIGHT = 38
ret.FrontEdge = {
	["Tap Note"] = true,
	["Tap Mine"] = true,
	["Hold Head Active"] = true
}

-- Etterna / StepMania pass element names with different capitalisation
-- (Topcap vs TopCap, Bottomcap vs BottomCap), and Lua tables are case-sensitive,
-- which let the default noteskin's hold caps through. Compare in lowercase.
local function isCap(sElement)
	local l = sElement:lower()
	return l:find("topcap", 1, true) ~= nil or l:find("bottomcap", 1, true) ~= nil
end

local canon = {}
for _, tbl in ipairs({ ret.ElementRedir, ret.Shared, ret.Blank, ret.FrontEdge }) do
	for k, v in pairs(tbl) do
		canon[k:lower()] = k
		if type(v) == "string" then canon[v:lower()] = v end
	end
end
local function canonical(sElement)
	return canon[sElement:lower()] or sElement
end

-- current scroll direction (true = downscroll)
local function reverse()
	local ok, rev = pcall(function()
		return GAMESTATE:GetPlayerState():GetCurrentPlayerOptions():UsingReverse()
	end)
	if ok and rev ~= nil then return rev == true end
	ok, rev = pcall(function()
		return GAMESTATE:GetPlayerState():GetPlayerOptions("ModsLevel_Preferred"):UsingReverse()
	end)
	return ok and rev == true
end

ret.Redir = function(sButton, sElement)
	sElement = ret.ElementRedir[sElement] or sElement
	if ret.Shared[sElement] then
		return "Fallback", sElement
	end
	return ret.ColumnColor[sButton] or "White", sElement
end

local function func()
	local sButton = Var "Button"
	local sElement = canonical(Var "Element")

	if ret.Blank[sElement] or isCap(sElement) then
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
	local actor = LoadActor(NOTESKIN:GetPath(sButtonToLoad, sElementToLoad))
	if Var "SpriteOnly" or not ret.FrontEdge[sElementToLoad] then
		return actor
	end

	-- shift the note half its height away from the keys; the direction is
	-- checked again while playing, so a scroll change after loading is followed
	local function place(frame)
		local child = frame:GetChild("note")
		if child then
			child:y(reverse() and -NOTE_HEIGHT / 2 or NOTE_HEIGHT / 2)
		end
	end
	return Def.ActorFrame {
		InitCommand = function(self)
			place(self)
			self:SetUpdateFunction(place)
			self:SetUpdateFunctionInterval(0.5)
		end,
		actor .. { Name = "note" }
	}
end

ret.Load = func
ret.CommonLoad = func

-- res extensa DP: the scratch lanes (button "scratch") are drawn like Key2,
-- in every table of this skin that has no entry of its own for them
do
	local seen = {}
	local function addScratch(tbl)
		if type(tbl) ~= "table" or seen[tbl] then
			return
		end
		seen[tbl] = true
		if tbl.Key2 ~= nil and tbl.scratch == nil then
			tbl.scratch = tbl.Key2
		end
		for _, v in pairs(tbl) do
			addScratch(v)
		end
	end
	addScratch(ret)
end

return ret
