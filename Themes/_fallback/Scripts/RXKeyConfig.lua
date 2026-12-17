-- res extensa: the key config (ScreenMapControllers) in the Poster style for
-- every theme, like the main menu's options screens (04 RXOptions.lua). It
-- was Res Extensa's own (r11); moved here so ECFN, bms1.6 and the others get
-- it too (user asked 2026-12-15). The drawing helpers below stand in for Res
-- Extensa's rxColor / rxFont / rxZoom / rxLabel / rxHLine, on the RXO fonts
-- and colors (Fonts/rxo), so a theme's own palette doesn't change the screen.
local kcPalette = {line2 = "#333333", line = "#333333", muted = "#8a8a8a", dim = "#5a5a5a", white = "#ffffff", lime = "#d4ff3a", text = "#ededed", bg = "#0c0c0c"}
function rxkcColor(name, alpha)
	local c = color(kcPalette[name] or name)
	if alpha then
		c[4] = alpha
	end
	return c
end
rxkcFont = {heavy = "RXO Heavy", black = "RXO Black", normal = "RXO Normal", semibold = "RXO SemiBold"}
local kcEm = {["RXO Heavy"] = 48, ["RXO Black"] = 96, ["RXO Normal"] = 24, ["RXO SemiBold"] = 24}
function rxkcZoom(font, px)
	return px / (kcEm[font] or 24)
end
function rxkcLabel(font, x, y, px, align, text, c, maxw)
	local z = rxkcZoom(font, px)
	return LoadFont(font) .. {
		InitCommand = function(self)
			self:xy(x, y):halign(align or 0):valign(0.5):zoom(z):diffuse(c or rxkcColor("muted"))
			if maxw then
				self:maxwidth(maxw / z)
			end
			self:settext(text)
		end,
	}
end
function rxkcHLine(x, y, w, c)
	return Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(x, y):zoomto(w, 1):diffuse(c or rxkcColor("line"))
		end,
	}
end

-- Res Extensa: the key config screen (ScreenMapControllers), Poster style
-- (r11). The engine builds the rows: one per button with its name, its menu
-- use and six key slots (1P side primary / secondary / default, then the 2P
-- side). The [ScreenMapControllers] metrics call these to lay the rows out
-- in the 1920x1080 space, and every row gets a mode chip, slot cells and a
-- rule (Graphics/ScreenMapControllers row.lua). The header and footer are
-- BGAnimations/ScreenMapControllers overlay.lua.

rxKC = {
	ROW0 = 344, -- the first row's middle
	ROWH = 44,
	VISIBLE = 14, -- = LinesVisible: rows 0..VISIBLE are shown
	LEFT = 120,
	RIGHT = 1800,
	TAGW = 66,
	NAMEX = 214,
	MENUX = 452,
	SLOTW = 150,
	SLOTH = 34,
	-- slot middles: 1P primary, secondary, default, then 2P
	slotX = {775, 933, 1091, 1335, 1493, 1651},
	GROUP1 = 700,
	GROUP2 = 1260,
	GROUPW = 466,
	rows = {},
}

local INK = "#0a0a0a"

local function sc()
	return math.min(SCREEN_HEIGHT / 1080, SCREEN_WIDTH / 1920)
end

function rxKCX(x)
	return rxoX and rxoX(x) or (SCREEN_WIDTH - 1920 * sc()) / 2 + x * sc()
end

-- the 1920x1080 frame is centered vertically when the screen is narrower than 16:9
function rxKCY(y)
	return (SCREEN_HEIGHT - 1080 * sc()) / 2 + y * sc()
end

-- zoom of RX Heavy (the screen's "title" and "entry" fonts) at px pixels
function rxKCZoom(px)
	return rxkcZoom("RXO Heavy", px) * sc()
end

-- the buttons, grouped by key mode. Played columns:
--   7K   Key1-7, 1P side only
--   9K   NineKey1-9, 1P side only
--   10K  TenKey1-5, 1P side = left hand, 2P side = right hand
--   DP   DPScratch + DPKey1-7, 1P side = left half, 2P side = right half
-- (TenScratch has no column in any style, so it is left out)
local groups = {
	{tag = "MENU", oneSide = false, buttons = {
		{"Start", "START"}, {"Select", "SELECT"}, {"Back", "BACK"},
		{"RestartGameplay", "RESTART"}, {"EffectUp", "EFFECT UP"},
		{"EffectDown", "EFFECT DOWN"}, {"Operator", "OPERATOR"}, {"Coin", "COIN"},
	}},
	{tag = "7K", oneSide = true, keys = {"Key", 7}},
	{tag = "9K", oneSide = true, keys = {"NineKey", 9}},
	{tag = "10K", oneSide = false, keys = {"TenKey", 5}},
	{tag = "DP", oneSide = false, buttons = {{"DPScratch", "SCRATCH"}}, keys = {"DPKey", 7}},
}

-- ButtonsToMap: the kb7 buttons in mode order. Another game maps all of
-- its buttons the engine's way ("" = every button).
function rxKCButtons()
	rxKC.rows = {}
	local game = GAMESTATE:GetCurrentGame()
	if not game or game:GetName() ~= "kb7" then
		return ""
	end
	local names = {}
	for _, g in ipairs(groups) do
		local list = {}
		for _, b in ipairs(g.buttons or {}) do
			list[#list + 1] = {b[1], b[2]}
		end
		if g.keys then
			for i = 1, g.keys[2] do
				list[#list + 1] = {g.keys[1] .. i, "KEY " .. i}
			end
		end
		for i, b in ipairs(list) do
			names[#names + 1] = b[1]
			rxKC.rows[#rxKC.rows + 1] = {
				button = b[1], label = b[2], tag = g.tag,
				first = i == 1, oneSide = g.oneSide,
			}
		end
	end
	return table.concat(names, ",")
end

-- the scroller: row 0 of the list is the slot captions (the engine's
-- header row); the slot label row before it stays hidden. The cursor's row
-- sits second from the top with one row above it, like the stock screen.
function rxKCTransform(self, offset, itemIndex, numItems)
	local cur = itemIndex - offset
	local eff = itemIndex - math.max(cur, 1)
	-- the scroller probes the function at offsets 0 and 1 of items 0 and 1,
	-- where the clamp above gives the same place; aux (drawn nowhere) keeps
	-- the offset visible to it, or it would stop passing offsets at all
	self:aux(offset)
	self:y(rxKCY(rxKC.ROW0 + eff * rxKC.ROWH))
	local a = 1
	if eff < 0 then
		a = 1 + eff * 2
	elseif eff > rxKC.VISIBLE then
		a = 1 - (eff - rxKC.VISIBLE) * 2
	end
	self:diffusealpha(math.max(0, math.min(1, a)))
end

function rxKCScroller(self)
	self:xy(0, 0)
	self:setsecondsperitem(0.08)
	self:SetTransformFromFunction(rxKCTransform)
end

-- a button's row: its name from the table above, the row's chip and cells
function rxKCLine(self)
	local row = rxKC.rows[(self.ItemIndex or 0) - 1]
	local p = self:GetChild("Primary")
	if row then
		if p then p:settext(row.label) end
	elseif p then
		p:settext(string.upper(p:GetText() or ""))
	end
	self.rxRow = row
	if not self.rxDecor then
		self.rxDecor = true
		local d = self:AddChildFromPath(THEME:GetPathG("ScreenMapControllers", "row"))
		if d then
			d:draworder(-1)
			self:SortByDrawOrder()
		end
	end
	local d = self:GetChild("RXRow")
	if d then
		d:playcommand("Setup", {row = row})
	end
end

-- the button's name and its menu use (MenuUp etc., from the key it shares)
function rxKCName(self)
	local z = rxKCZoom(24)
	self:halign(0):valign(0.5):xy(rxKCX(rxKC.NAMEX), 0):zoom(z)
	self:maxwidth((rxKC.MENUX - rxKC.NAMEX - 16) * sc() / z)
	self:diffuse(color("#ffffff")):shadowlength(0)
end

local menuNames = {
	MenuUp = "MENU UP", MenuDown = "MENU DOWN",
	MenuLeft = "MENU LEFT", MenuRight = "MENU RIGHT",
}
function rxKCMenu(self)
	local z = rxKCZoom(15)
	local s = self:GetText() or ""
	self:settext(menuNames[s] or string.upper(s))
	self:halign(0):valign(0.5):xy(rxKCX(rxKC.MENUX), 0):zoom(z)
	self:maxwidth((rxKC.GROUP1 - rxKC.MENUX - 24) * sc() / z)
	self:diffuse(rxkcColor("muted")):shadowlength(0)
end

-- the key slots
function rxKCSlotInit(self, n)
	self.rxSlot = n
	self:x(rxKCX(rxKC.slotX[n]))
end

-- is this slot one the row's mode never reads (7K/9K have no 2P side)
local function unused(self)
	local line = self:GetParent()
	local row = line and line.rxRow
	return row and row.oneSide and (self.rxSlot or 1) >= 4
end

function rxKCSlotPaint(self)
	local slot = self.rxSlot or 1
	local isDefault = slot == 3 or slot == 6
	local c
	if self.rxWait or self.rxFocus then
		c = color(INK)
	elseif self.rxMark then
		c = rxkcColor("lime")
	elseif isDefault or unused(self) then
		c = rxkcColor("dim")
	else
		c = color("#ffffff")
	end
	self:stopeffect():diffuse(c)
	if self.rxWait then
		self:settext("PRESS A KEY")
	end
	local line = self:GetParent()
	local d = line and line:GetChild("RXRow")
	if d then
		d:playcommand("Cell", {
			slot = slot, focus = self.rxFocus, wait = self.rxWait, mark = self.rxMark,
		})
	end
end

function rxKCSlotOn(self)
	local z = rxKCZoom(20)
	self:halign(0.5):valign(0.5):y(0):zoom(z)
	self:maxwidth((rxKC.SLOTW - 16) * sc() / z):shadowlength(0)
	rxKCSlotPaint(self)
end

function rxKCSlotState(self, what, on)
	if what == "focus" then
		self.rxFocus = on
		if not on then
			self.rxWait = false
		end
	elseif what == "wait" then
		self.rxWait = on
	elseif what == "mark" then
		self.rxMark = on
	end
	rxKCSlotPaint(self)
end

-- the engine writes "Key J", "left shift", "-----------"; shown as J,
-- LEFT SHIFT and nothing. Running it again changes nothing.
function rxKCKeyText(s)
	if s == nil or s == "-----------" then
		return ""
	end
	s = s:gsub("^Key ", "")
	return string.upper(s)
end

-- the slot captions row (the cursor starts there)
function rxKCHeadInit(self, n)
	self.rxSlot = n
	self:x(rxKCX(rxKC.slotX[n]))
end

function rxKCHeadOn(self)
	local z = rxKCZoom(14)
	self:settext(string.upper(self:GetText() or ""))
	self:halign(0.5):valign(0.5):y(0):zoom(z):shadowlength(0):stopeffect()
	self:diffuse(rxkcColor("muted"))
end

function rxKCHeadFocus(self, on)
	self:stopeffect():diffuse(on and rxkcColor("lime") or rxkcColor("muted"))
end

-- the input devices list, small, by the title
function rxKCDevices(self)
	local z = rxKCZoom(16)
	self:halign(0):valign(0):zoom(z):diffuse(rxkcColor("muted")):shadowlength(0)
	self:maxwidth(520 * sc() / z)
end
