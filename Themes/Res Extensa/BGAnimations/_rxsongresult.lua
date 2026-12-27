-- 7k: the result screen of a play that just ended, coming out of the band the
-- gameplay screen ended on (_rxsongend.lua). The band thins into the rule of
-- the result screen, the title goes up to be the headline, a line runs over
-- the graph and the numbers count with it, then the lamp is stamped.
-- ScreenEvaluation decorations/poster.lua loads this on top of itself and
-- says what everything ends on; all other parts of it only fade in.
local o = ...
local F = RXFlow
local mix, part, easeOut, easeInOut = F.mix, F.part, F.easeOut, F.easeInOut
local W, H = 1920, 1080
local scale = ecfnScale()
local side = (SCREEN_WIDTH / scale - W) / 2 + 2
local vside = math.max(0, (SCREEN_HEIGHT / scale - H) / 2) + 2
local BAND_Y, BAND_H = 390, 300
local INK, WHITE, LIME = color("#0a0a0a"), rxColor("white"), rxColor("lime")

local fin, live, graph = o.fin, o.live, o.graph
local bandColor = fin.failed and rxColor("failed") or LIME
local kit = F.kit()
local A, quad, box, label, put = kit.actors, kit.quad, kit.box, kit.label, kit.put

---------------------------------------------------------------------------
-- the score up to a moment of the song
---------------------------------------------------------------------------

local taps = {}
for i, tp in ipairs(o.taps) do
	taps[i] = tp
end
table.sort(taps, function(a, b) return a[1] < b[1] end)
-- a failed play ends where it was failed
local seconds = fin.failed and #taps > 0 and taps[#taps][1] or o.seconds

local function newCount()
	return {at = 1, c = {0, 0, 0, 0, 0, 0}, fast = {0, 0, 0, 0, 0, 0}, slow = {0, 0, 0, 0, 0, 0}, combo = 0, max = 0}
end
local function countTo(n, sec)
	while taps[n.at] and taps[n.at][1] <= sec do
		local offset, j = taps[n.at][2], taps[n.at][3]
		n.c[j] = n.c[j] + 1
		if j == 5 or offset > 0 then
			n.slow[j] = n.slow[j] + 1
		elseif offset < 0 then
			n.fast[j] = n.fast[j] + 1
		end
		n.combo = j <= 3 and n.combo + 1 or 0
		n.max = math.max(n.max, n.combo)
		n.at = n.at + 1
	end
end
local all, now = newCount(), newCount()
countTo(all, math.huge)
-- the replay doesn't hold everything the score counts (long note ends, empty
-- POORs), so what was counted is scaled to end on the score's own numbers
local function scaled(v, whole, final, k)
	return math.floor((whole > 0 and v / whole or k) * final + 0.5)
end

---------------------------------------------------------------------------
-- the clock
---------------------------------------------------------------------------

local q = 0
local shown, done = false, false
local final = {} -- the texts everything ends on
local changed = -1 -- when the DJ level last changed

local function write(name, s)
	if live[name] and live[name]:GetText() ~= s then
		live[name]:settext(s)
	end
end

local function grade(g, c)
	if live.level:GetText() ~= g then
		live.level:settext(g)
		changed = q
	end
	-- a level reached: a short lime pop
	local since = changed < 0 and 9 or q - changed
	live.level:zoom(rxZoom(rxFont.outline, 310) * (1 + 0.1 * math.exp(-since * 16)))
	live.level:diffusecolor(since < 0.09 and LIME or c)
end

-- the numbers with the song played up to k (0..1)
local function numbers(k)
	countTo(now, k * seconds)
	local c, cf, cs = {}, {}, {}
	for i = 1, 6 do
		c[i] = scaled(now.c[i], all.c[i], o.counts[i], k)
		cf[i] = scaled(now.fast[i], all.fast[i], o.fast[i], k)
		cs[i] = scaled(now.slow[i], all.slow[i], o.slow[i], k)
		write("count" .. i, tostring(c[i]))
		if i > 1 then
			write("fast" .. i, tostring(cf[i]))
		end
		if i > 1 and i < 6 then
			write("slow" .. i, tostring(cs[i]))
		end
	end
	local combo = scaled(now.max, all.max, o.maxCombo, k)
	write("rate", o.rate(c, k))
	write("ex", o.big(c, combo))
	if o.small then
		write("small", o.small(c, combo))
	end
	grade(o.grade(c, k))
end

local function draw()
	local z = easeInOut(part(q, 0, 0.42))
	-- the result comes up from black
	box("curtain", -side, -vside, W + side * 2, H + vside * 2, 1 - part(q, 0.08, 0.4))
	-- the title and the level go up to their places, behind the band
	local v = easeInOut(part(q, 0.02, 0.5))
	local a, b = fin.title, o.title
	put("title", mix(a.x, b.x, v), mix(a.y, b.y, v), mix(a.px, b.px, v), v < 1 and 1 or 0, mix(a.w, b.w, v))
	live.title:visible(v >= 1)
	a, b = fin.level, o.level
	put("level", mix(a.x, b.x, v), mix(a.y, b.y, v), mix(a.px, b.px, v),
		1 - (b.stays and part(q, 0.5, 0.14) or part(q, 0.05, 0.2)), mix(a.w, b.w, v))
	-- the band thins into the rule
	local h = mix(BAND_H, 2, z)
	local x0, x1, y = mix(-side, 56, z), mix(W + side, 1864, z), mix(BAND_Y, 630, z)
	A.line:diffuse(F.mixColor(bandColor, WHITE, part(q, 0.26, 0.16)))
	box("line", x0, y, x1 - x0, h, z < 1 and 1 or 0)
	live.rule:visible(z >= 1)
	local flat = math.max(0, (h - 24) / (BAND_H - 24))
	A.word:visible(flat > 0.01)
	if flat > 0.01 then
		local zoom = rxZoom(rxFont.black, 220) * 1.03
		A.word:xy(W / 2, y + h / 2):zoomx(zoom):zoomy(zoom * flat)
	end
	-- the graph is played: a line runs over it, what it passed stays
	local r = part(q, o.run, o.runLength)
	local k = easeInOut(r) * 0.35 + r * 0.65
	local w = graph.w * k * seconds / o.seconds
	live.cover:visible(r < 1):zoomto(math.max(graph.w - w, 0.01), graph.h)
	local down, off = easeOut(part(q, 0.3, 0.3)), 1 - part(q, o.run + o.runLength, 0.25)
	box("scan", graph.x + w - 1.5, 632, 3, (graph.y + graph.h - 632) * down, off)
	local line = graph.line or {}
	local life = line[math.max(1, math.min(#line, math.floor(w / graph.w * #line) + 1))] or 0
	box("dot", graph.x + w - 7, graph.y + graph.h * (1 - F.clamp(life, 0.01, 0.99)) - 7, 14, 14, r > 0 and off or 0)
	if r < 1 then
		numbers(k)
	else
		for name, s in pairs(final) do
			write(name, s)
		end
		grade(live.levelText, live.levelColor)
	end
	-- the stamp lands: the screen shakes a little
	local s = q - o.stamp - 0.13
	local x, dy = 0, 0
	if s > 0 and s < 0.24 then
		local m = math.exp(-s * 18) * 9
		x, dy = m * math.sin(s * 170), m * math.cos(s * 140)
	end
	A.root:GetParent():xy(ecfnOX() + x * scale, ecfnOY() + dy * scale)
end

local function show()
	shown = true
	BMSResultView.busy = false
	-- "ScreenEvaluation in" waits for this
	MESSAGEMAN:Broadcast("RXResultShown")
end

return Def.ActorFrame {
	Name = "RXSongResult",
	InitCommand = function(self)
		A.root = self
	end,
	OnCommand = function(self)
		for _, name in ipairs({"rate", "ex", "small", "count1", "count2", "count3", "count4", "count5", "count6",
			"fast2", "fast3", "fast4", "fast5", "fast6", "slow2", "slow3", "slow4", "slow5"}) do
			if live[name] then
				final[name] = live[name]:GetText()
			end
		end
		-- another judge rank ([ / ]) waits until this is over
		BMSResultView.busy = true
		A.word:settext(fin.failed and "FAILED" or "CLEAR")
		numbers(0)
		changed = -1
		draw()
		local enter = F.enterKey()
		local first = true
		F.run(self, function(dt)
			if done then
				return
			end
			if first then
				-- the fades of the screen keep step with this clock
				first = false
				self:GetParent():hurrytweening(1 / F.SPEED)
			end
			q = q + dt
			if not shown and enter() then
				-- Enter: the finished result at once
				q = 60
				MESSAGEMAN:Broadcast("RXResultSkip")
			end
			o.time(q)
			draw()
			if not shown and q >= o.stamp + 0.15 then
				show()
			end
			if q >= o.stamp + 0.5 then
				done = true
				F.finish = nil
				changed = -1
				grade(live.levelText, live.levelColor)
				self:visible(false)
			end
		end)
	end,
	quad("curtain", INK),
	label("title", rxFont.black, 0, WHITE, 1830, o.title.text),
	label("level", rxFont.heavy, 0, LIME, 1000, fin.levelText),
	quad("line", WHITE),
	LoadFont(rxFont.black) .. {
		InitCommand = function(self)
			A.word = self
			self:diffuse(INK):visible(false)
		end,
	},
	quad("scan", LIME),
	quad("dot", LIME),
}
