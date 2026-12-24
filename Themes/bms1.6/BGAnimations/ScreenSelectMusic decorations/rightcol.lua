-- bms1.6 chart browser layout (browser.lua): the right column's "Chart info"
-- and "Your best" group boxes, like the mockup. The group boxes, the picture
-- card and the options are mono.lua's (its regroup); this file writes the
-- numbers into them. The chart's numbers come from mono.lua's data
-- (BMS16SelectData), your best from this profile's plays of the chart in the
-- play mode and rate picked now.
if not hideMSD() then
	return Def.ActorFrame {}
end
local s = ecfnScale()
local open = false

local best = {}
local bestFor
local function readBest()
	local steps = GAMESTATE:GetCurrentSteps()
	local key = steps and (steps:GetChartKey() .. "@" .. tostring(getCurRateValue())) or nil
	if key == bestFor then
		return
	end
	bestFor = key
	best = {plays = 0, lamp = 0}
	if not steps then
		return
	end
	local rates = SCOREMAN:GetScoresByKey(steps:GetChartKey())
	if not rates then
		return
	end
	for _, hsl in pairs(rates) do
		for _, sc in ipairs(hsl:GetScores()) do
			if not bmsScoreInView or bmsScoreInView(sc, steps) then
				local t = function(x) return sc:GetTapNoteScore("TapNoteScore_" .. x) end
				local ex = t("W1") * 2 + t("W2")
				local bp = t("W4") + t("W5") + t("Miss")
				local judged = t("W1") + t("W2") + t("W3") + t("W4") + t("W5") + t("Miss")
				best.plays = best.plays + 1
				if best.ex == nil or ex > best.ex then
					best.ex, best.judged, best.sc = ex, judged, sc
				end
				best.bp = math.min(best.bp or bp, bp)
				best.combo = math.max(best.combo or 0, sc:GetMaxCombo())
				best.lamp = math.max(best.lamp, getBMSLampFrame(sc))
			end
		end
	end
end

local function D()
	return BMS16SelectData or {}
end
local function fmtInt(v)
	if not v then
		return "–"
	end
	local str = tostring(math.floor(v + 0.5))
	return str:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end
local function grade(r)
	local levels = {"F", "F", "E", "D", "C", "B", "A", "AA", "AAA"}
	return levels[math.max(1, math.min(9, math.floor(r * 9) + 1))]
end
local function bestRate()
	local d = D()
	local max = (d.maxEx and d.maxEx > 1 and not d.o2jam) and d.maxEx or ((best.judged or 0) * 2)
	if not best.ex or max <= 0 then
		return nil
	end
	return best.ex / max
end
local function clear(v, prefix)
	if v == nil then
		return "–"
	end
	return BMSLevelText and BMSLevelText(v, prefix) or string.format("%.1f", v)
end

local f = Def.ActorFrame {
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(s):visible(false)
		-- mono.lua fills its data a moment after the song changes (the
		-- clear rating later still), so the numbers are read again often
		self:SetUpdateFunction(function(af)
			if open then
				readBest()
				af:playcommand("Refresh")
			end
		end)
		self:SetUpdateFunctionInterval(0.25)
	end,
	BMS16BrowserStateMessageCommand = function(self, params)
		open = params.open
		self:visible(open)
	end,
}

-- Chart info: BPM, notes, time, total, then the EASY and HARD clear rating
local facts = {
	{"BPM", function()
		local d = D()
		if d.minBpm and d.minBpm ~= d.maxBpm then
			return d.minBpm .. "-" .. d.maxBpm
		end
		return fmtInt(d.maxBpm)
	end},
	{"NOTES", function() return fmtInt(D().judged) end},
	{"TIME", function()
		local l = D().length
		return l and string.format("%d:%02d", math.floor(l / 60), l % 60) or "–"
	end},
	{"TOTAL", function() return D().total and fmtInt(D().total) or "–" end},
}
for i, fc in ipairs(facts) do
	local x = 1404 + (i - 1) * 120
	f[#f + 1] = rxText(rxFont.semibold, x, 410, 27, 0, 114, fc[2], rxColor("white"))
	f[#f + 1] = rxLabel(rxFont.normal, x, 436, 13, 0, fc[1], rxColor("muted"))
end
f[#f + 1] = rxText(rxFont.bold, 1404, 472, 30, 0, 220, function()
	local d = D()
	if d.o2jam then
		return d.o2Level and string.format("%.1f", d.o2Level) or "–"
	end
	return clear(d.easyClear, d.clearPrefix)
end, rxColor("easy"))
f[#f + 1] = rxText(rxFont.normal, 1404, 497, 13, 0, 220, function()
	return D().o2jam and "O2JAM LEVEL" or "EASY CLEAR"
end, rxColor("muted"))
f[#f + 1] = rxText(rxFont.bold, 1634, 472, 30, 0, 220, function()
	local d = D()
	return d.o2jam and "" or clear(d.hardClear, d.hardPrefix)
end, rxColor("pr"))
f[#f + 1] = rxText(rxFont.normal, 1634, 497, 13, 0, 220, function()
	return D().o2jam and "" or "HARD CLEAR"
end, rxColor("muted"))

-- Your best: the lamp chip, the DJ level, the EX score and its rate, then BP,
-- max combo and plays
f[#f + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(1404, 560):zoomto(150, 30)
	end,
	RefreshCommand = function(self)
		self:diffuse(rxLampColor(best.lamp or 0))
	end,
}
f[#f + 1] = rxText(rxFont.bold, 1479, 575, 14, 0.5, 140, function()
	return rxLampLabel(best.lamp or 0)
end, function()
	return rxLampTextColor and rxLampTextColor(best.lamp or 0) or rxColor("shadow")
end)
f[#f + 1] = rxText(rxFont.bold, 1574, 575, 34, 0, 100, function()
	local r = bestRate()
	return r and grade(r) or ""
end, rxColor("accent"))
f[#f + 1] = rxText(rxFont.normal, 1674, 575, 20, 0, 200, function()
	local r = bestRate()
	if not best.ex then
		return "not played yet"
	end
	return r and string.format("EX %s  (%.1f%%)", fmtInt(best.ex), math.floor(r * 1000) / 10) or ("EX " .. fmtInt(best.ex))
end, rxColor("text"))
f[#f + 1] = rxText(rxFont.normal, 1404, 620, 15, 0, 316, function()
	if not best.ex then
		return ""
	end
	return string.format("BP %d   ·   MAX COMBO %d   ·   %d play%s", best.bp or 0, best.combo or 0, best.plays, best.plays == 1 and "" or "s")
end, rxColor("muted"))
-- View result: the result screen of that best play (made from its replay)
local function canView()
	return best.sc ~= nil and best.sc:HasReplayData()
end
f[#f + 1] = Def.ActorFrame {
	RefreshCommand = function(self)
		self:visible(canView())
	end,
	vgButtonFace(1730, 603, 136, 34, false),
	rxLabel(rxFont.semibold, 1798, 620, 15, 0.5, "View result", rxColor("text")),
	rxClick(1730, 603, 136, 34, function(event)
		if event == "DeviceButton_left mouse button" and best.sc then
			local top = SCREENMAN:GetTopScreen()
			if top and top.ShowEvalScreenForScore then
				top:ShowEvalScreenForScore(best.sc)
			end
		end
	end, function()
		return not open or not canView()
	end),
}
return f
