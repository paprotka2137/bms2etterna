-- bms1.6 addon: the kill feed (user asked 2026-12-16). POORs, BADs and
-- combo breaks slide in at the top right like an old shooter's kill feed,
-- in the theme's olive panels: "POOR x3   1:12   lane 4". The same
-- judgment again within 1.5 s adds to the last line instead of a new one.
-- Lines fade after 5 s; at most 5 show. Off in Player Options (Kill Feed).
if not hideMSD() then
	return Def.ActorFrame {}
end
local pc = playerConfig:get_data(pn_to_profile_slot(PLAYER_1))
if pc.KillFeed == false then
	return Def.ActorFrame {}
end

local s = ecfnScale()
local RIGHT, TOP, LH, MAXN = 1880, 118, 40, 5
local LIFE = 5
local kinds = {
	TapNoteScore_W4 = {"BAD", "bd"},
	TapNoteScore_W5 = {"BAD", "bd"},
	TapNoteScore_Miss = {"POOR", "pr"},
}
local keepsCombo = {TapNoteScore_W1 = true, TapNoteScore_W2 = true, TapNoteScore_W3 = true}
local lines = {} -- newest first: {kind, n, t, born, text}
local combo = 0

local function now()
	return GetTimeSinceStart()
end
local function songTime()
	local pos = GAMESTATE:GetSongPosition()
	local sec = pos and pos:GetMusicSeconds() or 0
	sec = math.max(0, sec)
	return string.format("%d:%02d", math.floor(sec / 60), math.floor(sec % 60))
end

local function push(kind, color, detail)
	local last = lines[1]
	if last and last.kind == kind and kind ~= "BREAK" and now() - last.born < 1.5 then
		last.n = last.n + 1
		last.born = now()
		last.detail = detail
		return
	end
	table.insert(lines, 1, {kind = kind, color = color, n = 1, born = now(), time = songTime(), detail = detail})
	while #lines > MAXN do
		table.remove(lines)
	end
end

local f = Def.ActorFrame {
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(s)
		self:SetUpdateFunction(function(af)
			af:playcommand("Tick")
		end)
		self:SetUpdateFunctionInterval(0.05)
	end,
	JudgmentMessageCommand = function(self, msg)
		if msg.HoldNoteScore or (msg.Player and msg.Player ~= PLAYER_1) then
			return
		end
		local tns = msg.Judgment or msg.TapNoteScore
		if keepsCombo[tns] then
			combo = combo + 1
			return
		end
		local k = kinds[tns]
		if not k then
			return
		end
		if combo >= 50 then
			push("BREAK", "failed", "combo " .. combo)
		end
		combo = 0
		local lane = msg.FirstTrack and ("lane " .. (msg.FirstTrack + 1)) or ""
		push(k[1], k[2], lane)
	end,
	DoneLoadingNextSongMessageCommand = function(self)
		lines = {}
		combo = 0
	end,
	PracticeModeResetMessageCommand = function(self)
		lines = {}
		combo = 0
	end,
}

for i = 1, MAXN do
	local y = TOP + (i - 1) * LH
	f[#f + 1] = Def.ActorFrame {
		Name = "Line" .. i,
		TickCommand = function(self)
			local l = lines[i]
			if not l or now() - l.born > LIFE then
				self:visible(false)
				return
			end
			local age = now() - l.born
			self:visible(true):diffusealpha(age > LIFE - 0.6 and (LIFE - age) / 0.6 or 1)
			-- slides in from the right in its first 0.15 s
			self:x(age < 0.15 and (1 - age / 0.15) * 60 or 0)
			local text = self:GetChild("Text")
			local what = l.kind == "BREAK" and "" or ("x" .. l.n)
			text:settext(string.format("%s   %s", what, (l.time .. "   " .. (l.detail or ""))))
			local kind = self:GetChild("Kind")
			kind:settext(l.kind):diffuse(rxColor(l.color))
			local w = kind:GetZoomedWidth() + text:GetZoomedWidth() + 40
			kind:x(RIGHT - w + 16)
			text:x(RIGHT - w + 26 + kind:GetZoomedWidth())
			self:GetChild("Back"):x(RIGHT - w):zoomto(w, LH - 8)
			self:GetChild("Edge"):x(RIGHT - w):diffuse(rxColor(l.color))
		end,
		Def.Quad {
			Name = "Back",
			InitCommand = function(self)
				self:halign(0):valign(0):y(y):diffuse(rxColor("panel", 0.92))
			end,
		},
		Def.Quad {
			Name = "Edge",
			InitCommand = function(self)
				self:halign(0):valign(0):y(y):zoomto(4, LH - 8)
			end,
		},
		LoadFont(rxFont.semibold) .. {
			Name = "Kind",
			InitCommand = function(self)
				self:halign(0):valign(0.5):y(y + (LH - 8) / 2):zoom(rxZoom(rxFont.semibold, 19))
			end,
		},
		LoadFont(rxFont.semibold) .. {
			Name = "Text",
			InitCommand = function(self)
				self:halign(0):valign(0.5):y(y + (LH - 8) / 2):zoom(rxZoom(rxFont.semibold, 19)):diffuse(rxColor("text"))
			end,
		},
	}
end

return f
