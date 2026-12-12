--- The pack downloader's "osu!" source: osu!mania sets found through the
-- ranking site (GET /api/osu/search, which asks the osu! API). Same methods as
-- PackList (09 PackList.lua). Results come 50 at a time; the next batch is
-- asked for when paging past what is loaded. Downloads come from the mirrors
-- the site names, installed by SongManager::InstallOsz into Songs/osu!/.
-- @module 09_OsuPackList

OsuPackList = {}

-- the filter row on the osu! tab: each filter cycles through its choices
-- (click: next, right click: back). The values go to the ranking site's
-- /api/osu/search, which hands them to osu!'s search.
OsuPackList.Filters = {
	{ id = "keys", label = "Keys", choices = {
		{ 7, "7K" }, { 4, "4K" }, { 5, "5K" }, { 6, "6K" }, { 8, "8K" }, { 9, "9K" }, { 10, "10K" }, { 0, "All" } } },
	{ id = "status", label = "Status", choices = {
		{ "leaderboard", "Ranked+Loved" }, { "rankedonly", "Ranked" }, { "loved", "Loved" }, { "qualified", "Qualified" },
		{ "pending", "Pending" }, { "graveyard", "Graveyard" }, { "any", "All" } } },
	{ id = "stars", label = "Stars", choices = {
		{ false, "All" }, { { 0, 3 }, "0-3" }, { { 3, 4.5 }, "3-4.5" }, { { 4.5, 6 }, "4.5-6" }, { { 6, 7.5 }, "6-7.5" }, { { 7.5, 20 }, "7.5+" } } },
	{ id = "bpm", label = "BPM", choices = {
		{ false, "All" }, { { 1, 150 }, "<150" }, { { 150, 200 }, "150-200" }, { { 200, 1000 }, "200+" } } },
	{ id = "length", label = "Length", choices = {
		{ false, "All" }, { { 1, 120 }, "<2 min" }, { { 120, 240 }, "2-4 min" }, { { 240, 36000 }, "4 min+" } } },
	{ id = "sort", label = "Sort", choices = {
		{ "relevance", "Relevance" }, { "plays", "Most played" }, { "newest", "Newest" }, { "favourites", "Favourites" },
		{ "stars_asc", "Easiest" }, { "stars_desc", "Hardest" }, { "title", "Title" } } },
}
-- the chosen choice of each filter, kept while the game runs
OsuFilterState = OsuFilterState or { keys = 1, status = 1, stars = 1, bpm = 1, length = 1, sort = 1 }

local function filterValue(id)
	for _, f in ipairs(OsuPackList.Filters) do
		if f.id == id then return f.choices[OsuFilterState[id] or 1][1] end
	end
end

local function splitOn(s, sep)
	local out = {}
	local from = 1
	while true do
		local a, b = s:find(sep, from, true)
		if not a then
			out[#out + 1] = s:sub(from)
			return out
		end
		out[#out + 1] = s:sub(from, a - 1)
		from = b + 1
	end
end

local sorters = {
	relevance = function(e) return e.order end,
	name = function(e) return (e.artist .. " - " .. e.title):lower() end,
	stars = function(e) return e.maxStars end,
	plays = function(e) return e.plays end,
	charts = function(e) return e.charts end,
	bpm = function(e) return e.bpm end,
}

function OsuPackList:new()
	local o = {
		all = {}, -- in the order osu! gave them
		shown = {}, -- sorted
		ids = {},
		page = 1,
		perPage = 15,
		query = nil,
		cursor = "",
		more = false,
		mirrors = {},
		keys = filterValue("keys"),
		sortColumn = "relevance",
		sortIsAscending = true,
		loading = false,
		failed = false,
		errorText = "",
		isOsu = true,
		-- column titles in place of EtternaOnline's
		headers = { AverageDiff = "Stars", Size = "BPM", PackPlays = "Plays", SongCount = "Charts" },
	}
	setmetatable(o, { __index = OsuPackList })
	return o
end

function OsuPackList:Request()
	if self.loading then return end
	self.loading = true
	self.failed = false
	local serial = self.serial
	local params = {
		q = self.query,
		status = filterValue("status"),
		keys = tostring(self.keys),
		sort = filterValue("sort"),
		cursor = self.cursor,
	}
	for _, r in ipairs({ { "stars", "minstars", "maxstars" }, { "bpm", "minbpm", "maxbpm" }, { "length", "minlength", "maxlength" } }) do
		local v = filterValue(r[1])
		if v then
			params[r[2]] = tostring(v[1])
			params[r[3]] = tostring(v[2])
		end
	end
	DLMAN:BMSRequest("GET", "/api/osu/search", params, function(status, body)
		if serial ~= self.serial then return end -- an older search
		self.loading = false
		if status ~= 200 then
			self.failed = true
			self.errorText = status == 0 and "Couldn't reach the ranking site" or (body or ""):gsub("^%s*{\"error\":\"(.-)\"}%s*$", "%1")
			MESSAGEMAN:Broadcast("PackListRequestFinished", { packList = self })
			return
		end
		self.more = false
		for _, line in ipairs(splitOn(body, "\n")) do
			local f = splitOn(line, "\t")
			if f[1] == "cursor" then
				self.cursor = f[2] or ""
				self.more = self.cursor ~= ""
			elseif f[1] == "mirrors" then
				self.mirrors = {}
				for i = 2, #f do self.mirrors[#self.mirrors + 1] = f[i] end
			elseif f[1] == "set" and #f >= 12 then
				local id = tonumber(f[2])
				if id and not self.ids[id] then
					local e = {
						id = id, artist = f[3], title = f[4], creator = f[5], status = f[6],
						plays = tonumber(f[7]) or 0, favourites = tonumber(f[8]) or 0, bpm = tonumber(f[9]) or 0,
						minStars = tonumber(f[10]) or 0, maxStars = tonumber(f[11]) or 0, charts = tonumber(f[12]) or 0,
						order = #self.all + 1,
					}
					-- the folder name in Songs/osu!/ (the game makes it safe for the disk)
					e.pack = DLMAN:BMSAddOsuSet(id, string.format("%d %s - %s", id, e.artist, e.title), self.mirrors, self.keys)
					if e.pack then
						e.name = string.format("%s - %s (%s)", e.artist, e.title, e.creator)
						e.cols = {
							AverageDiff = e.minStars == e.maxStars and string.format("%.2f", e.maxStars)
								or string.format("%.1f-%.1f", e.minStars, e.maxStars),
							Size = string.format("%d", e.bpm),
							PackPlays = string.format("%d", e.plays),
							SongCount = string.format("%d", e.charts),
						}
						self.ids[id] = true
						self.all[#self.all + 1] = e
					end
				end
			end
		end
		self:Apply()
		MESSAGEMAN:Broadcast("PackListRequestFinished", { packList = self })
	end)
end

function OsuPackList:Apply()
	local out = {}
	for i, e in ipairs(self.all) do out[i] = e end
	local key = sorters[self.sortColumn] or sorters.relevance
	local asc = self.sortIsAscending
	table.sort(out, function(a, b)
		local ka, kb = key(a), key(b)
		if ka == kb then return a.order < b.order end
		if asc then return ka < kb end
		return ka > kb
	end)
	self.shown = out
	self.page = math.max(1, math.min(self.page, self:GetTotalPages()))
end

-- starts a new search (tags are EtternaOnline's and don't apply)
function OsuPackList:FilterAndSearch(name, tags, tagsMatchAny, perPage)
	self.perPage = math.max(1, perPage or self.perPage)
	name = name or ""
	if name == self.query and not self.failed then
		return self
	end
	self.query = name
	self.serial = (self.serial or 0) + 1
	self.all, self.shown, self.ids = {}, {}, {}
	self.cursor, self.more, self.page = "", false, 1
	self.loading = false
	self:Request()
	return self
end

-- "Keys: 7K" for filter i
function OsuPackList:GetFilterText(i)
	local f = OsuPackList.Filters[i]
	return f.label .. ": " .. f.choices[OsuFilterState[f.id] or 1][2]
end

-- is filter i away from its first (default) choice
function OsuPackList:IsFilterSet(i)
	return (OsuFilterState[OsuPackList.Filters[i].id] or 1) ~= 1
end

-- filter i to its next (dir 1) or previous (dir -1) choice, then search again
function OsuPackList:CycleFilter(i, dir)
	local f = OsuPackList.Filters[i]
	local n = #f.choices
	OsuFilterState[f.id] = ((OsuFilterState[f.id] or 1) - 1 + (dir or 1)) % n + 1
	self.keys = filterValue("keys")
	local q = self.query
	self.query = nil
	self:FilterAndSearch(q, {}, true, self.perPage)
end

function OsuPackList:Reload()
	local q = self.query
	self.query = nil
	self:FilterAndSearch(q, {}, true, self.perPage)
end

function OsuPackList:IsAwaitingRequest() return self.loading and #self.all == 0 end
function OsuPackList:IsLoadingMore() return self.loading end
function OsuPackList:HasFailed() return self.failed end
function OsuPackList:GetErrorText() return self.errorText end

function OsuPackList:GetEntries()
	local out = {}
	local first = (self.page - 1) * self.perPage
	for i = 1, self.perPage do out[i] = self.shown[first + i] end
	return out
end

function OsuPackList:GetPacks()
	local out = {}
	for i, e in pairs(self:GetEntries()) do out[i] = e.pack end
	return out
end

function OsuPackList:GetCachedPacks()
	local out = {}
	for i, e in ipairs(self.all) do out[i] = e.pack end
	return out
end

function OsuPackList:IsInstalled(i)
	local e = self:GetEntries()[i]
	return e ~= nil and DLMAN:BMSIsOsuSetInstalled(e.id)
end

function OsuPackList:GetCurrentPage() return self.page end
function OsuPackList:GetTotalPages() return math.max(1, math.ceil(#self.shown / self.perPage)) end
function OsuPackList:GetTotalResults() return #self.shown end
function OsuPackList:HasMore() return self.more end

function OsuPackList:NextPage()
	if self.page < self:GetTotalPages() then
		self.page = self.page + 1
		-- getting near the end of what is loaded: ask for the next batch
		if self.more and not self.loading and self.page + 1 >= self:GetTotalPages() then
			self:Request()
		end
	elseif self.more and not self.loading then
		self:Request()
	end
	return true
end

function OsuPackList:PrevPage()
	if self.page > 1 then self.page = self.page - 1 end
	return true
end

function OsuPackList:SortByColumn(column)
	if column == self.sortColumn then
		self.sortIsAscending = not self.sortIsAscending
	else
		self.sortColumn = column
		self.sortIsAscending = column == "name"
	end
	self.page = 1
	self:Apply()
end

function OsuPackList:SortByName() self:SortByColumn("name") end
function OsuPackList:SortByOverall() self:SortByColumn("stars") end
function OsuPackList:SortBySize() self:SortByColumn("bpm") end
function OsuPackList:SortByPlays() self:SortByColumn("plays") end
function OsuPackList:SortBySongs() self:SortByColumn("charts") end
