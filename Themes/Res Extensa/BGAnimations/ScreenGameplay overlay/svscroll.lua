-- 7k: SV (Scripts/BMSScrollSV.lua): while the chart plays, the note field
-- draws with an X-mod made from the player's C-mod and the chart's main BPM.
-- Looked at every moment, so a new song of a dan course, a music rate change
-- in practice or a restart get theirs; the C-mod goes back when gameplay ends.
if not applyBMSSV then
	return Def.Actor {}
end
local used = false
local function rate()
	return GAMESTATE:GetSongOptionsObject("ModsLevel_Current"):MusicRate()
end
local function apply()
	used = applyBMSSV(GAMESTATE:GetCurrentSteps(), rate(), "ModsLevel_Stage") or used
end
local function restore()
	if used then
		restoreBMSSV("ModsLevel_Stage")
		used = false
	end
end
return Def.ActorFrame {
	Name = "SVScroll",
	BeginCommand = function(self)
		apply()
		self:SetUpdateFunction(apply)
		self:SetUpdateFunctionInterval(0.1)
	end,
	CurrentStepsChangedMessageCommand = apply,
	DoneLoadingNextSongMessageCommand = apply,
	OffCommand = restore,
	EndCommand = restore,
}
