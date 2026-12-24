-- 7k: the "Dan" window (key 5, its look is Scripts/ECFNWindow.lua): BMS dan
-- courses (段位認定) from Assets/BMSCourses/. The courses of a set on the left,
-- the picked one with its charts on the right. START plays its charts back to
-- back on a course gauge (CLASS, EX CLASS with HARD, EX HARD CLASS with EX
-- HARD or DEATH), like LR2 / beatoraja. Lanes: off or mirror only.
local W = ECFNWindow
local D = BMSDan
local tab = 11
local rows = 15
local listY = 270

local sets = {}
local setIdx = 1 -- which course file (GENOSIDE, Satellite, Stella...) is listed
local courses = {}
local found = {} -- [i] = {res, n}: the charts on this computer, how many
local sel = 1
local page = 0

local gaugeFromOption = {"Class", "Class", "ExClass", "ExHardClass", "ExHardClass"}
-- a cleared course has the color of its gauge
local gaugeColor = {Class = rxColor("clear"), ExClass = rxColor("white"), ExHardClass = rxColor("exhard")}

local function selected()
	return courses[sel]
end

local function load()
	D.loadSite() -- results from the ranking site too, when logged in
	D.allCourses() -- tags every course with its set name
	sets = D.load()
	if setIdx > #sets then
		setIdx = 1
	end
	courses = sets[setIdx] and sets[setIdx].courses or {}
	found = {}
	for i, c in ipairs(courses) do
		local res, n = D.resolve(c)
		found[i] = {res = res, n = n}
	end
	if sel > #courses then
		sel = 1
	end
	page = math.floor((sel - 1) / rows)
end

-- a course's record: "clear" with its gauge, "failed" with the songs it got
-- to, or nil when it was never played
local function result(c)
	local r = c and D.record(c.id)
	if r and tonumber(r.cleared) == 1 then
		return "clear", r.gauge_type or "Class", r
	elseif r then
		return "failed", r.best_songs or 0, r
	end
	return nil
end
-- what START plays it on
local function courseGauge()
	return gaugeFromOption[getBMSOption("Gauge")] or "Class"
end
local function startable()
	return selected() ~= nil and found[sel].n == #selected().charts
end

local t = W.frame(tab, "BMSDan", load)
local function showOpen(self)
	if self.open then
		self:playcommand("Show")
	end
end
t.BMSDanSiteLoadedMessageCommand = showOpen
-- the gauge picked on song select decides the course gauge
t.BMSOptionChangedMessageCommand = showOpen
t.PlayerOptionsChangedMessageCommand = showOpen
t.BMSDanRefreshMessageCommand = showOpen
local function refresh()
	MESSAGEMAN:Broadcast("BMSDanRefresh")
end

local function pickSet(step)
	setIdx = (setIdx - 1 + step) % #sets + 1
	sel = 1
	load()
	refresh()
end

-- the best clear of the set on the title bar
t[#t + 1] = W.info(function()
	local best = D.best(sets[setIdx] and sets[setIdx].name)
	if best then
		local r = D.record(best.id) or {}
		return "Best: " .. (best.short or best.name) .. "  " .. (D.gaugeNames[r.gauge_type] or "CLASS")
	end
	return #sets > 0 and "No dan cleared yet" or ""
end)
local function manySets()
	return #sets > 1
end
t[#t + 1] = W.drop(0, {
	W.button {x = W.LEFT, y = W.CONTROLS, w = 48, px = 24, label = "<", shown = manySets, click = function()
		pickSet(-1)
	end},
	W.button {x = W.LEFT + 56, y = W.CONTROLS, w = 48, px = 24, label = ">", shown = manySets, click = function()
		pickSet(1)
	end},
	W.text {x = W.LEFT + 128, y = W.CONTROLS, px = 32, w = 980, get = function()
		local c = selected()
		return c and c.set or "No dan courses (Assets/BMSCourses)"
	end},
})

---------------------------------------------------------------------------
-- the courses
---------------------------------------------------------------------------
local LIST_W = 520
t[#t + 1] = W.list {
	y = listY, rows = rows, x = W.LEFT - 20, w = LIST_W,
	entry = function(i)
		return courses[page * rows + i]
	end,
	id = function()
		return setIdx .. " " .. page
	end,
	picked = function(_, i)
		return page * rows + i == sel
	end,
	lamp = function(c)
		local what, gauge = result(c)
		return what == "clear" and gaugeColor[gauge] or rxColor(what == "failed" and "failed" or "noplay")
	end,
	click = function(_, i)
		sel = page * rows + i
		refresh()
	end,
	cols = {
		{x = W.LEFT + 6, head = "COURSE", px = 25, w = 250, get = function(c)
			return c.short or c.name, W.pale
		end},
		{x = W.LEFT + LIST_W - 40, align = 1, head = "RESULT", px = 18, w = 200, get = function(c, i)
			local what, x = result(c)
			local f = found[page * rows + i]
			if what == "clear" then
				return D.gaugeNames[x] or "CLEAR", gaugeColor[x]
			elseif what == "failed" then
				return "FAILED " .. x .. "/" .. #c.charts, W.red
			elseif f.n < #c.charts then
				return "MISSING " .. #c.charts - f.n, W.dim
			end
			return "-", W.dim
		end},
	},
}
t[#t + 1] = W.pager {
	rows = rows,
	count = function()
		return #courses
	end,
	get = function()
		return page
	end,
	set = function(to)
		page = to
		refresh()
	end,
}
-- the mouse wheel goes from course to course
W.onScroll(tab, function(delta)
	if courses[sel + delta] then
		sel = sel + delta
		page = math.floor((sel - 1) / rows)
		refresh()
	end
end)

---------------------------------------------------------------------------
-- the picked one: its name, the result, its charts, START
---------------------------------------------------------------------------
local X = 600
local detail = {
	ShowCommand = function(self)
		self:visible(selected() ~= nil)
	end,
	W.text {x = X - 3, y = 316, px = 78, font = rxFont.heavy, w = W.RIGHT - X, get = function()
		return selected() and (selected().short or selected().name) or ""
	end},
	W.text {x = X, y = 382, px = 24, w = W.RIGHT - X, get = function()
		local what, x, r = result(selected())
		if what == "clear" then
			return "CLEARED ON " .. (D.gaugeNames[x] or x), gaugeColor[x]
		elseif what == "failed" then
			local tries = tonumber(r.attempts) or 0
			return "FAILED ON SONG " .. math.min(tonumber(x) + 1, #selected().charts) .. (tries > 1 and " (" .. tries .. " tries)" or ""), W.red
		end
		return "NOT PLAYED YET", W.gray
	end},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):xy(X, 420):zoomto(W.END - X, 2):diffuse(W.white)
		end,
	},
}
for k = 1, 4 do
	local y = 466 + (k - 1) * 84
	local function chart()
		return selected() and selected().charts[k]
	end
	local function hit()
		return selected() and found[sel].res[k]
	end
	detail[#detail + 1] = W.text {x = X, y = y, px = 46, w = 50, color = W.dim, get = function()
		return chart() and tostring(k) or "", W.dim
	end}
	detail[#detail + 1] = W.text {x = X + 56, y = y - 12, px = 27, font = rxFont.bold, w = W.RIGHT - X - 56, get = function()
		local c = chart()
		return c and (c.table_title or c.title) or "", hit() and W.white or W.red
	end}
	detail[#detail + 1] = W.text {x = X + 56, y = y + 19, px = 18, w = W.RIGHT - X - 56, get = function()
		local h = hit()
		if h then
			return D.tablesText and D.tablesText(h.chartkey) or h.song:GetGroupName(), W.lime
		end
		return chart() and "Not on this computer" or "", W.red
	end}
end
detail[#detail + 1] = W.text {x = X, y = 814, px = 14, text = "COURSE GAUGE", color = W.gray}
detail[#detail + 1] = W.text {x = X, y = 842, px = 28, w = 330, get = function()
	local g = courseGauge()
	local shift = getBMSAutoShift and getBMSAutoShift() and g ~= "Class"
	return D.gaugeNames[g] .. (shift and " + AUTO SHIFT" or ""), gaugeColor[g]
end}
detail[#detail + 1] = W.text {x = W.RIGHT, y = 814, px = 14, align = 1, text = "RULES", color = W.gray}
detail[#detail + 1] = W.text {x = W.RIGHT, y = 842, px = 20, align = 1, text = "1.0x, lanes off or mirror"}
detail[#detail + 1] = W.button {
	x = X, y = 926, w = W.RIGHT - X, h = 72, px = 38, main = true, label = "START", enabled = startable,
	click = function()
		local ok, why = D.start(selected())
		if not ok then
			ms.ok("Dan: " .. tostring(why))
		end
	end,
}
t[#t + 1] = W.drop(0.08, detail)

return t
