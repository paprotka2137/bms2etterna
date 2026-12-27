-- Customize Gameplay panel (res extensa): the list of elements on screen,
-- grouped, with the picked element's values. Clicking a row picks it; the
-- keys and the dragging are in Scripts/02 CustomizeGameplay.lua.

local function trans(line, fallback)
	if THEME:HasString("CustomizeGameplay", line) then
		return THEME:GetString("CustomizeGameplay", line)
	end
	return fallback or line
end

local W = 200	-- panel width
local pad = 6
local rowH = 11
local headerH = 16
local textZoom = 0.36
local switchW = 30	-- the ON / OFF at the right end of a row
local maxRows = 56

local panelX = SCREEN_WIDTH - W - 10
local panelY = 24

local frame	-- the panel
local bg
local header
local headerText
local rows = {}	-- row actor frames
local rowInfo = {}	-- what each row shows
local lastAutoplay
local panelDrag	-- {dx, dy} while the header is dragged

local colors = {
	group = color("0.55,0.62,0.75,1"),
	element = color("0.92,0.92,0.92,1"),
	selected = color("1,0.86,0.35,1"),
	title = color("1,1,1,1"),
	mode = color("0.85,0.85,0.85,1"),
	hint = color("0.6,0.6,0.6,1"),
	note = color("1,0.5,0.4,1"),
	hidden = color("0.5,0.5,0.5,1"),	-- an element that is off
	on = color("0.55,0.9,0.5,1"),
	off = color("1,0.5,0.4,1"),
}

local function hintLines()
	return {
		trans("PanelHint1", "Click / Space: pick element, drag it to move"),
		trans("PanelHint2", "Arrows: change   Tab: faster   Shift: fine   Ctrl: size"),
		trans("PanelHint6", "Delete, or click ON / OFF: show or hide the element"),
		trans("PanelHint3", "PgUp/PgDn: position / size / ...   Wheel: size"),
		trans("PanelHint4", "Backspace: default (Shift: all)   Ctrl+Z: undo"),
		trans("PanelHint5", "Right click: drop pick   H: hide panel"),
	}
end

local function modeText(mode)
	return trans("Mode" .. mode.label, mode.label) .. ":  " .. MovableValueText(mode.key)
end

-- rebuild every row (full) or only the values of the picked element
local function layout(full)
	if frame == nil then
		return
	end
	if not full then
		for i, info in ipairs(rowInfo) do
			if info.kind == "mode" and rows[i] then
				rows[i]:GetChild("Text"):settext(modeText(info.mode))
			end
		end
		return
	end

	frame:xy(panelX, panelY)
	local hidden = Movable.panelHidden
	headerText:settext(trans("PanelTitle", "Customize Gameplay") .. (hidden and "   (H)" or ""))

	local lines = {}
	if not hidden then
		if getAutoplay() == 0 then
			lines[#lines + 1] = {kind = "note", text = trans("PanelAutoplay", "Turn on autoplay with Shift+F8")}
		end
		for _, g in ipairs(MovableShownGroups()) do
			lines[#lines + 1] = {kind = "group", text = trans(g.id, g.id)}
			for _, n in ipairs(g.names) do
				lines[#lines + 1] = {kind = "element", name = n, text = "  " .. trans("Element" .. n, n)}
			end
		end
		if Movable.selName then
			lines[#lines + 1] = {kind = "gap"}
			lines[#lines + 1] = {kind = "title", text = trans("Element" .. Movable.selName, Movable.selName)}
			for i, m in ipairs(MovableModes(Movable.selName)) do
				lines[#lines + 1] = {kind = "mode", index = i, mode = m}
			end
		end
		lines[#lines + 1] = {kind = "gap"}
		for _, h in ipairs(hintLines()) do
			lines[#lines + 1] = {kind = "hint", text = h}
		end
	end

	rowInfo = {}
	local y = headerH + 2
	for i = 1, maxRows do
		local row = rows[i]
		local info = lines[i]
		if info then
			rowInfo[i] = info
			local text = row:GetChild("Text")
			local hl = row:GetChild("Highlight")
			row:visible(true):y(y)
			local selected = (info.kind == "element" and info.name == Movable.selName)
				or (info.kind == "mode" and info.index == Movable.selMode)
			local clickable = info.kind == "element" or info.kind == "mode"
			hl:visible(clickable):diffusealpha(selected and 0.25 or 0)
			if info.kind == "mode" then
				text:settext(modeText(info.mode))
			else
				text:settext(info.text or "")
			end
			local c = colors[info.kind] or colors.element
			local switch = row:GetChild("Switch")
			local switchable = info.kind == "element" and MovableSwitches[info.name] ~= nil
			switch:visible(switchable)
			if switchable then
				local on = MovableIsOn(info.name)
				switch:settext(on and trans("SwitchOn", "ON") or trans("SwitchOff", "OFF"))
				switch:diffuse(on and colors.on or colors.off)
				if not on then
					c = colors.hidden
				end
			end
			if selected then
				c = colors.selected
			end
			text:diffuse(c)
			y = y + (info.kind == "gap" and rowH / 2 or rowH)
		else
			row:visible(false)
			rowInfo[i] = nil
		end
	end
	bg:visible(not hidden):zoomto(W, y + pad)
end

local function overPanel()
	if bg == nil or frame == nil then
		return false
	end
	return isOver(header) or (bg:GetVisible() and isOver(bg))
end

-- a click on the panel: true when it was on it
local function panelClick()
	if not overPanel() then
		return false
	end
	if isOver(header) then
		panelDrag = {INPUTFILTER:GetMouseX() - panelX, INPUTFILTER:GetMouseY() - panelY}
		return true
	end
	for i, info in pairs(rowInfo) do
		local hl = rows[i]:GetChild("Highlight")
		if hl:GetVisible() and isOver(hl) then
			if info.kind == "element" then
				MovableSelect(info.name)
				if INPUTFILTER:GetMouseX() - panelX > W - switchW then
					MovableToggle(info.name)
				end
			elseif info.kind == "mode" then
				MovableSelect(Movable.selName, info.index)
			end
			break
		end
	end
	return true
end

local function update(self)
	if panelDrag then
		if INPUTFILTER:IsBeingPressed("Mouse 0", "Mouse") then
			panelX = clamp(INPUTFILTER:GetMouseX() - panelDrag[1], 0, SCREEN_WIDTH - W)
			panelY = clamp(INPUTFILTER:GetMouseY() - panelDrag[2], 0, SCREEN_HEIGHT - headerH)
			frame:xy(panelX, panelY)
		else
			panelDrag = nil
		end
	end
	local ap = getAutoplay()
	if ap ~= lastAutoplay then
		lastAutoplay = ap
		layout(true)
	end
	-- hover look on the rows
	for i, info in pairs(rowInfo) do
		local hl = rows[i]:GetChild("Highlight")
		if hl:GetVisible() then
			local selected = (info.kind == "element" and info.name == Movable.selName)
				or (info.kind == "mode" and info.index == Movable.selMode)
			if selected then
				hl:diffusealpha(0.25)
			elseif isOver(hl) then
				hl:diffusealpha(0.12)
			else
				hl:diffusealpha(0)
			end
		end
	end
end

local t = Def.ActorFrame {
	Name = "CustomizePanel",
	InitCommand = function(self)
		frame = self
		self:xy(panelX, panelY)
	end,
	SwitchesCommand = function(self)
		MovableApplySwitches()
	end,
	OnCommand = function(self)
		self:queuecommand("Switches")
		if SCREENMAN:GetTopScreen():GetName() == "ScreenGameplaySyncMachine" then
			self:visible(false)
			return
		end
		Movable.panelClick = panelClick
		Movable.panelOver = overPanel
		SCREENMAN:GetTopScreen():AddInputCallback(MovableInput)
		self:SetUpdateFunction(update)
		-- the elements say they are there in their own Init/On commands
		self:sleep(0.1):queuecommand("Build")
	end,
	BuildCommand = function(self)
		MovableApplySwitches()
		layout(true)
	end,
	OffCommand = function(self)
		-- save CustomizeGameplay changes when leaving the screen
		playerConfig:save(pn_to_profile_slot(PLAYER_1))
	end,
	MovablePanelUpdateMessageCommand = function(self, params)
		layout(params and params.full)
	end,
	Def.Quad {
		Name = "BG",
		InitCommand = function(self)
			bg = self
			self:halign(0):valign(0):zoomto(W, 100):diffuse(color("0,0,0,0.78"))
		end
	},
	Def.Quad {
		Name = "Header",
		InitCommand = function(self)
			header = self
			self:halign(0):valign(0):zoomto(W, headerH):diffuse(color("0.2,0.26,0.38,0.95"))
		end
	},
	Def.BitmapText {
		Name = "HeaderText",
		Font = "Common Normal",
		InitCommand = function(self)
			headerText = self
			self:halign(0):valign(0.5):xy(pad, headerH / 2):zoom(0.42):diffuse(colors.title)
		end
	},
}

for i = 1, maxRows do
	t[#t + 1] = Def.ActorFrame {
		Name = "Row" .. i,
		InitCommand = function(self)
			rows[i] = self
			self:visible(false)
		end,
		Def.Quad {
			Name = "Highlight",
			InitCommand = function(self)
				self:halign(0):valign(0):x(2):zoomto(W - 4, rowH):diffuse(color("1,1,1,0"))
			end
		},
		Def.BitmapText {
			Name = "Text",
			Font = "Common Normal",
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(pad, rowH / 2):zoom(textZoom):maxwidth((W - 2 * pad) / textZoom)
			end
		},
		Def.BitmapText {
			Name = "Switch",
			Font = "Common Normal",
			InitCommand = function(self)
				self:halign(1):valign(0.5):xy(W - pad, rowH / 2):zoom(textZoom):visible(false)
			end
		},
	}
end

return t
