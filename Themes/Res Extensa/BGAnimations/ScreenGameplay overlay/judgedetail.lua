-- Live judge counter in the res extensa look: PGREAT GREAT GOOD BAD, empty
-- POOR, POOR, each with its FAST and SLOW, then max combo, combo breaks and
-- the FAST/SLOW totals. Same counting as the result screen.

local allowedCustomization = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).CustomizeGameplay
local PW, PH = 360, 352
-- panel size relative to the screen (it was drawn at 0.7 of the result's)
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

local function refresh()
	for _, set in ipairs(setters) do
		set()
	end
end

-- a number that changes with refresh(), dimmed while isOff() says so
local function LiveText(font, x, y, px, align, c, get, isOff)
	local z = rxZoom(font, px)
	return LoadFont(font) .. {
		InitCommand = function(self)
			self:xy(x, y):halign(align):zoom(z):diffuse(c):settext(tostring(get()))
			setters[#setters + 1] = function()
				self:settext(tostring(get()))
				if isOff then
					self:diffuse(isOff() and rxColor("dim") or c)
				end
			end
		end,
	}
end
local function Label(font, x, y, px, align, text, c)
	return LoadFont(font) .. {
		InitCommand = function(self)
			self:xy(x, y):halign(align):zoom(rxZoom(font, px)):diffuse(c):settext(text)
		end,
	}
end

local o2 = isO2JamPlay()
-- r8 Poster: laid out like the result screen's judgment table. A white rule
-- on a pitch black ground, TOTAL / FAST / SLOW over the columns, big counts.
-- The best judgment is always lime, the others are white, and grey while they
-- are still at 0. O2Jam has no GREAT and no empty POOR: those rows are left
-- out there.
local names = {"PGREAT", "GREAT", "GOOD", "BAD", "EMPTY POOR", "POOR"}
local shown = {1, 2, 3, 4, 6, 5}
if o2 then
	names = {"COOL", "", "GOOD", "BAD", "", "MISS"}
	shown = {1, 3, 4, 6}
end
local best, rest = rxColor("lime"), rxColor("white")
local cols = {best, rest, rest, rest, rest, rest}

local ROW, TOP = 44, 66
PH = TOP + ROW * #shown + 64
local xName, xCount, xFast, xSlow = 20, 220, 284, 344
local panel = Def.ActorFrame {
	InitCommand = function(self)
		self:zoom(zoom):xy(-PW * zoom, -PH * zoom / 2)
	end,
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):zoomto(PW, PH):diffuse(color("0,0,0,1"))
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):zoomto(PW, 4):diffuse(rxColor("white"))
		end,
	},
	Label(rxFont.heavy, xCount, 30, 14, 1, "TOTAL", rxColor("muted")),
	Label(rxFont.heavy, xFast, 30, 14, 1, "FAST", rxColor("fast")),
	Label(rxFont.heavy, xSlow, 30, 14, 1, "SLOW", rxColor("slow")),
}

-- the row's FAST/SLOW balance over its divider: blue from the left, orange
-- from the right, nothing before the first FAST or SLOW
local LINE, GAP = PW - 40, 2
local function BalanceLine(y, k)
	local function Side(x, align, c, mine, other)
		return Def.Quad {
			InitCommand = function(self)
				self:halign(align):valign(0):xy(x, y):zoomto(0, 3):diffuse(c)
				setters[#setters + 1] = function()
					local a, b = mine()[k], other()[k]
					local w = 0
					if a > 0 then
						w = b > 0 and (LINE - GAP) * a / (a + b) or LINE
					end
					self:zoomto(w, 3)
				end
			end,
		}
	end
	local function getFast() return fast end
	local function getSlow() return slow end
	return Def.ActorFrame {
		Side(xName, 0, rxColor("fast"), getFast, getSlow),
		Side(xName + LINE, 1, rxColor("slow"), getSlow, getFast),
	}
end

for n, k in ipairs(shown) do
	local y = TOP + ROW * (n - 1)
	local function isOff()
		return k > 1 and counts[k] == 0
	end
	panel[#panel + 1] = LiveText(rxFont.heavy, xName, y, 22, 0, cols[k], function()
		return names[k]
	end, isOff)
	panel[#panel + 1] = LiveText(rxFont.heavy, xCount, y, 30, 1, cols[k], function()
		return counts[k]
	end, isOff)
	if k > 1 then
		panel[#panel + 1] = LiveText(rxFont.heavy, xFast, y, 22, 1, rxColor("fast"), function()
			return fast[k]
		end, isOff)
	end
	if k > 1 and k ~= 5 then
		panel[#panel + 1] = LiveText(rxFont.heavy, xSlow, y, 22, 1, rxColor("slow"), function()
			return slow[k]
		end, isOff)
	end
	panel[#panel + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(xName, y + ROW / 2 - 1):zoomto(PW - 40, 1):diffuse(rxColor("white", 0.12))
		end,
	}
	-- a POOR is always SLOW and an empty POOR always FAST: no balance there
	if k >= 2 and k <= 4 then
		panel[#panel + 1] = BalanceLine(y + ROW / 2 - 2, k)
	end
end

-- FAST/SLOW totals leave PGREAT out like the result screen
local function total(t)
	return t[2] + t[3] + t[4] + t[5] + t[6]
end
do
	local y = TOP + ROW * #shown + 4
	panel[#panel + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(0, y - 14):zoomto(PW, 2):diffuse(rxColor("white"))
		end,
	}
	panel[#panel + 1] = Label(rxFont.heavy, xName, y + 6, 13, 0, "MAX COMBO", rxColor("muted"))
	panel[#panel + 1] = LiveText(rxFont.heavy, xName, y + 32, 24, 0, rxColor("lime"), function()
		return maxCombo
	end)
	panel[#panel + 1] = Label(rxFont.heavy, 150, y + 6, 13, 0, "BREAK", rxColor("muted"))
	panel[#panel + 1] = LiveText(rxFont.heavy, 150, y + 32, 24, 0, rxColor("white"), function()
		return counts[4] + counts[6]
	end)
	panel[#panel + 1] = LiveText(rxFont.heavy, xFast, y + 32, 20, 1, rxColor("fast"), function()
		return total(fast)
	end)
	panel[#panel + 1] = LiveText(rxFont.heavy, xSlow, y + 32, 20, 1, rxColor("slow"), function()
		return total(slow)
	end)
end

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
		local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats()
		if pss:MaxCombo() ~= maxCombo then
			maxCombo = pss:MaxCombo()
			refresh()
		end
	end,
	panel,
	MovableBorder(PW * zoom, PH * zoom, 1, -PW * zoom / 2, 0),
}
