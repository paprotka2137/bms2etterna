--- The pack downloader's "osu!" source: osu!mania sets found through the
-- ranking site (GET /api/osu/search, which asks the osu! API). Same methods as
-- PackList (09 PackList.lua). Results come 50 at a time; the next batch is
-- asked for when paging past what is loaded. Downloads come from the mirrors
-- the site names, installed by SongManager::InstallOsz into Songs/osu!/.
-- @module 09_OsuPackList

OsuPackList = {}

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
		keys = 7,
		rankedOnly = true,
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
		status = self.rankedOnly and "ranked" or "any",
		keys = tostring(self.keys),
		cursor = self.cursor,
	}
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

-- ranked/loved/qualified only, or every status (pending, graveyard too)
function OsuPackList:ToggleRankedOnly()
	self.rankedOnly = not self.rankedOnly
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
