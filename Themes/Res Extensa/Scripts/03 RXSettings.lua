-- Res Extensa: the game's settings in one place, grouped the same way in the
-- main menu's Options (metrics.ini, [ScreenOptionsRX*]) and in the settings
-- panel of song select (BGAnimations/ScreenSelectMusic overlay/settings.lua,
-- Ctrl+O).
--
-- A setting is a key of [ScreenOptionsRXChild] in metrics.ini: its Line<key>
-- says what the row is ("conf,<preference>" or "lua,<row function>()"). The
-- groups below only say which keys go where, so both places always agree.
--
-- The theme can't be changed while song select is up (the game starts over
-- with it): the panel shows it and opens the full Options for it. The
-- language and the wheel's sections are applied when the panel closes, by
-- loading song select again. The display settings (screen mode, resolution,
-- aspect, vsync, textures) are kept aside while the panel is open and go in
-- when it closes, through the game's ApplyGraphicOptionsLater(); song select
-- is loaded again only when the screen's shape changed. A game without
-- ApplyGraphicOptionsLater() (an older build) shows them as Options-only.

RXSettings = {}

-- where Options goes back to when it was opened from song select (nil: the
-- title menu). Scripts run again after a theme change, which clears it.
rxOptionsReturnTo = nil

---------------------------------------------------------------------------
-- the groups, in the order both places show them
---------------------------------------------------------------------------

local function windowsOnly(keys)
	if HOOKS and HOOKS.GetArchName and HOOKS.GetArchName():upper():find("^WINDOWS") then
		return keys
	end
	return {}
end

local function concat(...)
	local out = {}
	for _, list in ipairs({...}) do
		for _, k in ipairs(list) do
			out[#out + 1] = k
		end
	end
	return out
end

RXSettings.groups = {
	{
		id = "Gameplay",
		keys = {"GO", "VD", "HidePassed", "HN", "O2JamMissLN", "O2JamRecalc", "OsuLifts", "Center",
			"JudgmentTween", "ComboTween", "CenteredCombo", "Lyrics", "SI", "SM"},
	},
	{
		id = "Audio",
		keys = {"VolMaster", "VolMusic", "VolEffects", "MineSound", "PR", "TitleMusic", "SelectMusic"},
	},
	{
		id = "Display",
		keys = {"DisplayMode", "Resolution", "Aspect", "RefreshRate", "FSType", "Vsync",
			"FRGlobal", "FRGameplay", "FNR", "ShowStats",
			"HighResTex", "MaxTex", "TexDepth", "MovieDepth", "ColorDepth", "SmoothLines", "DelayedTex"},
	},
	{
		id = "Backgrounds",
		keys = {"SongBG", "BGBright", "BGFit", "Visualizer", "TapExpl", "NoGlow"},
	},
	{
		id = "Interface",
		keys = {"Language", "Theme", "Sections", "NativeLang", "Banners", "RateSort", "PackProgress",
			"NPSWindow", "InstantSearch", "IgnoreTabInput", "OptionsHint"},
	},
	{
		id = "Input",
		keys = function()
			return concat({"AutoMap", "MenuButtons", "DelayedBack", "HoldOptions", "GiveUp", "ThreeKey",
				"WheelSpeed", "InputDebounce", "ScrollDebounce", "NoDouble", "SyncFade"},
				windowsOnly({"WindowsKey", "KeyboardLayout"}))
		end,
	},
	{
		id = "Online",
		keys = {"DiscordRPC", "KeyData", "ReplayMods", "ReplayOffsets", "MultiToasty"},
	},
	{
		id = "System",
		keys = {"FastLoad", "SongDeletion", "EasterEggs"},
	},
}

function RXSettings.group(id)
	for _, g in ipairs(RXSettings.groups) do
		if g.id == id then
			return g
		end
	end
end

function RXSettings.keys(id)
	local g = RXSettings.group(id)
	if not g then
		return {}
	end
	if type(g.keys) == "function" then
		return g.keys()
	end
	return g.keys
end

-- LineNames of a group's screen in metrics.ini
function rxSettingsLineNames(id)
	return table.concat(RXSettings.keys(id), ",")
end

-- the group's name, as both places show it
function RXSettings.title(id)
	if THEME:HasString("RXSettings", id) then
		return THEME:GetString("RXSettings", id)
	end
	return id
end

-- the screen of the main menu's Options that holds the group
function RXSettings.screen(id)
	return "ScreenOptionsRX" .. id
end

-- NextScreen / PrevScreen of the Options screens: back to song select when
-- Options was opened from there
function rxOptionsBack(otherwise)
	return rxOptionsReturnTo or otherwise
end

---------------------------------------------------------------------------
-- settings that need the game to rebuild its window or screens: the panel
-- shows them but sends you to Options to change them
---------------------------------------------------------------------------

local menuOnly = {
	Theme = true,
	WindowsKey = true,
}

-- the display settings: changed in the panel only when the game can apply
-- them without starting over (ApplyGraphicOptionsLater, newer builds)
local displayKeys = {
	DisplayMode = true, Resolution = true, Aspect = true, RefreshRate = true, FSType = true,
	Vsync = true, HighResTex = true, MaxTex = true, TexDepth = true, MovieDepth = true,
	ColorDepth = true, SmoothLines = true, DelayedTex = true,
}

function RXSettings.canApplyDisplay()
	return type(ApplyGraphicOptionsLater) == "function"
end

function RXSettings.menuOnly(key)
	return menuOnly[key] == true or (displayKeys[key] == true and not RXSettings.canApplyDisplay())
end

-- display settings that can change the screen's shape (then song select is
-- loaded again): locked in multiplayer, like the language
local shapeKeys = {
	DisplayMode = true, Resolution = true, Aspect = true,
}

-- settings the panel applies when it closes, by loading song select again
-- (the language's strings and the wheel's sections are read when a screen
-- is built). Not in multiplayer: loading the screen again could leave the
-- room.
local needsReload = {
	Language = true, Sections = true,
}

function RXSettings.needsReload(key)
	return needsReload[key] == true
end

---------------------------------------------------------------------------
-- the display settings while the panel is open: kept here, not in the
-- preferences (the aspect is read while drawing, so setting it at once would
-- stretch the screen), and written when the panel closes
---------------------------------------------------------------------------

local pend = nil

local function prefNow(name)
	if pend and pend[name] ~= nil then
		return pend[name]
	end
	return PREFSMAN:GetPreference(name)
end

local function setPend(name, v)
	pend = pend or {}
	pend[name] = v
end

local displayRows = {}

local function refreshDisplayRows()
	for _, r in pairs(displayRows) do
		if r.refresh then
			r.refresh()
		end
	end
end

local function sameNum(a, b, eps)
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) < (eps or 0.0005)
	end
	return a == b
end

-- true when a kept display setting differs from the game's
function RXSettings.displayPending()
	if not pend then
		return false
	end
	for name, v in pairs(pend) do
		if not sameNum(v, PREFSMAN:GetPreference(name)) then
			return true
		end
	end
	return false
end

function RXSettings.dropDisplay()
	pend = nil
	refreshDisplayRows()
end

-- writes the kept display settings and asks the game to apply them at the
-- top of the next frame; it answers with GraphicOptionsApplied. false: there
-- was nothing to apply
function RXSettings.commitDisplay()
	if not RXSettings.displayPending() or not RXSettings.canApplyDisplay() then
		pend = nil
		return false
	end
	-- the aspect last: it is the one read while drawing
	local aspect = pend.DisplayAspectRatio
	for name, v in pairs(pend) do
		if name ~= "DisplayAspectRatio" then
			PREFSMAN:SetPreference(name, v)
		end
	end
	if aspect ~= nil then
		PREFSMAN:SetPreference("DisplayAspectRatio", aspect)
	end
	pend = nil
	ApplyGraphicOptionsLater()
	return true
end

-- what the panel does when it closes and a needsReload setting changed:
-- the language goes in first (the same call Options makes, only the strings
-- are loaded again), then song select is loaded again when reloadScreen
-- (the song picked stays picked: the wheel goes back to the preferred song)
function RXSettings.applyLanguage()
	local want = PREFSMAN:GetPreference("Language")
	if want ~= "" and want:lower() ~= THEME:GetCurLanguage():lower() and THEME:DoesLanguageExist(want) then
		THEME:SwitchThemeAndLanguage(THEME:GetCurThemeName(), want)
	end
end

function RXSettings.applyReload(reloadScreen)
	RXSettings.applyLanguage()
	if reloadScreen then
		SCREENMAN:SetNewScreen("ScreenSelectMusic")
	end
end

---------------------------------------------------------------------------
-- "conf,<preference>" rows for the panel. The main menu's rows come from the
-- game (ScreenOptionsMasterPrefs.cpp); these have the same choices in the
-- same order. values are what the preference holds for each choice.
---------------------------------------------------------------------------

local function on(name)
	return THEME:GetString("OptionNames", name)
end
local function offOn()
	return {on("Off"), on("On")}
end
local BOOL = {false, true}

local function pct(from, to)
	local labels, values = {}, {}
	for i = from, to do
		labels[#labels + 1] = (i * 10) .. "%"
		values[#values + 1] = i / 10
	end
	return labels, values
end

local function tnsLabels()
	local names = {"None", "HitMine", "AvoidMine", "CheckpointMiss", "Miss", "W5", "W4", "W3", "W2", "W1", "CheckpointHit"}
	local labels, values = {}, {}
	for i, n in ipairs(names) do
		local key = "TNS_" .. n
		labels[i] = THEME:HasString("OptionNames", key) and THEME:GetString("OptionNames", key) or n
		values[i] = "TapNoteScore_" .. n
	end
	return labels, values
end

local function enumValues(enum, names)
	local values = {}
	for i, n in ipairs(names) do
		values[i] = enum .. "_" .. n
	end
	return values
end

-- built when first asked for: THEME strings are not there yet while the
-- scripts load
local confCache
local function confRows()
	if confCache then
		return confCache
	end
	local bgLabels, bgValues = pct(0, 10)
	local tnsL, tnsV = tnsLabels()
	confCache = {
		HideNotesPastReceptors = {offOn(), BOOL},
		MinTNSToHideNotes = {tnsL, tnsV},
		O2JamHideMissedLNs = {{"Grey", "Disappear", "Normal"}, {0, 1, 2}},
		O2JamRecalcOldScores = {offOn(), {0, 1}},
		BMSSendKeyData = {offOn(), BOOL},
		LiftsOnOsuHolds = {offOn(), BOOL},
		Center1Player = {offOn(), BOOL},
		ShowLyrics = {{on("Hide"), on("Show")}, BOOL},
		EnableMineHitSound = {offOn(), BOOL},
		EnablePitchRates = {offOn(), BOOL},
		FastNoteRendering = {offOn(), BOOL},
		ShowStats = {offOn(), BOOL},
		ShowBackgrounds = {offOn(), BOOL},
		BGBrightness = {bgLabels, bgValues},
		BackgroundFitMode = {
			{"Cover, stretched", "Cover", "Fit inside", "Fit, avoid letterbox", "Fit, avoid pillarbox"},
			enumValues("BackgroundFitMode", {"CoverDistort", "CoverPreserve", "FitInside", "FitInsideAvoidLetter", "FitInsideAvoidPillar"}),
		},
		FullTapExplosions = {{"Short", "Full"}, BOOL},
		-- the preference is "no glow": its first choice (false) has the glow on
		NoGlow = {{on("On"), on("Off")}, BOOL},
		ShowNativeLanguage = {{"Romanization", "Native Language"}, BOOL},
		PackProgressInWheel = {offOn(), BOOL},
		AutoMapOnJoyChange = {{on("Off"), "On (recommended)"}, BOOL},
		OnlyDedicatedMenuButtons = {{"Use Gameplay Buttons", "Only Dedicated Buttons"}, BOOL},
		DelayedBack = {{"Instant", "Hold"}, BOOL},
		AllowHoldForOptions = {{"Double Tap", "Hold"}, BOOL},
		AllowStartToGiveUp = {offOn(), BOOL},
		ThreeKeyNavigation = {{"Five Key Menu", "Three Key Menu"}, BOOL},
		ForceNoDoubleSetup = {{"No", "Yes"}, BOOL},
		ReplaysUseScoreMods = {offOn(), BOOL},
		ReplaysShowOffsets = {offOn(), BOOL},
		MultiToasty = {offOn(), BOOL},
		FastLoad = {offOn(), BOOL},
		AllowSongDeletion = {offOn(), BOOL},
		EasterEggs = {offOn(), BOOL},
		MusicWheelUsesSections = {{"Never", "Always", "Title Only"}, enumValues("MusicWheelUsesSections", {"Never", "Always", "ABCOnly"})},
		-- the same steps as Options (MusicWheelSwitchSpeed in ScreenOptionsMasterPrefs.cpp)
		MusicWheelSwitchSpeed = {{"Slow", "Normal", "Fast", "Really Fast"}, {5, 10, 15, 25}},
		-- shown only (menu only): the value is all the panel needs
		Vsync = {{"No", "Yes"}, BOOL},
		SmoothLines = {offOn(), BOOL},
		DelayedTextureDeletion = {offOn(), BOOL},
		HighResolutionTextures = {
			{"Auto", "Force Off", "Force On"},
			enumValues("HighResolutionTextures", {"Auto", "ForceOff", "ForceOn"}),
		},
		TextureColorDepth = {{"16bit", "32bit"}, {16, 32}},
		-- the same list as MaxTextureResolutionOption() (_fallback/Scripts/02 ThemePrefs.lua)
		MaxTextureResolution = {
			{"256", "512", "1024", "2048", "4096", "8192", "Unlimited"},
			{256, 512, 1024, 2048, 4096, 8192, 1048576},
		},
		MovieColorDepth = {{"16bit", "32bit"}, {16, 32}},
		DisplayColorDepth = {{"16bit", "32bit"}, {16, 32}},
	}
	return confCache
end

local function sameValue(a, b)
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) < 0.0005
	end
	if type(a) == "boolean" and type(b) == "number" then
		return (b ~= 0) == a
	end
	if type(a) == "number" and type(b) == "boolean" then
		return (a ~= 0) == b
	end
	return a == b
end

-- the display preferences a "conf" row keeps aside while the panel is open
local displayPrefs = {
	Vsync = true, SmoothLines = true, DelayedTextureDeletion = true, HighResolutionTextures = true,
	TextureColorDepth = true, MovieColorDepth = true, DisplayColorDepth = true, MaxTextureResolution = true,
}

local function confRow(pref)
	local def = confRows()[pref]
	local kept = displayPrefs[pref] and RXSettings.canApplyDisplay()
	local row = {Name = pref, Choices = def and def[1] or {}}
	row.get = function()
		if not def then
			return nil
		end
		local v = kept and prefNow(pref) or PREFSMAN:GetPreference(pref)
		for i, want in ipairs(def[2]) do
			if sameValue(want, v) then
				return i
			end
		end
		-- an enum the game gave as its number
		if type(v) == "number" and def[2][v + 1] ~= nil then
			return v + 1
		end
		return nil
	end
	row.set = function(i)
		if def and def[2][i] ~= nil then
			if kept then
				setPend(pref, def[2][i])
			else
				PREFSMAN:SetPreference(pref, def[2][i])
			end
		end
	end
	row.text = function()
		if not def then
			local v = PREFSMAN:PreferenceExists(pref) and PREFSMAN:GetPreference(pref)
			if v == "" then
				return "Auto"
			end
			return v ~= nil and tostring(v) or ""
		end
		local i = row.get()
		return i and def[1][i] or tostring(kept and prefNow(pref) or PREFSMAN:GetPreference(pref))
	end
	row.canChange = def ~= nil
	row.display = kept
	return row
end

-- the language: the installed ones, by their own names as Options shows
-- them. The preference holds the one picked; the theme switches to it when
-- the panel closes (RXSettings.applyReload).
local englishNames = {
	de = "German", en = "English", es = "Spanish", fr = "French", ja = "Japanese",
	nl = "Dutch", pl = "Polish", zh = "Chinese", ko = "Korean", ru = "Russian",
	pt = "Portuguese", it = "Italian", sv = "Swedish", fi = "Finnish", cs = "Czech",
}
local function languageRow()
	local codes = THEME:GetLanguages() or {}
	table.sort(codes, function(a, b)
		return a:lower() < b:lower()
	end)
	local labels = {}
	for i, code in ipairs(codes) do
		local eng = englishNames[code:lower()]
		if eng and THEME:HasString("NativeLanguageNames", eng) then
			labels[i] = THEME:GetString("NativeLanguageNames", eng)
		else
			labels[i] = code
		end
	end
	local row = {Name = "Language", Choices = labels}
	row.get = function()
		local cur = PREFSMAN:GetPreference("Language")
		if cur == nil or cur == "" then
			cur = THEME:GetCurLanguage()
		end
		for i, code in ipairs(codes) do
			if code:lower() == cur:lower() then
				return i
			end
		end
		return nil
	end
	row.set = function(i)
		if codes[i] then
			PREFSMAN:SetPreference("Language", codes[i])
		end
	end
	row.text = function()
		local i = row.get()
		return i and labels[i] or THEME:GetCurLanguage()
	end
	row.canChange = #codes > 1
	return row
end

-- the speed mod steps ("lua,SpeedModIncSize()" / "SpeedModIncLarge()"): in
-- Options a number with +10 / +1 / -1 / -10 beside it, so a list that picks
-- several at once; here the number itself, one up or down per press
local stepPrefs = {
	["SpeedModIncSize()"] = {pref = "SpeedIncrement", default = 1},
	["SpeedModIncLarge()"] = {pref = "SpeedIncLarge", default = 50},
}
local function stepRow(expr, name)
	local sp = stepPrefs[expr]
	local row = {Name = name, Choices = {}}
	row.get = function()
		local v = sp.default
		if ReadGamePrefFromFile(sp.pref) then
			v = tonumber(GetGamePref(sp.pref)) or sp.default
		end
		return v
	end
	row.step = function(delta)
		local v = math.max(1, math.min(999, row.get() + delta))
		WriteGamePrefToFile(sp.pref, v)
		return v
	end
	row.text = function()
		return tostring(row.get())
	end
	row.canChange = true
	return row
end

-- the screen mode, aspect, resolution and refresh rate: the same lists as
-- Options (_fallback/Scripts/03 DisplaySpecs.lua), from the kept values. A
-- change to one picks the closest fit in the ones after it, as Options does.
local RATIO_EPSILON = .044

local function specs()
	return GetDisplaySpecs()
end

local function aspectList()
	local isWindowed = prefNow("Windowed")
	local ratios
	if isWindowed then
		ratios = GetWindowAspectRatios()
	else
		local dRatios = GetDisplayAspectRatios(specs())
		ratios = dRatios[prefNow("DisplayId")] or dRatios[specs()[1]:GetId()] or {}
	end
	local labels, vals = {}, {}
	foreach_ordered(ratios, function(_, f)
		vals[#vals + 1] = f.n / f.d
		labels[#labels + 1] = tostring(f.n) .. ":" .. tostring(f.d)
	end)
	return labels, vals
end

local function resolutionList()
	local r = prefNow("DisplayAspectRatio")
	local list
	if prefNow("Windowed") then
		list = GetFeasibleWindowSizesForRatio(specs(), r)
	else
		list = GetDisplayResolutionsForRatio(specs():ById(prefNow("DisplayId")), r)
	end
	local labels, vals = {}, {}
	for _, v in ipairs(list or {}) do
		vals[#vals + 1] = v
		labels[#labels + 1] = tostring(v.w) .. "x" .. tostring(v.h)
	end
	return labels, vals
end

local function rateList()
	local labels, vals = {"Default"}, {REFRESH_DEFAULT}
	if not prefNow("Windowed") then
		local rates = GetDisplayRatesForResolution(specs():ById(prefNow("DisplayId")),
			prefNow("DisplayWidth"), prefNow("DisplayHeight"))
		for _, rt in ipairs(rates) do
			vals[#vals + 1] = math.round(rt)
			labels[#labels + 1] = tostring(math.round(rt))
		end
	end
	return labels, vals
end

-- after the mode changed: the closest aspect this mode has
local function snapAspect()
	local _, vals = aspectList()
	local cur = prefNow("DisplayAspectRatio")
	local best, dist = nil, nil
	for _, v in ipairs(vals) do
		local d = math.abs(v - cur)
		if not dist or d < dist then
			best, dist = v, d
		end
	end
	if best and dist >= RATIO_EPSILON then
		setPend("DisplayAspectRatio", best)
	end
end

-- after the mode or aspect changed: the closest resolution there is
local function snapResolution()
	local _, vals = resolutionList()
	local w, h = prefNow("DisplayWidth"), prefNow("DisplayHeight")
	local best, dist = nil, nil
	for _, v in ipairs(vals) do
		local d = math.sqrt((v.w - w) ^ 2 + (v.h - h) ^ 2)
		if not dist or d < dist then
			best, dist = v, d
		end
	end
	if best and dist > 0 then
		setPend("DisplayWidth", best.w)
		setPend("DisplayHeight", best.h)
	end
end

local function snapRate()
	local _, vals = rateList()
	local cur = prefNow("RefreshRate")
	local bestI, dist = 1, nil
	for i, v in ipairs(vals) do
		local d = math.abs(v - cur)
		if not dist or d < dist then
			bestI, dist = i, d
		end
	end
	if not dist or dist >= 10 then
		bestI = 1
	end
	if vals[bestI] ~= cur then
		setPend("RefreshRate", vals[bestI])
	end
end

-- a display row whose list follows the kept values: Choices is filled again
-- in place (the panel keeps the same table)
local function listRow(key, name, build, find, pick, after)
	local row = {Name = name, Choices = {}, display = true}
	local vals = {}
	row.refresh = function()
		local labels
		labels, vals = build()
		for i = #row.Choices, 1, -1 do
			row.Choices[i] = nil
		end
		for i, l in ipairs(labels) do
			row.Choices[i] = l
		end
	end
	row.get = function()
		return find(vals)
	end
	row.set = function(i)
		if vals[i] == nil then
			return
		end
		pick(vals[i])
		if after then
			after()
		end
		refreshDisplayRows()
	end
	row.text = function()
		local i = row.get()
		return i and row.Choices[i] or ""
	end
	row.refresh()
	row.canChange = true
	displayRows[key] = row
	return row
end

local displayBuilders = {
	DisplayMode = function()
		local row = listRow("DisplayMode", "Windowed", function()
			local labels, vals = {}, {}
			for i, d in ipairs(specs()) do
				labels[i] = d:GetName()
				vals[i] = {windowed = false, id = d:GetId()}
			end
			labels[#labels + 1] = "Windowed"
			vals[#vals + 1] = {windowed = true}
			return labels, vals
		end, function(vals)
			if prefNow("Windowed") then
				return #vals
			end
			local id = specs():ById(prefNow("DisplayId")):GetId()
			for i, v in ipairs(vals) do
				if not v.windowed and v.id == id then
					return i
				end
			end
		end, function(v)
			setPend("Windowed", v.windowed)
			if not v.windowed then
				setPend("DisplayId", v.id)
			end
		end, function()
			snapAspect()
			snapResolution()
			snapRate()
		end)
		return row
	end,
	Aspect = function()
		return listRow("Aspect", "DisplayAspectRatio", aspectList, function(vals)
			local cur = prefNow("DisplayAspectRatio")
			for i, v in ipairs(vals) do
				if math.abs(cur - v) < RATIO_EPSILON then
					return i
				end
			end
		end, function(v)
			setPend("DisplayAspectRatio", v)
		end, function()
			snapResolution()
			snapRate()
		end)
	end,
	Resolution = function()
		local row = listRow("Resolution", "DisplayResolution", resolutionList, function(vals)
			local w, h = prefNow("DisplayWidth"), prefNow("DisplayHeight")
			for i, v in ipairs(vals) do
				if v.w == w and v.h == h then
					return i
				end
			end
		end, function(v)
			setPend("DisplayWidth", v.w)
			setPend("DisplayHeight", v.h)
		end, snapRate)
		-- a size that is not in the list (set by hand) is still shown
		local text = row.text
		row.text = function()
			local s = text()
			if s == "" then
				s = tostring(prefNow("DisplayWidth")) .. "x" .. tostring(prefNow("DisplayHeight"))
			end
			return s
		end
		return row
	end,
	RefreshRate = function()
		return listRow("RefreshRate", "RefreshRate", rateList, function(vals)
			return FindValue(vals, prefNow("RefreshRate"))
		end, function(v)
			setPend("RefreshRate", v)
		end)
	end,
	FSType = function()
		return listRow("FSType", "FullscreenType", function()
			if DISPLAY:SupportsFullscreenBorderlessWindow() then
				return {THEME:GetString("OptionNames", "ExclusiveFullscreen"), THEME:GetString("OptionNames", "BorderlessWindow")},
					{false, true}
			end
			return {"Default"}, {false}
		end, function(vals)
			return FindValue(vals, prefNow("FullscreenIsBorderlessWindow") == true)
		end, function(v)
			setPend("FullscreenIsBorderlessWindow", v)
		end)
	end,
	MaxTex = function()
		local row = confRow("MaxTextureResolution")
		row.Name = "MaxTextureResolution"
		return row
	end,
}

-- a "lua,<function>()" row: the same table the Options screen gets, with its
-- LoadSelections / SaveSelections
local function luaRow(expr)
	local f = loadstring("return " .. expr)
	if not f then
		return nil
	end
	local ok, t = pcall(f)
	if not ok or type(t) ~= "table" or type(t.Choices) ~= "table" then
		return nil
	end
	local row = {Name = t.Name, Choices = t.Choices}
	row.get = function()
		local list = {}
		for i = 1, #t.Choices do
			list[i] = false
		end
		local fine = pcall(t.LoadSelections, t, list, PLAYER_1)
		if not fine then
			return nil
		end
		for i = 1, #t.Choices do
			if list[i] then
				return i
			end
		end
		return nil
	end
	row.set = function(i)
		local list = {}
		for j = 1, #t.Choices do
			list[j] = j == i
		end
		local fine, err = pcall(t.SaveSelections, t, list, PLAYER_1)
		if not fine then
			if Warn then
				Warn("settings panel: " .. tostring(t.Name) .. ": " .. tostring(err))
			end
			return
		end
		if t.NotifyOfSelection then
			pcall(t.NotifyOfSelection, t, PLAYER_1, i)
		end
	end
	row.text = function()
		local i = row.get()
		return i and tostring(t.Choices[i]) or ""
	end
	-- one choice per row only: rows that pick several at once stay in Options
	row.canChange = t.SelectType ~= "SelectMultiple"
	return row
end

-- the row behind a key: {key, Name, Choices, get(), set(i), text(),
-- canChange, menuOnly}; nil when the game does not have it
function RXSettings.row(key)
	local spec = THEME:HasMetric("ScreenOptionsRXChild", "Line" .. key)
		and THEME:GetMetric("ScreenOptionsRXChild", "Line" .. key)
	if type(spec) ~= "string" then
		return nil
	end
	local row
	local kind, what = spec:match("^(%a+),(.+)$")
	if displayBuilders[key] and RXSettings.canApplyDisplay() then
		local ok, r = pcall(displayBuilders[key])
		if ok then
			row = r
		elseif Warn then
			Warn("settings panel: " .. key .. ": " .. tostring(r))
		end
	end
	if row then
		-- built above
	elseif kind == "conf" and what == "Language" then
		row = languageRow()
	elseif kind == "conf" then
		row = confRow(what)
	elseif kind == "lua" and stepPrefs[what] then
		local base = luaRow(what)
		row = stepRow(what, base and base.Name or key)
	elseif kind == "lua" then
		row = luaRow(what)
	end
	if not row then
		return nil
	end
	row.key = key
	row.needsReload = needsReload[key] == true
	-- loading song select again could leave a multiplayer room
	row.mpLocked = row.needsReload or (shapeKeys[key] == true and row.display == true)
	row.menuOnly = RXSettings.menuOnly(key)
	if row.menuOnly then
		row.canChange = false
	end
	return row
end

-- the row's title and the line on what it does, as Options shows them
function RXSettings.rowTitle(row)
	local name = row.Name or row.key
	local s = name
	if THEME:HasString("OptionTitles", name) then
		s = THEME:GetString("OptionTitles", name)
	end
	s = tostring(s):gsub("\\n", " "):gsub("\n", " "):gsub("^%s+", ""):gsub("%s+$", "")
	return s
end

function RXSettings.rowExplanation(row)
	local name = row.Name or row.key
	if THEME:HasString("OptionExplanations", name) then
		return THEME:GetString("OptionExplanations", name)
	end
	return ""
end

-- the big title of a group's Options screen (_fallback/Scripts/04 RXOptions.lua)
function rxoThemeTitle(name)
	local id = (name or ""):match("^ScreenOptionsRX(.+)$")
	if id and RXSettings.group(id) then
		return string.upper(RXSettings.title(id))
	end
	if name == "ScreenOptionsInputSub" then
		return "INPUT"
	end
end
