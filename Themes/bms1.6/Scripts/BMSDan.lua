-- BMS dan courses (段位認定, e.g. GENOSIDE 2018) for 7k, and DP (14K) for
-- course files with "keymode": "dp" (GENOSIDE 2018 DP, DP Satellite).
-- Courses come from the json files in Assets/BMSCourses/ (format 1, see
-- genoside2018.json). Charts are found among the loaded 7k songs by title:
-- converted charts have no bms md5, so each course chart lists the titles it
-- can go by (local_title = the BMS2SM convert's #TITLE + #SUBTITLE,
-- table_title = the difficulty table's, title = the course file's).
-- The engine plays the course (ScreenSelectMusic:StartBMSCourse) on a course
-- gauge, the eval screen saves the result here and sends it to the ranking
-- site (BMSDan.finish).

BMSDan = BMSDan or {}
local D = BMSDan
local COURSE_DIR = "/Assets/BMSCourses/"

---------------------------------------------------------------------------
-- a small json reader (the course files only)
---------------------------------------------------------------------------

local function jsonDecode(str)
	local pos = 1
	local value

	local function ws()
		pos = str:find("[^ \t\r\n]", pos) or #str + 1
	end

	local function utf8(cp)
		if cp < 0x80 then
			return string.char(cp)
		elseif cp < 0x800 then
			return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
		end
		return string.char(0xE0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
	end

	local function str_()
		local out = {}
		pos = pos + 1 -- opening quote
		while true do
			local c = str:sub(pos, pos)
			if c == "" then
				error("unterminated string")
			elseif c == '"' then
				pos = pos + 1
				return table.concat(out)
			elseif c == "\\" then
				local e = str:sub(pos + 1, pos + 1)
				local map = {b = "\b", f = "\f", n = "\n", r = "\r", t = "\t"}
				if e == "u" then
					out[#out + 1] = utf8(tonumber(str:sub(pos + 2, pos + 5), 16) or 63)
					pos = pos + 6
				else
					out[#out + 1] = map[e] or e
					pos = pos + 2
				end
			else
				local s, e = str:find('^[^"\\]+', pos)
				out[#out + 1] = str:sub(s, e)
				pos = e + 1
			end
		end
	end

	function value()
		ws()
		local c = str:sub(pos, pos)
		if c == "{" then
			local obj = {}
			pos = pos + 1
			ws()
			if str:sub(pos, pos) == "}" then
				pos = pos + 1
				return obj
			end
			while true do
				ws()
				local k = str_()
				ws()
				pos = pos + 1 -- :
				obj[k] = value()
				ws()
				local d = str:sub(pos, pos)
				pos = pos + 1
				if d == "}" then
					return obj
				end
			end
		elseif c == "[" then
			local arr = {}
			pos = pos + 1
			ws()
			if str:sub(pos, pos) == "]" then
				pos = pos + 1
				return arr
			end
			while true do
				arr[#arr + 1] = value()
				ws()
				local d = str:sub(pos, pos)
				pos = pos + 1
				if d == "]" then
					return arr
				end
			end
		elseif c == '"' then
			return str_()
		elseif str:sub(pos, pos + 3) == "true" then
			pos = pos + 4
			return true
		elseif str:sub(pos, pos + 4) == "false" then
			pos = pos + 5
			return false
		elseif str:sub(pos, pos + 3) == "null" then
			pos = pos + 4
			return nil
		end
		local s, e = str:find("^-?[%d%.eE+-]+", pos)
		if not s then
			error("bad json at " .. pos)
		end
		pos = e + 1
		return tonumber(str:sub(s, e))
	end

	return value()
end

local function readFile(path)
	local f = RageFileUtil.CreateRageFile()
	if not f:Open(path, 1) then
		f:destroy()
		return nil
	end
	local s = f:Read()
	f:Close()
	f:destroy()
	return s
end

---------------------------------------------------------------------------
-- courses
---------------------------------------------------------------------------

-- D.sets = {{name, courses = {{id, name, short, rank, constraint, charts}}}}
function D.load(force)
	if D.sets and not force then
		return D.sets
	end
	D.sets = {}
	local files = FILEMAN:GetDirListing(COURSE_DIR .. "*.json", false, false) or {}
	table.sort(files)
	for _, f in ipairs(files) do
		local text = readFile(COURSE_DIR .. f)
		local ok, data = pcall(jsonDecode, text or "")
		if ok and type(data) == "table" and type(data.courses) == "table" then
			D.sets[#D.sets + 1] = {name = data.set or f, file = f, courses = data.courses, keymode = data.keymode}
		else
			Trace("BMS dan: could not read " .. f .. ": " .. tostring(data))
		end
	end
	return D.sets
end

function D.allCourses()
	local out = {}
	for _, set in ipairs(D.load()) do
		for _, c in ipairs(set.courses) do
			c.set = set.name
			c.keymode = set.keymode
			out[#out + 1] = c
		end
	end
	return out
end

function D.byId(id)
	for _, c in ipairs(D.allCourses()) do
		if c.id == id then
			return c
		end
	end
end

-- titles compared without case, ASCII spaces / punctuation and the
-- ideographic space, so "SOLROS [MX]" finds "SOLROS[MX]"
local function norm(s)
	s = string.lower(s or "")
	s = s:gsub("%s", ""):gsub("%p", ""):gsub("\227\128\128", "")
	return s
end

-- pack names ("BMS2SM - OVERJOY5") to tables and the short names the site
-- uses (★12, ★★5, sl8, st3, dl4...)
local packTables = {
	sp = "insane", overjoy = "overjoy", oj = "overjoy", sl = "satellite", st = "stella",
	dl = "delayjoy", ["3slash"] = "delay", dy = "dystopia", ude = "ude", gachi = "gachimijoy",
	-- DP packs: "BMS2SM - DPDelta05", "DPInsane03", "DPOverjoy02", "DPsl4", "DPst1"
	dpdelta = "dpdelta", dpinsane = "dpinsane", dpoverjoy = "dpoverjoy", dpsl = "dpsl", dpst = "dpst",
}
local tablePrefix = {
	insane = "\226\152\133", overjoy = "\226\152\133\226\152\133", satellite = "sl", stella = "st",
	delayjoy = "dl", delay = "///", dystopia = "dy", ude = "Ude", gachimijoy = "\229\143\140",
	dpdelta = "\206\180", dpinsane = "\226\152\133", dpoverjoy = "\226\152\133\226\152\133", dpsl = "sl", dpst = "st",
}
local tableOrder = {
	insane = 1, overjoy = 2, satellite = 3, stella = 4, delayjoy = 5, delay = 6, dystopia = 7, ude = 8, gachimijoy = 9,
	dpdelta = 10, dpinsane = 11, dpoverjoy = 12, dpsl = 13, dpst = 14,
}
local oddLevels = {delayjoy = {BEGINNER = "BEG", DELAYMASTER = "MASTER"}}

-- "BMS2SM - OVERJOY5" -> "overjoy", 5, "★★5"; nil for other packs
local function packTable(group)
	local name = (group or ""):match("^BMS2SM %- (.+)$")
	if not name then
		return nil
	end
	local tbl, rest
	for prefix, t in pairs(packTables) do
		if name:lower():sub(1, #prefix) == prefix and not tbl then
			tbl, rest = t, name:sub(#prefix + 1)
		end
	end
	if not tbl then
		return nil
	end
	local lvl = tonumber(rest)
	local shown = (oddLevels[tbl] and oddLevels[tbl][rest]) or (lvl and tostring(lvl)) or "?"
	return tbl, lvl, tablePrefix[tbl] .. shown
end

-- a course chart's "level" ("★★5", "★12", "sl3", "st0"; DP: "δ5", "DP★3",
-- "DP★★1", "DPsl4", "DPst0") -> table, level
local function levelTable(level)
	level = level or ""
	for tbl, pre in pairs({
		dpoverjoy = "DP\226\152\133\226\152\133", dpinsane = "DP\226\152\133", dpdelta = "\206\180",
		dpsl = "DPsl", dpst = "DPst",
	}) do
		local m = level:match("^" .. pre .. "(%-?%d+)$")
		if m then
			return tbl, tonumber(m)
		end
	end
	local n = level:match("^\226\152\133\226\152\133(%-?%d+)$")
	if n then
		return "overjoy", tonumber(n)
	end
	n = level:match("^\226\152\133(%-?%d+)$")
	if n then
		return "insane", tonumber(n)
	end
	for tbl, pre in pairs({satellite = "sl", stella = "st", delayjoy = "dl", dystopia = "dy", ude = "Ude"}) do
		n = level:match("^" .. pre .. "(%-?%d+)$")
		if n then
			return tbl, tonumber(n)
		end
	end
end

-- the steps type of a course's key mode ("keymode" of its file)
local keymodeSteps = {sp = "StepsType_Kb7_Single", dp = "StepsType_Kb7_Double14"}
function D.stepsType(course)
	return keymodeSteps[course and course.keymode or "sp"] or "StepsType_Kb7_Single"
end

-- the hardest chart of a steps type in a song (getBMSSongSteps for 7k)
local diffOrder
local function songSteps(song, stt)
	if stt == "StepsType_Kb7_Single" then
		return getBMSSongSteps(song)
	end
	diffOrder = diffOrder or Enum.Reverse(Difficulty)
	local best
	for _, st in ipairs(song:GetAllSteps()) do
		if st:GetStepsType() == stt and (best == nil or diffOrder[st:GetDifficulty()] > diffOrder[best:GetDifficulty()]) then
			best = st
		end
	end
	return best
end

-- per steps type: norm(title) -> {{song, steps, chartkey}, ...} (one per
-- chart: the same chart sits in several packs with one chart key), and chart
-- key -> every pack (group name) it is in (all steps types)
local songIndexes, packsOf = {}, {}
local function index(stt)
	stt = stt or "StepsType_Kb7_Single"
	if songIndexes[stt] then
		return songIndexes[stt]
	end
	local songIndex = {}
	songIndexes[stt] = songIndex
	for _, song in ipairs(SONGMAN:GetAllSongs()) do
		local st = songSteps(song, stt)
		if st then
			local ck = st:GetChartKey()
			local groups = packsOf[ck]
			if not groups then
				groups = {}
				packsOf[ck] = groups
			end
			local g = song:GetGroupName()
			local have = false
			for _, x in ipairs(groups) do
				have = have or x == g
			end
			if not have then
				groups[#groups + 1] = g
			end
			local keys = {
				norm(song:GetDisplayMainTitle() .. song:GetDisplaySubTitle()),
				norm(song:GetTranslitMainTitle() .. song:GetTranslitSubTitle()),
				norm(song:GetDisplayMainTitle()),
			}
			local done = {}
			for _, k in ipairs(keys) do
				if k ~= "" and not done[k] then
					done[k] = true
					local list = songIndex[k]
					if not list then
						list = {}
						songIndex[k] = list
					end
					local dup = false
					for _, e in ipairs(list) do
						if e.chartkey == ck then
							dup = true
						end
					end
					if not dup then
						list[#list + 1] = {song = song, steps = st, chartkey = ck}
					end
				end
			end
		end
	end
	return songIndex
end

-- songs added or reloaded: look again
function D.reindex()
	songIndexes, packsOf = {}, {}
end

-- every table pack a chart is in, as short text ("★★5  ·  dl9"); packs that
-- are not a table go by their folder name
function D.tablesText(chartkey)
	if not packsOf[chartkey] then
		index("StepsType_Kb7_Single")
		index("StepsType_Kb7_Double14")
	end
	local seen, list = {}, {}
	for _, g in ipairs(packsOf[chartkey] or {}) do
		local tbl, lvl, label = packTable(g)
		label = label or g
		if not seen[label] then
			seen[label] = true
			list[#list + 1] = {o = tbl and tableOrder[tbl] or 99, l = lvl or 0, text = label}
		end
	end
	table.sort(list, function(a, b)
		if a.o ~= b.o then
			return a.o < b.o
		end
		if a.l ~= b.l then
			return a.l < b.l
		end
		return a.text < b.text
	end)
	local parts = {}
	for _, e in ipairs(list) do
		parts[#parts + 1] = e.text
	end
	return table.concat(parts, "  \194\183  ")
end

-- of the charts that go by a course chart's title, the one in the pack of
-- the course chart's level (several charts share a title: 運命論 is a dozen),
-- else one in a pack of that table, else the first
local function pick(cands, ch)
	if #cands == 1 then
		return cands[1]
	end
	local want, wantLvl = levelTable(ch.level)
	if want then
		local sameTable
		for _, c in ipairs(cands) do
			for _, g in ipairs(packsOf[c.chartkey] or {}) do
				local tbl, lvl = packTable(g)
				if tbl == want and lvl == wantLvl then
					return c
				elseif tbl == want and not sameTable then
					sameTable = c
				end
			end
		end
		if sameTable then
			return sameTable
		end
	end
	return cands[1]
end

-- {song, steps, chartkey} per course chart, nil where it is missing;
-- second value: how many were found. A course chart with "chartkey" (its
-- hash, written by tools/dan_chartkeys.py) is exactly that chart or missing:
-- a title can also match another chart, which then got played instead.
function D.resolve(course)
	local idx = index(D.stepsType(course))
	local out, found = {}, 0
	for i, ch in ipairs(course.charts or {}) do
		local hit
		if type(ch.chartkey) == "string" and ch.chartkey ~= "" then
			local st = SONGMAN:GetStepsByChartKey(ch.chartkey)
			local song = st and SONGMAN:GetSongByChartKey(ch.chartkey)
			if st and song then
				hit = {song = song, steps = st, chartkey = ch.chartkey}
			end
		end
		for _, t in ipairs((hit or ch.chartkey) and {} or {ch.local_title, ch.table_title, ch.title}) do
			local cands = t and idx[norm(t)]
			if cands and #cands > 0 then
				hit = pick(cands, ch)
				break
			end
		end
		if hit then
			out[i] = {song = hit.song, steps = hit.steps, chartkey = hit.chartkey}
			found = found + 1
		end
	end
	return out, found
end

-- starts the course from song select; returns ok, reason
function D.start(course)
	local res, found = D.resolve(course)
	if found < #course.charts then
		return false, (#course.charts - found) .. " chart(s) of the course are missing"
	end
	local keys = {}
	for i, r in ipairs(res) do
		keys[i] = r.chartkey
	end
	local top = SCREENMAN:GetTopScreen()
	if not top or not top.StartBMSCourse then
		return false, "this build of the game has no dan courses"
	end
	-- the wheel goes to the first song and chart first: a DP course picks the
	-- DP key mode (the wheel only has the songs of the picked mode), and a
	-- search or a filter that hides the song is dropped
	if ECFNWindow and ECFNWindow.pickSong then
		ECFNWindow.pickSong(res[1].song, res[1].steps)
	end
	-- grade_random (GENOSIDE DP 初段-六段): lane random is allowed
	local random = false
	for _, x in ipairs(course.constraint or {}) do
		random = random or x == "grade_random"
	end
	D.course = {id = course.id, songs = {}}
	return top:StartBMSCourse(course.id, course.name, keys, random)
end

---------------------------------------------------------------------------
-- a course being played: one gameplay and result screen per song, then the
-- COURSE RESULT screen (ScreenBMSCourseResult) with the songs added up
---------------------------------------------------------------------------

-- one course attempt, from SONGMAN:GetBMSCourseResult()
function D.courseKey(res)
	if not res or not res.id then
		return nil
	end
	return res.id .. ":" .. table.concat(res.scoreKeys or {}, ",")
end

-- the song result screen hands over what it worked out for a course song
-- (judgments, FAST/SLOW, the course gauge over the song): {key, notes,
-- counts = {PG GR GD BD PR}, emptyPoors, fast, slow, miss, maxCombo, arrange,
-- life = {0..1, ...}}
function D.addCourseSong(e)
	local res = SONGMAN.GetBMSCourseResult and SONGMAN:GetBMSCourseResult()
	if not res or not e or not e.key then
		return
	end
	local mine = false
	for _, k in ipairs(res.scoreKeys or {}) do
		if k == e.key then
			mine = true
		end
	end
	if not mine then
		return
	end
	if not D.course or D.course.id ~= res.id then
		D.course = {id = res.id, songs = {}}
	end
	for _, s in ipairs(D.course.songs) do
		if s.key == e.key then
			return -- the result screen was loaded again
		end
	end
	D.course.songs[#D.course.songs + 1] = e
end

-- after the song result screen: the next song, the course result, or the
-- usual way on
function D.afterEvaluation()
	local res = SONGMAN.GetBMSCourseResult and SONGMAN:GetBMSCourseResult()
	if res and res.active and not res.finished then
		return "next"
	end
	if res and res.finished and D.courseResultShown ~= D.courseKey(res) then
		return "result"
	end
	return nil
end



---------------------------------------------------------------------------
-- records (BMSDan.ini in the profile folder)
---------------------------------------------------------------------------

local function recordPath()
	return PROFILEMAN:GetProfileDir("ProfileSlot_Player1") .. "BMSDan.ini"
end

function D.records()
	if not D.rec then
		local ok, r = pcall(IniFile.ReadFile, recordPath())
		D.rec = ok and r or {}
	end
	return D.rec
end

-- course gauges from weakest to strongest
D.gaugeRank = {Class = 1, ExClass = 2, ExHardClass = 3}
D.gaugeNames = {Class = "CLASS", ExClass = "EX CLASS", ExHardClass = "EX HARD CLASS"}

-- this computer's record merged with the ranking site's (when logged in and
-- loaded, see D.loadSite): the best of both, so plays from another computer
-- count too. {cleared, gauge_type, best_songs, best_ex, best_miss, best_lamp,
-- attempts} or nil
function D.record(id)
	local l = D.records()[id]
	local w = D.site and D.site[id]
	if not w then
		return l
	end
	if not l then
		return w
	end
	local r = {}
	for k, v in pairs(l) do
		r[k] = v
	end
	if tonumber(w.cleared) == 1 then
		r.cleared = 1
		if (D.gaugeRank[w.gauge_type or ""] or 0) > (D.gaugeRank[r.gauge_type or ""] or 0) then
			r.gauge_type = w.gauge_type
		end
	end
	local function num(x)
		return tonumber(x)
	end
	r.best_songs = math.max(num(l.best_songs) or 0, num(w.best_songs) or 0)
	r.attempts = math.max(num(l.attempts) or 0, num(w.attempts) or 0)
	r.best_lamp = math.max(num(l.best_lamp) or 0, num(w.best_lamp) or 0)
	if num(l.best_ex) or num(w.best_ex) then
		r.best_ex = math.max(num(l.best_ex) or 0, num(w.best_ex) or 0)
	end
	if num(l.best_miss) and num(w.best_miss) then
		r.best_miss = math.min(num(l.best_miss), num(w.best_miss))
	else
		r.best_miss = num(l.best_miss) or num(w.best_miss)
	end
	return r
end

-- the dan courses of the logged in player from the ranking site, into D.site;
-- broadcasts BMSDanSiteLoaded when they are in
function D.loadSite(force)
	if not (BMSRanking and BMSRanking.loggedIn and BMSRanking.loggedIn()) then
		D.site = nil
		return
	end
	if D.sitePending then
		return
	end
	local now = GetTimeSinceStart()
	if not force and D.siteTime and now - D.siteTime < 20 then
		return
	end
	D.sitePending = true
	DLMAN:BMSRequest("POST", "/api/game/mydan", {}, function(status, body)
		D.sitePending = false
		D.siteTime = GetTimeSinceStart()
		local text = (body or ""):gsub("\r", "")
		local lines = {}
		for l in text:gmatch("[^\n]+") do
			local f = {}
			for v in (l .. "\t"):gmatch("([^\t]*)\t") do
				f[#f + 1] = v
			end
			lines[#lines + 1] = f
		end
		if status ~= 200 or not lines[1] or lines[1][1] ~= "OK" then
			return -- keep what was loaded before
		end
		local site = {}
		for i = 2, #lines do
			local f = lines[i]
			if f[1] and f[1] ~= "" then
				site[f[1]] = {
					cleared = tonumber(f[2]) or 0,
					gauge_type = f[3] ~= "" and f[3] or nil,
					best_songs = tonumber(f[4]) or 0,
					best_ex = tonumber(f[5]),
					best_miss = tonumber(f[6]),
					best_lamp = tonumber(f[7]) or 0,
					attempts = tonumber(f[8]) or 0,
				}
			end
		end
		D.site = site
		MESSAGEMAN:Broadcast("BMSDanSiteLoaded")
	end)
end

-- the hardest cleared course (of one set when setName is given): course
-- table (with .rank) or nil
function D.best(setName)
	local best
	for _, c in ipairs(D.allCourses()) do
		local r = D.record(c.id)
		if (not setName or c.set == setName) and r and tonumber(r.cleared) == 1 and (best == nil or (c.rank or 0) > (best.rank or 0)) then
			best = c
		end
	end
	return best
end

local function judgeText(j)
	local t = {}
	for i = 1, 6 do
		t[i] = tostring(j[i] or 0)
	end
	return table.concat(t, ",")
end

-- called once by the eval screen with SONGMAN:GetBMSCourseResult()
function D.finish(res)
	-- autoplay was on in a song of the course: the run is no clear and
	-- leaves no trace (no attempt, clear or best score, never sent)
	D.lastAutoplay = res ~= nil and res.autoplay == true
	if not res or not res.finished then
		return
	end
	local key = res.id .. ":" .. table.concat(res.scoreKeys or {}, ",")
	if D.lastFinished == key then
		return -- the eval screen was loaded again
	end
	D.lastFinished = key
	if D.lastAutoplay then
		return
	end

	local recs = D.records()
	local r = recs[res.id] or {}
	r.name = res.name
	r.attempts = (tonumber(r.attempts) or 0) + 1
	r.best_songs = math.max(tonumber(r.best_songs) or 0, res.songsPlayed)
	if res.cleared then
		local old = D.gaugeRank[r.gauge_type or ""] or 0
		local new = D.gaugeRank[res.classGauge] or 0
		if tonumber(r.cleared) ~= 1 or new > old or (new == old and res.gauge > (tonumber(r.gauge) or 0)) then
			r.gauge_type = res.classGauge
			r.gauge = string.format("%.1f", res.gauge)
			r.judges = judgeText(res.judges)
			r.date = os and os.date and os.date("%Y-%m-%d %H:%M:%S") or ""
		end
		r.cleared = 1
	else
		r.cleared = r.cleared or 0
	end
	recs[res.id] = r
	pcall(IniFile.WriteFile, recordPath(), recs)

	-- the ranking site keeps every attempt, the profile shows the best clear
	-- autoplay was on in a song: never sent
	if res.autoplay then
		return
	end
	if BMSRanking and BMSRanking.loggedIn and BMSRanking.loggedIn() then
		local c = D.byId(res.id) or {}
		local j = res.judges or {}
		-- the course gauge over the run for the site's graph: per song 50
		-- values 0-100 joined with ",", songs joined with ";" (a song without
		-- a record is empty)
		local graph = ""
		if D.course and D.course.id == res.id then
			local parts = {}
			for i = 1, res.songsPlayed or 0 do
				local s = D.course.songs[i]
				local life = s and s.life or {}
				local vals = {}
				if #life > 0 then
					for k = 1, 50 do
						local v = tonumber(life[math.floor((k - 0.5) / 50 * #life) + 1]) or 0
						vals[k] = tostring(math.max(0, math.min(100, math.floor(v * 100 + 0.5))))
					end
				end
				parts[i] = table.concat(vals, ",")
			end
			graph = table.concat(parts, ";")
		end
		DLMAN:BMSRequest("POST", "/api/game/dan", {
			course_id = res.id,
			course_name = res.name,
			course_set = c.set or "",
			course_rank = tostring(c.rank or 0),
			cleared = res.cleared and "1" or "0",
			gauge_type = res.classGauge,
			gauge = string.format("%.1f", res.gauge),
			songs = tostring(res.songsPlayed),
			songs_total = tostring(res.songsTotal),
			pg = tostring(j[1] or 0), gr = tostring(j[2] or 0), gd = tostring(j[3] or 0),
			bd = tostring(j[4] or 0), pr = tostring(j[5] or 0), ep = tostring(j[6] or 0),
			max_combo = tostring(res.maxCombo or 0),
			notes = tostring(res.notes or 0),
			score_keys = table.concat(res.scoreKeys or {}, ","),
			-- the charts played, the site checks them against the course
			chart_keys = table.concat(res.chartKeys or {}, ","),
			gauge_graph = graph,
		}, function(status, body)
			MESSAGEMAN:Broadcast("BMSDanUploaded", {ok = status == 200, body = body})
			D.loadSite(true)
		end)
	end
end

-- best EX score, miss count and lamp of a course, for the course result
function D.saveCourseBest(id, ex, miss, lamp)
	if D.lastAutoplay then
		return
	end
	local recs = D.records()
	local r = recs[id]
	if not r then
		return
	end
	local key = "saved:" .. tostring(D.lastFinished)
	if D.lastBestSaved == key then
		return
	end
	D.lastBestSaved = key
	r.best_ex = math.max(tonumber(r.best_ex) or 0, ex)
	if lamp > 1 then
		r.best_miss = math.min(tonumber(r.best_miss) or miss, miss)
	end
	r.best_lamp = math.max(tonumber(r.best_lamp) or 0, lamp)
	pcall(IniFile.WriteFile, recordPath(), recs)
end
