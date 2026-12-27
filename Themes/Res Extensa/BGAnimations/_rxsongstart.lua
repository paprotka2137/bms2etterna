-- 7k: from song select into the song, one picture over three screens. The
-- picked row of the wheel turns white and stretches over the screen, thins
-- into the rule of the decide screen, the title grows out of song select's
-- headline; the ratings are stamped on, the keys take the lane order this
-- play got; then the rule becomes the judge line, the keys go to their
-- columns, the title to its place in play and the playfield opens upwards.
--
-- LoadActor(this, "select" / "decide" / "play") gives the part of one screen:
--   select  "ScreenSelectMusic out"             p = 0 .. RXFlow.SELECT
--   decide  "ScreenStageInformation decorations" p goes on until the song
--   play    "ScreenGameplay in"                  p goes on, q = 0 .. PLAY_END
-- p: seconds since the song was picked, q: seconds since the gameplay screen
-- came up. All of it is drawn in the 1920x1080 frame (ecfnScale).
local host = ...
local F = RXFlow
local mix, part, easeOut, easeIn, easeInOut = F.mix, F.part, F.easeOut, F.easeIn, F.easeInOut

F.SELECT = 0.54 -- song select shows this much of it
local ALONE = 0.1 -- where the decide screen starts when it comes up on its own
local LOAD = 1.3 -- the gameplay screen is loaded here, nothing moves then
local LEAVE = 2.35 -- the song comes up
local PLAY_END = 0.85

local W, H = 1920, 1080
local scale = ecfnScale()
local side = (SCREEN_WIDTH / scale - W) / 2 + 2
local vside = math.max(0, (SCREEN_HEIGHT / scale - H) / 2) + 2
local X, RULE_Y = 120, 664
local INK, WHITE, LIME = color("#0a0a0a"), rxColor("white"), rxColor("lime")

local song, steps = GAMESTATE:GetCurrentSong(), GAMESTATE:GetCurrentSteps()
local rate = getCurRateValue and getCurRateValue() or 1

-- where it is now
local p, q = 0, nil
local st -- shared by the three screens: song, p, row, rowColor, loaded
local running = false

---------------------------------------------------------------------------
-- actors: made once, placed by draw() every frame
---------------------------------------------------------------------------

local kit = F.kit()
local A, own, quad, box, label, put = kit.actors, kit.own, kit.quad, kit.box, kit.label, kit.put

local t = Def.ActorFrame {}

-- the ground. On the gameplay screen it is four pieces: the playfield opens
-- on its own, after everything around it
for _, n in ipairs({"groundL", "groundR", "groundB", "field"}) do
	t[#t + 1] = quad(n, INK)
end

-- the song's picture, over the whole screen
local pic = song and (song:GetBackgroundPath() or song:GetJacketPath() or song:GetBannerPath())
local picReady = false
if pic then
	local function fit(self)
		local tex = self:GetTexture()
		local w, h = math.max(tex:GetSourceWidth(), 1), math.max(tex:GetSourceHeight(), 1)
		local z = math.max((W + side * 2) / w, (H + vside * 2) / h)
		A.pic, A.picW, A.picH = self, w * z, h * z
		self:xy(W / 2, H / 2)
		picReady = true
	end
	t[#t + 1] = Def.Sprite {
		InitCommand = function(self)
			self:visible(false)
			if host ~= "select" then
				self:LoadBackground(pic)
				fit(self)
			end
		end,
		-- song select has the picture loaded already; when it hasn't (Enter
		-- right after moving), the game reads it without stopping
		PictureCommand = function(self)
			if not self:LoadBackgroundAsync(pic) then
				-- not for longer than this screen is up
				if p < F.SELECT - 0.1 then
					self:sleep(0.02):queuecommand("Picture")
				end
				return
			end
			fit(self)
		end,
	}
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			A.shade = self
			self:visible(false):halign(0):valign(0):xy(-side, -vside):zoomto(side + 1400, H + vside * 2)
		end,
	}
end

-- header bar
t[#t + 1] = quad("bar", INK)
t[#t + 1] = quad("barLine", WHITE)
t[#t + 1] = label("brand", rxFont.heavy, 0, WHITE, 400, "res extensa")
t[#t + 1] = label("loading", rxFont.heavy, 1, LIME, 400, "NOW LOADING")

-- the texts
local info = host == "select" and {} or (F.start and F.start.song == song and F.start.info) or F.chartInfo(song, steps, rate)
local title = song and (song:GetDisplayMainTitle():gsub("[\r\n]+", " ")) or ""
local subtitle = song and song:GetDisplaySubTitle() or ""
local artist = song and song:GetDisplayArtist() or ""
local genre = song and string.upper(song:GetGenre() or "") or ""
if host == "select" then
	-- the tables as song select shows them; the rest is not on screen yet
	local ok, txt = pcall(function() return rxChartTablesText and rxChartTablesText(steps, song) end)
	info.level = ok and txt or nil
	info.inTables = info.level ~= nil and info.level ~= ""
end
local facts = {}
if song and steps then
	local bpms = song:GetDisplayBpms() or {}
	local lo, hi = math.floor((bpms[1] or 0) * rate + 0.5), math.floor((bpms[2] or 0) * rate + 0.5)
	if hi > 0 then
		facts[#facts + 1] = (lo ~= hi and (lo .. "-" .. hi) or tostring(hi)) .. " BPM"
	end
	facts[#facts + 1] = steps:GetRadarValues(PLAYER_1):GetValue("RadarCategory_Notes") .. " NOTES"
	-- the length is at the rate picked already
	facts[#facts + 1] = SecondsToMMSS(steps:GetLengthSeconds())
	if math.abs(rate - 1) > 0.001 then
		facts[#facts + 1] = string.format("%.2fx", rate)
	end
end

-- the line: wheel row, band, rule, judge line; and its lime block
t[#t + 1] = quad("line", WHITE)
t[#t + 1] = quad("block", LIME)
t[#t + 1] = label("rowTitle", rxFont.black, 0, INK, 560, title)

if host ~= "select" then
	t[#t + 1] = label("genre", rxFont.heavy, 0, rxColor("muted"), 1100, genre)
	t[#t + 1] = label("subtitle", rxFont.heavy, 0, rxColor("text"), 1500, subtitle)
	t[#t + 1] = label("artist", rxFont.heavy, 0, WHITE, 920, artist)
	for i = 1, #facts do
		t[#t + 1] = label("fact" .. i, rxFont.heavy, 1, rxColor("text"), 500, facts[i])
	end
end
t[#t + 1] = label("title", rxFont.black, 0, WHITE, 1680, title)
if info.level then
	t[#t + 1] = label("level", rxFont.heavy, 0, LIME, 1100, info.level)
end

---------------------------------------------------------------------------
-- the stamp: good enough rating EASY and HARD, or the O2Jam level
---------------------------------------------------------------------------

local stamp = info.stamp
local CELL, STAMP_H = 300, 150
if stamp then
	local n = #stamp
	local w = n == 1 and 380 or CELL * n
	local s = Def.ActorFrame {
		InitCommand = function(self)
			own("stamp")(self)
		end,
		Def.Quad {
			InitCommand = function(self)
				self:zoomto(w + 12, STAMP_H + 12):diffuse(WHITE)
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:zoomto(w, STAMP_H):diffuse(INK)
			end,
		},
	}
	for i, c in ipairs(stamp) do
		local x = (i - (n + 1) / 2) * CELL
		if i > 1 then
			s[#s + 1] = Def.Quad {
				InitCommand = function(self)
					self:x(x - CELL / 2):zoomto(4, STAMP_H):diffuse(WHITE)
				end,
			}
		end
		s[#s + 1] = rxLabel(rxFont.heavy, x, -22, 78, 0.5, c[1], c[3], (n == 1 and w or CELL) - 36)
		s[#s + 1] = rxLabel(rxFont.heavy, x, 42, 26, 0.5, c[2], WHITE, CELL - 36)
	end
	s[#s + 1] = Def.ActorFrame {
		InitCommand = function(self)
			A.tag = self
			self:xy(w / 2 - 110, STAMP_H / 2 + 14)
		end,
		Def.Quad {
			Name = "Fill",
			InitCommand = function(self)
				self:halign(0):x(-150):zoomto(0, 38):diffuse(LIME)
			end,
		},
		rxLabel(rxFont.heavy, 0, 0, 21, 0.5, stamp.tag, INK, 284) .. {Name = "Text"},
	}
	t[#t + 1] = s
end

---------------------------------------------------------------------------
-- the keys
---------------------------------------------------------------------------

local style = GAMESTATE:GetCurrentStyle()
local perSide, sides = F.keysOf(style and style:ColumnsPerPlayer() or 8)
local numKeys = perSide * sides
local KEY_W, KEY_GAP, KEY_Y, SIDE_GAP = 64, 6, 800, 40
local BLUE = rxColor("clear")
local POPN = {WHITE, color("#f2d64b"), color("#54c45e"), BLUE, color("#e04848"), BLUE, color("#54c45e"), color("#f2d64b"), WHITE}
local function keyColor(n)
	if perSide == 9 then
		return POPN[n]
	end
	return n % 2 == 1 and WHITE or BLUE
end
local function keyX(i)
	return X + (i - 1) * (KEY_W + KEY_GAP) + math.floor((i - 1) / perSide) * SIDE_GAP
end
local laneName, laneOrder
local slot = {} -- key -> the place it has on this play
local function readLanes()
	laneName, laneOrder = F.lanes(numKeys)
	for i = 1, numKeys do
		slot[i] = i
	end
	if laneOrder then
		for i = 1, numKeys do
			local s = math.floor((i - 1) / perSide)
			slot[s * perSide + tonumber(laneOrder:sub(i, i))] = i
		end
	end
	if A.laneName then
		A.laneName:settext(laneName or "")
		local text = laneOrder
		if laneOrder and sides == 2 then
			text = laneOrder:sub(1, perSide) .. " " .. laneOrder:sub(perSide + 1)
		end
		A.laneOrder:settext(text and ("THIS PLAY: " .. text) or "")
	end
end
if host ~= "select" then
	for i = 1, numKeys do
		local n = (i - 1) % perSide + 1
		t[#t + 1] = quad("key" .. i, keyColor(n))
		t[#t + 1] = label("num" .. i, rxFont.black, 0.5, INK, 60, tostring(n))
	end
	t[#t + 1] = label("laneName", rxFont.black, 0, WHITE, 900, "")
	t[#t + 1] = label("laneOrder", rxFont.heavy, 0, rxColor("muted"), 900, "")
end

---------------------------------------------------------------------------
-- the picture at p (and q)
---------------------------------------------------------------------------

local field, playTitle, playGauge -- read when the gameplay screen comes up
local loadedAt

local function draw()
	local z = q or 0
	local row = st.row
	-- ground
	if host == "select" then
		box("groundL", -side, -vside, row.x + side, H + vside * 2, easeOut(part(p, 0, 0.24)))
		box("groundR", row.x, -vside, W + side - row.x, H + vside * 2, part(p, 0.1, 0.2))
	elseif not q then
		box("groundL", -side, -vside, W + side * 2, H + vside * 2, 1)
	else
		local around = 1 - easeInOut(part(q, 0.12, 0.42))
		local open = easeOut(part(q, 0.34, 0.45))
		local x0, x1, y = field.x0, field.x1, field.y
		box("groundL", -side, -vside, x0 + side, H + vside * 2, around)
		box("groundR", x1, -vside, W + side - x1, H + vside * 2, around)
		if field.up then
			box("groundB", x0, -vside, x1 - x0, y + vside, around)
			local h = H + vside - y
			box("field", x0, y + h * open, x1 - x0, h * (1 - open), 1)
		else
			box("groundB", x0, y, x1 - x0, H + vside - y, around)
			box("field", x0, -vside, x1 - x0, (y + vside) * (1 - open), 1)
		end
	end
	local gone = 1 - part(z, 0, 0.3)
	-- the picture: a flash as the row covers the screen, dim on the decide screen
	if picReady then
		local b = mix(0, 0.74, part(p, 0.24, 0.14))
		b = mix(b, 0.4, easeOut(part(p, 0.38, 0.8))) * gone
		A.pic:visible(b > 0.004)
		if b > 0.004 then
			local zoom = 1.09 - 0.09 * easeOut(part(p, 0.24, 1.1)) + 0.012 * math.max(0, p - 0.6)
			A.pic:zoomto(A.picW * zoom, A.picH * zoom):diffusealpha(b)
		end
		local d = part(p, 0.2, 0.2) * gone
		A.shade:visible(d > 0.004)
		A.shade:diffuseleftedge({0.04, 0.04, 0.04, 0.7 * d}):diffuserightedge({0.04, 0.04, 0.04, 0})
	end
	-- header
	local hd = easeOut(part(p, 0.45, 0.3)) * (1 - part(z, 0, 0.18))
	box("bar", -side, -vside, W + side * 2, 72 + vside, 0.9 * hd)
	box("barLine", -side, 72, (W + side * 2) * easeOut(part(p, 0.45, 0.45)), 2, 0.9 * hd)
	put("brand", 48, 36, 26, hd)
	put("loading", W - 48, 36, 18, host == "select" and 0 or hd)

	-- the one line: wheel row > band > rule > judge line
	local a, c, j = easeOut(part(p, 0.08, 0.24)), easeInOut(part(p, 0.3, 0.24)), easeInOut(part(z, 0, 0.42))
	local x0 = mix(mix(row.x, -side, a), X, c)
	local x1 = mix(mix(row.x + row.w, W + side, a), W - X, c)
	local y = mix(row.y, RULE_Y, c)
	local h = mix(row.h, 2, easeOut(c) * 0.9 + c * 0.1)
	local lineAlpha = 1
	if q then
		x0, x1, y, h = mix(x0, field.x0, j), mix(x1, field.x1, j), mix(y, field.y - 1.5, j), mix(2, 3, j)
		lineAlpha = 1 - part(q, 0.6, 0.2)
	end
	-- the row blinks, then goes from its lamp's color to white
	local blink = p < 0.1 and math.floor(p * 30) % 2 == 0
	A.line:diffuse(blink and LIME or F.mixColor(st.rowColor or WHITE, WHITE, part(p, 0.1, 0.16)))
	box("line", x0, y, x1 - x0, h, lineAlpha)
	put("rowTitle", row.x + 48, row.y + row.h / 2, 36, st.alone and 0 or 1 - part(p, 0, 0.14))
	-- the lime edge of the row becomes the block on the rule, then the gauge
	local m = easeInOut(part(p, 0.34, 0.34))
	local bx, by = mix(x1 - 8, X, m), mix(y, RULE_Y - 6, m)
	local bw, bh = mix(8, 120, m) + 260 * math.sin(math.pi * m), mix(h, 14, m)
	local blockAlpha, rot = 1, 0
	if q then
		local g = playGauge
		if g then
			local e = part(q, 0.36, 0.26)
			bx, by = mix(X, g.x, j), mix(RULE_Y - 6, g.y - g.h / 2, j)
			bw, bh = mix(mix(120, 14, j), g.w, easeOut(e)), mix(14, g.h, j)
			rot = g.rot * j
			blockAlpha = 1 - part(q, 0.6, 0.2)
		else
			bx, by, bw = mix(X, field.x1 - 14, j), mix(RULE_Y - 6, field.y - 7, j), mix(120, 14, j)
			blockAlpha = 1 - part(q, 0.45, 0.2)
		end
	end
	A.block:rotationz(rot)
	box("block", bx, by, bw, bh, blockAlpha)

	-- title and level, the same texts all the way: song select's headline, the
	-- decide screen, the song title in play (or the bottom left corner)
	local k = easeInOut(part(p, 0.2, 0.42))
	local tx, ty, ts, tw = mix(43, X - 6, k), mix(192, 520, k), mix(112, 150, k), mix(1152, 1680, k)
	local lx, ly, ls = mix(48, X, k), mix(100, 324, k), mix(50, 84, k)
	local from = part(p, 0, 0.06) -- over song select's own
	if st.alone then
		from = easeOut(part(p, 0.24, 0.3))
	end
	local ta, la = from, from
	if not info.inTables then
		-- song select doesn't show a chart's own level there
		la = part(p, 0.4, 0.2)
	end
	if q then
		local v = easeInOut(part(q, 0, 0.42))
		local pt = playTitle
		if pt then
			local titleW = kit.width("title", pt.px, pt.w)
			tx, ty, ts, tw = mix(tx, pt.x - titleW / 2, v), mix(ty, pt.y, v), mix(ts, pt.px, v), mix(tw, pt.w, v)
			if A.level then
				local levelW = kit.width("level", pt.px2, pt.w)
				lx, ly, ls = mix(lx, pt.x - levelW / 2, v), mix(ly, pt.y2, v), mix(ls, pt.px2, v)
			end
		else
			tx, ty, ts = mix(tx, 46, v), mix(ty, 1010, v), mix(ts, 40, v)
			lx, ly, ls = mix(lx, 48, v), mix(ly, 966, v), mix(ls, 24, v)
		end
		ta = 1 - part(q, 0.44, 0.2)
		la = ta
	end
	put("title", tx, ty, ts, ta, tw)
	put("level", lx, ly, ls, la, host ~= "select" and stamp and 900 or 752)

	if host == "select" then
		return
	end

	-- the rest of the decide screen comes up from the rule
	local off = 1 - part(z, 0, 0.15)
	local s1 = easeOut(part(p, 0.5, 0.35))
	put("genre", X + 30 * (1 - s1), 260, 20, s1 * off)
	put("subtitle", X + 30 * (1 - s1), 622, 30, s1 * off)
	local s2 = easeOut(part(p, 0.56, 0.4))
	put("artist", X, 722 - 40 * (1 - s2), 40, s2 * off)
	local fx = W - X
	for i = #facts, 1, -1 do
		local s3 = easeOut(part(p, 0.62 + i * 0.05, 0.4))
		put("fact" .. i, fx, 722 - 40 * (1 - s3), 28, s3 * off)
		fx = fx - kit.width("fact" .. i, 28, 500) - 44
	end

	-- the stamp comes down, the screen shakes a little
	if A.stamp then
		local sp = part(p, 0.95, 0.13)
		local on = math.min(1, sp * 1.6) * (1 - part(z, 0, 0.14))
		A.stamp:visible(on > 0.004)
		if on > 0.004 then
			A.stamp:xy(1500, 268):zoom(mix(1.75, 1, easeIn(sp))):rotationz(mix(-15, -7, sp)):diffusealpha(on)
			local g = easeOut(part(p, 1.1, 0.18))
			A.tag:visible(g > 0.01)
			A.tag:GetChild("Fill"):zoomto(300 * g, 38)
			A.tag:GetChild("Text"):visible(g > 0.75)
		end
	end

	-- the keys drop in, take their places, and go on to be the playfield's
	local sw = loadedAt and easeInOut(part(p, loadedAt + 0.05, 0.4)) or 0
	local go, fade = easeInOut(part(z, 0.02, 0.42)), 1
	for i = 1, numKeys do
		local dr = easeOut(part(p, 0.66 + i * 0.035 * 7 / numKeys, 0.3))
		if q then
			fade = 1 - part(q, 0.46 + slot[i] * 0.03 * 7 / numKeys, 0.14)
		end
		local n = (i - 1) % perSide + 1
		local to = slot[i]
		local toN = (to - 1) % perSide + 1
		-- white keys are tall, blue ones short, by the place they are in
		local low = mix((n + 1) % 2, (toN + 1) % 2, sw)
		local kx = mix(keyX(i), keyX(to), sw)
		local ky = KEY_Y - 46 * (1 - dr) - (to ~= i and 14 * math.sin(math.pi * sw) or 0)
		local kw, kh = KEY_W, mix(124, 96, low)
		if q then
			local col = field.keys and field.keys[to]
			local w = col and col.w * 0.92 or 58
			kx = mix(kx, (col and col.x or keyX(to)) - w / 2, go)
			ky = mix(ky, field.up and field.y - 27 or field.y + 3, go)
			kw, kh = mix(kw, w, go), mix(kh, 24, go)
		end
		box("key" .. i, kx, ky, kw, kh, dr * fade)
		put("num" .. i, kx + kw / 2, ky + kh - 34 * (1 - go), 40, dr * fade * math.max(0, 1 - go * 2))
	end
	local lt = loadedAt and easeOut(part(p, loadedAt + 0.17, 0.3)) or 0
	local lnx = keyX(numKeys) + KEY_W + 26 + 16 * (1 - lt)
	lt = lt * (1 - part(z, 0, 0.14))
	put("laneName", lnx, KEY_Y + 28, 38, lt, W - X - lnx)
	put("laneOrder", lnx, KEY_Y + 68, 18, lt, W - X - lnx)
end

---------------------------------------------------------------------------
-- the three screens
---------------------------------------------------------------------------

local ROW = {x = 1244, y = 444, w = 640, h = 76} -- the wheel's middle row

local root = Def.ActorFrame {
	Name = "RXSongStart",
	InitCommand = function(self)
		A.root = self
		self:xy(ecfnOX(), ecfnOY()):zoom(scale):visible(false)
	end,
	t,
}

-- a small shake as the stamp lands
local function shake()
	local x, y = 0, 0
	if A.stamp and p > 1.08 and p < 1.3 and not q then
		local k = math.exp(-(p - 1.08) * 18) * 9
		x, y = k * math.sin(p * 170), k * math.cos(p * 140)
	end
	A.root:xy(ecfnOX() + x * scale, ecfnOY() + y * scale)
end

if host == "select" then
	-- the row the wheel stands on, in the color its bar has
	-- (Graphics/MusicWheel highlight.lua)
	local function rowColor()
		local frame = ecfnLampCache and ecfnLampCache[song:GetSongDir()]
		if frame == nil and getBestBMSLampFrame then
			frame = getBestBMSLampFrame(steps:GetChartKey())
		end
		return frame and frame > 0 and rxLampColor(frame) or WHITE
	end
	root.StartCommand = function(self)
		local ok, c = pcall(rowColor)
		st = {song = song, p = 0, row = ROW, rowColor = ok and c or WHITE}
		p, running = 0, true
		F.start = nil
		self:playcommand("Picture")
		-- the other rows leave to the right under the cover
		pcall(function()
			SCREENMAN:GetTopScreen():GetMusicWheel():stoptweening():accelerate(0.24):addx(760 * scale)
		end)
		self:visible(true)
		draw()
		F.run(self, function(dt)
			if running then
				p = math.min(p + dt, F.SELECT)
				st.p = p
				F.keepStart(st)
				draw()
			end
		end)
	end
	return root
end

if host == "decide" then
	root.BeginCommand = function(self)
		st = F.takeStart(song)
		if not st then
			-- not from song select: a line comes in from the right instead of the row
			st = {song = song, p = ALONE, alone = true, row = {x = W + side, y = ROW.y, w = 0, h = ROW.h}}
		end
		st.info = info
		p, running = st.p, true
		readLanes()
		self:visible(true)
		draw()
		local loading = false
		local next = SCREENMAN:GetTopScreen():GetNextScreenName()
		F.run(self, function(dt)
			p = p + dt
			if not loading and p >= LOAD then
				-- "ScreenStageInformation in" waits for this; the gameplay screen
				-- is loaded when it ends
				loading = true
				MESSAGEMAN:Broadcast("RXSongLoad")
			elseif loading and not loadedAt and SCREENMAN:ScreenIsPrepped(next) then
				loadedAt = p
				st.loadedAt = p
				readLanes()
				A.loading:settext("READY")
				local timer = SCREENMAN:GetTopScreen():GetChild("Timer")
				if timer then
					timer:SetSeconds(math.max(LEAVE - p, 0.85) / F.SPEED)
				end
			end
			st.p = p
			F.keepStart(st)
			draw()
			shake()
		end)
	end
	return root
end

-- the gameplay screen
root.StartCommand = function(self)
	st = F.takeStart(song)
	if not st then
		self:GetParent():playcommand("Plain")
		return
	end
	p, q, loadedAt = st.p, 0, st.loadedAt or st.p
	readLanes()
	A.loading:settext("READY")
	field, playTitle, playGauge = F.playfield(), F.playTitle(), F.playGauge()
	F.start = nil
	self:visible(true)
	draw()
	F.run(self, function(dt)
		if not q then
			return
		end
		p, q = p + dt, q + dt
		if q >= PLAY_END then
			q = nil
			self:visible(false)
			self:GetParent():playcommand("Done")
			return
		end
		draw()
	end)
end
return root
