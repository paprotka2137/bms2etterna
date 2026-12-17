-- bms1.6 addon: HUD numbers (user asked 2026-12-16). The gauge and the EX
-- score as blocky amber numbers in the bottom corners, like an old shooter's
-- health and ammo display, on dark olive plates. Off by default: HUD Numbers
-- in Player Options.
if not hideMSD() then
	return Def.ActorFrame {}
end
local pc = playerConfig:get_data(pn_to_profile_slot(PLAYER_1))
if not pc.HUDNumbers then
	return Def.ActorFrame {}
end

local s = ecfnScale()
local amber = color("#ebc85a")
local PW, PH = 380, 84
local ex, judged, life, gaugeName = 0, 0, 0, "NORMAL"
local function grade(rate)
	local names = {"F", "F", "E", "D", "C", "B", "A", "AA", "AAA"}
	return names[math.max(1, math.min(9, math.floor(rate * 9) + 1))]
end

local function plate(x, name)
	return Def.ActorFrame {
		Name = name,
		InitCommand = function(self)
			self:xy(x, 1080 - 30 - PH)
		end,
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):zoomto(PW, PH):diffuse(rxColor("shadow", 0.82))
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):zoomto(PW, 1):diffuse(rxColor("line2", 0.6))
			end,
		},
		LoadFont(rxFont.semibold) .. {
			Name = "Label",
			InitCommand = function(self)
				self:halign(0):valign(0):xy(16, 10):zoom(rxZoom(rxFont.semibold, 16)):diffuse(amber)
			end,
		},
		LoadFont(rxFont.bold or rxFont.semibold) .. {
			Name = "Value",
			InitCommand = function(self)
				self:halign(0):valign(0):xy(16, 30):zoom(rxZoom(rxFont.bold or rxFont.semibold, 40)):diffuse(amber)
			end,
		},
		LoadFont(rxFont.semibold) .. {
			Name = "Side",
			InitCommand = function(self)
				self:halign(1):valign(0):xy(PW - 16, 44):zoom(rxZoom(rxFont.semibold, 22)):diffuse(amber)
			end,
		},
	}
end

local f = Def.ActorFrame {
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(s)
	end,
	OnCommand = function(self)
		self:playcommand("Show")
	end,
	LifeChangedMessageCommand = function(self, params)
		local meter = params.LifeMeter
		if meter == nil or (params.Player ~= nil and params.Player ~= PLAYER_1) then
			return
		end
		life = meter:GetLife() * 100
		local g = (meter.GetBMSClassGauge and meter:GetBMSClassGauge()) or (meter.GetBMSGauge and meter:GetBMSGauge()) or "Normal"
		gaugeName = string.upper(tostring(g)):gsub("_", " ")
		self:playcommand("Show")
	end,
	JudgmentMessageCommand = function(self, msg)
		if msg.HoldNoteScore or (msg.Player and msg.Player ~= PLAYER_1) then
			return
		end
		local tns = msg.Judgment or msg.TapNoteScore
		if tns == "TapNoteScore_W1" then
			ex = ex + 2
		elseif tns == "TapNoteScore_W2" then
			ex = ex + 1
		end
		if tns and tns:find("TapNoteScore_") and tns ~= "TapNoteScore_None" and tns ~= "TapNoteScore_HitMine" and tns ~= "TapNoteScore_AvoidMine" then
			judged = judged + 1
		end
		self:playcommand("Show")
	end,
	DoneLoadingNextSongMessageCommand = function(self)
		ex, judged = 0, 0
		self:playcommand("Show")
	end,
	ShowCommand = function(self)
		local g = self:GetChild("Gauge")
		g:GetChild("Label"):settext("GAUGE  " .. gaugeName)
		g:GetChild("Value"):settext(string.format("+ %d%%", math.floor(life + 0.5)))
		local e = self:GetChild("Score")
		local rate = judged > 0 and ex / (2 * judged) or 0
		e:GetChild("Label"):settext("EX SCORE")
		e:GetChild("Value"):settext(tostring(ex))
		e:GetChild("Side"):settext(judged > 0 and string.format("%s  %.1f%%", grade(rate), rate * 100) or "")
	end,
}
f[#f + 1] = plate(30, "Gauge")
f[#f + 1] = plate(1920 - 30 - PW, "Score")
-- the gauge as a bar beside the number
f[#f + 1] = Def.ActorFrame {
	InitCommand = function(self)
		self:xy(30 + 170, 1080 - 30 - PH + 40)
	end,
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):zoomto(194, 26):diffuse(amber)
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(2, 2):zoomto(190, 22):diffuse(rxColor("shadow"))
		end,
	},
	Def.Quad {
		Name = "Fill",
		InitCommand = function(self)
			self:halign(0):valign(0):xy(4, 4):zoomto(0, 18):diffuse(amber)
		end,
		LifeChangedMessageCommand = function(self, params)
			if params.LifeMeter and (params.Player == nil or params.Player == PLAYER_1) then
				self:zoomto(186 * params.LifeMeter:GetLife(), 18)
			end
		end,
	},
}
return f
