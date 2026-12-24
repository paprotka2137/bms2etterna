-- Multiplayer: the BMS rating and the O2rating of other players, for the
-- lobby's room preview and the room's player cards. Worked out the same way
-- as the site's Players page: the player's best lamps from /api/players
-- (?name=, only that player), each chart's Easy / Hard value from
-- calcrating.json (the copy BMSSiteRating reads), BMSAggregateRating; the
-- O2rating is the O2Jam calc level of their 8th hardest O2Jam clear (the
-- site's /o2calc.json, asked once a game). Each name is asked at most once
-- every few minutes; answers come as the BMSMPInfoLoaded message.

BMSMPInfo = BMSMPInfo or {cache = {}, pending = {}}
local M = BMSMPInfo
local KEEP = 300 -- seconds an answer is kept
local O2TOP = 8
local TABLES = {insane = true, satellite = true, stella = true, overjoy = true, delay = true, delayjoy = true, dystopia = true, ude = true, gachimijoy = true, unranked = true}

local function has(tbls, want)
	for t in tostring(tbls or ""):gmatch("[^,]+") do
		if want[t] then
			return true
		end
	end
	return false
end
local O2SET = {o2jam = true}

-- chart key -> O2Jam calc level, from the site (nil until it answers)
local function askO2()
	if M.o2 or M.o2pending or not (DLMAN and DLMAN.BMSRequest) then
		return
	end
	M.o2pending = true
	local out = {}
	local function read(status, body)
		if status == 200 then
			for k, v in (body or ""):gmatch('"([XO]%x+)":(%-?[%d%.]+)') do
				out[k] = out[k] or tonumber(v)
			end
		end
	end
	DLMAN:BMSRequest("GET", "/o2calc.json", {}, function(status, body)
		read(status, body)
		-- the charts the file doesn't have, rated by the site
		DLMAN:BMSRequest("GET", "/api/o2-levels", {}, function(status2, body2)
			read(status2, body2)
			M.o2pending = false
			M.o2 = out
			-- O2ratings worked out before the levels came are worked out again
			for _, e in pairs(M.cache) do
				if e.best then
					e.o2 = M.o2Rating(e.best)
				end
			end
			MESSAGEMAN:Broadcast("BMSMPInfoLoaded", {})
		end)
	end)
end

local function o2Level(ck)
	local v = M.o2 and M.o2[ck]
	if v then
		return v
	end
	local steps = SONGMAN and SONGMAN:GetStepsByChartKey(ck)
	if steps and steps.GetO2JamLevel then
		local ok, l = pcall(function() return steps:GetO2JamLevel() end)
		if ok and type(l) == "number" and l > 0 then
			return l
		end
	end
	return nil
end

function M.o2Rating(best)
	local xs = {}
	for _, b in ipairs(best or {}) do
		local lamp = tonumber(b[2])
		if lamp and lamp >= 1 and lamp <= 5 and has(b[3], O2SET) then
			local v = o2Level(b[1])
			if v then
				xs[#xs + 1] = v
			end
		end
	end
	if #xs < O2TOP then
		return nil
	end
	table.sort(xs, function(a, b) return a > b end)
	return xs[O2TOP]
end

function M.bmsRating(best)
	local gr = BMSSiteRating and BMSSiteRating.goodRatings and BMSSiteRating.goodRatings() or {}
	local extra = BMSSiteRating and BMSSiteRating.calc or {}
	local vals = {}
	for _, b in ipairs(best or {}) do
		local k, lamp = b[1], tonumber(b[2])
		local g = gr[k] or extra[k]
		if g and lamp and lamp >= 1 and lamp <= 5 and has(b[3], TABLES) then
			vals[#vals + 1] = lamp <= 3 and g[2] or g[1]
		end
	end
	if #vals == 0 or not BMSAggregateRating then
		return nil
	end
	return (BMSAggregateRating(vals))
end

-- {bms = number or nil, o2 = number or nil} once known, else nil (and asks)
function M.get(name)
	if not name or name == "" then
		return nil
	end
	local key = string.lower(name)
	local e = M.cache[key]
	local now = GetTimeSinceStart()
	if e and now - e.t < KEEP then
		return e
	end
	askO2()
	if M.pending[key] or not (DLMAN and DLMAN.BMSRequest and BMSRanking and BMSRanking.json) then
		return e
	end
	M.pending[key] = true
	DLMAN:BMSRequest("GET", "/api/players", {name = name}, function(status, body)
		M.pending[key] = nil
		local entry = {t = GetTimeSinceStart()}
		if status == 200 then
			local ok, data = pcall(BMSRanking.json, body)
			local list = ok and type(data) == "table" and (data.players or data) or {}
			for _, p in ipairs(list) do
				if type(p) == "table" and string.lower(tostring(p.name)) == key then
					entry.best = p.best
					entry.bms = M.bmsRating(p.best)
					entry.o2 = M.o2Rating(p.best)
					entry.found = true
					break
				end
			end
		end
		M.cache[key] = entry
		MESSAGEMAN:Broadcast("BMSMPInfoLoaded", {name = name})
	end)
	return e
end

-- "24.55" / "Lv 79.1" / "-"
function M.bmsText(v)
	if not v then
		return "-"
	end
	return string.format("%.2f", v)
end
function M.o2Text(v)
	return v and string.format("Lv %.1f", v) or "-"
end
