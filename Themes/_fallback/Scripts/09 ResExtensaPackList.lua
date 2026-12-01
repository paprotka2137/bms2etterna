--- The pack downloader's "res extensa" source: the convert packs listed by the
-- ranking site (GET /api/packs, see DLMAN:BMSRefreshPacks). Same methods as
-- PackList (09 PackList.lua) so packlistDisplay.lua can switch between them,
-- but the whole list comes in one request and search/sort/pages happen here.
-- @module 09_ResExtensaPackList

ResExtensaPackList = {}

-- "3slash10" after "3slash9": compare runs of digits as numbers
local function naturalKey(s)
	return (s or ""):lower():gsub("%-?%d+", function(n)
		return string.format("%012d", tonumber(n) + 100000)
	end)
end

local sorters = {
	name = function(e) return naturalKey(e.pack:GetName()) end,
	level = function(e) return naturalKey(e.level) end,
	size = function(e) return e.pack:GetSize() end,
	songs = function(e) return e.pack:GetSongCount() end,
	charts = function(e) return e.charts end,
}

function ResExtensaPackList:new()
	local o = {
		all = {}, -- { {pack, level, charts}, ... } from DLMAN:BMSGetPacks()
		filtered = {},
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
			e.cols = { AverageDiff = e.level, PackPlays = string.format("%d", e.charts) }
		end
		self:Apply()
		MESSAGEMAN:Broadcast("PackListRequestFinished", { packList = self })
	end)
end

function ResExtensaPackList:Apply()
	local q = (self.name or ""):lower()
	local out = {}
	for _, e in ipairs(self.all) do
		if q == "" or e.pack:GetName():lower():find(q, 1, true) or (e.level or ""):lower():find(q, 1, true) then
			out[#out + 1] = e
		end
	end
	local key = sorters[self.sortColumn] or sorters.name
	local asc = self.sortIsAscending
	table.sort(out, function(a, b)
		local ka, kb = key(a), key(b)
		if ka == kb then return naturalKey(a.pack:GetName()) < naturalKey(b.pack:GetName()) end
		if asc then return ka < kb end
		return ka > kb
	end)
	self.filtered = out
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

-- the entries ({pack, level, charts}) on the current page
function ResExtensaPackList:GetEntries()
	local out = {}
	local first = (self.page - 1) * self.perPage
	for i = 1, self.perPage do
		out[i] = self.filtered[first + i]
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

function ResExtensaPackList:GetCachedPacks()
	local out = {}
	for i, e in ipairs(self.all) do out[i] = e.pack end
	return out
end

function ResExtensaPackList:GetCurrentPage() return self.page end
function ResExtensaPackList:GetTotalPages() return math.max(1, math.ceil(#self.filtered / self.perPage)) end
function ResExtensaPackList:GetTotalResults() return #self.filtered end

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
