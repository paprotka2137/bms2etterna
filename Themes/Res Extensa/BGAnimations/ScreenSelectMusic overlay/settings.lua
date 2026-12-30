-- Song select: the game's settings without leaving the screen, like osu's
-- options panel. Ctrl+O (or the "settings" key on the options line) slides it
-- in from the left. The groups and rows are the main menu's Options ones
-- (Scripts/03 RXSettings.lua), so a setting is found in the same place in
-- both.
--
-- Keys: Up / Down pick a setting, Left / Right change it, Page Up / Page Down
-- (or Tab) go to the next group, Enter on a setting that needs the full
-- Options opens it there, Esc or Ctrl+O closes. Mouse: the wheel scrolls, a
-- click on a group goes there, a click on a setting changes it (left click
-- forward, right click back, or the < > arrows), a click beside the panel
-- closes it.
--
-- While it is open the game's input is redirected, so the wheel stays put;
-- closePanel lets go of it on every way out.
--
-- The language and the wheel's sections are applied when the panel closes:
-- song select is loaded again, once, and the song picked stays picked. The
-- display settings are kept aside while it is open and go in when it closes
-- (the game applies them at the top of the next frame and answers with
-- GraphicOptionsApplied); song select is loaded again only when the screen's
-- shape changed. In a multiplayer room the ones that can load the screen
-- again stay locked, as that could leave the room.

local W, H = 1920, 1080
local scale = ecfnScale()
local EDGE = -ecfnOX() / scale
local RIGHT_EDGE = W + ecfnOX() / scale

local PW = 900
local SIDE_X, SIDE_TOP, SIDE_STEP = 48, 196, 50
local LIST_X, LIST_R = 300, 860
local LIST_TOP, LIST_BOTTOM = 160, 900
local ROW_H, HEAD_H, HEAD_GAP = 52, 70, 18
local ARROW_L, ARROW_R = LIST_R - 270, LIST_R - 6
local VALUE_X, VALUE_W = (ARROW_L + ARROW_R) / 2, 220

local panel, list
local open = false
local previewUp = false
local changedPrefs = false
local reloadPending = false
-- the panel asked the game to apply display settings: {reload = ...}
local waitingGraphics = nil
local lastStep = 0
local scroll = 0

---------------------------------------------------------------------------
-- what is in it: a header for every group and its rows below it
---------------------------------------------------------------------------

local items = {}
local rowItems = {}
local groups = {}
local totalH = 0
do
	local y = LIST_TOP
	for gi, g in ipairs(RXSettings.groups) do
		local first = nil
		local any = false
		for _, key in ipairs(RXSettings.keys(g.id)) do
			local row = RXSettings.row(key)
			if row then
				if not any then
					if gi > 1 then
						y = y + HEAD_GAP
					end
					items[#items + 1] = {kind = "head", group = gi, y = y, h = HEAD_H}
					y = y + HEAD_H
					any = true
				end
				items[#items + 1] = {kind = "row", group = gi, y = y, h = ROW_H, row = row}
				rowItems[#rowItems + 1] = #items
				first = first or #rowItems
				y = y + ROW_H
			end
		end
		groups[gi] = {id = g.id, title = RXSettings.title(g.id), first = first}
	end
	totalH = y - LIST_TOP
end
local focus = 1

local function focusedItem()
	return items[rowItems[focus]]
end

local function maxScroll()
	return math.max(0, totalH + 40 - (LIST_BOTTOM - LIST_TOP))
end

local function clampScroll(s)
	return math.max(0, math.min(maxScroll(), s))
end

-- brings the focused row into view (with its group's title when it is the
-- group's first row)
local function scrollToFocus()
	local it = focusedItem()
	if not it then
		return
	end
	local top = it.y - LIST_TOP
	if groups[it.group].first == focus then
		top = top - HEAD_H
	end
	local bottom = it.y + it.h - LIST_TOP
	local room = LIST_BOTTOM - LIST_TOP
	if top < scroll + 10 then
		scroll = clampScroll(top - 10)
	elseif bottom > scroll + room - 10 then
		scroll = clampScroll(bottom - room + 10)
	end
end

local function place(animate)
	if not list then
		return
	end
	list:stoptweening()
	if animate then
		list:decelerate(0.12)
	end
	list:y(-scroll)
	panel:playcommand("Refresh")
end

---------------------------------------------------------------------------
-- changing a setting
---------------------------------------------------------------------------

local function plainSelect()
	local top = SCREENMAN:GetTopScreen()
	return top ~= nil and top:GetName() == "ScreenSelectMusic"
end

-- a setting that can load song select again, in a multiplayer room
local function locked(row)
	return (row.mpLocked or row.needsReload) and not plainSelect()
end

local function canChange(row)
	return row.canChange and not locked(row)
end

local function changeRow(it, delta)
	local row = it.row
	if not canChange(row) then
		return
	end
	-- a number one up or down (the speed mod steps)
	if row.step then
		row.step(delta)
		changedPrefs = true
		MESSAGEMAN:Broadcast("RXSettingChanged", {key = row.key})
		panel:playcommand("Refresh")
		return
	end
	local n = #row.Choices
	if n == 0 then
		return
	end
	local cur = row.get() or 1
	local new
	-- short lists go round, long ones (offsets, volumes) stop at the ends
	if n <= 6 then
		new = (cur - 1 + delta) % n + 1
	else
		new = math.max(1, math.min(n, cur + delta))
	end
	if new == cur then
		return
	end
	row.set(new)
	changedPrefs = true
	if row.needsReload then
		reloadPending = true
	end
	MESSAGEMAN:Broadcast("RXSettingChanged", {key = row.key})
	panel:playcommand("Refresh")
end

---------------------------------------------------------------------------
-- opening and closing
---------------------------------------------------------------------------

local function inSelect()
	local top = SCREENMAN:GetTopScreen()
	local name = top and top:GetName()
	return name == "ScreenSelectMusic" or name == "ScreenNetSelectMusic", top
end

local function canOpen()
	local ok, top = inSelect()
	if not ok then
		return false
	end
	-- a song is picked already
	if top.GetSelectionState and top:GetSelectionState() == 2 then
		return false
	end
	-- something else has the keys (the search box, the play options)
	return not SCREENMAN:get_input_redirected(PLAYER_1) and not previewUp
end

local function openPanel()
	if open or not panel or not canOpen() then
		return
	end
	open = true
	changedPrefs = false
	reloadPending = false
	local wheel = SCREENMAN:GetTopScreen():GetMusicWheel()
	if wheel then
		wheel:Move(0)
	end
	SCREENMAN:set_input_redirected(PLAYER_1, true)
	scrollToFocus()
	place(false)
	panel:visible(true):playcommand("PanelIn")
	MESSAGEMAN:Broadcast("RXSettings", {open = true})
end

-- reload: load song select again when the language or the sections changed
-- (not when the screen is going away anyway: then only the language goes in,
-- so the next screen has it)
local function closePanel(reload)
	if not open then
		return
	end
	open = false
	SCREENMAN:set_input_redirected(PLAYER_1, false)
	if changedPrefs then
		PREFSMAN:SavePreferences()
	end
	panel:playcommand("PanelOut")
	MESSAGEMAN:Broadcast("RXSettings", {open = false})
	local doReload = reloadPending
	reloadPending = false
	if reload == true and RXSettings.displayPending and RXSettings.displayPending() then
		-- the display settings first; song select is loaded again (when it
		-- has to be) once the game says they are in
		RXSettings.applyLanguage()
		waitingGraphics = {reload = doReload and plainSelect()}
		RXSettings.commitDisplay()
		return
	end
	-- the screen is going away (or nothing to apply): kept display settings
	-- are dropped
	if RXSettings.dropDisplay then
		RXSettings.dropDisplay()
	end
	if doReload then
		RXSettings.applyReload(reload == true and plainSelect())
	end
end

local function closeAndApply()
	closePanel(true)
end

-- the full Options, at this row's group; back from there comes here again
local function openOptions(it)
	local _, top = inSelect()
	-- leaving the screen in multiplayer would leave the room
	if not top or top:GetName() ~= "ScreenSelectMusic" then
		return
	end
	closePanel()
	rxOptionsReturnTo = "ScreenSelectMusic"
	SCREENMAN:SetNewScreen(RXSettings.screen(groups[it.group].id))
end

local function enterRow(it)
	if locked(it.row) then
		return
	end
	if it.row.menuOnly or not it.row.canChange then
		openOptions(it)
	else
		changeRow(it, 1)
	end
end

local function goGroup(delta)
	local it = focusedItem()
	local gi = it and it.group or 1
	for _ = 1, #groups do
		gi = (gi - 1 + delta) % #groups + 1
		if groups[gi].first then
			break
		end
	end
	if groups[gi].first then
		focus = groups[gi].first
		scrollToFocus()
		place(true)
	end
end

local function moveFocus(delta)
	focus = math.max(1, math.min(#rowItems, focus + delta))
	scrollToFocus()
	place(true)
end

---------------------------------------------------------------------------
-- input
---------------------------------------------------------------------------

local function mouse()
	return (INPUTFILTER:GetMouseX() - ecfnOX()) / scale, (INPUTFILTER:GetMouseY() - ecfnOY()) / scale
end

local function itemAt(y)
	local ly = y + scroll
	for i, it in ipairs(items) do
		if ly >= it.y and ly < it.y + it.h then
			return i, it
		end
	end
end

local function click(button)
	local mx, my = mouse()
	if mx > PW then
		closeAndApply()
		return
	end
	-- a group on the left
	if mx < LIST_X - 30 then
		local gi = math.floor((my - SIDE_TOP + SIDE_STEP / 2) / SIDE_STEP) + 1
		if groups[gi] and groups[gi].first and my >= SIDE_TOP - SIDE_STEP / 2 then
			focus = groups[gi].first
			scrollToFocus()
			place(true)
		end
		return
	end
	if my < LIST_TOP or my >= LIST_BOTTOM then
		return
	end
	local index, it = itemAt(my)
	if not it or it.kind ~= "row" then
		return
	end
	for ri, ii in ipairs(rowItems) do
		if ii == index then
			focus = ri
		end
	end
	if it.row.menuOnly or not canChange(it.row) then
		place(false)
		if button == "left" and not locked(it.row) then
			openOptions(it)
		end
		return
	end
	local delta = 1
	if button == "right" or (mx >= ARROW_L - 20 and mx < ARROW_L + 30) then
		delta = -1
	end
	place(false)
	changeRow(it, delta)
end

local arrows = {
	["DeviceButton_left"] = "MenuLeft",
	["DeviceButton_right"] = "MenuRight",
	["DeviceButton_up"] = "MenuUp",
	["DeviceButton_down"] = "MenuDown",
}

-- true: nothing else gets this key
-- practice mode as it was when Ctrl went down: games built before
-- 2026-12-28 also turn practice mode on or off with Ctrl+O, before this
-- callback hears the key, so it is put back here
local practiceBefore = nil

local function input(event)
	local button = event.DeviceInput.button
	local first = event.type == "InputEventType_FirstPress"
	local release = event.type == "InputEventType_Release"

	if (button == "DeviceButton_left ctrl" or button == "DeviceButton_right ctrl") and first then
		practiceBefore = GAMESTATE:IsPracticeMode()
	end
	if button == "DeviceButton_o" and INPUTFILTER:IsControlPressed() then
		if first then
			if open then
				closeAndApply()
			else
				openPanel()
			end
			if practiceBefore ~= nil and GAMESTATE:IsPracticeMode() ~= practiceBefore then
				GAMESTATE:SetPracticeMode(practiceBefore)
				SCREENMAN:SystemMessage("Practice mode is in the player options now (Ctrl+O is settings)")
			end
		end
		return open
	end
	if not open then
		return false
	end

	if button == "DeviceButton_left mouse button" or button == "DeviceButton_right mouse button" then
		if first then
			click(button == "DeviceButton_left mouse button" and "left" or "right")
		end
		return true
	end
	if button == "DeviceButton_mousewheel up" or button == "DeviceButton_mousewheel down" then
		if first then
			scroll = clampScroll(scroll + (button == "DeviceButton_mousewheel up" and -2 or 2) * ROW_H)
			place(true)
		end
		return true
	end
	if release then
		return true
	end

	local move = arrows[button] or event.GameButton
	if move == "MenuUp" or move == "MenuDown" or move == "MenuLeft" or move == "MenuRight" then
		local now = GetTimeSinceStart()
		if not first and now - lastStep < 0.05 then
			return true
		end
		lastStep = now
		if move == "MenuUp" then
			moveFocus(-1)
		elseif move == "MenuDown" then
			moveFocus(1)
		else
			local it = focusedItem()
			if it then
				changeRow(it, move == "MenuLeft" and -1 or 1)
			end
		end
		return true
	end
	if not first then
		return true
	end
	if button == "DeviceButton_pgup" then
		goGroup(-1)
	elseif button == "DeviceButton_pgdn" then
		goGroup(1)
	elseif button == "DeviceButton_tab" then
		goGroup(INPUTFILTER:IsShiftPressed() and -1 or 1)
	elseif button == "DeviceButton_home" then
		focus = 1
		scrollToFocus()
		place(true)
	elseif button == "DeviceButton_end" then
		focus = #rowItems
		scrollToFocus()
		place(true)
	elseif event.GameButton == "Start" or button == "DeviceButton_enter" or button == "DeviceButton_KP enter" then
		local it = focusedItem()
		if it then
			enterRow(it)
		end
	elseif event.GameButton == "Back" or button == "DeviceButton_escape" then
		closeAndApply()
	end
	return true
end

---------------------------------------------------------------------------
-- actors
---------------------------------------------------------------------------

local function text(font, x, y, px, align, maxw, c, extra)
	local z = rxZoom(font, px)
	local static = extra and extra.Text
	local def = {
		InitCommand = function(self)
			self:xy(x, y):halign(align):valign(0.5):zoom(z):diffuse(c or rxColor("text"))
			if maxw then
				self:maxwidth(maxw / z)
			end
			if static then
				self:settext(static)
			end
		end,
	}
	for k, v in pairs(extra or {}) do
		if k ~= "Text" then
			def[k] = v
		end
	end
	return LoadFont(font) .. def
end

local t = Def.ActorFrame {
	Name = "SettingsPanel",
	InitCommand = function(self)
		panel = self
		self:xy(ecfnOX(), ecfnOY()):zoom(scale):visible(false)
	end,
	BeginCommand = function(self)
		SCREENMAN:GetTopScreen():AddInputCallback(input)
	end,
	OnCommand = function(self)
		-- back from the full Options: from here on it goes to the title again
		rxOptionsReturnTo = nil
	end,
	PanelOutCommand = function(self)
		self:stoptweening():sleep(0.25):queuecommand("PanelGone")
	end,
	PanelGoneCommand = function(self)
		self:visible(open)
	end,
	-- the "settings" key of the options line (mono.lua) was clicked
	RXSettingsToggleMessageCommand = function()
		if open then
			closeAndApply()
		else
			openPanel()
		end
	end,
	-- the game applied the display settings the panel kept (or went back to
	-- the previous mode when the display could not take them)
	GraphicOptionsAppliedMessageCommand = function(self, params)
		if not waitingGraphics then
			return
		end
		local w = waitingGraphics
		waitingGraphics = nil
		PREFSMAN:SavePreferences()
		if params and params.ok == false then
			SCREENMAN:SystemMessage("That display mode didn't work: back to the previous one.")
		end
		if plainSelect() and (w.reload or (params and params.aspectChanged)) then
			SCREENMAN:SetNewScreen("ScreenSelectMusic")
		else
			panel:playcommand("Refresh")
		end
	end,
	-- a setting changed the same way as Left / Right do it, by its key
	-- ({key = "Sections", delta = 1}); for scripts and the test harness
	RXSettingsStepMessageCommand = function(self, params)
		if not open or not params then
			return
		end
		for ri, ii in ipairs(rowItems) do
			if items[ii].row.key == params.key then
				focus = ri
				scrollToFocus()
				place(false)
				changeRow(items[ii], params.delta or 1)
				return
			end
		end
	end,
	ChartPreviewOnMessageCommand = function()
		previewUp = true
		closePanel()
	end,
	ChartPreviewOffMessageCommand = function()
		previewUp = false
	end,
	OffCommand = closePanel,
	CancelCommand = closePanel,
	EndCommand = closePanel,
}

-- takes every click while the panel is up, so the buttons under it (the
-- wheel, the chart's panels) don't get them too: the top button by z is the
-- only one that hears a click (Scripts/97 UIElements.lua)
t[#t + 1] = UIElements.QuadButton(1000, 0) .. {
	InitCommand = function(self)
		self:z(1000):halign(0):valign(0):xy(EDGE, 0):zoomto(RIGHT_EDGE - EDGE, H):diffusealpha(0)
	end,
}

-- the rest of the screen, darker
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(EDGE, 0):zoomto(RIGHT_EDGE - EDGE, H):diffuse(color("0,0,0,0"))
	end,
	PanelInCommand = function(self)
		self:stoptweening():decelerate(0.22):diffusealpha(0.55)
	end,
	PanelOutCommand = function(self)
		self:stoptweening():linear(0.2):diffusealpha(0)
	end,
}

local p = Def.ActorFrame {
	InitCommand = function(self)
		self:x(EDGE - PW)
	end,
	PanelInCommand = function(self)
		self:stoptweening():decelerate(0.22):x(0)
	end,
	PanelOutCommand = function(self)
		self:stoptweening():accelerate(0.2):x(EDGE - PW)
	end,
}
t[#t + 1] = p

p[#p + 1] = rxBox(EDGE, 0, PW - EDGE, H, rxColor("bg", 0.98))
p[#p + 1] = rxBox(PW - 2, 0, 2, H, rxColor("white", 0.9))

-- the rows; the top and bottom boxes drawn after them hide what is scrolled
-- out of the list
list = nil
local l = Def.ActorFrame {
	InitCommand = function(self)
		list = self
	end,
}
p[#p + 1] = l

for i, it in ipairs(items) do
	if it.kind == "head" then
		local g = groups[it.group]
		l[#l + 1] = Def.ActorFrame {
			InitCommand = function(self)
				self:y(it.y)
			end,
			text(rxFont.black, LIST_X - 4, HEAD_H / 2 + 4, 40, 0, LIST_R - LIST_X, rxColor("white"), {
				Text = string.upper(g.title),
			}),
			rxBox(LIST_X, HEAD_H - 6, LIST_R - LIST_X, 2, rxColor("white", 0.9)),
		}
	else
		local row = it.row
		local ri
		for k, ii in ipairs(rowItems) do
			if ii == i then
				ri = k
			end
		end
		local function focused()
			return open and focus == ri
		end
		l[#l + 1] = Def.ActorFrame {
			InitCommand = function(self)
				self:y(it.y)
			end,
			Def.Quad {
				InitCommand = function(self)
					self:halign(0):valign(0):xy(LIST_X - 16, 2):zoomto(LIST_R - LIST_X + 24, ROW_H - 4)
						:diffuse(rxColor("hover", 0))
				end,
				RefreshCommand = function(self)
					self:diffusealpha(focused() and 1 or 0)
				end,
			},
			Def.Quad {
				InitCommand = function(self)
					self:halign(0):valign(0):xy(LIST_X - 16, 2):zoomto(4, ROW_H - 4):diffuse(rxColor("lime"))
				end,
				RefreshCommand = function(self)
					self:visible(focused())
				end,
			},
			text(rxFont.semibold, LIST_X, ROW_H / 2, 21, 0, ARROW_L - LIST_X - 30, nil, {
				Text = RXSettings.rowTitle(row),
				RefreshCommand = function(self)
					self:diffuse(focused() and rxColor("white") or rxColor("text"))
				end,
			}),
			text(rxFont.heavy, VALUE_X, ROW_H / 2, 20, 0.5, VALUE_W, nil, {
				RefreshCommand = function(self)
					local ok, s = pcall(row.text)
					self:settext(ok and s or "")
					if canChange(row) then
						self:diffuse(focused() and rxColor("lime") or rxColor("white"))
					else
						self:diffuse(rxColor("dim"))
					end
				end,
			}),
			text(rxFont.heavy, ARROW_L, ROW_H / 2, 20, 0.5, nil, rxColor("muted"), {
				Text = "<",
				RefreshCommand = function(self)
					self:visible(canChange(row) and focused())
				end,
			}),
			text(rxFont.heavy, ARROW_R, ROW_H / 2, 20, 0.5, nil, rxColor("muted"), {
				Text = ">",
				RefreshCommand = function(self)
					self:visible(canChange(row) and focused())
				end,
			}),
			-- needs the full Options: a small tag in place of the arrows
			text(rxFont.heavy, ARROW_R, ROW_H / 2, 13, 1, nil, rxColor("muted"), {
				RefreshCommand = function(self)
					self:settext(locked(row) and "NOT IN ROOMS" or "OPTIONS")
					self:visible(not canChange(row) and focused())
				end,
			}),
		}
	end
end

-- top: the title
p[#p + 1] = rxBox(EDGE, 0, PW - 2 - EDGE, LIST_TOP, rxColor("bg"))
p[#p + 1] = text(rxFont.black, SIDE_X - 4, 84, 72, 0, nil, rxColor("white"), {Text = "SETTINGS"})
p[#p + 1] = text(rxFont.heavy, LIST_R, 84, 15, 1, nil, rxColor("muted"), {Text = "CTRL+O / ESC TO CLOSE"})

-- bottom: what the picked setting does, and the keys
p[#p + 1] = rxBox(EDGE, LIST_BOTTOM, PW - 2 - EDGE, H - LIST_BOTTOM, rxColor("bg"))
p[#p + 1] = rxBox(LIST_X - 16, LIST_BOTTOM + 8, LIST_R - LIST_X + 24, 1, rxColor("line2"))
p[#p + 1] = LoadFont(rxFont.normal) .. {
	InitCommand = function(self)
		local z = rxZoom(rxFont.normal, 18)
		self:xy(LIST_X, LIST_BOTTOM + 26):halign(0):valign(0):zoom(z):diffuse(rxColor("muted"))
			:wrapwidthpixels((LIST_R - LIST_X) / z):maxheight(100 / z)
	end,
	RefreshCommand = function(self)
		local it = focusedItem()
		if not it then
			self:settext("")
			return
		end
		local s = RXSettings.rowExplanation(it.row)
		if locked(it.row) then
			s = "Can't be changed in a multiplayer room: song select would have to load again." .. (s ~= "" and "  " .. s or "")
		elseif it.row.needsReload then
			s = "Applied when this panel closes: song select loads again, the song stays picked." .. (s ~= "" and "  " .. s or "")
		elseif it.row.display then
			s = "Applied when this panel closes" .. (it.row.mpLocked and " (song select loads again if the screen's shape changes)." or ".")
				.. (s ~= "" and "  " .. s or "")
		elseif it.row.menuOnly then
			local _, top = inSelect()
			local where = top and top:GetName() == "ScreenSelectMusic" and " Enter opens it there." or ""
			s = "Changed in Options: the game rebuilds its screens to apply it." .. where .. (s ~= "" and "  " .. s or "")
		end
		self:settext(s)
	end,
}
p[#p + 1] = text(rxFont.heavy, LIST_X, H - 34, 14, 0, LIST_R - LIST_X, rxColor("dim"), {
	Text = "UP / DOWN  PICK     LEFT / RIGHT  CHANGE     PG UP / PG DN  GROUP     ENTER  FULL OPTIONS",
})

-- left: the groups; the one the picked setting is in is lit
for gi, g in ipairs(groups) do
	p[#p + 1] = Def.ActorFrame {
		InitCommand = function(self)
			self:y(SIDE_TOP + (gi - 1) * SIDE_STEP)
		end,
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):xy(SIDE_X - 16, 0):zoomto(4, 30):diffuse(rxColor("lime"))
			end,
			RefreshCommand = function(self)
				local it = focusedItem()
				self:visible(it ~= nil and it.group == gi)
			end,
		},
		text(rxFont.heavy, SIDE_X, 0, 22, 0, LIST_X - SIDE_X - 50, nil, {
			Text = string.upper(g.title),
			RefreshCommand = function(self)
				local it = focusedItem()
				if not g.first then
					self:diffuse(rxColor("noplay"))
				elseif it and it.group == gi then
					self:diffuse(rxColor("lime"))
				else
					self:diffuse(rxColor("muted"))
				end
			end,
		}),
	}
end

return t
