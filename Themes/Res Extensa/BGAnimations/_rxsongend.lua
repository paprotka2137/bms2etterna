-- 7k: the end of a song. The playfield shuts down to the judge line, the
-- line turns lime (red on a fail), goes over the whole screen and opens into
-- the band with CLEAR / FAILED. The result screen goes on from that band
-- (ScreenEvaluation decorations/poster.lua).
--
-- LoadActor(this, "out" / "failed"): what "ScreenGameplay out" (the song is
-- over, or given up) and "ScreenGameplay failed" show.
local host = ...

local F = RXFlow
local mix, part, easeOut, easeIn, easeInOut = F.mix, F.part, F.easeOut, F.easeIn, F.easeInOut
local W, H = 1920, 1080
local scale = ecfnScale()
local side = (SCREEN_WIDTH / scale - W) / 2 + 2
local vside = math.max(0, (SCREEN_HEIGHT / scale - H) / 2) + 2
local BAND_Y, BAND_H = 390, 300
local INK, WHITE, LIME, RED = color("#0a0a0a"), rxColor("white"), rxColor("lime"), rxColor("failed")

local kit = F.kit()
local A, quad, box, label, put = kit.actors, kit.quad, kit.box, kit.label, kit.put

local song = GAMESTATE:GetCurrentSong()
local steps = GAMESTATE:GetCurrentSteps()
local rate = getCurRateValue and getCurRateValue() or 1
local title = song and (song:GetDisplayMainTitle():gsub("[\r\n]+", " ")) or ""
local levelText = F.chartInfo(song, steps, rate).level or ""

local e -- seconds since the song's end, negative while the music plays out
local failed, bandColor
local field, from, to -- the playfield, the title in play and under the band

-- where the title and the level start: the song info under the playfield, or
-- the bottom left corner when it isn't shown; and where they stop, under the band
local function centered(name, x, y, px, w)
	return {x = x - kit.width(name, px, w) / 2, y = y, px = px, w = w}
end
local function places()
	local pt = F.playTitle()
	local from = {title = {x = 46, y = 1010, px = 40, w = 1700}, level = {x = 48, y = 966, px = 24, w = 900}}
	if pt then
		from = {title = centered("title", pt.x, pt.y, pt.px, pt.w), level = centered("level", pt.x, pt.y2, pt.px2, pt.w)}
	end
	return from, {title = centered("title", W / 2, 772, 58, 1500), level = centered("level", W / 2, 832, 30, 1500)}
end
local function between(a, b, k)
	return {x = mix(a.x, b.x, k), y = mix(a.y, b.y, k), px = mix(a.px, b.px, k), w = mix(a.w, b.w, k)}
end

local function draw()
	if e <= 0 then
		return
	end
	-- the playfield, shut towards the judge line
	local shut = easeIn(part(e, 0.02, 0.3))
	local x0, x1, y = field.x0, field.x1, field.y
	if field.up then
		local h = (H + vside - y) * shut
		box("field", x0, H + vside - h, x1 - x0, h, 1)
	else
		box("field", x0, -vside, x1 - x0, (y + vside) * shut, 1)
	end
	if failed then
		box("tint", x0, -vside, x1 - x0, H + vside * 2, 0.45 * part(e, 0, 0.12))
	end
	-- everything else goes dark
	box("ground", -side, -vside, W + side * 2, H + vside * 2, part(e, 0.2, 0.2))
	local ta = part(e, 0.24, 0.16)
	local k = easeInOut(part(e, 0.34, 0.34))
	local a, b = between(from.title, to.title, k), between(from.level, to.level, k)
	put("title", a.x, a.y, a.px, ta, a.w)
	put("level", b.x, b.y, b.px, ta, b.w)
	-- the line: judge line > over the screen > band
	local s, g = easeInOut(part(e, 0.08, 0.32)), easeInOut(part(e, 0.36, 0.26))
	A.line:diffuse(F.mixColor(WHITE, bandColor, part(e, failed and 0 or 0.08, 0.14)))
	local h = mix(3, BAND_H, g)
	local lx0, lx1 = mix(x0, -side, s), mix(x1, W + side, s)
	box("line", lx0, mix(y - 1.5, BAND_Y, g), lx1 - lx0, h, part(e, 0, 0.05))
	-- the word stands up in the band
	local up = easeOut(part(e, 0.46, 0.3))
	A.word:visible(up > 0.01)
	if up > 0.01 then
		local z = rxZoom(rxFont.black, 220) * (1 + 0.03 * easeOut(part(e, 0.5, 1.1)))
		A.word:xy(W / 2, mix(y - 1.5, BAND_Y, g) + h / 2):zoomx(z):zoomy(z * up)
	end
end

local function finish()
	F.keepFinish {song = song, failed = failed, title = to.title, level = to.level, levelText = levelText}
end

local root = Def.ActorFrame {
	InitCommand = function(self)
		A.root = self
		self:xy(ecfnOX(), ecfnOY()):zoom(scale):visible(false)
	end,
	quad("tint", RED),
	quad("field", INK),
	quad("ground", INK),
	label("title", rxFont.black, 0, WHITE, 1700, title),
	label("level", rxFont.heavy, 0, LIME, 900, levelText),
	quad("line", WHITE),
	LoadFont(rxFont.black) .. {
		InitCommand = function(self)
			A.word = self
			self:diffuse(INK):visible(false)
		end,
	},
}

root.StartCommand = function(self)
	-- a song that was given up is a failed one, though it ends like a clear
	local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats()
	failed = host == "failed" or pss:GetFailed()
	local position = GAMESTATE:GetSongPosition()
	if not failed and position and position:GetMusicSeconds() < steps:GetLastSecond() - 0.5 then
		failed = true
	end
	bandColor = failed and RED or LIME
	A.word:settext(failed and "FAILED" or "CLEAR")
	field = F.playfield()
	from, to = places()
	-- the last seconds of the music are heard first; a fail stops it
	e = failed and 0 or -F.endWait() * F.SPEED
	self:GetParent():GetChild("Wait"):sleep(8)
	self:visible(true)
	finish()
	if failed then
		pcall(function()
			-- the notes drop out of the playfield
			local nf = SCREENMAN:GetTopScreen():GetChild("PlayerP1"):GetChild("NoteField")
			nf:stoptweening():accelerate(0.42):addy(260)
		end)
	end
	local enter = F.enterKey()
	F.run(self, function(dt)
		if e >= F.END_LENGTH then
			return
		end
		-- Enter goes on to the result at once
		e = enter() and F.END_LENGTH or math.min(e + dt, F.END_LENGTH)
		draw()
		if e >= F.END_LENGTH then
			self:GetParent():GetChild("Wait"):finishtweening()
		end
	end)
end

return Def.ActorFrame {
	Def.Actor {Name = "Wait"},
	root,
	StartTransitioningCommand = function()
		root.StartCommand(A.root)
	end,
}
