-- 7k: the lane window over song select (the lane option on the Shift options,
-- shiftoptions.lua, opened with Enter or a click). The seven keys stand side by
-- side like the site's lane order popup: a key is white or blue by the chart
-- lane on it (1 3 5 7 white, 2 4 6 blue), tall or short by where it sits. Where
-- every play rolls its own order the keys keep changing places the way that
-- option does it.
--
-- It opens like the tab windows (Scripts/ECFNWindow.lua). From the options it
-- takes over their bar: ECFNWindow.laneFrom = {x, w (the lime cell on the bar),
-- label}. The song select is told with RXLanes {open}, so that the panels under
-- the window stay away until it closes.
--
-- Left / Right or a click picks a lane option. Random has a numbers switch (N):
-- with the numbers off every play only shuffles white lanes among white keys and
-- blue lanes among blue keys. Custom is your own order: type 1-7 (Backspace), or
-- drag a key onto another, or click both; C switches "keep colors", where every
-- play rolls the lanes and each key keeps its color.
-- Enter starts the song with it, S only keeps it, Esc or right click changes nothing.

local W = ECFNWindow
local HEAVY, BLACK, SEMI = "RX Heavy", "RX Black", "RX SemiBold"
local BLUE = color("#4aa8ff")

-- the wheel's picked row, where the bar starts
local ROW_Y, ROW_H = 444, 76
local MIDDLE = W.TOP + W.HEAD / 2
-- the keys
local KEY_W, KEY_GAP, KEY_Y = 150, 17, 284
local TALL, SHORT = 330, 250
local LABEL_Y = KEY_Y + TALL + 26
local SAY_Y, SWITCH_Y = 706, 772
local BUTTON_Y, BUTTON_H = 880, 84

local from = W.laneFrom or {}
W.laneFrom = nil

local choices = getBMSArrangeChoices()
local sel = 1
-- Random's numbers switch: off = colors only (the CRandom setting on the
-- chart's own WBWBWBW pattern)
local numbers = true
-- Custom: every play rolls the lanes keeping each key's white/blue color from
-- the order shown (the CRandom setting on a custom pattern)
local keepColors = false
local buffer = getBMSLanes() or ""
if #buffer ~= 7 then
	buffer = "1234567"
end
-- the first digit typed starts a new order
local fresh = true
-- the key a click picked for a swap, and the one the mouse button went down on
local picked, pressed

local function alternating(order)
	for k = 1, #order do
		if tonumber(order:sub(k, k)) % 2 ~= k % 2 then
			return false
		end
	end
	return true
end
do
	local cur = getBMSArrangeValue()
	if cur == "CRandom" and alternating(buffer) then
		cur, numbers = "Random", false
	elseif cur == "CRandom" then
		cur, keepColors = "Custom", true
	end
	for i, c in ipairs(choices) do
		if c.value == cur then
			sel = i
		end
	end
end

local function value()
	return choices[sel].value
end
local function isCustom()
	return value() == "Custom"
end

local says = {
	Off = "The chart as it is.",
	Mirror = "The lanes are turned left to right.",
	Random = "The lanes change places once, in a new order every play.",
	RandomColors = "A new order every play, but white lanes stay on white keys and blue ones on blue.",
	RRandom = "The lanes are turned round by a random number of steps, sometimes mirrored too.",
	SRandom = "Every note goes to a random lane.",
	HRandom = "S-Random without fast repeats on one lane.",
	Custom = "Your own order. Type 1-7, or drag a key onto another one to swap them.",
	CustomColors = "A new order every play, but every key keeps the color it has here. Drag keys to swap colors.",
}
local function say()
	local v = value()
	if v == "Random" and not numbers then
		v = "RandomColors"
	elseif v == "Custom" and keepColors then
		v = "CustomColors"
	end
	return says[v]
end

---------------------------------------------------------------------------
-- the keys. Key i shows chart lane lanes[i] and stands at place places[i];
-- 0 is a lane that isn't typed yet.
---------------------------------------------------------------------------

local lanes, places = {}, {}
for i = 1, 7 do
	lanes[i], places[i] = i, i
end
local rolledAt = 0
-- seconds between two rolls; S-Random and H-Random change one key at a time
local ROLL = {Random = 1.3, RRandom = 1.3, SRandom = 0.13, HRandom = 0.13}

-- every lane on its key, the order given as in "3216547"
local function setOrder(order)
	for i = 1, 7 do
		lanes[i] = i
		places[i] = order:find(tostring(i), 1, true) or 0
	end
end

-- the places of some keys, changed among themselves
local function shuffle(which)
	for i = #which, 2, -1 do
		local j = math.random(i)
		local a, b = which[i], which[j]
		places[a], places[b] = places[b], places[a]
	end
end

local function roll()
	local v = value()
	if v == "Random" and numbers then
		shuffle({1, 2, 3, 4, 5, 6, 7})
	elseif v == "Random" then
		shuffle({1, 3, 5, 7})
		shuffle({2, 4, 6})
	elseif v == "RRandom" then
		local steps, mirrored = math.random(6), math.random(2) == 1
		for i = 1, 7 do
			local at = (places[i] - 1 + steps) % 7 + 1
			places[i] = mirrored and 8 - at or at
		end
	else
		lanes[math.random(7)] = math.random(7)
	end
end

local function reset()
	local v = value()
	if v == "Custom" then
		setOrder(buffer)
	else
		setOrder(v == "Mirror" and "7654321" or "1234567")
	end
	rolledAt = GetTimeSinceStart()
end

local function placeX(k)
	return W.LEFT + (k - 1) * (KEY_W + KEY_GAP)
end
local function placeH(k)
	return k % 2 == 1 and TALL or SHORT
end

---------------------------------------------------------------------------
-- what the keys and the mouse do
---------------------------------------------------------------------------

local root
local closing = false
local redirBefore = false

local function show()
	root:playcommand("Show")
end

-- the screen closes once the bar is back in the wheel
local function close(start)
	if closing then
		return
	end
	closing = true
	MESSAGEMAN:Broadcast("RXLanes", {open = false})
	root:playcommand("BarBack")
	root:sleep(0.2):queuecommand("Leave")
	if start then
		-- mono.lua starts the song when this screen is gone
		MESSAGEMAN:Broadcast("BMSLanesStart")
	end
end

local function accept(start)
	local v = value()
	if v == "Custom" and #buffer ~= 7 then
		SCREENMAN:PlayInvalidSound()
		SCREENMAN:SystemMessage(THEME:GetString("GeneralInfo", "BMSLanesInvalid"))
		return
	elseif v == "Custom" then
		setBMSArrangeByName(keepColors and "CRandom" or "Custom", buffer)
	elseif v == "Random" and not numbers then
		setBMSArrangeByName("CRandom", "1234567")
	else
		setBMSArrangeByName(v)
	end
	close(start)
end

local function pick(i)
	sel = i
	picked, pressed = nil, nil
	reset()
	show()
end

local function pickCustom()
	for i, c in ipairs(choices) do
		if c.value == "Custom" then
			sel = i
		end
	end
end

local function typeDigit(d)
	if isCustom() and keepColors then
		SCREENMAN:PlayInvalidSound()
		return
	end
	if not isCustom() or fresh or #buffer >= 7 then
		buffer = ""
		fresh, keepColors = false, false
	end
	pickCustom()
	picked, pressed = nil, nil
	if buffer:find(d, 1, true) then
		SCREENMAN:PlayInvalidSound()
	else
		buffer = buffer .. d
	end
	reset()
	show()
end

local function erase()
	if not isCustom() or keepColors then
		return
	end
	fresh, picked = false, nil
	buffer = buffer:sub(1, -2)
	reset()
	show()
end

local function swap(a, b)
	local t = {}
	for k = 1, 7 do
		t[k] = buffer:sub(k, k)
	end
	t[a], t[b] = t[b], t[a]
	buffer = table.concat(t)
	fresh = false
	reset()
end

-- the switch of the picked option: Random's numbers, Custom's colors
local switches = {
	Random = {
		key = "N",
		label = function()
			return "Numbers " .. (numbers and "on" or "off")
		end,
		lit = function()
			return numbers
		end,
		click = function()
			numbers = not numbers
			pick(sel)
		end,
	},
	Custom = {
		key = "C",
		label = function()
			return "Keep colors " .. (keepColors and "on" or "off")
		end,
		lit = function()
			return keepColors
		end,
		click = function()
			keepColors = not keepColors
			if #buffer ~= 7 then
				buffer = "1234567"
			end
			pick(sel)
		end,
	},
}

-- everything to click: {x, y, w, h, click} from the top left corner, and
-- shown() for what isn't always there
local areas = {}
local function mouse()
	return (INPUTFILTER:GetMouseX() - ecfnOX()) / ecfnScale(), (INPUTFILTER:GetMouseY() - ecfnOY()) / ecfnScale()
end
local function areaUnderMouse()
	local x, y = mouse()
	for _, a in ipairs(areas) do
		if x >= a.x and x < a.x + a.w and y >= a.y and y < a.y + a.h and (not a.shown or a.shown()) then
			return a
		end
	end
end
-- the place of a whole custom order under the mouse
local function placeUnderMouse()
	local x, y = mouse()
	local k = math.floor((x - W.LEFT) / (KEY_W + KEY_GAP)) + 1
	if isCustom() and #buffer == 7 and k >= 1 and k <= 7 and x < placeX(k) + KEY_W and y >= KEY_Y and y < KEY_Y + placeH(k) then
		return k
	end
end

local function mouseDown()
	pressed = placeUnderMouse()
	if not pressed then
		picked = nil
		local a = areaUnderMouse()
		if a then
			a.click()
			return
		end
	end
	show()
end

local function mouseUp()
	if not pressed then
		return
	end
	local a, b = pressed, placeUnderMouse()
	pressed = nil
	if b and b ~= a then
		-- dragged onto another key
		picked = nil
		swap(a, b)
	elseif b and picked and picked ~= b then
		-- the second click of a swap
		swap(picked, b)
		picked = nil
	elseif b then
		picked = picked ~= b and b or nil
	end
	show()
end

local keys = {
	["DeviceButton_enter"] = function() accept(true) end,
	["DeviceButton_KP enter"] = function() accept(true) end,
	["DeviceButton_escape"] = function() close() end,
	["DeviceButton_right mouse button"] = function() close() end,
	["DeviceButton_left mouse button"] = mouseDown,
}
local repeating = {
	["DeviceButton_backspace"] = erase,
	["DeviceButton_delete"] = erase,
}
for _, b in ipairs({"left", "up"}) do
	repeating["DeviceButton_" .. b] = function() pick((sel - 2) % #choices + 1) end
end
for _, b in ipairs({"right", "down", "tab"}) do
	repeating["DeviceButton_" .. b] = function() pick(sel % #choices + 1) end
end

-- nothing reaches the screen below
local function input(event)
	local button = event.DeviceInput.button
	if closing then
		return true
	elseif event.type == "InputEventType_Release" then
		if button == "DeviceButton_left mouse button" then
			mouseUp()
		end
		return true
	elseif repeating[button] then
		repeating[button]()
		return true
	elseif event.type ~= "InputEventType_FirstPress" then
		return true
	elseif keys[button] then
		keys[button]()
		return true
	end
	local ch = button:match("^DeviceButton_KP (%d)$") or (event.charNoModifiers or ""):lower()
	local switch = switches[value()]
	if ch:match("^[1-7]$") then
		typeDigit(ch)
	elseif ch == "s" then
		accept(false)
	elseif switch and ch == switch.key:lower() then
		switch.click()
	end
	return true
end

---------------------------------------------------------------------------
-- actors
---------------------------------------------------------------------------

-- frames until the bar starts: the one this screen is made in can be a long one
local wait = 2
local hovered

local t = Def.ActorFrame {
	InitCommand = function(self)
		root = self
		self:xy(ecfnOX(), ecfnOY()):zoom(ecfnScale())
	end,
	BeginCommand = function(self)
		math.randomseed(os.time())
		redirBefore = SCREENMAN:get_input_redirected(PLAYER_1)
		SCREENMAN:set_input_redirected(PLAYER_1, true)
		SCREENMAN:GetTopScreen():AddInputCallback(input)
		MESSAGEMAN:Broadcast("RXLanes", {open = true})
		reset()
		show()
		self:playcommand("Hold")
		self:SetUpdateFunction(function()
			if wait then
				wait = wait - 1
				if wait == 0 then
					wait = nil
					rolledAt = GetTimeSinceStart() + 0.5
					self:playcommand("BarOut")
					self:playcommand("Drop", {base = from.x and 0.12 or 0.27})
				end
				return
			end
			if closing then
				return
			end
			local every, now = ROLL[value()], GetTimeSinceStart()
			if every and now - rolledAt > every then
				rolledAt = now
				roll()
				self:playcommand("Keys")
			end
			local a = areaUnderMouse()
			if a ~= hovered then
				hovered = a
				self:playcommand("Hover")
			end
			if pressed then
				self:playcommand("Keys")
			end
		end)
	end,
	LeaveCommand = function()
		SCREENMAN:set_input_redirected(PLAYER_1, redirBefore)
		SCREENMAN:GetTopScreen():Cancel()
	end,
}

-- the ground and the bar, as in ECFNWindow.stage
local WIDTH = W.END - W.edge()
t[#t + 1] = Def.Quad {
	Name = "Ground",
	InitCommand = function(self)
		self:halign(0):valign(0):xy(W.edge(), W.TOP):zoomto(WIDTH, W.BOTTOM - W.TOP):diffuse(rxColor("bg", 0))
	end,
	BarOutCommand = function(self)
		self:decelerate(0.22):diffusealpha(0.95)
	end,
	BarBackCommand = function(self)
		self:stoptweening():linear(0.2):diffusealpha(0)
	end,
}
-- the end of the wheel's picked row, which the ground would cover
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(1):valign(0):xy(W.END, ROW_Y):zoomto(12, ROW_H):diffuse(W.white)
	end,
}
t[#t + 1] = Def.Quad {
	Name = "Bar",
	InitCommand = function(self)
		self:halign(1):valign(0):xy(W.END, ROW_Y):zoomto(from.x and WIDTH or 0, ROW_H):diffuse(W.white)
	end,
	BarOutCommand = function(self)
		if not from.x then
			self:decelerate(0.15):zoomto(WIDTH, ROW_H)
		end
		self:decelerate(0.18):y(W.TOP):zoomto(WIDTH, W.HEAD)
	end,
	BarBackCommand = function(self)
		self:stoptweening():accelerate(0.2):y(ROW_Y):zoomto(0, ROW_H)
	end,
}
t[#t + 1] = Def.Quad {
	Name = "Front",
	InitCommand = function(self)
		self:halign(0):valign(0):y(ROW_Y):diffuse(W.lime)
		self:x(from.x or W.END - 12):zoomto(from.w or 12, ROW_H):diffusealpha(from.x and 1 or 0)
	end,
	BarOutCommand = function(self)
		self:diffusealpha(1)
		if not from.x then
			self:decelerate(0.15):x(W.edge())
		end
		self:decelerate(0.18):xy(W.edge(), W.TOP):zoomto(12, W.HEAD)
	end,
	BarBackCommand = function(self)
		self:stoptweening():accelerate(0.2):xy(W.END - 12, ROW_Y):zoomto(12, ROW_H):linear(0.04):diffusealpha(0)
	end,
}
t[#t + 1] = LoadFont(BLACK) .. {
	Name = "Title",
	InitCommand = function(self)
		local z = rxZoom(BLACK, 62)
		self:halign(0):xy(W.LEFT - 4, ROW_Y + ROW_H / 2):zoom(z):maxwidth(620 / z):diffuse(W.alpha(W.ink, 0))
		self:settext(string.upper(from.label or THEME:GetString("GeneralInfo", "ProfileArrange")))
	end,
	BarOutCommand = function(self)
		if not from.x then
			self:diffusealpha(1):sleep(0.15)
		end
		self:decelerate(0.18):y(MIDDLE):diffusealpha(1)
	end,
	BarBackCommand = function(self)
		self:stoptweening():diffusealpha(0)
	end,
}

-- everything else fades out before the bar goes back
local parts = Def.ActorFrame {
	BarBackCommand = function(self)
		self:stoptweening():linear(0.08):diffusealpha(0)
	end,
	ShowCommand = function(self)
		self:playcommand("Lift")
	end,
	KeysCommand = function(self)
		self:playcommand("Lift")
	end,
	-- the key being dragged goes over the others. Not from the keys' own
	-- commands: the frame is going through them then.
	LiftCommand = function(self)
		for i = 1, 7 do
			self:GetChild("Key" .. i):draworder(places[i] > 0 and places[i] == pressed and 1 or 0)
		end
		self:SortByDrawOrder()
	end,
}
t[#t + 1] = parts

parts[#parts + 1] = W.info(function()
	return "← → option"
end)

-- the lane options, the picked one over a lime line
do
	local px, gap, y = 28, 32, W.CONTROLS
	local z = rxZoom(HEAVY, px)
	local row = {
		ShowCommand = function(self)
			local x = W.LEFT
			for i = 1, #choices do
				local word, area = self:GetChild("Word" .. i), areas[i]
				local w = word:GetWidth() * z
				word:x(x)
				area.x, area.w = x - gap / 2, w + gap
				if i == sel then
					local line = self:GetChild("Line")
					line:stoptweening()
					if line.placed then
						line:decelerate(0.16)
					end
					line.placed = true
					line:x(x):zoomto(w, 5)
				end
				x = x + w + gap
			end
			self:playcommand("Hover")
		end,
		Def.Quad {
			Name = "Line",
			InitCommand = function(self)
				self:halign(0):y(y + px / 2 + 9):zoomto(0, 5):diffuse(W.lime)
			end,
		},
	}
	for i, c in ipairs(choices) do
		areas[i] = {x = 0, y = y - 30, w = 0, h = 60, click = function() pick(i) end}
		row[#row + 1] = LoadFont(HEAVY) .. {
			Name = "Word" .. i,
			InitCommand = function(self)
				self:halign(0):y(y):zoom(z):settext(string.upper(c.name))
			end,
			HoverCommand = function(self)
				self:diffuse((i == sel or hovered == areas[i]) and W.white or W.gray)
			end,
		}
	end
	parts[#parts + 1] = W.drop(0, row)
end

-- the places: an empty one, its key's number, and where the next digit goes
for k = 1, 7 do
	local x, h = placeX(k), placeH(k)
	parts[#parts + 1] = W.drop(0.04 + k * 0.02, {
		rxBox(x, KEY_Y, KEY_W, h, W.alpha(W.white, 0.07)),
		rxLabel(HEAVY, x + KEY_W / 2, LABEL_Y, 15, 0.5, "KEY " .. k, W.gray),
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(x, KEY_Y + h + 6):zoomto(KEY_W, 5):diffuse(W.lime)
			end,
			ShowCommand = function(self)
				self:visible(isCustom() and #buffer == k - 1)
			end,
		},
	})
end

for i = 1, 7 do
	local function lifted()
		return places[i] > 0 and (places[i] == pressed or places[i] == picked)
	end
	parts[#parts + 1] = Def.ActorFrame {
		Name = "Key" .. i,
		-- they come down one after another and then go on to where they belong
		HoldCommand = function(self)
			self:finishtweening():y(KEY_Y - 60):diffusealpha(0)
		end,
		DropCommand = function(self, params)
			self:sleep(params.base + 0.05 + math.max(places[i], 1) * 0.03):decelerate(0.24):y(KEY_Y):diffusealpha(places[i] > 0 and 1 or 0)
		end,
		ShowCommand = function(self)
			self:playcommand("Keys")
		end,
		KeysCommand = function(self)
			local k = places[i]
			if k == 0 then
				self:stoptweening():linear(0.08):diffusealpha(0)
				self.at = nil
				return
			end
			-- hopping note by note there is nowhere to go
			local moved = self.at and self.at ~= k
			if not self.at then
				self:finishtweening():x(placeX(k))
			elseif moved or pressed or self.lifted ~= lifted() or self.state ~= sel then
				self:stoptweening():decelerate(moved and 0.3 or 0.1)
			end
			self.at, self.lifted, self.state = k, lifted(), sel
			local x = placeX(k)
			if k == pressed then
				x = math.max(W.LEFT, math.min(W.RIGHT - KEY_W, mouse() - KEY_W / 2))
			end
			self:x(x)
			if not wait then
				self:y(lifted() and KEY_Y - 12 or KEY_Y):diffusealpha(1)
			end
			local h = placeH(k)
			for _, name in ipairs({"Edge", "Face", "Number"}) do
				local a = self:GetChild(name)
				if moved then
					a:stoptweening():decelerate(0.3)
				end
				if name == "Number" then
					a:y(h - 76)
				else
					local edge = name == "Edge" and 12 or 0
					a:zoomto(KEY_W + edge, h + edge)
				end
			end
			self:GetChild("Edge"):visible(lifted())
			self:GetChild("Face"):diffuse(lanes[i] % 2 == 1 and W.white or BLUE)
			self:GetChild("Number"):settext((value() == "Random" and not numbers or isCustom() and keepColors) and "" or lanes[i])
		end,
		Def.Quad {
			Name = "Edge",
			InitCommand = function(self)
				self:halign(0):valign(0):xy(-6, -6):diffuse(W.lime)
			end,
		},
		Def.Quad {
			Name = "Face",
			InitCommand = function(self)
				self:halign(0):valign(0)
			end,
		},
		LoadFont(BLACK) .. {
			Name = "Number",
			InitCommand = function(self)
				self:x(KEY_W / 2):zoom(rxZoom(BLACK, 104)):diffuse(W.ink)
			end,
		},
	}
end

parts[#parts + 1] = W.drop(0.2, {
	W.text {x = W.LEFT, y = SAY_Y, px = 24, font = SEMI, w = W.RIGHT - W.LEFT, color = W.pale, get = say},
})

-- a button with the key that does the same on it
local function button(o)
	local area = {x = o.x, y = o.y, w = o.w, h = o.h, click = o.click, shown = o.shown}
	areas[#areas + 1] = area
	local px = o.px or 30
	local function ink()
		return o.main or o.lit and o.lit()
	end
	return Def.ActorFrame {
		ShowCommand = function(self)
			if o.shown then
				self:visible(o.shown())
			end
			self:playcommand("Hover")
		end,
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(o.x, o.y):zoomto(o.w, o.h)
			end,
			HoverCommand = function(self)
				local over = hovered == area
				if o.main then
					self:diffuse(over and W.white or W.lime)
				elseif ink() then
					self:diffuse(W.white)
				else
					self:diffuse(W.alpha(W.white, over and 0.28 or 0.12))
				end
			end,
		},
		LoadFont(HEAVY) .. {
			InitCommand = function(self)
				self:halign(0):xy(o.x + px * 0.8, o.y + o.h / 2):zoom(rxZoom(HEAVY, px))
			end,
			ShowCommand = function(self)
				self:settext(string.upper(type(o.label) == "function" and o.label() or o.label)):diffuse(ink() and W.ink or W.white)
			end,
		},
		LoadFont(HEAVY) .. {
			InitCommand = function(self)
				self:halign(1):xy(o.x + o.w - px * 0.8, o.y + o.h / 2):zoom(rxZoom(HEAVY, 16)):settext(o.key)
			end,
			ShowCommand = function(self)
				self:diffuse(ink() and W.alpha(W.ink, 0.6) or W.gray)
			end,
		},
	}
end

for v, s in pairs(switches) do
	parts[#parts + 1] = W.drop(0.24, {
		button {x = W.LEFT, y = SWITCH_Y, w = 330, h = 48, px = 20, label = s.label, key = s.key, lit = s.lit, click = s.click, shown = function()
			return value() == v
		end},
	})
end
parts[#parts + 1] = W.drop(0.28, {
	button {x = W.LEFT, y = BUTTON_Y, w = 552, h = BUTTON_H, label = "Play", key = "ENTER", main = true, click = function() accept(true) end},
	button {x = W.LEFT + 576, y = BUTTON_Y, w = 276, h = BUTTON_H, label = "Keep", key = "S", click = function() accept(false) end},
	button {x = W.LEFT + 876, y = BUTTON_Y, w = 276, h = BUTTON_H, label = "Cancel", key = "ESC", click = function() close() end},
})

return t
