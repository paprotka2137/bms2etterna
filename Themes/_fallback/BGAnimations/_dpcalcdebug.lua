-- DP calc debug view (Scripts/DPClearCalc.lua, getDPClearDebug) for a DP 14K
-- chart in song select, the DP side of the 7K one (calcdebug.lua): same keys,
-- same layout, drawn over the whole screen. Each theme's ScreenSelectMusic
-- overlay loads it from here.
--   F5   open / close
--   F6   next graph (note difficulty, left / right hand, miss chance, expected
--        gauge, the notes themselves)
--   F7   next pattern shaded over the graph (a click on a pattern name too)
--   F10  to the next of the seconds that decide the EASY rating
--   a click in the graph: that moment; the notes graph shows 6 s from there

local dbg = {open = false, graph = 1, focus = 0, data = nil, at = nil, spot = 0}
local graphs = {"NOTE DIFFICULTY", "LEFT / RIGHT HAND", "MISS CHANCE", "EXPECTED GAUGE", "NOTES"}
local BINS = 300
local WINDOW = 6 -- seconds of the notes graph

-- laid out in 1080p pixels and zoomed to the screen
local Z = SCREEN_HEIGHT / 1080
local SW, SH = SCREEN_WIDTH / Z, 1080
local m = 24
local legendW = 230
local gx, gy = m + legendW, 150
local gw = SW - gx - m
local bandH, bandGap = 24, 5
local nPat = #DPCalcPatterns
local gh = SH - gy - 50 - nPat * (bandH + bandGap) - 34
local by = gy + gh + 46

local gaugeColors = {color("#7dff4f"), color("#ffffff"), color("#ff4a4a")}
local gaugeNames = {"EASY", "GROOVE", "HARD"}
local partColors = {color("#b0b0b0"), color("#4fa3ff"), color("#ffd23a"), color("#ff4f6a")}
local partNames = {"BOTH HANDS", "OWN HAND", "FINGERING", "JACK"}
local handColors = {color("#ff9a40"), color("#4fc3ff")}
local handNames = {"LEFT HAND", "RIGHT HAND"}
local fingerColors = {[0] = color("#ff5a5a"), color("#ffc040"), color("#7dff4f"), color("#4fc3ff"), color("#c080ff"), [-1] = color("#888888")}

local function rgba(hex, a)
	local c = color(hex)
	c[4] = a
	return c
end

local function quad(v, x1, y1, x2, y2, c)
	v[#v + 1] = {{x1, y1, 0}, c}
	v[#v + 1] = {{x2, y1, 0}, c}
	v[#v + 1] = {{x2, y2, 0}, c}
	v[#v + 1] = {{x1, y2, 0}, c}
end

local function Quads(x, y, build)
	return Def.ActorMultiVertex {
		InitCommand = function(self)
			self:xy(x, y)
		end,
		DrawCommand = function(self)
			local v = {}
			if dbg.data then
				build(v, dbg.data)
			end
			if #v == 0 then
				self:visible(false)
				return
			end
			self:visible(true):SetVertices(v)
			self:SetDrawState {Mode = "DrawMode_Quads", First = 1, Num = #v}
		end,
	}
end

-- text of a height in screen pixels, y is its middle
local function Text(x, y, h, align, maxw, get, c)
	return LoadFont("Common Normal") .. {
		InitCommand = function(self)
			self:xy(x, y):halign(align):valign(0.5)
			self:settext("Ag")
			local z = h / self:GetHeight() * 1.25
			self:zoom(z)
			if maxw then
				self:maxwidth(maxw / z)
			end
			self:diffuse(c or color("1,1,1,1"))
			self:settext("")
		end,
		DrawCommand = function(self)
			self:settext(get() or "")
		end,
	}
end

local function dpSteps()
	local steps = GAMESTATE:GetCurrentSteps()
	return steps and isDPSteps(steps) and steps or nil
end

local function load()
	dbg.data = nil
	local steps = dpSteps()
	if not dbg.open or not steps then
		return
	end
	local rate = GAMESTATE:GetSongOptionsObject("ModsLevel_Preferred"):MusicRate()
	local ok, d = pcall(getDPClearDebug, steps, rate)
	if ok and d then
		d.first = d.t[1]
		d.last = math.max(d.t[#d.t], d.first + 1)
		-- opens at the second that decides the rating most
		dbg.spot = 1
		dbg.at = d.decides.seconds[1] and d.decides.seconds[1][1] or d.first
		dbg.data = d
	elseif not ok then
		SCREENMAN:SystemMessage("DP calc debug: " .. tostring(d))
	end
end

local function xOf(d, time)
	return (time - d.first) / (d.last - d.first) * gw
end
-- the notes graph's window: a second before the moment picked
local function window(d)
	local from = math.max(d.first - .2, math.min(dbg.at - 1, d.last - WINDOW + .2))
	return from, from + WINDOW
end

local function bins(d)
	local b = {}
	for i = 1, BINS do
		b[i] = {}
	end
	for i, time in ipairs(d.t) do
		local k = math.min(BINS, math.floor((time - d.first) / (d.last - d.first) * BINS) + 1)
		local list = b[k]
		list[#list + 1] = i
	end
	return b
end

local function mmss(s)
	s = math.max(0, math.floor(s + 0.5))
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local t = Def.ActorFrame {
	Name = "DPCalcDebug",
	InitCommand = function(self)
		self:zoom(Z):visible(false)
	end,
	BeginCommand = function(self)
		SCREENMAN:GetTopScreen():AddInputCallback(function(event)
			if event.type ~= "InputEventType_FirstPress" then
				return false
			end
			local b = event.DeviceInput.button
			if b == "DeviceButton_F5" and (dbg.open or dpSteps()) then
				dbg.open = not dbg.open
				load()
			elseif b == "DeviceButton_F6" and dbg.open then
				dbg.graph = dbg.graph % #graphs + 1
			elseif b == "DeviceButton_F7" and dbg.open then
				dbg.focus = (dbg.focus + 1) % (nPat + 1)
			elseif b == "DeviceButton_F10" and dbg.open and dbg.data then
				local s = dbg.data.decides.seconds
				if #s > 0 then
					dbg.spot = dbg.spot % math.min(#s, 8) + 1
					dbg.at = s[dbg.spot][1]
				end
			else
				return false
			end
			self:visible(dbg.open)
			self:playcommand("Draw")
			return true
		end)
	end,
	-- another chart: blank until the wheel stops, then the calc runs once
	CurrentSongChangedMessageCommand = function(self)
		if dbg.open then
			dbg.data = nil
			self:playcommand("Draw")
		end
	end,
	CurrentStepsChangedMessageCommand = function(self)
		self:playcommand("CurrentSongChangedMessage")
	end,
	DelayedChartUpdateMessageCommand = function(self)
		if dbg.open then
			load()
			self:playcommand("Draw")
		end
	end,
	CurrentRateChangedMessageCommand = function(self)
		self:playcommand("DelayedChartUpdateMessage")
	end,
}

-- opaque backdrop, the graph area and its grid
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):zoomto(SW, SH):diffuse(color("0.03,0.04,0.07,1"))
	end,
}
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(gx, gy):zoomto(gw, gh):diffuse(color("0.09,0.10,0.14,1"))
	end,
}
t[#t + 1] = Quads(gx, gy, function(v)
	if dbg.graph == 5 then return end
	for k = 1, 3 do
		local y = gh * k / 4
		quad(v, 0, y - 0.5, gw, y + 0.5, color("1,1,1,0.10"))
	end
end)

-- header
t[#t + 1] = Text(m, 30, 30, 0, SW * 0.6, function()
	local focus = DPCalcPatterns[dbg.focus]
	return "DP CALC  -  " .. graphs[dbg.graph] .. (focus and ("  -  " .. focus.name) or "")
end, color("#ffc040"))
t[#t + 1] = Text(SW - m, 30, 18, 1, SW * 0.38, function()
	return "F5 close    F6 graph    F7 pattern    F10 next hard spot    click: go there"
end, color("#9fc8ff"))
t[#t + 1] = Text(m, 72, 26, 0, SW * 0.55, function()
	local d = dbg.data
	if not d then
		return dpSteps() and "waiting for the wheel to stop..." or "not a DP chart"
	end
	return "EASY " .. d.levels[1] .. "    GROOVE " .. d.levels[2] .. "    HARD " .. d.levels[3]
end)
t[#t + 1] = Text(SW - m, 72, 17, 1, SW * 0.4, function()
	local d = dbg.data
	if not d then return nil end
	return string.format("skill %.0f / %.0f / %.0f     TOTAL %.0f    %d notes    %.1f nps", math.exp(d.skill[1]),
		math.exp(d.skill[2]), math.exp(d.skill[3]), d.total, #d.t, #d.t / (d.last - d.first))
end, color("1,1,1,0.75"))
-- what decides the EASY rating, in words
t[#t + 1] = Text(m, 112, 20, 0, SW - 2 * m, function()
	local d = dbg.data
	if not d then return nil end
	local c = d.decides
	local at = {}
	for k = 1, math.min(4, #c.seconds) do at[k] = mmss(c.seconds[k][1]) end
	local kinds = {}
	for _, p in ipairs(DPCalcPatterns) do
		if p.key ~= "decides" and (c.share[p.key] or 0) >= .1 then kinds[#kinds + 1] = {p.name, c.share[p.key]} end
	end
	table.sort(kinds, function(x, y) return x[2] > y[2] end)
	local s = {}
	for k = 1, math.min(5, #kinds) do s[k] = string.format("%s %.0f%%", kinds[k][1]:lower(), kinds[k][2] * 100) end
	return string.format("Decided at %s    left hand %.0f%%    %s", table.concat(at, ", "), c.left * 100,
		#s > 0 and table.concat(s, ", ") or "plain streams")
end, color("#ffe6a8"))

-- focused pattern shaded over the graph (over the whole chart ones)
t[#t + 1] = Quads(gx, gy, function(v, d)
	local k = DPCalcPatterns[dbg.focus]
	if not k or dbg.graph == 5 then return end
	local c = rgba(k.color, 0.25)
	for _, r in ipairs(d.patterns[k.key] or {}) do
		local x1, x2 = xOf(d, r[1]), xOf(d, r[2])
		quad(v, x1, 0, math.max(x2, x1 + 3), gh, c)
	end
end)

-- the graph
local top = nil
local lane = gh / 17
-- a column's lane in the notes graph, left hand's scratch at the top; the
-- hands are a lane apart
local function laneOf(c)
	return c < 8 and c or c + 1
end
t[#t + 1] = Quads(gx, gy, function(v, d)
	if dbg.graph == 5 then
		local from, to = window(d)
		local px = gw / WINDOW
		for c = 0, 15 do
			local key = c < 8 and c or c - 7
			local scr = c == 0 or c == 15
			local ring = (c == 2 or c == 3 or c == 12 or c == 13)
			local y = laneOf(c) * lane
			quad(v, 0, y, gw, y + lane - 1, scr and color("0.20,0.08,0.10,1") or ring and color("0.20,0.13,0.07,1")
				or key % 2 == 1 and color("0.13,0.13,0.15,1") or color("0.07,0.09,0.16,1"))
		end
		for s = math.ceil(from * 2) / 2, to, .5 do
			quad(v, (s - from) * px - .5, 0, (s - from) * px + .5, gh, color(s % 1 == 0 and "1,1,1,0.28" or "1,1,1,0.10"))
		end
		local focus = DPCalcPatterns[dbg.focus]
		for i, time in ipairs(d.t) do
			if time >= from and time <= to then
				local x, y = (time - from) * px, laneOf(d.col[i]) * lane
				local on = not focus or d.kinds[i][focus.key]
				local c = {unpack(fingerColors[d.finger[i]] or fingerColors[-1])}
				c[4] = on and 1 or .25
				quad(v, x - 5, y + 2, x + 5, y + lane - 3, c)
				-- how likely an EASY player misses it, as a white bar from the bottom of the note
				local miss = math.min(1, d.miss[1][i])
				quad(v, x + 6, y + lane - 3 - (lane - 5) * miss, x + 10, y + lane - 3, color(on and "1,1,1,0.95" or "1,1,1,0.25"))
			end
		end
		return
	end
	local b = bins(d)
	local bw = gw / BINS
	local function line(values, max, c, thick)
		local prev
		for i = 1, BINS do
			local val = values[i]
			if val then
				local y = gh - math.min(val / max, 1) * gh
				quad(v, (i - 1) * bw, y - thick, i * bw, y + thick, c)
				if prev and math.abs(prev - y) > thick then
					quad(v, (i - 1) * bw - thick / 2, math.min(prev, y), (i - 1) * bw + thick / 2, math.max(prev, y), c)
				end
				prev = y
			else
				prev = nil
			end
		end
	end
	if dbg.graph <= 2 then
		-- the hardest note of every bar (of each hand on the second graph)
		top = 0
		local hardest = {}
		for i = 1, BINS do
			hardest[i] = {}
			for _, n in ipairs(b[i]) do
				local k = dbg.graph == 1 and 1 or (d.col[n] < 8 and 1 or 2)
				if not hardest[i][k] or d.d[n] > d.d[hardest[i][k]] then
					hardest[i][k] = n
				end
				top = math.max(top, d.d[n])
			end
		end
		for g = 1, 3 do
			top = math.max(top, math.exp(d.skill[g]))
		end
		top = top * 1.05
		for i = 1, BINS do
			if dbg.graph == 1 then
				local n = hardest[i][1]
				if n then
					local y = gh
					for k, part in ipairs(d.parts[n]) do
						local h = part / top * gh
						if h > 0 then
							quad(v, (i - 1) * bw, y - h, i * bw - 1, y, partColors[k])
							y = y - h
						end
					end
				end
			else
				-- left hand up from the middle, right hand down
				for k = 1, 2 do
					local n = hardest[i][k]
					if n then
						local h = d.d[n] / top * gh / 2
						quad(v, (i - 1) * bw, k == 1 and gh / 2 - h or gh / 2 + 1, i * bw - 1, k == 1 and gh / 2 - 1 or gh / 2 + h, handColors[k])
					end
				end
			end
		end
		for g = 1, 3 do
			local h = math.exp(d.skill[g]) / top * gh
			if dbg.graph == 1 then
				quad(v, 0, gh - h - 1.5, gw, gh - h + 1.5, gaugeColors[g])
			else
				quad(v, 0, gh / 2 - h / 2 - 1, gw, gh / 2 - h / 2 + 1, gaugeColors[g])
				quad(v, 0, gh / 2 + h / 2 - 1, gw, gh / 2 + h / 2 + 1, gaugeColors[g])
			end
		end
	elseif dbg.graph == 3 then
		-- average miss chance of each bar at the skill each gauge needs
		top = 0.05
		local vals = {{}, {}, {}}
		for g = 1, 3 do
			for i = 1, BINS do
				local s, c = 0, 0
				for _, n in ipairs(b[i]) do
					s = s + d.miss[g][n]
					c = c + 1
				end
				if c > 0 then
					vals[g][i] = s / c
					top = math.max(top, s / c)
				end
			end
		end
		top = top * 1.05
		for g = 3, 1, -1 do
			line(vals[g], top, gaugeColors[g], 2)
		end
	else
		-- the expected gauge at the end of every bar
		top = 100
		local yT = gh * (1 - DPClearTarget / 100)
		quad(v, 0, yT - 1, gw, yT + 1, color("0.5,1,0.4,0.5"))
		local y32 = gh * 0.68
		quad(v, 0, y32 - 1, gw, y32 + 1, color("1,0.3,0.3,0.4"))
		for g = 3, 1, -1 do
			local vals = {}
			for i = 1, BINS do
				local list = b[i]
				if #list > 0 then
					vals[i] = d.gauge[g][list[#list]]
				end
			end
			line(vals, 100, gaugeColors[g], 2)
		end
	end
	-- the moment picked, and a tick every 30 seconds
	local x = xOf(d, math.max(d.first, math.min(dbg.at, d.last)))
	quad(v, x - 1, 0, x + 1, gh, color("1,0.8,0.3,0.8"))
	for s = 30, d.last - d.first, 30 do
		local tx = s / (d.last - d.first) * gw
		quad(v, tx - 1, gh, tx + 1, gh + 10, color("1,1,1,0.6"))
	end
end)

-- lane names of the notes graph
for c = 0, 15 do
	t[#t + 1] = Text(gx - 10, gy + (laneOf(c) + .5) * lane, 17, 1, 60, function()
		if dbg.graph ~= 5 or not dbg.data then return nil end
		return (c == 0 or c == 15) and "S" or tostring(c < 8 and c or c - 7)
	end, color((c == 2 or c == 3 or c == 12 or c == 13) and "#ff9a40" or "#c8c8d0"))
end

-- axis labels
t[#t + 1] = Text(gx - 10, gy + 10, 16, 1, 90, function()
	if not dbg.data or not top or dbg.graph == 5 or dbg.graph == 2 then return nil end
	if dbg.graph == 3 then return string.format("%.0f%%", top * 100) end
	if dbg.graph == 4 then return "100%" end
	return string.format("%.0f", top)
end, color("1,1,1,0.7"))
t[#t + 1] = Text(gx, gy + gh + 22, 16, 0, 120, function()
	local d = dbg.data
	if not d then return nil end
	if dbg.graph == 5 then return string.format("%.1f s", (window(d))) end
	return mmss(d.first)
end, color("1,1,1,0.7"))
t[#t + 1] = Text(gx + gw, gy + gh + 22, 16, 1, 120, function()
	local d = dbg.data
	if not d then return nil end
	if dbg.graph == 5 then return string.format("%.1f s", (window(d)) + WINDOW) end
	return mmss(d.last)
end, color("1,1,1,0.7"))
t[#t + 1] = Text(gx + gw / 2, gy + gh + 22, 15, 0.5, gw * 0.8, function()
	if not dbg.data then return nil end
	return ({
		"hardest note in each bar, split into what makes it hard; lines: skill each gauge needs",
		"hardest note of each hand in each bar (left up, right down); lines: skill each gauge needs",
		"average miss chance in each bar, for a player who just clears each gauge",
		string.format("expected gauge (no luck) for a player who just clears it; green line: where EASY / GROOVE has to end (%d%%), red line: HARD's 32%% (less damage below)", math.floor(DPClearTarget + .5)),
		"notes left to right, colored by the finger the calc plays them with; white bar: how likely an EASY player misses it; orange lanes: ring finger keys",
	})[dbg.graph]
end, color("1,1,1,0.55"))

-- legend
local function legend()
	if dbg.graph == 1 then return partColors, partNames, 4 end
	if dbg.graph == 2 then return handColors, handNames, 2 end
	if dbg.graph == 5 then return fingerColors, DPFingerNames, 5, 0 end
	return gaugeColors, gaugeNames, 3
end
for k = 1, 5 do
	local y = gy + 46 + 34 * (k - 1)
	t[#t + 1] = Quads(m, y, function(v)
		local cols, _, n, base = legend()
		if k <= n then
			quad(v, 0, -9, 18, 9, cols[base and k - 1 or k])
		end
	end)
	t[#t + 1] = Text(m + 28, y, 20, 0, legendW - 80, function()
		local _, names, n, base = legend()
		return k <= n and names[base and k - 1 or k] or nil
	end)
end
for g = 1, 3 do
	local y = gy + 46 + 34 * 4 + 20 + 28 * (g - 1)
	t[#t + 1] = Quads(m, y, function(v)
		if dbg.graph <= 2 then
			quad(v, 0, -2, 18, 2, gaugeColors[g])
		end
	end)
	t[#t + 1] = Text(m + 28, y, 16, 0, legendW - 80, function()
		if dbg.graph > 2 then return nil end
		return gaugeNames[g] .. " SKILL"
	end, color("1,1,1,0.8"))
end

-- a click in the graph or on the strips picks that moment
local function pick(self)
	local d = dbg.data
	if not dbg.open or not d then return end
	local x = (INPUTFILTER:GetMouseX() / Z - gx) / gw
	if dbg.graph == 5 and self:GetName() == "Graph" then
		dbg.at = (window(d)) + x * WINDOW
	else
		dbg.at = d.first + x * (d.last - d.first)
	end
	self:GetParent():playcommand("Draw")
end
t[#t + 1] = UIElements.QuadButton(1, 1) .. {
	Name = "Graph",
	InitCommand = function(self)
		self:halign(0):valign(0):xy(gx, gy):zoomto(gw, gh):diffusealpha(0)
	end,
	MouseDownCommand = function(self, params)
		if params.event == "DeviceButton_left mouse button" then pick(self) end
	end,
}

-- one strip per pattern under the graph
for k, pk in ipairs(DPCalcPatterns) do
	local y = by + (k - 1) * (bandH + bandGap)
	t[#t + 1] = Text(m, y + bandH / 2, 18, 0, legendW - 80, function()
		return pk.name
	end, color(pk.color))
	-- its share of the notes that decide the rating
	t[#t + 1] = Text(gx - 10, y + bandH / 2, 16, 1, 70, function()
		local d = dbg.data
		if not d then return nil end
		if pk.key == "decides" then return string.format("%d", d.decides.n) end
		return string.format("%.0f%%", (d.decides.share[pk.key] or 0) * 100)
	end, color("1,1,1,0.6"))
	t[#t + 1] = Quads(gx, y, function(v, d)
		local focused = dbg.focus == k
		quad(v, 0, 0, gw, bandH, color(focused and "0.24,0.24,0.32,1" or "0.11,0.12,0.16,1"))
		local c = rgba(pk.color, (dbg.focus == 0 or focused) and 1 or 0.35)
		for _, r in ipairs(d.patterns[pk.key] or {}) do
			local x1, x2 = xOf(d, r[1]), xOf(d, r[2])
			quad(v, x1, 3, math.max(x2, x1 + 3), bandH - 3, c)
		end
		if dbg.graph == 5 then
			local from, to = window(d)
			quad(v, xOf(d, math.max(from, d.first)), 0, xOf(d, math.min(to, d.last)), bandH, color("1,0.8,0.3,0.25"))
		end
	end)
	t[#t + 1] = UIElements.QuadButton(1, 1) .. {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(m, y):zoomto(legendW, bandH):diffusealpha(0)
		end,
		MouseDownCommand = function(self, params)
			if dbg.open and params.event == "DeviceButton_left mouse button" then
				dbg.focus = dbg.focus == k and 0 or k
				self:GetParent():playcommand("Draw")
			end
		end,
	}
	t[#t + 1] = UIElements.QuadButton(1, 1) .. {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(gx, y):zoomto(gw, bandH):diffusealpha(0)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then pick(self) end
		end,
	}
end

return t
