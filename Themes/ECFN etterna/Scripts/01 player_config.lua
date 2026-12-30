local defaultGameplayCoordinates = {
	-- 7k O2Jam pills; -1 = under the combo
	O2JamPillsX = -1,
	O2JamPillsY = -1,
	JudgeX = 0,
	JudgeY = 40,
	ComboX = 30,
	ComboY = -20,
	ErrorBarX = SCREEN_CENTER_X,
	ErrorBarY = SCREEN_CENTER_Y + 53,
	TargetTrackerX = SCREEN_CENTER_X + 26,
	TargetTrackerY = SCREEN_CENTER_Y + 30,
	MiniProgressBarX = SCREEN_CENTER_X + 44,
	MiniProgressBarY = SCREEN_CENTER_Y + 34,
	FullProgressBarX = SCREEN_CENTER_X,
	FullProgressBarY = 20,
	JudgeCounterX = SCREEN_CENTER_X -200,
	JudgeCounterY = SCREEN_CENTER_Y,
	DisplayPercentX = SCREEN_CENTER_X - 170,
	DisplayPercentY = SCREEN_CENTER_Y - 60,
	DisplayMeanX = SCREEN_CENTER_X - 170,
	DisplayMeanY = SCREEN_CENTER_Y - 75,
	NPSDisplayX = 5,
	NPSDisplayY = SCREEN_BOTTOM - 175,
	NPSGraphX = 0,
	NPSGraphY = SCREEN_BOTTOM - 163,
	NotefieldX = 0,
	NotefieldY = 0,
	ProgressBarPos = 1,
	LeaderboardX = 0,
	LeaderboardY = SCREEN_HEIGHT / 10,
	ReplayButtonsX = SCREEN_WIDTH - 45,
	ReplayButtonsY = SCREEN_HEIGHT / 2 - 100,
	LifeP1X = 178,
	LifeP1Y = 10,
	LifeP1Rotation = 0,
	PracticeCDGraphX = 10,
	PracticeCDGraphY = 85,
	BPMTextX = SCREEN_CENTER_X,
	BPMTextY = SCREEN_BOTTOM - 20,
	MusicRateX = SCREEN_CENTER_X,
	MusicRateY = SCREEN_BOTTOM - 10,
	-- 7k lane order display; -1 = next to the bottom right of the notefield
	LaneOrderX = -1,
	LaneOrderY = -1,
	-- 7k ECFN score graph (pacemaker); -1 = right of the notefield
	PacemakerX = -1,
	PacemakerY = -1,
	-- 7k BMS style progress (bmsprogress.lua); -1 = by the notefield
	BMSSongInfoX = -1,
	BMSSongInfoY = -1,
	BMSProgressX = -1,
	BMSProgressY = -1
}

local defaultGameplaySizes = {
	O2JamPillsZoom = 1.0, -- 7k O2Jam pills
	JudgeZoom = 1.0,
	ComboZoom = 0.6,
	ErrorBarWidth = 240,
	ErrorBarHeight = 10,
	TargetTrackerZoom = 0.4,
	FullProgressBarWidth = 1.0,
	FullProgressBarHeight = 1.0,
	DisplayPercentZoom = 1,
	DisplayMeanZoom = 1,
	NPSDisplayZoom = 0.4,
	NPSGraphWidth = 1.0,
	NPSGraphHeight = 1.0,
	NotefieldWidth = 1.0,
	NotefieldHeight = 1.0,
	NotefieldSpacing = 0.0,
	NotefieldNoteWidth = 1.0, -- the notes (lanes follow the width), on top of the notefield's size
	NotefieldNoteHeight = 1.0,
	NotefieldGap = 0.0, -- DP / 10K: gap between the 1P and 2P halves, pixels
	LeaderboardWidth = 1.0,
	LeaderboardHeight = 1.0,
	LeaderboardSpacing = 0.0,
	ReplayButtonsZoom = 1.0,
	ReplayButtonsSpacing = 0.0,
	LifeP1Width = 1.0,
	LifeP1Height = 1.0,
	PracticeCDGraphWidth = 0.8,
	PracticeCDGraphHeight = 1,
	MusicRateZoom = 1.0,
	LaneOrderZoom = 1.0, -- 7k lane order display
	PacemakerZoom = 1.0, -- 7k ECFN score graph
	BMSSongInfoZoom = 1.0, -- 7k BMS style song info
	BMSProgressWidth = 8, -- 7k BMS style progress bar, pixels
	BMSProgressHeight = 300,
	BPMTextZoom = 1.0
}

local defaultConfig = {
	ScreenFilter = 1,
	JudgeType = 1,
	AvgScoreType = 0,
	GhostScoreType = 1,
	DisplayPercent = true,
	DisplayMean = false,
	TargetTracker = true,
	TargetGoal = 93,
	TargetTrackerMode = 0, -- 0: set percent, 1: pb, 2: pb (replay)
	PacemakerGraph = true, -- 7k: ECFN score graph next to the notefield
	PacemakerTarget = "GOAL", -- 7k: A- .. AAA+, MAX, NEXT, MYBEST, GOAL (TargetGoal %)
	PacemakerRival = "", -- 7k: a rival's nick: pace against their best EX on the chart ("" = off)
	JudgeCounter = true,
	-- shown in gameplay, turned on and off in Customize Gameplay
	ShowLifeBar = true,
	ShowBPM = true,
	ShowMusicRate = true,
	ShowLaneOrder = true,
	ShowO2JamPills = true,
	ShowBMSSongInfo = true,
	ShowBMSProgress = true,
	ErrorBar = 1,
	leaderboardEnabled = false,
	PlayerInfo = true,
	FullProgressBar = true,
	MiniProgressBar = true,
	ProgressBarStyle = 0, -- 7k: 0 Etterna bars, 1 BMS song info + vertical bar
	LaneCover = 0, -- soon to be changed to: 0=off, 1=sudden, 2=hidden
	LaneCoverHeight = 10,
	NPSDisplay = true,
	NPSGraph = false,
	CBHighlight = false,
	OneShotMirror = false,
	JudgmentText = true,
	JudgmentSkin = "", -- 7k: folder in JudgmentSkins/, "" for the LR2 style text
	ComboSkin = "", -- 7k: folder in ComboSkins/ (digits after the judgment), "" for text
	ComboText = true,
	-- DP / 10K: judgment and combo under the side the note was on (on for new
	-- players; configs saved before DefaultsVersion keep theirs, see load)
	SplitJudgment = true,
	-- 7k: 0 the Etterna combo (number + COMBO), 1 BMS style (the number right
	-- after the judgment, flashing with it, like LR2)
	ComboStyle = 0,
	ReceptorSize = 100,
	-- res extensa: ReceptorSize, LaneCover and LaneCoverHeight per key mode (getCurrentKeyMode);
	-- the fields above hold the current key mode's, syncKeyModeSettings swaps them. set: the
	-- key mode has its own values yet (one never played starts with the current ones)
	-- JudgmentSkin and ComboSkin go per key mode too (Scripts/KeyModeSettings.lua). DP
	-- ("16K") has its own defaults for new players: 60% receptors, the LR2 judgment
	-- and combo; the lane cover still comes from the key mode played before.
	KeyModeSettingsKM = "7K",
	KeyModeSettings = {
		["7K"] = {set = false, ReceptorSize = 100, LaneCover = 0, LaneCoverHeight = 10},
		["9K"] = {set = false, ReceptorSize = 100, LaneCover = 0, LaneCoverHeight = 10},
		["10K"] = {set = false, ReceptorSize = 100, LaneCover = 0, LaneCoverHeight = 10},
		["16K"] = {set = true, ReceptorSize = 60, JudgmentSkin = "LR2 default", ComboSkin = "LR2 default"},
	},
	ErrorBarCount = 30,
	BackgroundType = 1,
	UserName = "",
	PasswordToken = "",
	CustomizeGameplay = false,
	-- res extensa: the DP gap default (DP_DEFAULT_GAP) was put into configs
	-- saved before it existed, once
	DPGapDefaulted = false,
	-- res extensa: 1 = made with the new player defaults (downscroll comes from
	-- the program, DP's above, Split Judgment on); configs saved before it get 0
	-- and keep what they had (see playerConfig.load)
	DefaultsVersion = 1,
	-- ECFN etterna: a new player starts on the res-extensa noteskin (see
	-- LoadProfileCustom); true once that was decided for this profile
	NoteSkinDefaulted = false,
	CustomEvaluationWindowTimings = false,
	PracticeMode = false,
	GameplayXYCoordinates = {
		["3K"] = DeepCopy(defaultGameplayCoordinates),
		["4K"] = DeepCopy(defaultGameplayCoordinates),
		["5K"] = DeepCopy(defaultGameplayCoordinates),
		["6K"] = DeepCopy(defaultGameplayCoordinates),
		["7K"] = DeepCopy(defaultGameplayCoordinates),
		["8K"] = DeepCopy(defaultGameplayCoordinates),
		["9K"] = DeepCopy(defaultGameplayCoordinates),
		["10K"] = DeepCopy(defaultGameplayCoordinates),
		["12K"] = DeepCopy(defaultGameplayCoordinates),
		["14K"] = DeepCopy(defaultGameplayCoordinates),
		["16K"] = DeepCopy(defaultGameplayCoordinates)
	},
	GameplaySizes = {
		["3K"] = DeepCopy(defaultGameplaySizes),
		["4K"] = DeepCopy(defaultGameplaySizes),
		["5K"] = DeepCopy(defaultGameplaySizes),
		["6K"] = DeepCopy(defaultGameplaySizes),
		["7K"] = DeepCopy(defaultGameplaySizes),
		["8K"] = DeepCopy(defaultGameplaySizes),
		["9K"] = DeepCopy(defaultGameplaySizes),
		["10K"] = DeepCopy(defaultGameplaySizes),
		["12K"] = DeepCopy(defaultGameplaySizes),
		["14K"] = DeepCopy(defaultGameplaySizes),
		["16K"] = DeepCopy(defaultGameplaySizes)
	}
}

-- DP 14K is 16 lanes of 64px (scratch on each side), wider than the screen
-- at full size
defaultConfig.GameplaySizes["16K"].NotefieldWidth = 0.75
-- DP 14K starts with a gap between the 1P and the 2P side (pixels, Customize
-- Gameplay > Notefield > Gap); 0.75 x (16 x 64 + 2 x 32 wide scratch) + 32
-- still fits a 16:9 screen
DP_DEFAULT_GAP = 32
defaultConfig.GameplaySizes["16K"].NotefieldGap = DP_DEFAULT_GAP

function getDefaultGameplaySize(obj)
	return defaultGameplaySizes[obj]
end

function getDefaultGameplayCoordinate(obj)
	return defaultGameplayCoordinates[obj]
end

-- create the playerConfig global
playerConfig = create_setting("playerConfig", "playerConfig.lua", defaultConfig, -1)

-- shadow settings_mt.load to do several things:
--	load missing values from default
--	load missing values for the current keymode from the 4k config
--	load missing values for the current slot from the global slot
local tmp2 = playerConfig.load
playerConfig.load = function(self, slot)
	-- redefinition of force_table_elements_to_match_type to let settings_system
	-- completely ignore the format of the table if it changed dramatically between versions
	-- this lets us introduce backwards/forwards compatibility
	local tmp = force_table_elements_to_match_type
	force_table_elements_to_match_type = function()
	end

	local x = create_setting("playerConfig", "playerConfig.lua", {}, -1)
	x = x:load(slot)
	local coords = x.GameplayXYCoordinates
	local sizes = x.GameplaySizes
	if sizes and not sizes["4K"] then
		defaultConfig.GameplaySizes["3K"] = sizes
		defaultConfig.GameplaySizes["4K"] = sizes
		defaultConfig.GameplaySizes["5K"] = sizes
		defaultConfig.GameplaySizes["6K"] = sizes
		defaultConfig.GameplaySizes["7K"] = sizes
		defaultConfig.GameplaySizes["8K"] = sizes
		defaultConfig.GameplaySizes["9K"] = sizes
		defaultConfig.GameplaySizes["10K"] = sizes
		defaultConfig.GameplaySizes["12K"] = sizes
		defaultConfig.GameplaySizes["14K"] = sizes
		defaultConfig.GameplaySizes["16K"] = sizes

	end
	if coords and not coords["4K"] then
		defaultConfig.GameplayXYCoordinates["3K"] = coords
		defaultConfig.GameplayXYCoordinates["4K"] = coords
		defaultConfig.GameplayXYCoordinates["5K"] = coords
		defaultConfig.GameplayXYCoordinates["6K"] = coords
		defaultConfig.GameplayXYCoordinates["7K"] = coords
		defaultConfig.GameplayXYCoordinates["8K"] = coords
		defaultConfig.GameplayXYCoordinates["9K"] = coords
		defaultConfig.GameplayXYCoordinates["10K"] = coords
		defaultConfig.GameplayXYCoordinates["12K"] = coords
		defaultConfig.GameplayXYCoordinates["14K"] = coords
		defaultConfig.GameplayXYCoordinates["16K"] = coords
	end
	force_table_elements_to_match_type = tmp
	local data = tmp2(self, slot)
	-- res extensa: a config saved before the new player defaults (no
	-- DefaultsVersion in its file) keeps what it had: the fields it lacks were
	-- just filled from the new defaults, they get the old ones back. Split
	-- Judgment was off; a key mode it never had stays unset (it starts with
	-- the current values, as before); the judgment and combo skin, global
	-- before, go to every key mode as they are now.
	if type(data) == "table" and type(x) == "table" and next(x) ~= nil and x.DefaultsVersion == nil then
		if x.SplitJudgment == nil then
			data.SplitJudgment = false
		end
		local rawKM = type(x.KeyModeSettings) == "table" and x.KeyModeSettings or {}
		for km, kms in pairs(type(data.KeyModeSettings) == "table" and data.KeyModeSettings or {}) do
			if type(kms) == "table" then
				local r = rawKM[km]
				if type(r) ~= "table" then
					kms.set = false
				end
				if type(r) ~= "table" or r.ReceptorSize == nil then
					kms.ReceptorSize = tonumber(data.ReceptorSize) or 100
				end
				if type(r) ~= "table" or r.JudgmentSkin == nil then
					kms.JudgmentSkin = data.JudgmentSkin
				end
				if type(r) ~= "table" or r.ComboSkin == nil then
					kms.ComboSkin = data.ComboSkin
				end
			end
		end
		data.DefaultsVersion = 0
		self:set_dirty(slot)
	end
	-- ECFN etterna: a config saved before NoteSkinDefaulted keeps its noteskin
	if type(data) == "table" and type(x) == "table" and next(x) ~= nil and x.NoteSkinDefaulted == nil then
		data.NoteSkinDefaulted = true
		self:set_dirty(slot)
	end
	-- configs saved before the DP gap default had 0 there: give them the
	-- default once (a gap set in Customize Gameplay later is kept, 0 too)
	if type(data) == "table" and not data.DPGapDefaulted then
		local dp = data.GameplaySizes and data.GameplaySizes["16K"]
		if dp and (dp.NotefieldGap or 0) == 0 then
			dp.NotefieldGap = DP_DEFAULT_GAP
		end
		data.DPGapDefaulted = true
		self:set_dirty(slot)
	end
	return data
end
playerConfig:load()

function LoadProfileCustom(profile, dir)
	local players = GAMESTATE:GetEnabledPlayers()
	local playerProfile
	local pn
	for k, v in pairs(players) do
		playerProfile = PROFILEMAN:GetProfile(v)
		if playerProfile:GetGUID() == profile:GetGUID() then
			pn = v
		end
	end

	if pn then
		local conf = playerConfig:load(pn_to_profile_slot(pn))
		defaultNewPlayerNoteSkin(pn, profile, dir, conf)
	end
end

-- ECFN etterna: the theme's noteskin default is still DivideByZero (the
-- _fallback metric), and the game does not save the default noteskin in a
-- profile's modifiers, so changing that metric would move every player who
-- never picked a noteskin. Instead a new player gets res-extensa written
-- into their options once, on their first profile load in this theme (the
-- profile then saves it like a noteskin they picked). New: no config of this
-- theme yet, no other theme's settings in the profile folder and no song
-- played; everyone else keeps what they had.
local NEW_PLAYER_NOTESKIN = "res-extensa"
function defaultNewPlayerNoteSkin(pn, profile, dir, conf)
	if type(conf) ~= "table" or conf.NoteSkinDefaulted ~= false then
		return
	end
	local slot = pn_to_profile_slot(pn)
	conf.NoteSkinDefaulted = true
	playerConfig:set_dirty(slot)
	local fresh = true
	pcall(function()
		if (profile:GetTotalNumSongsPlayed() or 0) > 0 or (profile:GetTotalSessions() or 0) > 0 then
			fresh = false
		end
	end)
	local own = THEME:GetRealThemeDisplayName() .. "_settings"
	for _, d in ipairs(FILEMAN:GetDirListing(dir, true, false) or {}) do
		if d:sub(-9) == "_settings" and d ~= own then
			fresh = false
		end
	end
	if not fresh or not NOTESKIN:DoesNoteSkinExist(NEW_PLAYER_NOTESKIN) then
		return
	end
	local po = GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Preferred")
	if po:NoteSkin() ~= THEME:GetMetric("Common", "DefaultNoteSkinName") then
		return
	end
	GAMESTATE:ApplyPreferredModifiers(pn, NEW_PLAYER_NOTESKIN)
end

function SaveProfileCustom(profile, dir)
	local players = GAMESTATE:GetEnabledPlayers()
	local playerProfile
	local pn
	for k, v in pairs(players) do
		playerProfile = PROFILEMAN:GetProfile(v)
		if playerProfile:GetGUID() == profile:GetGUID() then
			pn = v
		end
	end

	if pn then
		playerConfig:set_dirty(pn_to_profile_slot(pn))
		playerConfig:save(pn_to_profile_slot(pn))
	end
end
