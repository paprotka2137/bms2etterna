--- The pack downloader's "res extensa" source: the convert packs listed by the
-- ranking site (GET /api/packs, see DLMAN:BMSRefreshPacks), shown by BMS
-- table. Each table is a row (click its name to open it) with its folders
-- (levels, one pack each) under it; Download on a table row gets every folder
-- not installed yet, on a folder row just that folder. Same methods as
-- PackList (09 PackList.lua) so packlistDisplay.lua can switch between them;
-- the whole list comes in one request and search/sort/pages happen here.
-- @module 09_ResExtensaPackList

ResExtensaPackList = {}

-- "BMS2SM - <prefix><level>": the tables, in the order the song select's
-- table browser uses (src/Etterna/Actor/Menus/BMSTableBrowser.cpp). The
-- symbols are plain ASCII here: the downloader's font has no ★ / δ / 双.
-- Longer prefixes first so "dpdelta" wins over "dp...", "dlBEGINNER" is dl.
local TABLES = {
	{ prefix = "dpdelta", name = "DP Delta", symbol = "DPDelta", order = 10 },
	{ prefix = "dpinsane", name = "DP Insane", symbol = "DPInsane", order = 11 },
	{ prefix = "dpoverjoy", name = "DP Overjoy", symbol = "DPOJ", order = 13 },
	{ prefix = "dpsl", name = "DP Satellite", symbol = "DPsl", order = 14 },
	{ prefix = "dpst", name = "DP Stella", symbol = "DPst", order = 15 },
	{ prefix = "3slash", name = "/// (Delay)", symbol = "///", order = 6 },
	{ prefix = "overjoy", name = "Overjoy", symbol = "OJ", order = 4 },
	{ prefix = "gachi", name = "Gachimijoy", symbol = "Gachi", order = 9 },
	{ prefix = "normal", name = "Normal", symbol = "Normal", order = 0 },
	{ prefix = "ude", name = "Ude", symbol = "Ude", order = 8 },
	{ prefix = "sp", name = "Insane", symbol = "SP", order = 1 },
	{ prefix = "sl", name = "Satellite", symbol = "sl", order = 2 },
	{ prefix = "st", name = "Stella", symbol = "st", order = 3 },
	{ prefix = "sr", name = "Starlight", symbol = "sr", order = 12 },
	{ prefix = "dl", name = "Delayjoy", symbol = "dl", order = 5 },
	{ prefix = "dy", name = "Dystopia", symbol = "dy", order = 7 },
}
local PREFIX = "BMS2SM - "

-- "3slash10" after "3slash9": compare runs of digits as numbers
local function naturalKey(s)
	return (s or ""):lower():gsub("%-?%d+", function(n)
		return string.format("%012d", tonumber(n) + 100000)
	end)
end

-- which table a pack is in, and its level ("sl05" -> Satellite, "05")
local function tableOf(packName)
	local rest = packName
	if rest:sub(1, #PREFIX) == PREFIX then rest = rest:sub(#PREFIX + 1) end
	local low = rest:lower()
	for _, t in ipairs(TABLES) do
		if low:sub(1, #t.prefix) == t.prefix then
			return t, rest:sub(#t.prefix + 1)
		end
	end
	-- unknown prefix: its letters are the table
	local letters = rest:match("^(%a+)") or rest
	return { prefix = letters:lower(), name = letters, symbol = letters, order = 100 }, rest:sub(#letters + 1)
end

local function isInstalled(pack)
	return SONGMAN:DoesSongGroupExist(pack:GetName())
end

local function isDownloading(pack)
	local name = pack:GetName()
	for _, d in ipairs(DLMAN:GetDownloadingPacks()) do
		if d:GetName() == name then return true end
	end
	return false
end

local sorters = {
	name = function(e) return e.isTable and string.format("%04d", e.table.order) or naturalKey(e.level) end,
	level = function(e) return e.isTable and string.format("%04d", e.table.order) or naturalKey(e.level) end,
	size = function(e) return e.size end,
	songs = function(e) return e.songs end,
	charts = function(e) return e.charts end,
}

-- a table row: stands in for a DownloadablePack in packlistDisplay
local function makeTableRow(tbl, folders)
	local row = { isTable = true, table = tbl, folders = folders, size = 0, songs = 0, charts = 0 }
	for _, e in ipairs(folders) do
		row.size = row.size + e.pack:GetSize()
		row.songs = row.songs + e.pack:GetSongCount()
		row.charts = row.charts + (e.charts or 0)
	end
	local levels = {}
	for _, e in ipairs(folders) do levels[#levels + 1] = e.level end
	row.pack = {
		GetName = function() return tbl.name end,
		GetSize = function() return row.size end,
		GetSongCount = function() return row.songs end,
		GetAvgDifficulty = function() return 0 end,
		GetPlayCount = function() return 0 end,
		GetID = function() return 0 end,
		IsNSFW = function() return false end,
		IsQueued = function()
			for _, e in ipairs(folders) do if e.pack:IsQueued() then return true end end
			return false
		end,
		-- every folder not installed, downloading or queued yet
		DownloadAndInstall = function()
			for _, e in ipairs(folders) do
				if not isInstalled(e.pack) and not isDownloading(e.pack) and not e.pack:IsQueued() then
					e.pack:DownloadAndInstall(false)
				end
			end
		end,
		DownloadExternally = function() end,
	}
	row.download = row.pack.DownloadAndInstall
	-- the Download column: how far the table is
	row.status = function()
		local have, busy = 0, 0
		for _, e in ipairs(folders) do
			if isInstalled(e.pack) then have = have + 1
			elseif isDownloading(e.pack) or e.pack:IsQueued() then busy = busy + 1 end
		end
		if have == #folders then return "Installed", "installed" end
		if busy > 0 then return string.format("Getting %d/%d", have, #folders), "busy" end
		if have > 0 then return string.format("Get rest (%d)", #folders - have), "download" end
		return "Download all", "download"
	end
	row.cols = {
		AverageDiff = #levels > 1 and (tbl.symbol .. levels[1] .. "-" .. levels[#levels]) or (tbl.symbol .. (levels[1] or "")),
		Size = string.format("%dMB", math.floor(row.size / 1048576)),
		PackPlays = string.format("%d", row.charts),
		SongCount = string.format("%d", row.songs),
	}
	return row
end

function ResExtensaPackList:new()
	local o = {
		all = {}, -- folder entries { pack, level, charts, table } from DLMAN:BMSGetPacks()
		rows = {}, -- what is shown: table rows, each followed by its folders when open
		open = {}, -- table prefix -> true
		page = 1,
		perPage = 15,
		name = "",
		sortColumn = "name",
		sortIsAscending = true,
		loading = false,
		loaded = false,
		failed = false,
		isResExtensa = true,
		-- column titles in place of EtternaOnline's
		headers = { AverageDiff = "Level", PackPlays = "Charts" },
	}
	setmetatable(o, { __index = ResExtensaPackList })
	return o
end

function ResExtensaPackList:Load()
	if self.loading then return end
	self.loading = true
	self.failed = false
	DLMAN:BMSRefreshPacks(function(ok, count)
		self.loading = false
		self.loaded = ok
		self.failed = not ok
		self.all = DLMAN:BMSGetPacks()
		for _, e in ipairs(self.all) do
			local tbl, level = tableOf(e.pack:GetName())
			e.table = tbl
			e.level = level ~= "" and level or (e.level or "")
			e.size = e.pack:GetSize()
			e.songs = e.pack:GetSongCount()
			e.charts = e.charts or 0
			e.name = "      " .. tbl.symbol .. " " .. e.level .. "   (" .. e.pack:GetName() .. ")"
			e.cols = { AverageDiff = tbl.symbol .. e.level, PackPlays = string.format("%d", e.charts) }
		end
		self:Apply()
		MESSAGEMAN:Broadcast("PackListRequestFinished", { packList = self })
	end)
end

function ResExtensaPackList:Apply()
	local q = (self.name or ""):lower()
	-- folders by table, after the search
	local byTable, tables = {}, {}
	for _, e in ipairs(self.all) do
		local t = e.table
		local hit = q == "" or e.pack:GetName():lower():find(q, 1, true) or t.name:lower():find(q, 1, true)
			or (t.symbol .. e.level):lower():find(q, 1, true)
		if hit then
			if not byTable[t.prefix] then
				byTable[t.prefix] = {}
				tables[#tables + 1] = t
			end
			table.insert(byTable[t.prefix], e)
		end
	end
	local key = sorters[self.sortColumn] or sorters.name
	local asc = self.sortIsAscending
	local function cmp(a, b)
		local ka, kb = key(a), key(b)
		if ka == kb then return naturalKey(a.pack:GetName()) < naturalKey(b.pack:GetName()) end
		if asc then return ka < kb end
		return ka > kb
	end
	local tableRows = {}
	for _, t in ipairs(tables) do
		local folders = byTable[t.prefix]
		table.sort(folders, function(a, b) return naturalKey(a.level) < naturalKey(b.level) end)
		tableRows[#tableRows + 1] = makeTableRow(t, folders)
	end
	table.sort(tableRows, cmp)
	local rows = {}
	for _, row in ipairs(tableRows) do
		local isOpen = self.open[row.table.prefix] or q ~= "" -- a search shows what it found
		row.name = (isOpen and "[-] " or "[+] ") .. row.table.name .. string.format("   %d folder%s", #row.folders, #row.folders == 1 and "" or "s")
		row.onNameClick = function()
			self.open[row.table.prefix] = not self.open[row.table.prefix]
			self:Apply()
		end
		rows[#rows + 1] = row
		if isOpen then
			local folders = {}
			for i, e in ipairs(row.folders) do folders[i] = e end
			if self.sortColumn ~= "name" and self.sortColumn ~= "level" then table.sort(folders, cmp) end
			for _, e in ipairs(folders) do rows[#rows + 1] = e end
		end
	end
	self.rows = rows
	self.page = math.max(1, math.min(self.page, self:GetTotalPages()))
end

-- tags are EtternaOnline's; they don't apply here
function ResExtensaPackList:FilterAndSearch(name, tags, tagsMatchAny, perPage)
	self.name = name or ""
	self.perPage = math.max(1, perPage or self.perPage)
	self.page = 1
	if not self.loaded and not self.loading then
		self:Load()
	end
	self:Apply()
	return self
end

-- loads the list again from the site
function ResExtensaPackList:Reload()
	self.loaded = false
	self:Load()
end

function ResExtensaPackList:IsAwaitingRequest() return self.loading end
function ResExtensaPackList:HasFailed() return self.failed end

-- the rows on the current page: table rows and folder entries
function ResExtensaPackList:GetEntries()
	local out = {}
	local first = (self.page - 1) * self.perPage
	for i = 1, self.perPage do
		out[i] = self.rows[first + i]
	end
	return out
end

function ResExtensaPackList:GetPacks()
	local out = {}
	for i, e in pairs(self:GetEntries()) do
		out[i] = e.pack
	end
	return out
end

function ResExtensaPackList:IsInstalled(i)
	local e = self:GetEntries()[i]
	if not e then return false end
	if e.isTable then
		return (e.status()) == "Installed"
	end
	return isInstalled(e.pack)
end

function ResExtensaPackList:GetCachedPacks()
	local out = {}
	for i, e in ipairs(self.all) do out[i] = e.pack end
	return out
end

function ResExtensaPackList:GetCurrentPage() return self.page end
function ResExtensaPackList:GetTotalPages() return math.max(1, math.ceil(#self.rows / self.perPage)) end
-- the count in the corner: folders found
function ResExtensaPackList:GetTotalResults()
	local n = 0
	for _, r in ipairs(self.rows) do if not r.isTable then n = n + 1 end end
	if n == 0 then
		for _, r in ipairs(self.rows) do n = n + #r.folders end
	end
	return n
end

function ResExtensaPackList:NextPage()
	if self.page < self:GetTotalPages() then self.page = self.page + 1 end
	return true
end

function ResExtensaPackList:PrevPage()
	if self.page > 1 then self.page = self.page - 1 end
	return true
end

function ResExtensaPackList:SortByColumn(column)
	if column == self.sortColumn then
		self.sortIsAscending = not self.sortIsAscending
	else
		self.sortColumn = column
		self.sortIsAscending = true
	end
	self.page = 1
	self:Apply()
end

function ResExtensaPackList:SortByName() self:SortByColumn("name") end
function ResExtensaPackList:SortByOverall() self:SortByColumn("level") end -- the "Level" column
function ResExtensaPackList:SortBySize() self:SortByColumn("size") end
function ResExtensaPackList:SortBySongs() self:SortByColumn("songs") end
function ResExtensaPackList:SortByPlays() self:SortByColumn("charts") end -- the "Charts" column
