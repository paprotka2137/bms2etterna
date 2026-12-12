-- Res Extensa (r4): "sort by difficulty". The good enough rating (EASY and
-- HARD, insane star scale) and the O2Jam level of every 7k chart, written as
-- table files for the wheel's table browser (Assets/BMSTables, read by
-- src/Etterna/Actor/Menus/BMSTableBrowser.cpp). The sort button opens them
-- (ScreenSelectMusic overlay/ecfnsearch.lua), and they are also listed in
-- the Tables folder. Written once per game start from the title menu, before
-- the song select first reads the tables.
-- Only the game's own cached calc numbers are used (no note reading here):
-- a chart the game has no numbers for yet is left out.

RXDiffTables = {
	{id = "rx-ge-easy", name = "Good enough EASY", label = "GE EASY", symbol = "\226\152\133", order = 90},
	{id = "rx-ge-hard", name = "Good enough HARD", label = "GE HARD", symbol = "\226\152\133", order = 91},
	{id = "rx-o2jam", name = "O2Jam level", label = "O2JAM LV", symbol = "Lv.", order = 92},
}
local DIR = "/Assets/BMSTables/"
local written = false

local function esc(s)
	s = tostring(s or "")
	s = s:gsub('[%c"\\]', function(c)
		if c == '"' then
			return '\\"'
		elseif c == "\\" then
			return "\\\\"
		end
		return string.format("\\u%04x", c:byte())
	end)
	return s
end

local function level(v)
	if v < 0 then
		return "0"
	end
	return tostring(math.floor(v))
end

local function write(def, rows)
	local lv, seen = {}, {}
	local parts = {}
	for _, r in ipairs(rows) do
		if not seen[r[1]] then
			seen[r[1]] = true
			lv[#lv + 1] = tonumber(r[1])
		end
		-- r[4]: the chart's hash (chart key), so the game finds this exact chart
		-- and not another song with the same title
		parts[#parts + 1] = string.format('{"level": "%s", "title": "%s", "artist": "%s", "chartkey": "%s"}',
			r[1], esc(r[2]), esc(r[3]), esc(r[4]))
	end
	table.sort(lv)
	local levels = {}
	for i, v in ipairs(lv) do
		levels[i] = '"' .. v .. '"'
	end
	local str = string.format('{"id": "%s", "name": "%s", "symbol": "%s", "order": %d, "levels": [%s],\n "charts": [\n%s\n]}\n',
		def.id, esc(def.name), esc(def.symbol), def.order, table.concat(levels, ", "), table.concat(parts, ",\n"))
	local f = RageFileUtil.CreateRageFile()
	if f:Open(DIR .. def.id .. ".json", 2) then
		f:Write(str)
		f:Close()
	end
	f:destroy()
end

-- r4 fix: the whole song list in one frame froze the title menu, so the
-- work is split: RXDiffTablesStep() reads a few songs per call (the title
-- menu calls it every frame) and writes the files once it has read them all
local job
local PER_STEP = 40

local function readSong(song)
	local ok, st = pcall(getBMSSongSteps, song)
	if not ok or not st then
		return
	end
	local title = (song:GetDisplayMainTitle() or "") .. (song:GetDisplaySubTitle() or "")
	local artist = song:GetDisplayArtist() or ""
	local ck = st:GetChartKey() or ""
	if isO2JamPlayOf and isO2JamPlayOf(st) then
		-- r6: the level written in the O2Jam file (the meter). The O2Jam calc
		-- reads every chart's notes from disk, which lagged the menu for
		-- minutes with a couple thousand O2Jam charts
		local m = st:GetMeter()
		if m and m > 0 then
			job.o2[#job.o2 + 1] = {level(m), title, artist, ck}
		end
	elseif st.GetBMSClearCache and getBMSSiteRating then
		local ver = st:GetBMSClearCache()
		if ver == BMSClearCalcVersion then
			local okR, e, h = pcall(getBMSSiteRating, st)
			if okR and e then
				job.easy[#job.easy + 1] = {level(e), title, artist, ck}
				job.hard[#job.hard + 1] = {level(h or e), title, artist, ck}
			end
		end
	end
end

-- true once done (or nothing to do)
function RXDiffTablesStep()
	if written then
		return true
	end
	if not SONGMAN or not getBMSSongSteps then
		written = true
		return true
	end
	if not job then
		job = {songs = SONGMAN:GetAllSongs(), i = 0, easy = {}, hard = {}, o2 = {}}
	end
	local n = #job.songs
	local last = math.min(job.i + PER_STEP, n)
	-- and at most ~6 ms of a frame (an O2Jam level can take a while)
	local clock = GetTimeSinceStart
	local t0 = clock and clock() or 0
	local i = job.i
	while i < last do
		i = i + 1
		readSong(job.songs[i])
		if clock and clock() - t0 > 0.006 then
			break
		end
	end
	last = i
	job.i = last
	if last >= n then
		write(RXDiffTables[1], job.easy)
		write(RXDiffTables[2], job.hard)
		write(RXDiffTables[3], job.o2)
		written = true
		job = nil
		return true
	end
	return false
end
