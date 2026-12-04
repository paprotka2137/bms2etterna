-- The game's own calc numbers for the table charts on this computer, kept in
-- Save/BMSCache/gamecalc.txt so windows like Recommend read them instead of
-- running the calc when they open. Each chart: its Good enough rating
-- {EASY, HARD} on the insane ★ scale (getBMSSiteRating, the numbers the
-- site's calcrating.json has) and its main skillsets (getBMSMainSkillsets,
-- like calcskills.json).
--
-- Only charts the site's files don't cover are worked out: charts missing
-- from calcrating.json / calcskills.json, or every table chart on this
-- computer when those files are from another calc version (a new
-- BMSClearCalcVersion). The file is made for one calc version: a new version
-- starts it again. The work runs in the background after the game starts
-- (BMSGameCalcStep, called each frame from the ScreenSystemLayer overlay,
-- never in gameplay), a few ms a frame, and the file is saved as it goes, so
-- a game closed halfway keeps what was done.
--
-- A game built with the calc in C (src/Etterna/Models/BMS) already rated
-- every 7k chart while songs loaded, like Etterna's MSD: getBMSSiteRating and
-- getBMSMainSkillsets then just read those numbers, so the job takes no time
-- and BMSGameCalcGet answers for any chart at once. Only a game built for an
-- older calc version (or a chart the C calc could not rate) runs the Lua
-- calc here.

local FILE = "/Save/BMSCache/gamecalc.txt"
local SITE_DIR = "/leaderboard/site/public/"
local CACHE_DIR = "/Save/BMSCache/"
-- how many charts are worked out between two saves of the file
local SAVE_EVERY = 250

local function readPath(path)
	local str
	local f = RageFileUtil.CreateRageFile()
	if f:Open(path, 1) then
		str = f:Read()
		f:Close()
	end
	f:destroy()
	if str and str ~= "" then
		return str
	end
	return nil
end

-- ck -> {e, h, skills} (e and h nil when the calc does not rate the chart,
-- skills "delay,technical" or ""), read once per game start
local data
local function load()
	if data then
		return data
	end
	data = {}
	local str = readPath(FILE)
	if str and BMSClearCalcVersion and tonumber(str:match("^calcVersion\t(%d+)")) == BMSClearCalcVersion then
		for ck, e, h, sk in str:gmatch("\n([^\t\n]+)\t([^\t\n]*)\t([^\t\n]*)\t([^\t\n]*)") do
			data[ck] = {tonumber(e), tonumber(h), sk}
		end
	end
	return data
end

local function save()
	local out = {"calcVersion\t" .. tostring(BMSClearCalcVersion or 0)}
	for ck, v in pairs(data or {}) do
		out[#out + 1] = string.format("%s\t%s\t%s\t%s", ck,
			v[1] and string.format("%.4f", v[1]) or "",
			v[2] and string.format("%.4f", v[2]) or "", v[3] or "")
	end
	local f = RageFileUtil.CreateRageFile()
	if f:Open(FILE, 2) then
		f:Write(table.concat(out, "\n") .. "\n")
		f:Close()
	end
	f:destroy()
end


---------------------------------------------------------------------------
-- the background job
---------------------------------------------------------------------------

-- the chart keys of a site file of this calc version (site folder first,
-- else the downloaded copy); an empty set when there is none
local function currentKeys(name)
	local set = {}
	local str = readPath(SITE_DIR .. name)
	if not (str and BMSCalcFileCurrent and BMSCalcFileCurrent(str)) then
		str = readPath(CACHE_DIR .. name)
	end
	if str and BMSCalcFileCurrent and BMSCalcFileCurrent(str) then
		for ck in str:gmatch('"(X%x+)":') do
			set[ck] = true
		end
	end
	return set
end

-- nil: not started; {queue, i, done (worked out), since (unsaved)}
local job
BMSGameCalcState = {running = false, done = 0, total = 0}

local function start()
	local d = load()
	local tc = readPath(SITE_DIR .. "tablecharts.json") or readPath(CACHE_DIR .. "tablecharts.json") or ""
	local gr, sk = currentKeys("calcrating.json"), currentKeys("calcskills.json")
	local queue, seen = {}, {}
	for ck in tc:gmatch('%["(X%x+)","') do
		if not seen[ck] then
			seen[ck] = true
			if not d[ck] and not (gr[ck] and sk[ck]) then
				queue[#queue + 1] = ck
			end
		end
	end
	job = {queue = queue, i = 1, since = 0}
	BMSGameCalcState = {running = #queue > 0, done = 0, total = #queue}
end

local function workOut(ck)
	local steps = SONGMAN:GetStepsByChartKey(ck)
	if not steps then
		return false -- not on this computer
	end
	local e, h, list = nil, nil, {}
	if getBMSSiteRating then
		local ok, a, b = pcall(getBMSSiteRating, steps)
		if ok then
			e, h = a, b
		end
	end
	if getBMSMainSkillsets then
		local ok, s = pcall(getBMSMainSkillsets, steps, 1)
		if ok and type(s) == "table" then
			for _, x in ipairs(s) do
				list[#list + 1] = x.key
			end
		end
	end
	data[ck] = {e, h, table.concat(list, ",")}
	return true
end

-- the game's own numbers for a chart (rated while songs loaded), when they
-- are from this calc version
local function fromGame(ck)
	local steps = SONGMAN and SONGMAN:GetStepsByChartKey(ck)
	if not (steps and steps.GetBMSClearCache) then
		return false
	end
	if steps:GetBMSClearCache() ~= BMSClearCalcVersion then
		return false
	end
	return workOut(ck)
end

-- a chart's cached numbers: {e, h, skills}, nil when not worked out (yet)
function BMSGameCalcGet(ck)
	local v = load()[ck]
	if v then
		return v
	end
	if fromGame(ck) then
		return data[ck]
	end
	return nil
end

-- adds a chart outside the tables (an unranked chart the player cleared, for
-- the local rating) to the background job, unless it is worked out already
-- or waiting; BMSGameCalcDone comes again once it is done
function BMSGameCalcQueue(ck)
	if not ck or load()[ck] then
		return
	end
	if not job then
		if not (SONGMAN and BMSClearCalcVersion) then
			return
		end
		start()
	end
	if not job.queued then
		job.queued = {}
		for _, k in ipairs(job.queue) do
			job.queued[k] = true
		end
	end
	if job.queued[ck] then
		return
	end
	job.queued[ck] = true
	job.queue[#job.queue + 1] = ck
	BMSGameCalcState.total = BMSGameCalcState.total + 1
	BMSGameCalcState.running = true
end

-- works on the queue for about budget seconds (at least one chart)
function BMSGameCalcStep(budget)
	if not job then
		if not (SONGMAN and BMSClearCalcVersion) then
			return
		end
		start()
	end
	local q = job.queue
	if job.i > #q then
		return
	end
	local t0 = GetTimeSinceStart()
	repeat
		local ck = q[job.i]
		job.i = job.i + 1
		BMSGameCalcState.done = job.i - 1
		if workOut(ck) then
			job.since = job.since + 1
		end
	until job.i > #q or GetTimeSinceStart() - t0 >= budget
	if job.since >= SAVE_EVERY or (job.i > #q and job.since > 0) then
		save()
		job.since = 0
	end
	if job.i > #q then
		BMSGameCalcState.running = false
		MESSAGEMAN:Broadcast("BMSGameCalcDone")
	end
end
