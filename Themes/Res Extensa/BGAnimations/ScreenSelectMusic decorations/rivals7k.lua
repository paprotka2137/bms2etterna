-- 7k: the "Rivals" window (key 7, its look is Scripts/ECFNWindow.lua), the game's side of the ranking site's rivals (#/rivals
-- and a profile's Rivals tab). It uses the same rivals as the site and the
-- chat's /rival, through POST /api/game/chat/rival:
--   PASSED YOU  charts a rival passed your best EX on in the last 30 days
--               (op=beaten, the site's "Passed you" list), newest first
--   RIVALS      your rivals with how many charts each one is ahead of you /
--               behind you on (op=list); a click opens VS with that rival
--   VS          one rival chart by chart (op=vs): AHEAD lists the charts
--               they beat you on, BEHIND the ones you beat them on, the
--               smallest gap first, so the top rows are the easiest to take
-- "+ ADD" adds a rival by nickname, VS has REMOVE / ADD for the one shown.
-- Clicking a chart row moves the wheel to its song (gray = not on this
-- computer). Needs the in-game login of the ranking site (Ranking window).
local W = ECFNWindow
local tab = 13
local listY = 318
local rows = 14
local page = 0

-- kept in a global so the data and the view stay when the screen is reloaded
BMSRivals = BMSRivals or {mode = "passed", vsSide = "ahead"}
local S = BMSRivals
local RELOAD = 30 -- seconds before opening the window asks the site again

---------------------------------------------------------------------------
-- talking to the site
---------------------------------------------------------------------------
local function split(s, sep)
	local out = {}
	local start = 1
	while true do
		local i = s:find(sep, start, true)
		if not i then
			out[#out + 1] = s:sub(start)
			return out
		end
		out[#out + 1] = s:sub(start, i - 1)
		start = i + #sep
	end
end

local function parse(body)
	local lines = {}
	for _, l in ipairs(split((body or ""):gsub("\r", ""), "\n")) do
		if l ~= "" then
			lines[#lines + 1] = split(l, "\t")
		end
	end
	return lines
end

local function errorOf(status, lines)
	if status == 0 then
		return "No connection to the ranking site"
	end
	local msg = lines[1] and lines[1][1] == "ERR" and lines[1][2]
	if msg == "op must be add or remove" then
		-- a site from before this window: the worker needs deploying
		return "The ranking site does not have this yet (deploy the site's worker)"
	end
	return msg or ("Site error " .. tostring(status))
end

local function loggedIn()
	return BMSRanking ~= nil and BMSRanking.loggedIn ~= nil and BMSRanking.loggedIn()
end

local function refresh()
	MESSAGEMAN:Broadcast("BMSRivalsRefresh")
end

-- the last error of each request (list, beaten, vs, add, remove)
S.errs = S.errs or {}
local function request(params, done)
	DLMAN:BMSRequest("POST", "/api/game/chat/rival", params, function(status, body)
		local lines = parse(body)
		if status ~= 200 or not lines[1] or lines[1][1] ~= "OK" then
			S.errs[params.op] = errorOf(status, lines)
		else
			S.errs[params.op] = nil
			done(lines)
		end
		refresh()
	end)
end

local function loadList()
	request({op = "list", name = ""}, function(lines)
		local list = {}
		for i = 2, #lines do
			local f = lines[i]
			list[#list + 1] = {name = f[1] or "?", ahead = tonumber(f[2]) or 0, behind = tonumber(f[3]) or 0}
		end
		S.list = list
		S.listTime = GetTimeSinceStart()
		-- the chat's player menu knows who is a rival too
		if BMSChat and BMSChat.rivals then
			BMSChat.rivals = {}
			for _, r in ipairs(list) do
				BMSChat.rivals[string.lower(r.name)] = r.name
			end
		end
	end)
end

local function loadPassed()
	request({op = "beaten", name = ""}, function(lines)
		local out = {}
		for i = 2, #lines do
			local f = lines[i]
			if f[1] == "B" then
				out[#out + 1] = {
					rival = f[2] or "?", ck = f[3] or "", title = f[4] or "", lv = f[5] or "", tbl = f[6] or "",
					them = tonumber(f[7]) or 0, me = tonumber(f[8]) or 0,
				}
			end
		end
		S.passed = out
		S.passedTime = GetTimeSinceStart()
	end)
end

local function loadVs(name)
	S.vsName = name
	S.vs = nil
	request({op = "vs", name = name}, function(lines)
		local v = {name = lines[1][2] or name, isRival = lines[1][3] == "1", ahead = {}, behind = {}}
		for i = 2, #lines do
			local f = lines[i]
			if f[1] == "C" then
				local e = {
					ck = f[2] or "", title = f[3] or "", lv = f[4] or "", tbl = f[5] or "",
					them = tonumber(f[6]) or 0, me = tonumber(f[7]) or 0,
					themLamp = tonumber(f[8]), myLamp = tonumber(f[9]),
				}
				local side = e.them > e.me and v.ahead or v.behind
				side[#side + 1] = e
			end
		end
		S.vsName = v.name
		S.vs = v
		S.vsTime = GetTimeSinceStart()
	end)
end

local function setRival(name, op)
	S.errs.add, S.errs.remove = nil, nil
	request({op = op, name = name}, function(lines)
		local nick = lines[1][3] or name
		if S.vs and string.lower(S.vs.name) == string.lower(nick) then
			S.vs.isRival = lines[1][2] == "1"
		end
		if op == "add" then
			S.mode = "vs"
			page = 0
			loadVs(nick)
		end
		loadList()
		loadPassed()
	end)
end

local function stale(time)
	return not time or GetTimeSinceStart() - time > RELOAD
end

local function loadAll()
	if not loggedIn() then
		return
	end
	if stale(S.listTime) then
		loadList()
	end
	if stale(S.passedTime) then
		loadPassed()
	end
	if S.mode == "vs" and S.vsName and stale(S.vsTime) then
		loadVs(S.vsName)
	end
end

---------------------------------------------------------------------------
-- what the rows show
---------------------------------------------------------------------------
local function score(tbl, ex)
	if tbl == "o2jam" then
		return string.format("%.2f%%", ex / 1000)
	end
	return tostring(ex)
end
local function gap(tbl, d)
	if tbl == "o2jam" then
		return string.format("+%.2f%%", d / 1000)
	end
	return "+" .. d
end

-- the error of the request behind the view shown
local viewOp = {passed = "beaten", list = "list", vs = "vs"}
local function viewErr()
	return S.errs[viewOp[S.mode]]
end

local function current()
	if S.mode == "list" then
		return S.list or {}
	elseif S.mode == "vs" then
		return S.vs and S.vs[S.vsSide] or {}
	end
	return S.passed or {}
end
local function entry(i)
	return current()[page * rows + i]
end

local function songOf(e)
	return e and e.ck and e.ck ~= "" and SONGMAN:GetSongByChartKey(e.ck) or nil
end
local function titleOf(e)
	local song = songOf(e)
	return song and song:GetDisplayMainTitle() or e.title, song and W.pale or W.gray
end
local function lampColor(lamp)
	if lamp and lamp >= 1 and lamp <= 6 and getBMSLampInfo then
		return getBMSLampInfo(lamp, 2)
	end
	return W.white
end

local t = W.frame(tab, "BMSRivals", function()
	page = 0
	if S.mode == "vs" and not S.vsName then
		S.mode = "passed"
	end
	loadAll()
end)
t.BMSRivalsRefreshMessageCommand = function(self)
	if self.open then
		self:playcommand("Show")
	end
end

-- views
local function setMode(m)
	S.errs.add, S.errs.remove = nil, nil
	S.mode = m
	page = 0
	if m == "vs" and S.vsName and stale(S.vsTime) then
		loadVs(S.vsName)
	end
	refresh()
end
local function inVs()
	return loggedIn() and S.mode == "vs" and S.vs ~= nil
end

t[#t + 1] = W.info(function()
	if not loggedIn() then
		return ""
	elseif S.mode == "vs" then
		return S.vs and S.vs.name or S.vsName or ""
	end
	return S.list and string.format("%d rival%s", #S.list, #S.list == 1 and "" or "s") or ""
end)
t[#t + 1] = W.drop(0, {
	W.switch {
		x = W.LEFT, y = W.CONTROLS, items = {{"passed", "PASSED YOU"}, {"list", "RIVALS"}, {"vs", "VS"}},
		get = function()
			return S.mode
		end,
		set = setMode,
		enabled = function(m)
			return loggedIn() and (m ~= "vs" or S.vsName ~= nil)
		end,
	},
	-- by nickname
	W.button {x = W.RIGHT, y = W.CONTROLS, w = 200, align = 1, label = "ADD RIVAL", main = true, enabled = loggedIn, click = function()
		easyInputStringWithFunction("Nickname of the rival on the ranking site:", 32, false, function(answer)
			answer = (answer or ""):gsub("^%s+", ""):gsub("%s+$", "")
			if answer ~= "" then
				setRival(answer, "add")
			end
		end)
	end},
})

-- second line: what the view is about, or what went wrong in red; VS: which
-- side, and rival or not
t[#t + 1] = W.drop(0.02, {
	W.switch {
		x = W.LEFT, y = 256, px = 24, gap = 26, shown = inVs,
		items = {
			{"ahead", function()
				return "AHEAD " .. (S.vs and #S.vs.ahead or 0)
			end},
			{"behind", function()
				return "BEHIND " .. (S.vs and #S.vs.behind or 0)
			end},
		},
		get = function()
			return S.vsSide
		end,
		set = function(side)
			S.vsSide = side
			page = 0
			refresh()
		end,
	},
	W.button {
		x = W.RIGHT, y = 256, w = 200, h = 34, px = 17, align = 1, shown = inVs,
		label = function()
			return S.vs and not S.vs.isRival and "ADD" or "REMOVE RIVAL"
		end,
		click = function()
			if S.vs then
				setRival(S.vs.name, S.vs.isRival and "remove" or "add")
			end
		end,
	},
	W.text {x = W.LEFT, y = 256, px = 21, font = rxFont.semibold, w = 1150, color = W.gray, get = function()
		local err = loggedIn() and (S.errs.add or S.errs.remove or viewErr())
		if err and not inVs() then
			return err, W.red
		elseif not loggedIn() or S.mode == "vs" then
			return ""
		elseif S.mode == "list" then
			return "Best EX on the charts you both cleared."
		end
		return S.passed and string.format("They passed your best EX on %d chart%s in the last 30 days.", #S.passed, #S.passed == 1 and "" or "s") or ""
	end},
	W.text {x = 960, y = 256, px = 18, font = rxFont.semibold, align = 1, w = 480, color = W.red, get = function()
		return inVs() and (S.errs.add or S.errs.remove or viewErr()) or "", W.red
	end},
})

-- the columns of each view
local lists = {
	list = {
		{x = W.LEFT, head = "RIVAL", font = rxFont.bold, px = 25, w = 480, get = function(e)
			return e.name, W.pale
		end},
		{x = 760, align = 1, head = "AHEAD OF YOU", px = 26, get = function(e)
			return tostring(e.ahead), W.red
		end},
		{x = 960, align = 1, head = "BEHIND YOU", px = 26, get = function(e)
			return tostring(e.behind), W.green
		end},
		{x = W.RIGHT, align = 1, px = 20, get = function()
			return "VS", W.gray
		end},
	},
	passed = {
		{x = W.LEFT, head = "RIVAL", font = rxFont.bold, px = 22, w = 180, get = function(e)
			return e.rival, W.white
		end},
		{x = 244, head = "LEVEL", w = 80, get = function(e)
			return e.lv, W.lime
		end},
		{x = 340, head = "TITLE", font = rxFont.bold, px = 23, w = 470, get = titleOf},
		{x = 950, align = 1, head = "RIVAL", get = function(e)
			return score(e.tbl, e.them), W.white
		end},
		{x = 1080, align = 1, head = "YOU", get = function(e)
			return score(e.tbl, e.me), W.gray
		end},
		{x = W.RIGHT, align = 1, head = "GAP", px = 25, get = function(e)
			return gap(e.tbl, e.them - e.me), W.red
		end},
	},
	vs = {
		{x = W.LEFT, head = "LEVEL", w = 90, get = function(e)
			return e.lv, W.lime
		end},
		{x = 150, head = "TITLE", font = rxFont.bold, px = 23, w = 660, get = titleOf},
		{x = 950, align = 1, head = "RIVAL", get = function(e)
			return score(e.tbl, e.them), lampColor(e.themLamp)
		end},
		{x = 1080, align = 1, head = "YOU", get = function(e)
			return score(e.tbl, e.me), lampColor(e.myLamp)
		end},
		{x = W.RIGHT, align = 1, head = "GAP", px = 25, get = function(e)
			return gap(e.tbl, math.abs(e.them - e.me)), e.them > e.me and W.red or W.green
		end},
	},
}
for mode, cols in pairs(lists) do
	t[#t + 1] = W.list {
		y = listY, rows = rows, cols = cols, entry = entry,
		shown = function()
			return loggedIn() and S.mode == mode
		end,
		id = function()
			return mode .. " " .. S.vsSide .. " " .. page .. " " .. #current() .. (S.vsName or "")
		end,
		-- your own lamp, or who is ahead
		lamp = mode == "vs" and function(e)
			return rxSiteLampColor(e.myLamp)
		end or nil,
		click = function(e)
			if mode == "list" then
				S.mode = "vs"
				page = 0
				loadVs(e.name)
				refresh()
				return
			end
			local song = songOf(e)
			if song then
				W.pickSong(song)
			end
		end,
	}
end

-- in place of an empty list: why it is empty
t[#t + 1] = W.empty(listY + 60, function()
	if not loggedIn() then
		return "Log in to the ranking site in the Ranking window (key 1)"
	elseif viewErr() or #current() > 0 then
		return ""
	elseif S.mode == "list" then
		return S.list and "No rivals yet" or "Loading..."
	elseif S.mode == "passed" then
		return S.passed and "No rival passed you in the last 30 days" or "Loading..."
	elseif not S.vs then
		return "Loading..."
	elseif S.vsSide == "ahead" then
		return S.vs.name .. " is not ahead of you on any chart"
	end
	return "You are not ahead of " .. S.vs.name .. " on any chart"
end)
t[#t + 1] = W.pager {
	tab = tab, rows = rows,
	count = function()
		return loggedIn() and #current() or 0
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
	if not loggedIn() then
		return ""
	elseif S.mode == "list" then
		return "Click a rival to compare chart by chart."
	elseif S.mode == "vs" then
		return "Charts you both cleared, the smallest gap first."
	end
	return "Click a line to go to the song."
end)

return t
