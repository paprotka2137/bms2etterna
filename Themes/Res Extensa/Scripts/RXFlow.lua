-- 7k: the animations between song select, the decide screen, the song and the
-- result screen. One picture runs over two or three screens, so what it shows
-- and how far it got is kept here and the next screen goes on from there:
--   song select -> song   BGAnimations/_rxsongstart.lua, drawn by
--                         "ScreenSelectMusic out", "ScreenStageInformation
--                         decorations" and "ScreenGameplay in"
--   song -> result        BGAnimations/_rxsongend.lua ("ScreenGameplay out"
--                         and "failed"), then the result screen itself
--                         (ScreenEvaluation decorations/poster.lua)
-- Everything moves by one clock and plain functions of it, no actor tweens.

RXFlow = {}
local F = RXFlow

---------------------------------------------------------------------------
-- easing
---------------------------------------------------------------------------

local function clamp(v, a, b)
	return v < a and a or v > b and b or v
end
F.clamp = clamp
function F.mix(a, b, k)
	return a + (b - a) * k
end
-- how far t is through the `len` seconds from `from`, 0..1
function F.part(t, from, len)
	return clamp((t - from) / len, 0, 1)
end
function F.easeOut(k)
	return 1 - (1 - k) ^ 4
end
function F.easeIn(k)
	return k * k * k
end
function F.easeInOut(k)
	return k < 0.5 and 4 * k * k * k or 1 - (2 - 2 * k) ^ 3 / 2
end
-- a color between two
function F.mixColor(a, b, k)
	return {F.mix(a[1], b[1], k), F.mix(a[2], b[2], k), F.mix(a[3], b[3], k), 1}
end

---------------------------------------------------------------------------
-- the clock
---------------------------------------------------------------------------

-- how fast all of it plays: 1 = the times written in the files, 1.25 = a
-- quarter faster. What waits for the animation (sleep, the decide screen's
-- timer) runs in real seconds: a time of the animation divided by this.
F.SPEED = 1.25

-- calls step(seconds of the animation since the last call) while the actor
-- frame is updated, once per picture of the monitor. The time is read from the
-- clock: the engine calls an update function only now and then and hands it the
-- length of the last frame alone, a tenth of the time gone by at 600 fps. A
-- longer stop (a screen or a picture being loaded) doesn't make the picture
-- jump ahead.
function F.run(frame, step)
	local last = GetTimeSinceStart()
	local hz = clamp(DISPLAY:GetDisplayRefreshRate() or 60, 60, 240)
	frame:SetUpdateFunctionInterval(0.9 / hz)
	frame:SetUpdateFunction(function()
		local now = GetTimeSinceStart()
		local dt = clamp(now - last, 0, 0.05)
		last = now
		step(dt * F.SPEED)
	end)
end

-- a function that is true once each time Enter goes down. Scripts get no key
-- presses while a screen is fading in or out, so the key itself is read.
function F.enterKey()
	local function down()
		return INPUTFILTER:IsBeingPressed("enter") or INPUTFILTER:IsBeingPressed("KP enter")
	end
	local was = true
	return function()
		local now = down()
		local pressed = now and not was
		was = now
		return pressed
	end
end

---------------------------------------------------------------------------
-- actors: made once by name, placed every frame
---------------------------------------------------------------------------

-- own(name)    an InitCommand that keeps the actor as kit.actors[name], hidden
-- quad, label  definitions of a rectangle and of a line of text
-- box, put     place them: a rectangle by its corner, a text by the middle of
--              its height at px pixels, both with an alpha (0 hides them)
function F.kit()
	local A, texts = {}, {}
	local k = {actors = A, texts = texts}
	function k.own(name)
		return function(self)
			A[name] = self
			self:visible(false)
		end
	end
	function k.quad(name, c)
		return Def.Quad {
			InitCommand = function(self)
				k.own(name)(self)
				self:halign(0):valign(0):diffuse(c)
			end,
		}
	end
	function k.box(name, x, y, w, h, alpha)
		local a = A[name]
		if alpha <= 0.004 or w <= 0 or h <= 0 then
			a:visible(false)
			return
		end
		a:visible(true):xy(x, y):zoomto(w, h):diffusealpha(alpha)
	end
	function k.label(name, font, align, c, maxw, s)
		-- RX Black titles with Japanese in them are drawn in RX Heavy
		font = rxFontFor(font, s)
		texts[name] = {font = font, maxw = maxw}
		return LoadFont(font) .. {
			InitCommand = function(self)
				k.own(name)(self)
				self:halign(align):valign(0.5):diffuse(c):settext(s or "")
			end,
		}
	end
	function k.put(name, x, y, px, alpha, maxw)
		local a = A[name]
		if not a then
			return
		end
		if alpha <= 0.004 then
			a:visible(false)
			return
		end
		local i = texts[name]
		local z = rxZoom(i.font, px)
		a:visible(true):xy(x, y):zoom(z):maxwidth((maxw or i.maxw or 1800) / z):diffusealpha(alpha)
	end
	-- how wide a text is at px pixels, at most maxw
	function k.width(name, px, maxw)
		return math.min(A[name]:GetWidth() * rxZoom(texts[name].font, px), maxw)
	end
	return k
end

---------------------------------------------------------------------------
-- song select -> song
---------------------------------------------------------------------------

-- F.start = {p = seconds since the song was picked, at = when that was true}
-- (nil when the decide screen comes up on its own: a dan course's next song, a
-- restart from the result screen)
function F.keepStart(st)
	st.at = GetTimeSinceStart()
	F.start = st
end
function F.takeStart(song)
	local st = F.start
	if st and st.song == song and GetTimeSinceStart() - st.at < 4 then
		return st
	end
	F.start = nil
	return nil
end

-- what the decide screen says about the chart
function F.chartInfo(song, steps, rate)
	local info = {}
	if not song or not steps then
		return info
	end
	if isO2JamSteps and isO2JamSteps(steps) then
		-- an O2Jam file: its own difficulty and level
		local names = {Difficulty_Beginner = "EX", Difficulty_Easy = "EX", Difficulty_Medium = "NX",
			Difficulty_Hard = "HX", Difficulty_Challenge = "HX", Difficulty_Edit = "HX"}
		local d = names[steps:GetDifficulty()]
		local m = steps:GetMeter()
		if m and m > 0 then
			info.level = (d and (d .. " ") or "Lv.") .. m
		end
	elseif rxChartTablesText then
		local ok, txt = pcall(rxChartTablesText, steps, song)
		if ok and txt and txt ~= "" then
			info.level = txt
		end
	end
	info.inTables = info.level ~= nil
	if not info.level then
		local ok, d = pcall(getDifficulty, steps:GetDifficulty())
		info.level = string.upper((ok and d) and (d .. " ") or "") .. "Lv" .. steps:GetMeter()
	end
	-- the stamp: the O2Jam level calc when it is played by O2Jam rules, else
	-- the good enough rating, EASY and HARD
	if isO2JamPlayOf and isO2JamPlayOf(steps) then
		local v = getO2JamCalcLevel and getO2JamCalcLevel(steps, rate)
		if v then
			info.stamp = {tag = "O2 CALC RATING", {string.format("%.1f", v), "O2JAM LEVEL", rxColor("lime")}}
		end
	else
		-- the same numbers and scale as song select's EASY CLEAR / HARD CLEAR
		local ok, e, _, h, pe, ph = false
		if getBMSClearDifficulty then
			ok, e, _, h, pe, ph = pcall(getBMSClearDifficulty, steps, rate)
		end
		if ok and e and h then
			info.stamp = {tag = "GOOD ENOUGH RATING", {BMSLevelText(e, pe), "EASY", rxColor("easy")},
				{BMSLevelText(h, ph or pe), "HARD", rxColor("#ff4545")}}
		end
	end
	return info
end

-- the keys of the style: how many on a side, how many sides
function F.keysOf(cols)
	if cols == 9 then
		return 9, 1
	elseif cols == 10 then
		return 5, 2
	elseif cols == 16 then
		return 7, 2
	end
	return 7, 1
end

local laneNames = {
	BMSArrange_Mirror = "MIRROR",
	BMSArrange_Random = "RANDOM",
	BMSArrange_CRandom = "RANDOM (COLORS)",
	BMSArrange_RRandom = "R-RANDOM",
	BMSArrange_SRandom = "S-RANDOM",
	BMSArrange_HRandom = "H-RANDOM",
	BMSArrange_Custom = "RANDOM",
}
-- the lane option's name (nil when it is off) and the order of the keys this
-- play got ("3547126", both sides one after the other on 10K and DP; nil
-- when the lanes stay or the notes move one by one). The order is this
-- play's once its gameplay screen is loaded, that is when RANDOM is rolled.
function F.lanes(numKeys)
	local po = GAMESTATE:GetPlayerState():GetPlayerOptions("ModsLevel_Preferred")
	local two = numKeys == 10 or numKeys == 14
	local name = po.ArrangeSetting and laneNames[po:ArrangeSetting()]
	if two and po.BMSArrange2P and po:BMSArrange2P() then
		local second = laneNames[po:Arrange2PSetting()]
		if name or second then
			name = (name or "OFF") .. " / " .. (second or "OFF")
		end
	end
	if two and po.BMSFlip and po:BMSFlip() then
		name = name and ("FLIP, " .. name) or "FLIP"
	end
	-- S-RANDOM and H-RANDOM move every note on its own
	if not name or name:find("S-RANDOM", 1, true) or name:find("H-RANDOM", 1, true) then
		return name
	end
	local order = GAMESTATE.GetBMSLaneOrder and GAMESTATE:GetBMSLaneOrder() or ""
	order = order:gsub("%s", "")
	return name, #order == numKeys and order or nil
end

---------------------------------------------------------------------------
-- where things are on the gameplay screen, in the 1920x1080 frame
---------------------------------------------------------------------------

-- {x0, x1, y, up}: the edges of the notefield and the judge line; up = the
-- notes come from below
function F.playfield()
	local scale = ecfnScale()
	local f = {x0 = 736, x1 = 1184, y = 904, up = false}
	local top = SCREENMAN:GetTopScreen()
	local player = top and top:GetChild("PlayerP1")
	if not player or not NotefieldLayout then
		return f
	end
	local ok, L = pcall(NotefieldLayout)
	if not ok then
		return f
	end
	local x, y, z = player:GetX(), player:GetY(), player:GetZoom()
	local nf = player:GetChild("NoteField")
	local nz = getNoteFieldScale and getNoteFieldScale(PLAYER_1) or 1
	if nf then
		x, y = x + nf:GetX() * z, y + nf:GetY() * z
	end
	f.up = not GAMESTATE:GetPlayerState():GetCurrentPlayerOptions():UsingReverse()
	local ry = THEME:GetMetric("Player", f.up and "ReceptorArrowsYStandard" or "ReceptorArrowsYReverse")
	z = z * nz
	f.x0 = (x + L.left * z - ecfnOX()) / scale
	f.x1 = (x + L.right * z - ecfnOX()) / scale
	f.y = (y + ry * z - ecfnOY()) / scale
	-- each column's middle and width, for the keys
	f.keys = {}
	local style = GAMESTATE:GetCurrentStyle()
	for i = 1, L.cols do
		local info = style:GetColumnInfo(PLAYER_1, i) or {}
		if info.Name ~= "scratch" then
			f.keys[#f.keys + 1] = {x = (x + L.x[i] * z - ecfnOX()) / scale, w = L.width[i] * z / scale}
		end
	end
	return f
end

-- the song title of the BMS progress style (bmsprogress.lua): its middle and
-- how high the title and the table line are, or nil when it isn't shown
function F.playTitle()
	local pcfg = playerConfig:get_data(pn_to_profile_slot(PLAYER_1))
	local mv = MovableValues
	if pcfg.ProgressBarStyle ~= 1 or not mv or not mv.BMSSongInfoX or not mv.BMSSongInfoY or mv.BMSSongInfoX < 0 or mv.BMSSongInfoY < 0 then
		return nil
	end
	local s = ecfnScale()
	local z = mv.BMSSongInfoZoom or 1
	return {
		x = (mv.BMSSongInfoX - ecfnOX()) / s,
		y = (mv.BMSSongInfoY - 7 * z - ecfnOY()) / s,
		px = 12 * z / s,
		y2 = (mv.BMSSongInfoY + 8 * z - ecfnOY()) / s,
		px2 = 9.6 * z / s,
		w = 380 * z / s,
	}
end

-- the gauge: its left end, length, height and angle, or nil
function F.playGauge()
	local mv = MovableValues
	if not mv or not mv.LifeP1X or not mv.LifeP1Y then
		return nil
	end
	local s = ecfnScale()
	local w, h, rot = mv.LifeP1Width or 1, mv.LifeP1Height or 1, mv.LifeP1Rotation or 0
	-- the bar is 200x5, its middle 35 left of the gauge's own place
	-- (Graphics/LifeMeterBar over.lua)
	local a, off = math.rad(rot), -135 * w
	return {
		x = (mv.LifeP1X + math.cos(a) * off - ecfnOX()) / s,
		y = (mv.LifeP1Y + math.sin(a) * off - ecfnOY()) / s,
		w = 200 * w / s,
		h = 5 * h / s,
		rot = rot,
	}
end

---------------------------------------------------------------------------
-- song -> result
---------------------------------------------------------------------------

-- the animation on the gameplay screen, and how long the playfield stays open
-- before it: until the music has ended, at most 0.5 s
F.END_LENGTH = 1.6
function F.endWait()
	local song, steps = GAMESTATE:GetCurrentSong(), GAMESTATE:GetCurrentSteps()
	local ok, tail = pcall(function()
		local rate = getCurRateValue and getCurRateValue() or 1
		return (song:MusicLengthSeconds() - steps:GetLastSecond()) / math.max(rate, 0.1)
	end)
	return clamp((ok and tail or 0) - F.END_LENGTH / F.SPEED, 0, 0.5)
end

-- F.finish: the band the gameplay screen ended on, for the result screen
--   song, failed, at    what was played and when it ended
--   title, level        where the two texts stood: {x, y, px, w}
--   levelText
--   result              true while the result screen goes on from it
function F.keepFinish(fin)
	fin.at = GetTimeSinceStart()
	F.finish = fin
end
function F.takeFinish(song)
	local fin = F.finish
	if fin and fin.song == song and not fin.result and GetTimeSinceStart() - fin.at < 15 then
		fin.result = true
		return fin
	end
	F.finish = nil
	return nil
end
