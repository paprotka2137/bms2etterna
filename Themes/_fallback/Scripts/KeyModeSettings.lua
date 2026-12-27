-- res extensa: theme settings kept per key mode, for every theme. The game keeps the player options
-- (noteskin, speed, gauge, mods) per key mode itself (GameState::SetCurrentStyle); settings a theme
-- keeps in its own playerConfig (Scripts/01 player_config.lua) are swapped here: the fields in
-- KM_SETTINGS hold the current key mode's values, playerConfig's KeyModeSettings the others.
-- A theme calls syncKeyModeSettings(pn) where it reads or changes them.
-- JudgmentSkin and ComboSkin too (since the DP defaults: LR2 judgment and combo on DP only); a
-- key mode's entry may leave a field out, it then keeps the value of the key mode played before
local KM_SETTINGS = {"ReceptorSize", "LaneCover", "LaneCoverHeight", "JudgmentSkin", "ComboSkin"}
-- puts the current key mode's KM_SETTINGS (ReceptorSize, LaneCover, judgment skin...) in place (after keeping
-- the ones in place under the key mode they belong to); called where they are read or changed
function syncKeyModeSettings(pn)
	pn = pn or PLAYER_1
	local ok, km = pcall(getCurrentKeyMode)
	if not ok or not km then return end
	local slot = pn_to_profile_slot(pn)
	if not playerConfig then return end
	local pc = playerConfig:get_data(slot)
	if not pc then return end
	pc.KeyModeSettings = pc.KeyModeSettings or {}
	local cur = pc.KeyModeSettingsKM or "7K"
	if cur == km then return end
	local keep = pc.KeyModeSettings[cur] or {}
	for _, k in ipairs(KM_SETTINGS) do keep[k] = pc[k] end
	keep.set = true
	pc.KeyModeSettings[cur] = keep
	local new = pc.KeyModeSettings[km]
	if new and new.set then
		for _, k in ipairs(KM_SETTINGS) do
			if new[k] ~= nil then pc[k] = new[k] end
		end
	end
	pc.KeyModeSettingsKM = km
	playerConfig:set_dirty(slot)
end


-- res extensa: chart preview speed, for every theme. Gameplay shrinks the whole field, the notes
-- and the distance between them, by the receptor size (Mini in ScreenGameplay underlay), so
-- players with small receptors raise their scroll speed to make up for it. The song select
-- preview didn't shrink, so for them it scrolled far too fast. A theme's preview multiplies its
-- zoom by PreviewReceptorScale() to look like gameplay, only smaller.
function PreviewReceptorScale(pn)
	pn = pn or PLAYER_1
	local rs
	pcall(function()
		syncKeyModeSettings(pn)
		local pc = playerConfig:get_data(pn_to_profile_slot(pn))
		rs = tonumber(pc.ReceptorSize)
	end)
	if not rs or rs <= 0 then
		return 1
	end
	return math.min(math.max(rs, 10), 200) / 100
end

-- the engine scales a field's draw distance by 1 + |Mini| (NoteField.cpp), and gameplay leaves
-- the receptor size's Mini set when it returns to song select; a preview that sets its own draw
-- distance divides by this so the notes still stop at the top of its window
function PreviewMiniDrawScale()
	local m = 0
	pcall(function()
		m = GAMESTATE:GetPlayerState():GetCurrentPlayerOptions():Mini()
	end)
	return 1 + math.abs(tonumber(m) or 0)
end

-- the draw distance (before the receptors) that reaches as far up the screen as
-- baseDraw did at baseZoom, for a field zoomed to zoom
function PreviewDrawDistance(baseDraw, baseZoom, zoom)
	return math.floor(baseDraw * baseZoom / math.max(zoom, 0.01) / PreviewMiniDrawScale() + 0.5)
end
