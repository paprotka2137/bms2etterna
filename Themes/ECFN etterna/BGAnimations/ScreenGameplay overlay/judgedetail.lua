-- The JUDGE DETAIL panel of the ECFN result screen, counted live during play.
-- Graphics and layout come from ScreenEvaluation decorations/ecfn.lua, in the
-- skin's 1920x1080 space with the panel's top left corner moved to 0,0.

local dir = THEME:GetCurrentThemeDirectory()
if dir:sub(1, 1) ~= "/" then
	dir = "/" .. dir
end
dir = dir .. "BGAnimations/ScreenEvaluation decorations/ecfn/"

local allowedCustomization = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).CustomizeGameplay
local PX, PY, PW, PH = 3, 676, 514, 369
-- panel size relative to the result screen
local zoom = ecfnScale() * 0.7

-- rows: PGREAT GREAT GOOD BAD, POOR (empty POOR, a press with no note),
-- FAIL (a note that went by)
local rowOf = {
	TapNoteScore_W1 = 1,
	TapNoteScore_W2 = 2,
	TapNoteScore_W3 = 3,
	TapNoteScore_W4 = 4,
	TapNoteScore_W5 = 4,
	TapNoteScore_Miss = 6,
}
local counts, fast, slow
local maxCombo
local setters = {}

-- the last judged note of each lane (its row and offset), for a long note
-- that is let go later
local lastHead = {}
local letGoIsBad = not isO2JamPlay()
local function reset()
	counts = {0, 0, 0, 0, 0, 0}
	fast = {0, 0, 0, 0, 0, 0}
	slow = {0, 0, 0, 0, 0, 0}
	maxCombo = 0
	lastHead = {}
end
reset()

-- bitmap number like Num of the result screen, right aligned with the faded
-- 0 of the sheet (frame 10) in front, but its glyphs change with set()
local function LiveNum(file, x, y, gw, gh, digits, get)
	local glyphs = {}
	local f = Def.ActorFrame {
		InitCommand = function(self)
			self:xy(x - PX, y - PY)
		end,
	}
	for i = 1, digits do
		f[#f + 1] = Def.Sprite {
			Texture = dir .. file,
			InitCommand = function(self)
				self:animate(false):setstate(10):halign(0):valign(0):x((i - 1) * gw):zoomto(gw, gh)
				glyphs[i] = self
			end,
		}
	end
	-- performance: the glyphs change only when the number does (most of the
	-- 22 numbers stay the same on a judgment)
	local shown
	setters[#setters + 1] = function()
		local v = math.floor(math.abs(get()) + 0.5)
		if v == shown then
			return
		end
		shown = v
		local s = tostring(v)
		if #s > digits then
			s = s:sub(-digits)
		end
		local first = digits - #s + 1
		for i = 1, digits do
			glyphs[i]:setstate(i >= first and tonumber(s:sub(i - first + 1, i - first + 1)) or 10)
		end
	end
	return f
end

local function Img(file, x, y, w, h)
	return Def.Sprite {
		Texture = dir .. file,
		InitCommand = function(self)
			self:halign(0):valign(0):xy(x - PX, y - PY):zoomto(w, h)
		end,
	}
end

local function refresh()
	for _, set in ipairs(setters) do
		set()
	end
end

local panel = Def.ActorFrame {
	InitCommand = function(self)
		self:zoom(zoom):xy(-PW * zoom, -PH * zoom / 2)
	end,
	Img("judge_detail.png", PX, PY, PW, PH),
	Def.Sprite {
		Texture = dir .. "p_great 1x4.png",
		InitCommand = function(self)
			self:halign(0):valign(0):xy(55 - PX, 746 - PY):zoomto(91, 22)
			self:SetAllStateDelays(0.25 / 4)
		end,
	},
	Img("detail_fast.png", 403, 732, 31, 8),
	Img("detail_slow.png", 317, 732, 36, 8),
}
for k = 1, 6 do
	local y = 34 * (k - 1)
	panel[#panel + 1] = LiveNum("num_judge 11x1.png", 170, 747 + y, 22, 20, 4, function()
		return counts[k]
	end)
	panel[#panel + 1] = LiveNum("num_fast 11x1.png", 390, 750 + y, 14, 13, 4, function()
		return fast[k]
	end)
	panel[#panel + 1] = LiveNum("num_slow 11x1.png", 308, 750 + y, 14, 13, 4, function()
		return slow[k]
	end)
end
-- O2Jam charts: O2Jam names over the LR2 ones (COOL, no GREAT, GOOD, BAD,
-- MISS, no empty POOR)
if isO2JamPlay() then
	local labels = {
		{"COOL", "TapNoteScore_W1"}, {"-", nil}, {"GOOD", "TapNoteScore_W3"},
		{"BAD", "TapNoteScore_W4"}, {"-", nil}, {"MISS", "TapNoteScore_Miss"},
	}
	for k, l in ipairs(labels) do
		local y = 744 + 34 * (k - 1)
		panel[#panel + 1] = Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(48 - PX, y - PY):zoomto(112, 27):diffuse(color("0.02,0.03,0.07,1"))
			end,
		}
		panel[#panel + 1] = LoadFont("Common Normal") .. {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(55 - PX, y + 13 - PY):settext(l[1])
				self:zoom(22 / math.max(self:GetHeight(), 1)):maxwidth(100 / self:GetZoom())
				self:diffuse(l[2] and getBMSJudgeColor(l[2]) or color("1,1,1,0.4"))
			end,
		}
	end
end

-- FAST/SLOW totals leave PGREAT out like the result screen
local function total(t)
	return t[2] + t[3] + t[4] + t[5] + t[6]
end
panel[#panel + 1] = LiveNum("num_small 11x1.png", 199, 954, 14, 13, 4, function()
	return maxCombo
end)
panel[#panel + 1] = LiveNum("num_small 11x1.png", 199, 977, 14, 13, 4, function()
	return counts[4] + counts[6]
end)
panel[#panel + 1] = LiveNum("num_small 11x1.png", 390, 954, 14, 13, 4, function()
	return total(fast)
end)
panel[#panel + 1] = LiveNum("num_small 11x1.png", 390, 977, 14, 13, 4, function()
	return total(slow)
end)

local function resetCommand(self)
	reset()
	refresh()
end

-- the X/Y of the judge counter is the right edge of the panel, centered
return Def.ActorFrame {
	Name = "JudgeCounter",
	InitCommand = function(self)
		if allowedCustomization then
			Movable.DeviceButton_p.element = self
			Movable.DeviceButton_p.condition = true
		end
		self:xy(MovableValues.JudgeCounterX, MovableValues.JudgeCounterY)
	end,
	OnCommand = resetCommand,
	PracticeModeResetCommand = resetCommand,
	PracticeModeResetMessageCommand = resetCommand,
	JudgmentMessageCommand = function(self, msg)
		if msg.HoldNoteScore then
			-- LR2: a long note let go early is one BAD whatever its head got
			-- (Player.cpp): the head moves to a FAST BAD, like the result
			local head = msg.FirstTrack and lastHead[msg.FirstTrack]
			if head and letGoIsBad and msg.HoldNoteScore == "HoldNoteScore_LetGo" then
				lastHead[msg.FirstTrack] = nil
				local k = head[1]
				if k <= 3 and rowOf[msg.TapNoteScore] == k then
					counts[k] = counts[k] - 1
					if head[2] > 0 then
						slow[k] = slow[k] - 1
					elseif head[2] < 0 then
						fast[k] = fast[k] - 1
					end
					counts[4] = counts[4] + 1
					fast[4] = fast[4] + 1
					refresh()
				end
			end
			return
		end
		local k = rowOf[msg.Judgment]
		if k == nil then
			return
		end
		counts[k] = counts[k] + 1
		if msg.FirstTrack then
			lastHead[msg.FirstTrack] = {k, msg.Offset or 0}
		end
		-- misses went by, beatoraja counts them as late
		if k == 6 or (msg.Offset and msg.Offset > 0) then
			slow[k] = slow[k] + 1
		elseif msg.Offset and msg.Offset < 0 then
			fast[k] = fast[k] + 1
		end
		refresh()
	end,
	-- LR2 BADs that leave the note in the lane
	LR2BadMessageCommand = function(self, msg)
		counts[4] = counts[4] + 1
		if msg.Offset and msg.Offset > 0 then
			slow[4] = slow[4] + 1
		else
			fast[4] = fast[4] + 1
		end
		refresh()
	end,
	-- empty POORs are presses before the note
	EmptyPoorMessageCommand = function(self)
		counts[5] = counts[5] + 1
		fast[5] = fast[5] + 1
		refresh()
	end,
	ComboChangedMessageCommand = function(self)
		local mc = STATSMAN:GetCurStageStats():GetPlayerStageStats():MaxCombo()
		if mc ~= maxCombo then
			maxCombo = mc
			refresh()
		end
	end,
	panel,
	MovableBorder(PW * zoom, PH * zoom, 1, -PW * zoom / 2, 0),
}
