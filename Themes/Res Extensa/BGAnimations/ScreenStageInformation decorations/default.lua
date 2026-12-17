-- 7k: the decide screen between the song select and gameplay, Poster style
-- (r9): the song's picture dimmed behind everything, what the chart is rated
-- big in lime (its tables; else its good enough ★ ratings and O2Jam level;
-- an O2Jam file its own level), the title huge, the artist and the chart's
-- facts under a rule, then out to black. 1920x1080 space, scaled.
if not hideMSD() then
	return Def.ActorFrame {}
end

local W, H = 1920, 1080
local scale = ecfnScale()
local side = (SCREEN_WIDTH / scale - W) / 2 + 2
local vside = math.max(0, (SCREEN_HEIGHT / scale - H) / 2) + 2
local ink = color("#0a0a0a")

local song = GAMESTATE:GetCurrentSong()
local steps = GAMESTATE:GetCurrentSteps()
local rate = getCurRateValue and getCurRateValue() or 1

-- the rating line: tables > O2Jam file level > ratings
local headline, subline
if song and steps then
	local o2file = isO2JamSteps and isO2JamSteps(steps)
	if o2file then
		local names = {Difficulty_Beginner = "EX", Difficulty_Easy = "EX", Difficulty_Medium = "NX",
			Difficulty_Hard = "HX", Difficulty_Challenge = "HX", Difficulty_Edit = "HX"}
		local d = names[steps:GetDifficulty()]
		local m = steps:GetMeter()
		if m and m > 0 then
			headline = (d and (d .. " ") or "Lv.") .. m
		end
		if getO2JamCalcLevel then
			local v = getO2JamCalcLevel(steps, rate)
			if v then
				subline = string.format("O2 %.1f", v)
			end
		end
	else
		if rxChartTablesText then
			local ok, txt = pcall(rxChartTablesText, steps, song)
			if ok and txt and txt ~= "" then
				headline = txt
			end
		end
		local parts = {}
		if getBMSSiteRating then
			local ok, e, h = pcall(getBMSSiteRating, steps)
			if ok and e then
				parts[#parts + 1] = BMSStarText(e, "%.1f") .. " EASY"
				if h then
					parts[#parts + 1] = BMSStarText(h, "%.1f") .. " HARD"
				end
			end
		end
		if getO2JamCalcLevel then
			local v = getO2JamCalcLevel(steps, 1)
			if v then
				parts[#parts + 1] = string.format("O2 %.1f", v)
			end
		end
		local r = #parts > 0 and table.concat(parts, "   ·   ") or nil
		if headline then
			subline = r
		else
			headline = r
		end
	end
end

local X = 120
local CW = W - 2 * X

-- fades and slides in after `delay`
local function slide(a, delay)
	return a .. {
		OnCommand = function(self)
			local x = self:GetX()
			self:x(x + 30):diffusealpha(0):sleep(delay or 0):decelerate(0.35):x(x):diffusealpha(1)
		end,
	}
end
local function text(font, x, y, px, align, s, c, maxw, delay)
	font = rxFontFor(font, s)
	local z = rxZoom(font, px)
	return slide(LoadFont(font) .. {
		InitCommand = function(self)
			self:halign(align):valign(0.5):xy(x, y):zoom(z):maxwidth((maxw or CW) / z)
			self:settext(s or ""):diffuse(c or rxColor("text"))
		end,
	}, delay)
end

local t = Def.ActorFrame {
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(scale)
	end,
	OnCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(scale)
	end,
}

-- ground and the picture
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(-side, -vside):zoomto(W + side * 2, H + vside * 2):diffuse(ink)
	end,
}
local pic = song and (song:GetBackgroundPath() or song:GetJacketPath() or song:GetBannerPath())
if pic then
	local bx, bw, bh = -side, W + side * 2, H + vside * 2
	t[#t + 1] = Def.Sprite {
		InitCommand = function(self)
			self:LoadBackground(pic)
			local w, h = self:GetTexture():GetSourceWidth(), self:GetTexture():GetSourceHeight()
			w, h = math.max(w, 1), math.max(h, 1)
			local z = math.max(bw / w, bh / h)
			self:xy(bx + bw / 2, bh / 2 - vside):zoomto(w * z, h * z)
		end,
		OnCommand = function(self)
			self:diffusealpha(0):linear(0.4):diffusealpha(0.4)
		end,
	}
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(-side, -vside):zoomto(side + 1400, H + vside * 2)
			self:diffuseleftedge(color("0.04,0.04,0.04,0.7")):diffuserightedge(color("0.04,0.04,0.04,0"))
		end,
	}
end

-- header bar
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(-side, 0):zoomto(W + side * 2, 72):diffuse(ink):diffusealpha(0.9)
	end,
}
t[#t + 1] = rxHLine(-side, 72, W + side * 2, rxColor("white", 0.9))
t[#t + 1] = rxLabel(rxFont.heavy, 48, 36, 26, 0, "res extensa", rxColor("white"))
t[#t + 1] = rxLabel(rxFont.heavy, W - 48, 36, 18, 1, "NOW LOADING", rxColor("lime"))

local midY = 560

-- genre, small, over the rating line
if song then
	t[#t + 1] = text(rxFont.heavy, X, midY - 300, 20, 0, string.upper(song:GetGenre() or ""), rxColor("muted"), CW, 0)
end
-- the rating line, big and lime, and the ratings under it when there are tables
if headline then
	t[#t + 1] = text(rxFont.heavy, X, midY - 236, 84, 0, headline, rxColor("lime"), CW, 0)
end
if subline then
	t[#t + 1] = text(rxFont.heavy, X, midY - 168, 34, 0, subline, rxColor("white"), CW, 0.03)
end

-- the title, huge
if song then
	local title = (song:GetDisplayMainTitle():gsub("[\r\n]+", " "))
	t[#t + 1] = text(rxFont.black, X - 6, midY - 40, 150, 0, title, rxColor("white"), CW, 0.05)
	local sub = song:GetDisplaySubTitle() or ""
	if sub ~= "" then
		t[#t + 1] = text(rxFont.heavy, X, midY + 62, 30, 0, sub, rxColor("text"), CW, 0.1)
	end
end

-- the rule drawn across, with a lime block at its start
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(X, midY + 104):zoomto(0, 2):diffuse(rxColor("white"))
	end,
	OnCommand = function(self)
		self:sleep(0.1):decelerate(0.6):zoomto(CW, 2)
	end,
}
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(X, midY + 98):zoomto(0, 14):diffuse(rxColor("lime"))
	end,
	OnCommand = function(self)
		self:sleep(0.1):decelerate(0.6):zoomto(120, 14)
	end,
}

-- artist on the left, the chart's facts on the right
if song then
	t[#t + 1] = text(rxFont.heavy, X, midY + 162, 40, 0, song:GetDisplayArtist() or "", rxColor("white"), CW - 760, 0.15)
end
if song and steps then
	local notes = steps:GetRadarValues(PLAYER_1):GetValue("RadarCategory_Notes")
	local len = SecondsToMMSS(steps:GetLengthSeconds() / rate)
	local bpms = song:GetDisplayBpms() or {}
	local lo, hi = math.floor((bpms[1] or 0) * rate + 0.5), math.floor((bpms[2] or 0) * rate + 0.5)
	local parts = {}
	if hi > 0 then
		parts[#parts + 1] = (lo ~= hi and (lo .. "-" .. hi) or tostring(hi)) .. " BPM"
	end
	parts[#parts + 1] = notes .. " NOTES"
	parts[#parts + 1] = len
	if math.abs(rate - 1) > 0.001 then
		parts[#parts + 1] = string.format("%.2fx", rate)
	end
	t[#t + 1] = text(rxFont.heavy, W - X, midY + 162, 28, 1, table.concat(parts, "   ·   "), rxColor("text"), 740, 0.2)
end

-- out to black at the end (the screen waits 2.5 seconds)
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(-side, -vside):zoomto(W + side * 2, H + vside * 2):diffuse(color("0,0,0,0"))
	end,
	OnCommand = function(self)
		self:sleep(1.5):decelerate(0.5):diffusealpha(1)
	end,
}

-- the screen sets up its decorations frame itself, the scaling sits inside it
return Def.ActorFrame {t}
