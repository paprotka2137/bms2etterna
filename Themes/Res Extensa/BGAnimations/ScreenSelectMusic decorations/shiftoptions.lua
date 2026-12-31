-- 7k song select: the play options as small wheels, up while Shift is held.
-- Every option is a column, its picked value stands in a white row that runs
-- from the song wheel's selected bar to the left edge of the screen.
-- Left / Right (or play keys 2 / 6) go to another option, Up / Down (keys
-- 5 / 3) change it, letting Shift go closes it. For the mouse: a click on the
-- options line (mono.lua) keeps it open, a click on a value picks it, the
-- mouse wheel turns the column under it.
-- Enter on Lanes, or a click on its picked value, opens the lane window
-- (ScreenBMSLanes), which takes the white row over as its title bar.
-- While it is open the game's own input is redirected, so the song wheel
-- stays where it is. That has to be let go on every way out (closePanel).
--
-- mono.lua gives api: data() what it read of the chart, dp() a style with two
-- sides, preview() the chart preview is up.
local api = ...

local MAX_COLS, MAX_VALUES = 8, 8
-- the 1920x1080 frame: the white row lines up with the wheel's selected bar
-- (76 high around y 482, from x 1228) and ends at the rule on x 1240
local ROW = 76
local MID = 482
local BAR_Y, BAR_RIGHT = MID - ROW / 2, 1240
local AREA_X, AREA_W = 28, 1200
local TOP, BOTTOM = 72, 1013
local LINE_Y = 978
-- the screen's left edge, past the frame on screens wider than 16:9
local EDGE = -ecfnOX() / ecfnScale()
local INK = color("#0a0a0a")

local panel
local open = false
-- opened with the mouse: stays until a click, Shift, Enter or Back
local pinned = false
-- the columns on screen, the option the keys are on, and what every option
-- was when the panel opened
local shown = {}
local focusId = "Arrange"
local before = {}
local lastStep = 0

---------------------------------------------------------------------------
-- the options: id (the kind BMSOptionChanged gives), label, values, index of
-- the picked one, change(delta), and one line on what it does
---------------------------------------------------------------------------

local laneSays = {
	Off = "The chart as it is.",
	Mirror = "The lanes are turned left to right.",
	Random = "The lanes change places once, in a new order every play.",
	RRandom = "The lanes are turned round by a random number of steps.",
	SRandom = "Every note goes to a random lane.",
	HRandom = "S-Random without fast repeats on one lane.",
	CRandom = "Random that keeps white lanes on white keys and blue on blue.",
}
local laneOrder = {"Off", "Mirror", "Random", "RRandom", "SRandom", "HRandom"}

local function lanes(dp)
	local index = getBMSOption("Arrange")
	local values = {}
	for i, c in ipairs(getBMSArrangeChoices()) do
		values[i] = c.name
	end
	-- Random with the numbers off is a setting of Random, not a stop
	if index > #values then
		values[3] = getBMSOptionName("Arrange", index)
		index = 3
	end
	local label = THEME:GetString("GeneralInfo", "ProfileArrange")
	return {
		id = "Arrange",
		label = dp and label .. " 1P" or label,
		values = values,
		index = index,
		change = function(delta)
			changeBMSOption("Arrange", delta)
		end,
		say = (isBMSCustomArrange() and "Your own order, " .. getBMSLanes() .. "."
			or laneSays[getBMSArrangeValue()]) .. " Enter shows the lanes.",
	}
end

local function lanes2P()
	-- the picked one's place is known by its name only
	local values = {THEME:GetString("OptionNames", "Arrange2PSame")}
	for i = 1, #laneOrder do
		values[i + 1] = getBMSOptionName("Arrange", i)
	end
	local cur = getBMSArrange2PText()
	local index = 1
	for i, v in ipairs(values) do
		if v == cur then
			index = i
		end
	end
	return {
		id = "Arrange2P",
		label = THEME:GetString("GeneralInfo", "ProfileArrange") .. " 2P",
		values = values,
		index = index,
		change = changeBMSArrange2P,
		say = index == 1 and "The 2P side uses the 1P side's option." or laneSays[laneOrder[index - 1]],
	}
end

local function flip()
	local on = getBMSFlip()
	return {
		id = "Flip",
		label = "Flip",
		values = {THEME:GetString("OptionNames", "Off"), THEME:GetString("OptionNames", "On")},
		index = on and 2 or 1,
		change = function(delta)
			if delta % 2 == 1 then
				toggleBMSFlip()
			end
		end,
		say = on and "The 1P and the 2P side change places." or "The sides stay as they are.",
	}
end

local gaugeSays = {
	"The gentlest gauge. End at 80% or more to clear.",
	"End at 80% or more to clear.",
	"Starts full and falls. Empty means failed.",
	"Starts full and falls fast. Empty means failed.",
	"One BAD or POOR and the song is over.",
}
local function gauge()
	local values = {}
	for i = 1, 5 do
		values[i] = getBMSOptionName("Gauge", i)
	end
	local index = getBMSOption("Gauge")
	return {
		id = "Gauge",
		label = THEME:GetString("GeneralInfo", "ProfileGauge"),
		values = values,
		index = index,
		change = function(delta)
			changeBMSOption("Gauge", delta)
		end,
		say = gaugeSays[index],
	}
end

local function autoShift()
	local values = {THEME:GetString("OptionNames", "Off"), THEME:GetString("OptionNames", "On")}
	-- the lowest gauge it may drop to, on a game that has that setting
	if GAMESTATE:GetPlayerState():GetPlayerOptions("ModsLevel_Preferred").MinGaugeSetting then
		for i = 2, 4 do
			values[i + 1] = "min " .. getBMSOptionName("Gauge", i)
		end
	end
	local index = getBMSAutoShift() and getBMSMinGauge() + 1 or 1
	local say = "When the gauge runs out, the song is over."
	if index == 2 then
		say = "When the gauge runs out, you drop to the next easier one."
	elseif index > 2 then
		say = "Drops to an easier gauge, but never under " .. getBMSOptionName("Gauge", index - 1) .. "."
	end
	return {
		id = "AutoShift",
		label = THEME:GetString("GeneralInfo", "ProfileAutoShift"),
		values = values,
		index = index,
		change = cycleBMSAutoShift,
		say = say,
	}
end

local function judge(o2jam)
	if o2jam then
		return {id = "JudgeRank", label = "Judge", values = {"O2Jam"}, index = 1, say = "The timing follows the chart's BPM."}
	end
	local auto = getBMSJudgeAuto()
	local rank = getBMSOption("JudgeRank")
	-- what Auto gives on this chart
	local values = {
		THEME:GetString("OptionNames", "JudgeRankAuto") .. " ("
			.. getBMSOptionName("JudgeRank", getBMSChartJudgeRank() or rank) .. ")",
	}
	for i = 1, 4 do
		values[i + 1] = getBMSOptionName("JudgeRank", i)
	end
	local w = getBMSWindowsMs(rank)
	return {
		id = "JudgeRank",
		label = "Judge",
		values = values,
		index = auto and 1 or rank + 1,
		change = function(delta)
			changeBMSOption("JudgeRank", delta)
		end,
		say = auto and "Every chart is judged on its own rank."
			or string.format("PGREAT %d ms, GREAT %d ms, GOOD %d ms.", w[1], w[2], w[3]),
	}
end

local function mode(steps, dp)
	local index = getBMSOption("PlayMode")
	return {
		id = "PlayMode",
		label = "Mode",
		values = {
			"Auto (" .. (not dp and isO2JamSteps(steps) and "O2Jam" or "BMS") .. ")",
			getBMSOptionName("PlayMode", 2),
			getBMSOptionName("PlayMode", 3),
		},
		index = index,
		change = function(delta)
			changeBMSOption("PlayMode", delta)
		end,
		say = ({
			"O2Jam charts play by O2Jam rules, all others by BMS rules.",
			"Every chart plays by BMS rules.",
			"Every 7K chart plays by O2Jam rules.",
		})[index],
	}
end

-- O2Jam plays on its own gauge: the long note modifier and its size are there
-- in place of the gauge and auto shift
local function lnMod()
	local index = getBMSOption("LNMod")
	return {
		id = "LNMod",
		label = "LN",
		values = {getBMSOptionName("LNMod", 1), getBMSOptionName("LNMod", 2), getBMSOptionName("LNMod", 3)},
		index = index,
		change = function(delta)
			changeBMSOption("LNMod", delta)
		end,
		say = ({
			"Long notes as the chart has them.",
			"Every note is held almost to the next one in its lane.",
			"Every note becomes a short long note.",
		})[index],
	}
end

local lnRows = {3, 4, 6, 8, 12, 16, 24, 48}
local lnNames = {"1/16 beat", "1/12 beat", "1/8 beat", "1/6 beat", "1/4 beat", "1/3 beat", "1/2 beat", "1 beat"}
local function lnValue()
	local rows, label = getBMSLNValue()
	local c = {id = "LNValue", label = "LN " .. getBMSLNValueLabel(), values = {"-"}, index = 1, say = "Pick FLN or SLN first."}
	if rows then
		c.values = lnNames
		for i, v in ipairs(lnRows) do
			if v <= rows then
				c.index = i
			end
		end
		c.change = changeBMSLNValue
		c.say = label == "Gap" and "The room left after every long note." or "How long every long note is."
	end
	return c
end

-- SV: the notes follow the chart's BPM changes and stops (Scripts/BMSScrollSV.lua)
local function sv(data)
	local on = getBMSSV()
	local kind = getBMSSpeedKind()
	local forced = isBMSSVForced and isBMSSVForced()
	local say
	if kind ~= "C" then
		say = "Your speed is " .. kind .. "-mod: the notes follow the BPM either way."
	elseif on then
		local main = getBMSMainBPM(data.steps)
		say = "The notes follow the BPM and stop on stops; your speed holds at "
			.. (main and string.format("%g", math.floor(main * 10 + 0.5) / 10) or "the main")
			.. " BPM."
			.. (forced and " Always on for O2Jam charts." or "")
	else
		say = "The notes keep one speed, whatever the BPM does."
	end
	return {
		id = "SV",
		label = "SV",
		values = forced and {THEME:GetString("OptionNames", "On")}
			or {THEME:GetString("OptionNames", "Off"), THEME:GetString("OptionNames", "On")},
		index = (on and not forced) and 2 or 1,
		change = changeBMSSV,
		say = say,
	}
end

local function baseColumns(data)
	local dp = api.dp()
	if data.o2jam then
		return {lanes(false), lnMod(), lnValue(), judge(true), mode(data.steps, false)}
	elseif dp then
		return {lanes(true), lanes2P(), flip(), gauge(), autoShift(), judge(false), mode(data.steps, true)}
	end
	return {lanes(false), gauge(), autoShift(), judge(false), mode(data.steps, false)}
end

local function columns()
	local data = api.data()
	local list = baseColumns(data)
	-- themes on top of this one may come without Scripts/BMSScrollSV.lua
	if getBMSSV then
		list[#list + 1] = sv(data)
	end
	return list
end

---------------------------------------------------------------------------
-- putting the columns on screen
---------------------------------------------------------------------------

local function focusIndex()
	for i, c in ipairs(shown) do
		if c.id == focusId then
			return i
		end
	end
	return 1
end

local function columnsId(list)
	local ids = {}
	for i, c in ipairs(list) do
		ids[i] = c.id
	end
	return table.concat(ids, " ")
end

-- a value d rows from the picked one: its height and color
local function valueY(d)
	-- the picked one makes room for the option's name over it
	return d == 0 and MID + 11 or MID + d * ROW
end
local function valueColor(d)
	if d == 0 then
		return INK
	end
	local y = MID + d * ROW
	if y < TOP + 24 or y > LINE_Y - 80 then
		return rxColor("white", 0)
	end
	return rxColor("white", math.max(0.28, math.min(0.8, 1.02 - 0.17 * math.abs(d))))
end

local function place(slide)
	local fresh = columns()
	if columnsId(fresh) ~= columnsId(shown) then
		slide = false
	end
	shown = fresh
	local cw = AREA_W / #shown
	local px = #shown > 7 and 24 or #shown > 5 and 26 or 30
	for i = 1, MAX_COLS do
		local f = panel:GetChild("Col" .. i)
		local c = shown[i]
		f:visible(c ~= nil)
		if c then
			before[c.id] = before[c.id] or c.values[c.index]
			if not slide then
				f:finishtweening()
			end
			f:x(AREA_X + (i - 1) * cw)
			f:GetChild("Area"):zoomto(cw, LINE_Y - 40 - TOP)
			local lz = rxZoom(rxFont.heavy, 13)
			f:GetChild("Label"):maxwidth((cw - 30) / lz):settext(string.upper(c.label))
			local z = rxZoom(rxFont.heavy, px)
			for j = 1, MAX_VALUES do
				local v = f:GetChild("V" .. j)
				local s = c.values[j]
				v:visible(s ~= nil)
				if s then
					local d = j - c.index
					v:stoptweening():zoom(z):maxwidth((cw - 30) / z):settext(s)
					if slide then
						v:decelerate(0.16)
					end
					v:y(valueY(d)):diffuse(valueColor(d))
				end
			end
		end
	end
	local fi = focusIndex()
	local focus = panel:GetChild("Focus")
	if slide then
		focus:stoptweening():decelerate(0.14)
	else
		focus:finishtweening()
	end
	focus:x(AREA_X + (fi - 1) * cw):zoomto(cw, ROW):diffusealpha(1)
	panel:GetChild("Say"):settext(shown[fi].say or "")
end

local function change(i, delta)
	local c = shown[i]
	focusId = c.id
	if c.change and delta ~= 0 then
		-- broadcasts BMSOptionChanged, mono.lua answers with Refresh
		c.change(delta)
	end
	if open then
		place(true)
	end
end

---------------------------------------------------------------------------
-- opening and closing
---------------------------------------------------------------------------

local function shiftDown()
	return INPUTFILTER:IsBeingPressed("left shift") or INPUTFILTER:IsBeingPressed("right shift")
end

local function canOpen()
	local top = SCREENMAN:GetTopScreen()
	local name = top and top:GetName()
	if name ~= "ScreenSelectMusic" and name ~= "ScreenNetSelectMusic" then
		return false
	end
	-- a song is picked already
	if top.GetSelectionState and top:GetSelectionState() == 2 then
		return false
	end
	-- something else has the keys (the search box), or Shift is part of
	-- another shortcut (Ctrl+Shift+R)
	return not SCREENMAN:get_input_redirected(PLAYER_1) and not INPUTFILTER:IsControlPressed()
		and getTabIndex() == 0 and not api.preview()
end

local function openPanel(withMouse)
	if open or not panel or not canOpen() then
		return
	end
	open, pinned = true, withMouse
	-- a wheel that is still moving would not see its key let go
	local wheel = SCREENMAN:GetTopScreen():GetMusicWheel()
	if wheel then
		wheel:Move(0)
	end
	SCREENMAN:set_input_redirected(PLAYER_1, true)
	before = {}
	place(false)
	panel:visible(true):playcommand("OptionsIn")
	MESSAGEMAN:Broadcast("RXOptions", {open = true})
end

-- the options whose value is another one than when the panel opened
local function changedOptions()
	local out = {}
	for _, c in ipairs(shown) do
		out[c.id] = before[c.id] ~= c.values[c.index] or nil
	end
	return out
end

local function closePanel()
	if not open then
		return
	end
	open, pinned = false, false
	SCREENMAN:set_input_redirected(PLAYER_1, false)
	panel:playcommand("OptionsOut")
	MESSAGEMAN:Broadcast("RXOptions", {open = false, changed = changedOptions()})
end

local shiftKeys = {
	["DeviceButton_left shift"] = "right shift",
	["DeviceButton_right shift"] = "left shift",
}
local arrows = {
	["DeviceButton_left"] = "MenuLeft",
	["DeviceButton_right"] = "MenuRight",
	["DeviceButton_up"] = "MenuUp",
	["DeviceButton_down"] = "MenuDown",
}
local moves = {
	MenuLeft = {focus = -1},
	MenuRight = {focus = 1},
	MenuUp = {value = -1},
	MenuDown = {value = 1},
}

-- the column under the mouse, and the row of it counted from the picked value
local function underMouse()
	local x = (INPUTFILTER:GetMouseX() - ecfnOX()) / ecfnScale()
	local y = (INPUTFILTER:GetMouseY() - ecfnOY()) / ecfnScale()
	if x < AREA_X or x >= AREA_X + AREA_W or y < TOP or y > LINE_Y - 40 then
		return nil
	end
	local i = math.floor((x - AREA_X) / (AREA_W / #shown)) + 1
	return shown[i] and i or nil, math.floor((y - MID) / ROW + 0.5)
end

local function pickLanes()
	local cw = AREA_W / #shown
	local i = focusIndex()
	ECFNWindow.laneFrom = {x = AREA_X + (i - 1) * cw, w = cw, label = shown[i].label}
	-- the window keeps the input as it finds it, so let go of it first
	closePanel()
	panel:playcommand("BarTaken")
	editBMSLanes()
end

-- true: nothing else gets this key
local function input(event)
	local button = event.DeviceInput.button
	local first = event.type == "InputEventType_FirstPress"
	local otherShift = shiftKeys[button]
	if otherShift then
		if first and open then
			-- from here on it goes by the key
			pinned = false
		elseif first then
			openPanel(false)
		elseif event.type == "InputEventType_Release" and open and not pinned
			and not INPUTFILTER:IsBeingPressed(otherShift) then
			closePanel()
		end
		return false
	end
	if not open then
		return false
	end
	if button == "DeviceButton_left ctrl" or button == "DeviceButton_right ctrl" then
		closePanel()
		return false
	end
	if button == "DeviceButton_mousewheel up" or button == "DeviceButton_mousewheel down" then
		local i = underMouse()
		if not i then
			return false
		end
		if first then
			change(i, button == "DeviceButton_mousewheel up" and -1 or 1)
		end
		return true
	end
	local move = moves[arrows[button] or event.GameButton or ""]
	if move then
		if event.type == "InputEventType_Release" then
			return true
		end
		local now = GetTimeSinceStart()
		if not first and now - lastStep < 0.09 then
			return true
		end
		lastStep = now
		local i = focusIndex()
		if move.focus then
			focusId = shown[(i - 1 + move.focus) % #shown + 1].id
			place(true)
		else
			change(i, move.value)
		end
		return true
	end
	if event.GameButton == "Start" or button == "DeviceButton_enter" then
		if first then
			if focusId == "Arrange" then
				pickLanes()
			elseif pinned then
				closePanel()
			end
		end
		return true
	end
	if event.GameButton == "Back" or button == "DeviceButton_escape" then
		if first then
			closePanel()
		end
		return true
	end
	-- the chart preview would come up under the options
	return button == "DeviceButton_space"
end

---------------------------------------------------------------------------
-- actors
---------------------------------------------------------------------------

local t = Def.ActorFrame {
	Name = "ShiftOptions",
	InitCommand = function(self)
		panel = self
		self:xy(ecfnOX(), ecfnOY()):zoom(ecfnScale()):visible(false)
	end,
	RefreshCommand = function()
		if open then
			place(true)
		end
	end,
	OptionsInCommand = function(self)
		self:stoptweening()
	end,
	OptionsOutCommand = function(self)
		self:stoptweening():sleep(0.26):queuecommand("OptionsGone")
	end,
	OptionsGoneCommand = function(self)
		self:visible(open)
	end,
	-- the options line of mono.lua was clicked
	RXOptionsToggleMessageCommand = function()
		if open then
			closePanel()
		else
			openPanel(true)
		end
	end,
	TabChangedMessageCommand = closePanel,
	ChartPreviewOnMessageCommand = closePanel,
	OffCommand = closePanel,
	CancelCommand = closePanel,
	EndCommand = closePanel,
}

t[#t + 1] = Def.Quad {
	Name = "Veil",
	InitCommand = function(self)
		self:halign(0):valign(0):xy(EDGE, TOP):zoomto(1240 - EDGE, BOTTOM - TOP):diffuse(rxColor("bg", 0))
	end,
	OptionsInCommand = function(self)
		self:stoptweening():decelerate(0.25):diffusealpha(0.6)
	end,
	OptionsOutCommand = function(self)
		self:stoptweening():linear(0.2):diffusealpha(0)
	end,
}
t[#t + 1] = Def.Quad {
	Name = "Bar",
	InitCommand = function(self)
		self:halign(1):valign(0):xy(BAR_RIGHT, BAR_Y):zoomto(0, ROW):diffuse(rxColor("white"))
	end,
	OptionsInCommand = function(self)
		self:stoptweening():decelerate(0.26):zoomto(BAR_RIGHT - EDGE, ROW)
	end,
	OptionsOutCommand = function(self)
		self:stoptweening():accelerate(0.2):zoomto(0, ROW)
	end,
	BarTakenCommand = function(self)
		self:finishtweening()
	end,
}
t[#t + 1] = Def.Quad {
	Name = "Focus",
	InitCommand = function(self)
		self:halign(0):valign(0):y(BAR_Y):diffuse(rxColor("lime", 0))
	end,
	OptionsInCommand = function(self)
		self:diffusealpha(0):sleep(0.16):linear(0.1):diffusealpha(1)
	end,
	OptionsOutCommand = function(self)
		self:stoptweening():diffusealpha(0)
	end,
}

for i = 1, MAX_COLS do
	local f = Def.ActorFrame {
		Name = "Col" .. i,
		-- the columns drop in one after another
		OptionsInCommand = function(self)
			self:stoptweening():y(-140):diffusealpha(0)
			self:sleep(0.04 + (i - 1) * 0.03):decelerate(0.24):y(0):diffusealpha(1)
		end,
		OptionsOutCommand = function(self)
			self:stoptweening():linear(0.12):diffusealpha(0)
		end,
		UIElements.QuadButton(5, 1) .. {
			Name = "Area",
			InitCommand = function(self)
				self:halign(0):valign(0):y(TOP):zoomto(1, 1):diffusealpha(0)
			end,
			MouseDownCommand = function(self, params)
				local col, d = underMouse()
				if not open or not col or params.event ~= "DeviceButton_left mouse button" then
					return
				end
				local c = shown[col]
				if d == 0 and c.id == "Arrange" then
					focusId = c.id
					pickLanes()
				elseif c.values[c.index + d] then
					change(col, d)
				end
			end,
		},
		LoadFont(rxFont.heavy) .. {
			Name = "Label",
			InitCommand = function(self)
				self:halign(0):xy(21, BAR_Y + 18):zoom(rxZoom(rxFont.heavy, 13)):diffuse(color("#0a0a0a")):diffusealpha(0.62)
			end,
		},
	}
	for j = 1, MAX_VALUES do
		f[#f + 1] = LoadFont(rxFont.heavy) .. {
			Name = "V" .. j,
			InitCommand = function(self)
				self:halign(0):x(21)
			end,
		}
	end
	t[#t + 1] = f
end

-- what the picked value does, the keys, and Shift lit up; a click closes
local function fadeWithPanel(actor)
	actor.OptionsInCommand = function(self)
		self:stoptweening():diffusealpha(0):sleep(0.18):linear(0.12):diffusealpha(1)
	end
	actor.OptionsOutCommand = function(self)
		self:stoptweening():linear(0.1):diffusealpha(0)
	end
	return actor
end
t[#t + 1] = fadeWithPanel(LoadFont(rxFont.semibold) .. {
	Name = "Say",
	InitCommand = function(self)
		local z = rxZoom(rxFont.semibold, 20)
		self:halign(0):xy(49, LINE_Y):zoom(z):maxwidth(740 / z):diffuse(rxColor("text"))
	end,
})
t[#t + 1] = fadeWithPanel(rxLabel(rxFont.semibold, 1110, LINE_Y, 17, 1, "← → option    ↑ ↓ change", rxColor("muted")))
t[#t + 1] = fadeWithPanel(Def.ActorFrame {
	rxBox(1130, LINE_Y - 14, 70, 28, rxColor("lime")),
	rxLabel(rxFont.heavy, 1165, LINE_Y, 14, 0.5, "SHIFT", INK),
})
t[#t + 1] = rxClick(28, LINE_Y - 24, 1192, 48, function(event)
	if event == "DeviceButton_left mouse button" then
		closePanel()
	end
end)

-- the keys, and a look every moment whether Shift is still down: its release
-- goes missing when the chat or another window takes the keyboard
t[#t + 1] = Def.ActorFrame {
	BeginCommand = function(self)
		SCREENMAN:GetTopScreen():AddInputCallback(input)
		self:SetUpdateFunction(function()
			if open and (not pinned and not shiftDown() or not SCREENMAN:get_input_redirected(PLAYER_1)) then
				closePanel()
			end
		end)
		self:SetUpdateFunctionInterval(0.1)
	end,
}

return t
