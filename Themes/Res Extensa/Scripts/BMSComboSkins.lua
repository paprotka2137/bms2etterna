-- 7k: combo number pictures, picked in Player Options like the judgment
-- skins (user asked 2026-12-15). Each folder in ComboSkins/ is one skin, see
-- ComboSkins/README.txt. A skin's digits are drawn right after the judgment,
-- like LR2 (the BMS combo style); "Text (default)" keeps the theme's text.

local IMAGE_EXT = {png = true, jpg = true, jpeg = true, gif = true, bmp = true}

-- the judgment a picture is for; a missing one falls back like LR2's
-- (GOOD uses GREAT's digits, GREAT uses PGREAT's)
local SKIN_KEYS = {"PGREAT", "GREAT", "GOOD", "COOL"}
local SKIN_FALLBACK = {GOOD = "GREAT", GREAT = "PGREAT", COOL = "PGREAT"}

function getComboSkinDir()
	local dir = THEME:GetCurrentThemeDirectory()
	if dir:sub(1, 1) ~= "/" then
		dir = "/" .. dir
	end
	if dir:sub(-1) ~= "/" then
		dir = dir .. "/"
	end
	return dir .. "ComboSkins/"
end

function listComboSkins()
	local out = {}
	for _, d in ipairs(FILEMAN:GetDirListing(getComboSkinDir(), true, false) or {}) do
		if d:sub(1, 1) ~= "." and d:sub(1, 1) ~= "_" then
			out[#out + 1] = d
		end
	end
	table.sort(out, function(a, b)
		return a:lower() < b:lower()
	end)
	return out
end

-- {PGREAT = {path, cols, rows, ms, w, h}, ...}, nil when the skin has none.
-- "PGREAT 10x3 80ms.png": 10 columns (the digits 0 to 9), 3 rows (frames of
-- the animation), the whole loop in 80 ms; "(res WxH)" draws it at that size
function getComboSkinFiles(name)
	if not name or name == "" then
		return nil
	end
	local dir = getComboSkinDir() .. name .. "/"
	local files = FILEMAN:GetDirListing(dir, false, false) or {}
	table.sort(files)
	local wanted = {}
	for _, k in ipairs(SKIN_KEYS) do
		wanted[k:lower()] = k
	end
	local out, any = {}, false
	for _, f in ipairs(files) do
		local ext = f:match("%.(%w+)$")
		local base = f:lower():match("^(%a+)")
		local key = base and wanted[base]
		if ext and IMAGE_EXT[ext:lower()] and key and not out[key] then
			local cols, rows = f:match("(%d+)x(%d+)")
			cols, rows = tonumber(cols) or 10, tonumber(rows) or 1
			local ms = tonumber(f:lower():match("[%s_](%d+)ms"))
			local rw, rh = f:lower():match("%(res%s*(%d+)x(%d+)%)")
			out[key] = {
				path = dir .. f,
				cols = cols,
				rows = rows,
				ms = ms or (rows > 1 and rows * 100 or 0),
				resW = tonumber(rw),
				resH = tonumber(rh),
			}
			any = true
		end
	end
	return any and out or nil
end

-- the picture for a judgment name ("PGREAT", "GOOD"...), nil for none
function getComboSkinKey(files, judgeName)
	if not files or not judgeName then
		return nil
	end
	local k = judgeName
	while k do
		if files[k] then
			return k
		end
		k = SKIN_FALLBACK[k]
	end
	return nil
end

function getComboSkinKeys()
	return SKIN_KEYS
end

-- the skin the player picked, nil for the text or when the folder is gone
function getPlayerComboSkin(pn)
	-- per key mode (DP has its own): the current key mode's in place first
	if syncKeyModeSettings then
		syncKeyModeSettings(pn or PLAYER_1)
	end
	local name = playerConfig:get_data(pn_to_profile_slot(pn or PLAYER_1)).ComboSkin
	if type(name) ~= "string" or name == "" then
		return nil
	end
	for _, d in ipairs(listComboSkins()) do
		if d == name then
			return name
		end
	end
	return nil
end

-- Player Options row
function ComboSkin()
	local skins = listComboSkins()
	local choices = {THEME:GetString("OptionNames", "JudgmentSkinText")}
	for _, s in ipairs(skins) do
		choices[#choices + 1] = s
	end
	local t = {
		Name = "ComboSkin",
		LayoutType = "ShowOneInRow",
		SelectType = "SelectOne",
		OneChoiceForAllPlayers = false,
		ExportOnChange = false,
		ExportOnCancel = true,
		Choices = choices,
		LoadSelections = function(self, list, pn)
			local cur = getPlayerComboSkin(pn)
			for i, s in ipairs(skins) do
				if s == cur then
					list[i + 1] = true
					return
				end
			end
			list[1] = true
		end,
		SaveSelections = function(self, list, pn)
			local value = ""
			for i = 2, #list do
				if list[i] then
					value = skins[i - 1]
					break
				end
			end
			playerConfig:get_data(pn_to_profile_slot(pn)).ComboSkin = value
			playerConfig:set_dirty(pn_to_profile_slot(pn))
			playerConfig:save(pn_to_profile_slot(pn))
		end
	}
	setmetatable(t, t)
	return t
end
