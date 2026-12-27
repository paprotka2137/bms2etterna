-- 7k multiplayer: the live room ranking during the song, Res Extensa style. One row
-- per player with the EX score, the EX rate with its DJ level and the BP
-- (BAD + POOR) count, sorted by EX score. The others come from the server
-- every 250 ms (NSMAN:GetMPLeaderboard), our own row is live.
-- Sits at the leaderboard position of the gameplay layout (LeaderboardX/Y).
-- O2Jam play (COOL is W1, GOOD W3, BAD W4) ranks by the O2Jam score instead:
-- COOL 100 and GOOD 99 points, shown as the running O2Jam score with its
-- grade and the BAD / MISS counts, the same score the HUD shows.
local o2jam = isO2JamPlay and isO2JamPlay() or false

local ROWS = 8
local W = 210
local H = 26
local GAP = 2
local ACCENT = color("#ededed")
local GOLD = color("#ffd24a")
local GREY = color("#9aa4b0")
local DIM = color("#5c6670")
local WHITE = color("#ffffff")
local LIME = color("#d4ff3a")
local RED = color("#ff6a55")

local me = NSMAN:GetLoggedInUsername() or ""
local mine = {w1 = 0, w2 = 0, w3 = 0, w4 = 0, w5 = 0, miss = 0, combo = 0}
local jkeys = {
	TapNoteScore_W1 = "w1",
	TapNoteScore_W2 = "w2",
	TapNoteScore_W3 = "w3",
	TapNoteScore_W4 = "w4",
	TapNoteScore_W5 = "w5",
	TapNoteScore_Miss = "miss",
}

local function djLevel(r)
	if r == nil then
		return "", DIM
	end
	local n = r * 9
	if n >= 8 then
		return "AAA", GOLD
	elseif n >= 7 then
		return "AA", color("#e0e8f0")
	elseif n >= 6 then
		return "A", color("#7ee08a")
	elseif n >= 5 then
		return "B", GREY
	elseif n >= 4 then
		return "C", GREY
	elseif n >= 3 then
		return "D", DIM
	elseif n >= 2 then
		return "E", DIM
	end
	return "F", DIM
end

-- counts of a judgment string "W1 I W2 I W3 I W4 I W5 I Miss  xCombo"
local function parse(jdgstr)
	local v = {}
	for n in tostring(jdgstr or ""):gmatch("%d+") do
		v[#v + 1] = tonumber(n)
	end
	return {w1 = v[1] or 0, w2 = v[2] or 0, w3 = v[3] or 0, w4 = v[4] or 0, w5 = v[5] or 0, miss = v[6] or 0, combo = v[7] or 0}
end

local function entryOf(name, c)
	local judged = c.w1 + c.w2 + c.w3 + c.w4 + c.w5 + c.miss
	if o2jam then
		local cool, good, bad = c.w1 + c.w2, c.w3, c.w4 + c.w5
		return {
			name = name,
			-- ranks like the final O2Jam score does (same notes for everyone)
			ex = cool * 100 + good * 99,
			rate = judged > 0 and getO2JamScoreOf(cool, good, judged, judged) / 100 or nil,
			bad = bad,
			miss = c.miss,
			bp = bad + c.miss,
			combo = c.combo,
			me = name == me,
		}
	end
	local ex = c.w1 * 2 + c.w2
	return {
		name = name,
		ex = ex,
		rate = judged > 0 and ex / (judged * 2) or nil,
		bp = c.w4 + c.w5 + c.miss,
		combo = c.combo,
		me = name == me,
	}
end

local function standings()
	local list = {}
	for _, s in ipairs(NSMAN:GetMPLeaderboard() or {}) do
		if s.user ~= me then
			list[#list + 1] = entryOf(s.user, parse(s.jdgstr))
		end
	end
	list[#list + 1] = entryOf(me, mine)
	table.sort(list, function(a, b)
		if a.ex ~= b.ex then
			return a.ex > b.ex
		end
		if o2jam and a.bp ~= b.bp then
			return a.bp < b.bp
		end
		return a.name:lower() < b.name:lower()
	end)
	return list
end

local function Label(name, x, y, px, align, c, maxw, font)
	font = font or "RX SemiBold"
	local zoom = rxZoom(font, px)
	return LoadFont(font) .. {
		Name = name,
		InitCommand = function(self)
			self:halign(align):valign(0.5):xy(x, y):zoom(zoom):diffuse(c or WHITE)
			if maxw then
				self:maxwidth(maxw / zoom)
			end
		end,
	}
end

-- Res Extensa look: a rank, a square with the first letter, the name with the
-- combo and BP under it, the EX score and rate on the right. Our row is lime
-- with dark text, the leader has a white bar. Under the rows: how far we are
-- behind the player above us and ahead of the one below (EX).
local INK = color("#0c0c0c")
local function row(i)
	return Def.ActorFrame {
		Name = "Row" .. i,
		InitCommand = function(self)
			self:y(16 + (i - 1) * (H + GAP)):visible(false)
		end,
		SetRowCommand = function(self, e)
			if not e then
				self:visible(false)
				return
			end
			self:visible(true)
			local ink = e.me and INK or WHITE
			local sub = e.me and color("#2b3300") or GREY
			self:GetChild("Bg"):diffuse(e.me and LIME or color("#0c0c0c")):diffusealpha(e.me and 1 or 0.82)
			self:GetChild("Bar"):visible(i == 1 and not e.me)
			self:GetChild("Rank"):settext(i):diffuse(ink)
			self:GetChild("Sq"):diffuse(e.me and INK or color("#262626"))
			self:GetChild("Initial"):settext(string.upper(e.name:sub(1, 1))):diffuse(e.me and LIME or GREY)
			self:GetChild("Name"):settext(e.name):diffuse(ink)
			if o2jam then
				self:GetChild("Bp"):settextf("x%d   BAD %d  MISS %d", e.combo, e.bad, e.miss):diffuse(sub)
				local pct = (e.rate or 0) * 100
				self:GetChild("Ex"):settext(string.format("%.2f", pct)):diffuse(ink)
				self:GetChild("Rate"):settext(e.rate and getO2JamGrade(pct) or "--"):diffuse(sub)
				return
			end
			self:GetChild("Bp"):settextf("x%d   BP %d", e.combo, e.bp):diffuse(sub)
			self:GetChild("Ex"):settext(e.ex):diffuse(ink)
			local dj = djLevel(e.rate)
			self:GetChild("Rate"):settext(e.rate and string.format("%s  %.2f%%", dj, e.rate * 100) or "--"):diffuse(sub)
		end,
		Def.Quad {
			Name = "Bg",
			InitCommand = function(self)
				self:halign(0):valign(0):zoomto(W, H)
			end,
		},
		Def.Quad {
			Name = "Bar",
			InitCommand = function(self)
				self:halign(0):valign(0):zoomto(2, H):diffuse(WHITE)
			end,
		},
		Label("Rank", 10, H / 2, 11, 0.5, WHITE, nil, "RX Heavy"),
		Def.Quad {
			Name = "Sq",
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(20, H / 2):zoomto(H - 8, H - 8)
			end,
		},
		Label("Initial", 20 + (H - 8) / 2, H / 2, 9, 0.5, GREY, nil, "RX Heavy"),
		Label("Name", H + 18, H / 2 - 5, 9, 0, WHITE, 100, "RX SemiBold"),
		Label("Bp", H + 18, H / 2 + 6, 6, 0, GREY, 100, "RX SemiBold"),
		Label("Ex", W - 6, H / 2 - 4, 11, 1, WHITE, nil, "RX Heavy"),
		Label("Rate", W - 6, H / 2 + 7, 6, 1, GREY, nil, "RX SemiBold"),
	}
end

local t = Def.ActorFrame {
	Name = "LeaderboardMP",
	InitCommand = function(self)
		self:xy(math.max(6, MovableValues.LeaderboardX or 0), MovableValues.LeaderboardY or 48)
	end,
	BeginCommand = function(self)
		self:playcommand("Refresh")
	end,
	RefreshCommand = function(self)
		local list = standings()
		local mi
		for i = 1, ROWS do
			self:GetChild("Row" .. i):playcommand("SetRow", list[i])
		end
		for i, e in ipairs(list) do
			if e.me then
				mi = i
			end
		end
		-- the gaps sit under the last row
		local n = math.min(#list, ROWS)
		local gy = 16 + n * (H + GAP) + 8
		local up, down = self:GetChild("Up"), self:GetChild("Down")
		up:y(gy)
		down:y(gy + 10)
		if not mi or #list < 2 then
			up:settext("")
			down:settext("")
			return
		end
		-- the gaps: EX points, on O2Jam score percent points
		local function gap(a, b)
			if o2jam then
				return string.format("%.2f", math.abs((a.rate or 0) - (b.rate or 0)) * 100)
			end
			return tostring(a.ex - b.ex)
		end
		if o2jam then
			if mi == 1 then
				up:settext("LEADING  +" .. gap(list[1], list[2])):diffuse(LIME)
				down:settext("ahead of " .. list[2].name):diffuse(GREY)
			else
				local a = list[mi - 1]
				up:settext(string.format("#%d  -%s", mi - 1, gap(a, list[mi]))):diffuse(RED)
				down:settext(list[mi + 1] and string.format("behind %s, +%s on %s", a.name, gap(list[mi], list[mi + 1]), list[mi + 1].name) or ("behind " .. a.name)):diffuse(GREY)
			end
			return
		end
		if mi == 1 then
			up:settext(string.format("LEADING  +%d", list[1].ex - list[2].ex)):diffuse(LIME)
			down:settext("ahead of " .. list[2].name):diffuse(GREY)
		else
			local a = list[mi - 1]
			up:settext(string.format("#%d  -%d", mi - 1, a.ex - list[mi].ex)):diffuse(RED)
			down:settext(list[mi + 1] and string.format("behind %s, +%d on %s", a.name, list[mi].ex - list[mi + 1].ex, list[mi + 1].name) or ("behind " .. a.name)):diffuse(GREY)
		end
	end,
	MPLeaderboardUpdateMessageCommand = function(self)
		self:playcommand("Refresh")
	end,
	JudgmentMessageCommand = function(self, params)
		local k = jkeys[params.Judgment]
		if k and params.Val then
			mine[k] = params.Val
			self:playcommand("Refresh")
		end
	end,
	ComboChangedMessageCommand = function(self, params)
		mine.combo = params.PlayerStageStats and params.PlayerStageStats:GetCurrentCombo() or params.OldCombo or mine.combo
	end,
	Label("Title", 0, 5, 7, 0, GREY, W - 40, "RX SemiBold") .. {
		BeginCommand = function(self)
			local room = NSMAN:GetCurrentRoomName() or ""
			self:settext(room ~= "" and ("ROOM  ·  " .. string.upper(room)) or "ROOM")
		end,
	},
	Label("Live", W, 5, 7, 1, RED, nil, "RX SemiBold") .. {
		BeginCommand = function(self)
			self:settext("LIVE")
		end,
	},
	Label("Up", 0, 0, 9, 0, LIME, W, "RX Heavy"),
	Label("Down", 0, 0, 6, 0, GREY, W, "RX SemiBold"),
}
for i = 1, ROWS do
	t[#t + 1] = row(i)
end
return t
