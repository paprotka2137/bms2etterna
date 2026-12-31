-- res extensa: SV (the Shift play options): the notes speed up and slow
-- down with the chart's BPM changes and stand still on its stops, as in
-- O2Jam and BMS (user asked 2026-12-29). Off by default.
--
-- How: the player's C-mod stays what it is (Preferred and Stage levels, so
-- the score's modifiers, the profile and the ranking never see SV). While a
-- chart plays, only the Song and Current levels (what the note field draws
-- with) get an X-mod of C / (main BPM x rate): at the chart's main BPM, the
-- one it spends the longest at, the notes move as fast as the C-mod would,
-- faster on higher BPMs, slower on lower ones and not at all on a stop.
-- Leaving gameplay (or the chart preview) puts the C-mod back on those two.
-- X-mod and M-mod already scroll with the BPM: SV leaves them alone.
--
-- The setting is playerConfig's ScrollChanges (per profile, all key modes).

local function cfg()
	return playerConfig:get_data(pn_to_profile_slot(PLAYER_1))
end

-- O2Jam charts have SV on whatever is picked here (the game does that itself,
-- BMS/O2JamSV.h)
function isBMSSVForced()
	return O2JamForcesSV ~= nil and O2JamForcesSV()
end

function getBMSSV()
	if isBMSSVForced() then
		return true
	end
	return cfg().ScrollChanges == true
end

function setBMSSV(on)
	cfg().ScrollChanges = on and true or false
	playerConfig:set_dirty(pn_to_profile_slot(PLAYER_1))
	playerConfig:save(pn_to_profile_slot(PLAYER_1))
	MESSAGEMAN:Broadcast("BMSOptionChanged", {kind = "SV"})
end

function changeBMSSV(delta)
	if isBMSSVForced() then
		return
	end
	if (delta or 1) % 2 == 1 then
		setBMSSV(not getBMSSV())
	end
end

-- "C", "X" or "M": the kind of speed the player picked
function getBMSSpeedKind()
	local po = GAMESTATE:GetPlayerState():GetPlayerOptions("ModsLevel_Preferred")
	if po:CMod() then
		return "C"
	elseif po:MMod() then
		return "M"
	end
	return "X"
end

-- the BPM the chart spends the most time at between its first and its last
-- note (stops not counted), per chart
local mainBPMCache = {}
function getBMSMainBPM(steps)
	if not steps then
		return nil
	end
	local key = steps:GetChartKey()
	if key ~= "" and mainBPMCache[key] then
		return mainBPMCache[key]
	end
	local td = steps:GetTimingData()
	local segs = td:GetBPMsAndTimes(true) or {}
	local first = td:GetBeatFromElapsedTime(steps:GetFirstSecond())
	local last = td:GetBeatFromElapsedTime(steps:GetLastSecond())
	local time = {}
	for i, s in ipairs(segs) do
		local from = math.max(s[1], first)
		local to = math.min(segs[i + 1] and segs[i + 1][1] or last, last)
		local bpm = s[2]
		if bpm and bpm > 0 and to > from then
			local b = math.floor(bpm * 1000 + 0.5) / 1000
			time[b] = (time[b] or 0) + (to - from) * 60 / bpm
		end
	end
	local main, most = nil, -1
	for b, t in pairs(time) do
		if t > most or (t == most and b > main) then
			main, most = b, t
		end
	end
	main = main or td:GetBPMAtBeat(first)
	if not main or main <= 0 then
		main = 120
	end
	if key ~= "" then
		mainBPMCache[key] = main
	end
	return main
end

-- the X-mod SV draws the chart with, nil when SV has nothing to do (off, no
-- chart, an X-mod or M-mod player). from: the level holding the player's own
-- speed (Stage in gameplay, Preferred in song select).
function getBMSSVXMod(steps, rate, from)
	if not getBMSSV() or not steps then
		return nil
	end
	local po = GAMESTATE:GetPlayerState():GetPlayerOptions(from or "ModsLevel_Stage")
	local c = po:CMod()
	if not c then
		return nil
	end
	return c / (getBMSMainBPM(steps) * (rate or 1))
end

-- puts the X-mod on the Song and Current levels when it is not there yet;
-- true when SV is in use
function applyBMSSV(steps, rate, from)
	local x = getBMSSVXMod(steps, rate, from)
	if not x then
		return false
	end
	local ps = GAMESTATE:GetPlayerState()
	for _, lvl in ipairs({"ModsLevel_Song", "ModsLevel_Current"}) do
		local po = ps:GetPlayerOptions(lvl)
		local cur = (not po:CMod() and not po:MMod()) and po:XMod() or nil
		if not cur or math.abs(cur - x) > 1e-5 then
			po:XMod(x)
		end
	end
	return true
end

-- the player's own speed back on the Song and Current levels
function restoreBMSSV(from)
	local ps = GAMESTATE:GetPlayerState()
	local c = ps:GetPlayerOptions(from or "ModsLevel_Stage"):CMod()
	if not c then
		return
	end
	for _, lvl in ipairs({"ModsLevel_Song", "ModsLevel_Current"}) do
		local po = ps:GetPlayerOptions(lvl)
		if not po:CMod() or math.abs(po:CMod() - c) > 1e-5 then
			po:CMod(c)
		end
	end
end

-- the speed the notes move at right now in C-mod numbers (the lane cover's
-- green number), nil when SV is not in use
function getBMSSVSpeedNow(bpm)
	local po = GAMESTATE:GetPlayerState():GetPlayerOptions("ModsLevel_Current")
	local stage = GAMESTATE:GetPlayerState():GetPlayerOptions("ModsLevel_Stage")
	if not getBMSSV() or not stage:CMod() or po:CMod() or po:MMod() then
		return nil
	end
	return po:XMod() * bpm
end
