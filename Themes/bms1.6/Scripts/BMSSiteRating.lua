-- The player's rating as the ranking site shows it on Players and on the
-- profile ("Good enough rating"): Etterna style from every clear (the
-- BMSAggregateRating in BMSClearCalc.lua, on the linear scale, shown in ★),
-- each chart at its best lamp (Hard value for FC / EX HARD / HARD, Easy
-- value for CLEAR / EASY), from the site's /calcrating.json and the best
-- lamps in /api/players, the same way public/app.js playerRating() does it
-- with every table on. Asked once per song select visit; the answer comes
-- as the BMSSiteRatingLoaded message.
--
-- By default the footer shows the same rating worked out from this
-- computer's scores (S.localRating): the best lamp of every 7k chart played
-- with BMS rules, its Easy / Hard value from calcrating.json on this computer,
-- else the game's clear calc, and the same Etterna-style rating. The site's
-- number is asked for and shown only while the Profile window's SITE switch
-- (BMSProfileSite) is on.

BMSSiteRating = BMSSiteRating or {}
local S = BMSSiteRating
-- unranked: 7k charts in no table, rated by the game's clear calc (/api/unranked-calc)
local TABLES = {insane = true, satellite = true, stella = true, overjoy = true, delay = true, delayjoy = true, dystopia = true, ude = true, gachimijoy = true, unranked = true}

-- chart key -> {easy, hard}, read with a pattern (the file is big)
local function parseCalc(body)
	local gr = {}
	for k, e, h in (body or ""):gmatch('"([^"]+)":%[(%-?[%d%.eE%-]+),(%-?[%d%.eE%-]+)%]') do
		gr[k] = {tonumber(e), tonumber(h)}
	end
	return gr
end

local function inTables(tbls)
	for t in tostring(tbls or ""):gmatch("[^,]+") do
		if TABLES[t] then
			return true
		end
	end
	return false
end

local function compute(best)
	local vals = {}
	for _, b in ipairs(best or {}) do
		local key, lamp, tbls = b[1], tonumber(b[2]), b[3]
		local g = S.calc and S.calc[key]
		if g and lamp and lamp >= 1 and lamp <= 5 and inTables(tbls) then
			vals[#vals + 1] = lamp <= 3 and g[2] or g[1]
		end
	end
	if #vals == 0 or not BMSAggregateRating then
		return nil
	end
	return (BMSAggregateRating(vals))
end

---------------------------------------------------------------------------
-- the local rating
---------------------------------------------------------------------------

local GR_FILE = "/leaderboard/site/public/calcrating.json"
-- the copy the Recommend window downloads (a plain install has no site folder)
local GR_CACHE = "/Save/BMSCache/calcrating.json"
local function readGR(path)
	local out = {}
	local f = RageFileUtil.CreateRageFile()
	if f:Open(path, 1) then
		local str = f:Read() or ""
		f:Close()
		if BMSCalcFileCurrent and not BMSCalcFileCurrent(str) then
			str = ""
		end
		for k, e, h in str:gmatch('"([^"]+)":%[(-?[%d%.]+),(-?[%d%.]+)%]') do
			out[k] = {tonumber(e), tonumber(h)}
		end
	end
	f:destroy()
	return out
end
-- chart key -> {easy, hard} from the site's file on this computer, else the
-- downloaded copy (shared with the Profile window: the same global)
local function loadGR()
	if BMSGoodRatingFile then
		return BMSGoodRatingFile
	end
	local out = readGR(GR_FILE)
	if not next(out) then
		out = readGR(GR_CACHE)
	end
	BMSGoodRatingFile = out
	return out
end

-- a chart calcrating.json has no rating for (an unranked chart): the game
-- calc's numbers from Save/BMSCache/gamecalc.txt (Scripts/BMSCalcCache.lua in
-- _fallback). The calc itself never runs here: it ran for every such chart
-- on the first song select of a game and stalled the screen. A chart not
-- worked out yet is handed to the background job and counts once it is done
-- (BMSGameCalcDone refreshes the rating).
local function chartGR(ck)
	local v = loadGR()[ck]
	if v then
		return v
	end
	local g = BMSGameCalcGet and BMSGameCalcGet(ck)
	if g then
		if g[1] and g[2] then
			return {g[1], g[2]}
		end
		return nil
	end
	if BMSGameCalcQueue then
		BMSGameCalcQueue(ck)
	end
	return nil
end

-- for BMSMPInfo.lua (other players' ratings in multiplayer)
S.goodRatings = loadGR

function S.computeLocal()
	if not (SCOREMAN and getBestBMSLamp) then
		return nil
	end
	local vals, seen = {}, {}
	SCOREMAN:SortRecentScoresForGame()
	local n = 1
	local hs = SCOREMAN:GetRecentScoreForGame(n)
	while hs do
		local ck = hs:GetChartKey()
		if not seen[ck] and not (isO2JamScore and isO2JamScore(hs)) then
			seen[ck] = true
			local steps = SONGMAN:GetStepsByChartKey(ck)
			if steps and steps:GetStepsType() == "StepsType_Kb7_Single" then
				local lamp = getBestBMSLamp(ck)
				if lamp and lamp >= 1 and lamp <= 5 then
					local g = chartGR(ck)
					local v = g and (lamp <= 3 and g[2] or g[1])
					if v then
						vals[#vals + 1] = v
					end
				end
			end
		end
		n = n + 1
		hs = SCOREMAN:GetRecentScoreForGame(n)
	end
	if #vals == 0 or not BMSAggregateRating then
		return nil, 0
	end
	return (BMSAggregateRating(vals)), #vals
end

---------------------------------------------------------------------------
-- the local rating of every profile, kept in a file so the profile select
-- screen can show it before a profile is loaded (its scores are not read
-- yet there). One line per profile: guid, rating, rated clears.
---------------------------------------------------------------------------

local PROFILE_FILE = "/Save/BMSCache/profileratings.txt"

local function readProfiles()
	local out = {}
	local f = RageFileUtil.CreateRageFile()
	if f:Open(PROFILE_FILE, 1) then
		local str = f:Read() or ""
		f:Close()
		for g, r, n in str:gmatch("([^\t\n]+)\t([^\t\n]*)\t([^\t\n]*)") do
			out[g] = {rating = tonumber(r), clears = tonumber(n) or 0}
		end
	end
	f:destroy()
	return out
end

-- {rating, clears} of a profile (a Profile object), nil before its first song select
function S.profileRating(profile)
	local ok, g = pcall(function() return profile:GetGUID() end)
	if not ok or not g or g == "" then
		return nil
	end
	S.profileCache = S.profileCache or readProfiles()
	return S.profileCache[g]
end

local function storeProfile(v, n)
	local ok, g = pcall(function() return PROFILEMAN:GetProfile(PLAYER_1):GetGUID() end)
	if not ok or not g or g == "" then
		return
	end
	local all = readProfiles()
	local old = all[g]
	if old and old.rating == v and old.clears == (n or 0) then
		return
	end
	all[g] = {rating = v, clears = n or 0}
	S.profileCache = all
	local lines = {}
	for k, e in pairs(all) do
		lines[#lines + 1] = string.format("%s\t%s\t%d", k, e.rating and string.format("%.4f", e.rating) or "", e.clears or 0)
	end
	local f = RageFileUtil.CreateRageFile()
	if f:Open(PROFILE_FILE, 2) then
		f:Write(table.concat(lines, "\n") .. "\n")
		f:Close()
	end
	f:destroy()
end

local function done()
	MESSAGEMAN:Broadcast("BMSSiteRatingLoaded", {rating = S.rating})
end

-- only this player's lamps (?name=): the whole Players list reads every play
-- of every player from the site's database (an older site ignores ?name and
-- sends the whole list, which still works)
local function askPlayers(name)
	DLMAN:BMSRequest("GET", "/api/players", {name = name}, function(status, body)
		if status ~= 200 then
			return
		end
		local ok, data = pcall(BMSRanking.json, body)
		if not ok or type(data) ~= "table" then
			return
		end
		local list = data.players or data
		local me = string.lower(name)
		for _, p in ipairs(list) do
			if type(p) == "table" and string.lower(tostring(p.name)) == me then
				S.rating = compute(p.best)
				S.name = name
				done()
				return
			end
		end
	end)
end

-- work out the local rating again (no site request)
function S.refreshLocal()
	local t0 = GetTimeSinceStart()
	local ok, v, n = pcall(S.computeLocal)
	Trace(string.format("BMSSiteRating: local rating worked out in %.1f ms", (GetTimeSinceStart() - t0) * 1000))
	S.localRating = ok and v or nil
	if ok then
		pcall(storeProfile, v, n)
	end
	done()
end

-- work out the local rating, and ask the site again when SITE is on (the
-- cached value stays shown until it answers)
function S.refresh()
	S.refreshLocal()
	if not (BMSRanking and BMSRanking.loggedIn and BMSRanking.loggedIn()) then
		return
	end
	local name = BMSRanking.name()
	if name == "" then
		return
	end
	if S.name ~= name then
		S.rating = nil
	end
	-- once per game start: after a calc update, send the unranked charts' ratings again
	if BMSRanking.resendCalc then
		BMSRanking.resendCalc()
	end
	if not BMSProfileSite then
		return
	end
	-- the unranked charts' ratings change as people play them: asked every time,
	-- calcrating.json wins where both have a chart
	local function withUnranked()
		DLMAN:BMSRequest("GET", "/api/unranked-calc", {}, function(status, body)
			S.calc = {}
			if status == 200 then
				for k, v in pairs(parseCalc(body)) do
					S.calc[k] = v
				end
			end
			for k, v in pairs(S.base) do
				S.calc[k] = v
			end
			askPlayers(name)
		end)
	end
	if S.base then
		withUnranked()
		return
	end
	DLMAN:BMSRequest("GET", "/calcrating.json", {}, function(status, body)
		if status ~= 200 then
			return
		end
		S.base = parseCalc(body)
		withUnranked()
	end)
end

-- "12.34": the local rating, the site's while SITE is on ("-" before the
-- site answered); "-" with no rated clears
function S.text()
	local v = S.localRating
	if BMSProfileSite then
		v = S.rating
	end
	if v == nil then
		return "-"
	end
	return string.format("%.2f", v)
end
