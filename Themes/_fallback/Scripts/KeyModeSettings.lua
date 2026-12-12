-- res extensa: theme settings kept per key mode, for every theme. The game keeps the player options
-- (noteskin, speed, gauge, mods) per key mode itself (GameState::SetCurrentStyle); settings a theme
-- keeps in its own playerConfig (Scripts/01 player_config.lua) are swapped here: the fields in
-- KM_SETTINGS hold the current key mode's values, playerConfig's KeyModeSettings the others.
-- A theme calls syncKeyModeSettings(pn) where it reads or changes them.
local KM_SETTINGS = {"ReceptorSize", "LaneCover", "LaneCoverHeight"}
-- puts the current key mode's ReceptorSize / LaneCover / LaneCoverHeight in place (after keeping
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

