-- 7k: the "Playlists" window (key 4, its look is Scripts/ECFNWindow.lua).
-- The playlists on the left (clicking one makes it the active one), the
-- charts of the active one on the right. NEW asks for a name, ADD puts the
-- selected chart in the active playlist, PLAY plays it as a course, the X on
-- a chart takes it out.
local W = ECFNWindow
local tab = 7
local listY = 270
local plRows, chartRows = 15, 15
local plPage, chartPage = 0, 0
local playlists = {}
local active

local function plPages()
	return math.max(1, math.ceil(#playlists / plRows))
end
local function chartPages()
	local n = active and #active:GetAllSteps() or 0
	return math.max(1, math.ceil(n / chartRows))
end

local function gather()
	local was = active and active:GetName()
	playlists = SONGMAN:GetPlaylists() or {}
	table.sort(playlists, function(a, b)
		return a:GetName():lower() < b:GetName():lower()
	end)
	local a = SONGMAN:GetActivePlaylist()
	active = nil
	for i, pl in ipairs(playlists) do
		if a and pl:GetName() == a:GetName() then
			active = pl
			-- another one was picked (or a new one made): show the page it is on
			if pl:GetName() ~= was then
				plPage = math.floor((i - 1) / plRows)
			end
		end
	end
	-- a page can be gone (its last playlist or chart was taken out)
	plPage = math.min(plPage, plPages() - 1)
	chartPage = math.min(chartPage, chartPages() - 1)
end

local function charts()
	return active and active:GetAllSteps() or {}
end

local function plEntry(i)
	return playlists[plPage * plRows + i]
end

local function chartEntry(i)
	return charts()[chartPage * chartRows + i]
end

local t = W.frame(tab, "BMSPlaylists", function()
	active = nil
	plPage, chartPage = 0, 0
	gather()
end)
t.BMSPlaylistsRefreshMessageCommand = function(self)
	if self.open then
		gather()
		self:playcommand("Show")
	end
end
-- the engine's new playlist dialog ends with this
t.DisplayAllPlaylistsMessageCommand = t.BMSPlaylistsRefreshMessageCommand
local function refresh()
	MESSAGEMAN:Broadcast("BMSPlaylistsRefresh")
end

local function isActive(pl)
	return active ~= nil and pl:GetName() == active:GetName()
end

t[#t + 1] = W.info(function()
	return active and active:GetName() or ""
end)
-- the playlists' side, and the charts' side
local SPLIT, CHARTS_X = 400, 440
t[#t + 1] = W.drop(0, {
	W.button {x = W.LEFT, y = W.CONTROLS, w = 170, label = "NEW", click = function()
		SONGMAN:NewPlaylist()
	end},
	W.button {
		x = CHARTS_X, y = W.CONTROLS, w = 250, label = "ADD THIS CHART",
		click = function()
			SCREENMAN:GetTopScreen():AddCurrentChartToActivePlaylist()
			refresh()
		end,
		enabled = function()
			return active ~= nil and GAMESTATE:GetCurrentSteps() ~= nil
		end,
	},
	W.button {
		x = W.RIGHT, y = W.CONTROLS, w = 200, align = 1, label = "PLAY", main = true,
		click = function()
			SCREENMAN:GetTopScreen():StartPlaylistAsCourse(active:GetName())
		end,
		enabled = function()
			return active ~= nil and active:GetNumCharts() > 0
		end,
	},
})

t[#t + 1] = W.list {
	y = listY, rows = plRows, x = W.LEFT - 20, w = SPLIT - W.LEFT + 20,
	entry = plEntry,
	id = function()
		return tostring(plPage)
	end,
	picked = isActive,
	click = function(pl)
		SONGMAN:SetActivePlaylist(pl:GetName())
		chartPage = 0
		refresh()
	end,
	cols = {
		{x = W.LEFT, head = "PLAYLIST", font = rxFont.bold, px = 23, w = 270, get = function(pl)
			return pl:GetName(), W.pale
		end},
		{x = SPLIT - 16, align = 1, head = "CHARTS", px = 22, get = function(pl)
			return tostring(pl:GetNumCharts()), W.gray
		end},
	},
}

-- the playlist's own chart (7K, 9K, DP...), not the song's 7K one
local function chartSong(i)
	local k = chartPage * chartRows + i
	local song = active and active:GetSonglist()[k]
	return song, song and (active:GetStepslist()[k] or getBMSSongSteps(song))
end
t[#t + 1] = W.list {
	y = listY, rows = chartRows, x = CHARTS_X - 20, w = W.END - CHARTS_X + 20,
	entry = chartEntry,
	id = function()
		return (active and active:GetName() or "") .. " " .. chartPage
	end,
	click = function(_, i)
		local song = chartSong(i)
		if song then
			W.pickSong(song)
		end
	end,
	cols = {
		{x = CHARTS_X, head = "LEVEL", w = 104, get = function(_, i)
			local song, steps = chartSong(i)
			if not song then
				return ""
			end
			local _, name = getBMSLevel(song, steps)
			-- every table the chart is in
			return rxTablesLabel and rxTablesLabel(steps:GetChartKey(), steps, song, nil, name) or name or "", W.lime
		end},
		{x = CHARTS_X + 120, head = "TITLE", font = rxFont.bold, px = 23, w = 460, get = function(ch)
			return ch:GetSongTitle(), ch:IsLoaded() and W.pale or W.red
		end},
		{x = 1130, align = 1, head = "RATE", px = 20, get = function(ch)
			return getRateString(notShit.round(ch:GetRate(), 3)), W.gray
		end},
		W.deleteCol(1178, function(i)
			if active and chartEntry(i) then
				active:DeleteChart(chartPage * chartRows + i)
				refresh()
			end
		end),
	},
}
t[#t + 1] = W.empty(listY + 60, function()
	return #playlists == 0 and "No playlists yet" or ""
end, W.LEFT, SPLIT - W.LEFT - 20)
t[#t + 1] = W.empty(listY + 60, function()
	if not active then
		return #playlists > 0 and "Pick a playlist" or ""
	end
	return #charts() == 0 and "Empty, add a chart" or ""
end, CHARTS_X, W.RIGHT - CHARTS_X)

local plPager = {
	rows = plRows,
	count = function()
		return #playlists
	end,
	get = function()
		return plPage
	end,
	set = function(to)
		plPage = to
		refresh()
	end,
}
local chartPager = {
	x = CHARTS_X, rows = chartRows,
	count = function()
		return #charts()
	end,
	get = function()
		return chartPage
	end,
	set = function(to)
		chartPage = to
		refresh()
	end,
}
t[#t + 1] = W.pager(plPager)
t[#t + 1] = W.pager(chartPager)
-- the mouse wheel turns the side it is over
W.onScroll(tab, function(delta)
	local side = INPUTFILTER:GetMouseX() < ecfnX(SPLIT + 20) and plPager or chartPager
	local to = side.get() + delta
	if to >= 0 and to < math.ceil(side.count() / side.rows) then
		side.set(to)
	end
end)

return t
