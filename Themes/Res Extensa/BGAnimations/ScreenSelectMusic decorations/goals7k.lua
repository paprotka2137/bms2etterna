-- 7k: the "Goals" window (key 3, its look is Scripts/ECFNWindow.lua): the
-- profile's score goals (7K, 9K, 10K, DP), open ones first. The line under a
-- row is how far the best play is on the way to the goal.
-- ADD sets a goal on the selected chart, clicking a row moves the wheel to
-- its song, the X on a row deletes that goal.
local W = ECFNWindow
local tab = 6
local rows = 15
local page = 0
local goals = {}

local function gather()
	goals = {}
	local profile = PROFILEMAN:GetProfile(PLAYER_1)
	profile:SetFromAll()
	for _, g in ipairs(profile:GetGoalTable() or {}) do
		local steps = SONGMAN:GetStepsByChartKey(g:GetChartKey())
		if steps and isBMSStepsType(steps:GetStepsType()) then
			local song = SONGMAN:GetSongByChartKey(g:GetChartKey())
			local level, levelName = getBMSLevel(song, steps)
			local pb = g:GetPBUpTo()
			goals[#goals + 1] = {
				goal = g, song = song, steps = steps,
				-- every table the chart is in
				levelName = rxTablesLabel and rxTablesLabel(g:GetChartKey(), steps, song, nil, levelName) or levelName,
				-- goals are reached on the wife percent, so that is what BEST shows
				done = g:IsAchieved(), best = pb and pb:GetWifeScore() or nil,
			}
		end
	end
	table.sort(goals, function(a, b)
		if a.done ~= b.done then return not a.done end
		return a.goal:WhenAssigned() > b.goal:WhenAssigned()
	end)
end

local function pages()
	return math.max(1, math.ceil(#goals / rows))
end

local t = W.frame(tab, "BMSGoals", function()
	gather()
	page = 0
end)
t.BMSGoalsRefreshMessageCommand = function(self)
	if self.open then
		gather()
		page = math.min(page, pages() - 1)
		self:playcommand("Show")
	end
end
local function refresh()
	MESSAGEMAN:Broadcast("BMSGoalsRefresh")
end

t[#t + 1] = W.info(function()
	local open = 0
	for _, g in ipairs(goals) do
		if not g.done then
			open = open + 1
		end
	end
	return #goals > 0 and string.format("%d open, %d reached", open, #goals - open) or ""
end)
t[#t + 1] = W.drop(0, {
	W.button {
		x = W.LEFT, y = W.CONTROLS, w = 300, label = "ADD THIS CHART", main = true,
		click = function()
			SCREENMAN:GetTopScreen():GoalFromCurrentChart()
			refresh()
		end,
		enabled = function()
			return GAMESTATE:GetCurrentSteps() ~= nil
		end,
	},
	W.text {x = W.LEFT + 324, y = W.CONTROLS, px = 20, font = rxFont.semibold, w = 820, color = W.gray, get = function()
		local song = GAMESTATE:GetCurrentSong()
		return song and song:GetDisplayMainTitle() or ""
	end},
})

local listY = 270
local TITLE_X = 176
t[#t + 1] = W.list {
	y = listY, rows = rows,
	entry = function(i)
		return goals[page * rows + i]
	end,
	id = function()
		return page .. " " .. #goals
	end,
	click = function(e)
		W.pickSong(e.song, e.steps)
	end,
	lamp = function(e)
		return e.done and W.green or rxColor("noplay")
	end,
	cols = {
		{x = W.LEFT, head = "LEVEL", w = 112, get = function(e)
			return e.levelName, W.lime
		end},
		{x = TITLE_X, head = "TITLE", font = rxFont.bold, px = 23, w = 550, get = function(e)
			return e.song and e.song:GetDisplayMainTitle() or "", e.done and W.gray or W.pale
		end},
		{x = 800, align = 0.5, head = "RATE", px = 20, get = function(e)
			return getRateString(notShit.round(e.goal:GetRate(), 3)), W.gray
		end},
		{x = 980, align = 1, head = "GOAL", px = 25, get = function(e)
			return string.format("%.2f%%", e.goal:GetPercent() * 100)
		end},
		{x = 1130, align = 1, head = "BEST", px = 25, get = function(e)
			return e.best and string.format("%.2f%%", e.best * 100) or "-", e.done and W.green or W.gray
		end},
		-- how much of the goal the best play has
		{make = function(_, y)
			return Def.Quad {
				InitCommand = function(self)
					self:halign(0):xy(TITLE_X, y + W.ROW / 2 - 2):zoomto(0, 3)
				end,
				RowCommand = function(self, params)
					local e = params.e
					local goal = e.goal:GetPercent()
					local part = goal > 0 and math.max(0, math.min(1, (e.best or 0) / goal)) or 0
					self:zoomto((1130 - TITLE_X) * part, 3):diffuse(e.done and W.green or W.lime):diffusealpha(0.7)
				end,
			}
		end},
		W.deleteCol(1178, function(i)
			local e = goals[page * rows + i]
			if e then
				e.goal:Delete()
				refresh()
			end
		end),
	},
}
t[#t + 1] = W.empty(listY + 60, function()
	return #goals == 0 and "No goals yet" or ""
end)
t[#t + 1] = W.pager {
	tab = tab, rows = rows,
	count = function()
		return #goals
	end,
	get = function()
		return page
	end,
	set = function(to)
		page = to
		refresh()
	end,
}
t[#t + 1] = W.hint(function()
	return #goals > 0 and "Click a goal to go to its song." or "A goal is a score you want to reach on a chart."
end)

return t
