-- bms1.6 multiplayer lobby: a "find rooms" browser like the server lists of
-- early 2000s PC shooters. The engine's room wheel stays (moved off screen in
-- metrics [ScreenNetRoom]) and keeps doing the work: the selected row is the
-- wheel's selection, Enter joins it (or creates a room on the first item).
-- Left: the Rooms window with filter tabs and a sortable-looking list. Right:
-- the selected room, who is online and how a round works.
-- Everything is placed in 1920x1080 space and scaled.
local s = ecfnScale()
local ox = (SCREEN_WIDTH - 1920 * s) / 2

local WX, WY, WW, WH = 24, 92, 1322, 840
local FX, FW = WX + 12, WW - 24
local TABY = WY + 40
local HY = WY + 84 -- column headers
local PITCH = 28
local RY0 = HY + 30
local ROWS = 23
local LISTH = 30 + ROWS * PITCH + 6
local BTNY = WY + WH - 56
local BTNH = 38
local CX, CW = 1374, 522

local cols = {
	{key = "lock", x = 0, w = 40, label = ""},
	{key = "name", x = 40, w = 460, label = "Room"},
	{key = "players", x = 500, w = 130, label = "Players"},
	{key = "state", x = 630, w = 150, label = "Status"},
	{key = "desc", x = 780, w = FW - 780, label = "Description"},
}

local filters = {
	{label = "All rooms", fn = function(r) return true end},
	{label = "Open", fn = function(r) return r.state ~= 2 and not r.passworded end},
	{label = "In game", fn = function(r) return r.state == 2 end},
	{label = "Password", fn = function(r) return r.passworded end},
}
local filterIndex = 1

-- the list as drawn: rows = {room table + idx (the wheel index)}
local rooms, rows = {}, {}
local selIdx = 0
local first = 0 -- scroll offset into rows
local hover = nil
local lastClick = {t = -1, i = -1}
local F

local function wheel()
	local top = SCREENMAN:GetTopScreen()
	if top and top.GetRoomWheel then
		return top:GetRoomWheel(), top
	end
end

local function selected()
	for _, r in ipairs(rows) do
		if r.idx == selIdx then
			return r
		end
	end
	if selIdx > 0 and rooms[selIdx] then
		return rooms[selIdx]
	end
	return nil
end

local function rebuild()
	local w = wheel()
	rooms = w and (w:GetRooms() or {}) or {}
	selIdx = w and w:GetCurrentIndex() or 0
	rows = {}
	for i, r in ipairs(rooms) do
		r.idx = i -- item 0 of the wheel is "Create Room", the rooms follow
		if filters[filterIndex].fn(r) then
			rows[#rows + 1] = r
		end
	end
	-- keep the selection on screen
	for n, r in ipairs(rows) do
		if r.idx == selIdx then
			if n - 1 < first then
				first = n - 1
			elseif n > first + ROWS then
				first = n - ROWS
			end
		end
	end
	first = math.max(0, math.min(first, #rows - ROWS))
end

local function moveTo(idx)
	local w = wheel()
	if not w then
		return
	end
	local d = idx - w:GetCurrentIndex()
	if d ~= 0 then
		w:Move(d)
		w:Move(0)
	end
end

local function join(r)
	local _, top = wheel()
	if top and r and r.name then
		top:SelectRoom(r.name)
	end
end

local function create()
	local w = wheel()
	if w then
		w:MakeNewRoom()
	end
end

local function refresh()
	if F then
		rebuild()
		F:playcommand("Refresh")
	end
end

local function T(font, x, y, px, align, maxw, get, c)
	return rxText(font, x, y, px, align, maxw, get, c)
end

local t = Def.ActorFrame {
	Name = "BMS16Rooms",
	InitCommand = function(self)
		F = self
		self:xy(ox, ecfnOY()):zoom(s)
		self:SetUpdateFunction(function(af)
			local w = wheel()
			if not w then
				return
			end
			-- mouse hover over the rows
			local mx = (INPUTFILTER:GetMouseX() - ox) / s
			local my = (INPUTFILTER:GetMouseY() - ecfnOY()) / s
			local h = nil
			if mx >= FX and mx <= FX + FW and my >= RY0 and my < RY0 + ROWS * PITCH then
				h = math.floor((my - RY0) / PITCH) + 1
			end
			local list = w:GetRooms() or {}
			local key = tostring(w:GetCurrentIndex()) .. "|" .. tostring(h) .. "|" .. #list
			for _, r in ipairs(list) do
				key = key .. "|" .. r.name .. (r.state or 0) .. #(r.players or {}) .. tostring(r.passworded)
			end
			key = key .. "|" .. #(NSMAN:GetLobbyUserList() or {})
			if key ~= af.lastKey then
				af.lastKey = key
				hover = h
				refresh()
			end
		end)
		self:SetUpdateFunctionInterval(0.05)
	end,
	BeginCommand = function(self)
		refresh()
	end,
	RoomListUpdatedMessageCommand = function(self)
		self.lastKey = nil
	end,
	UsersUpdateMessageCommand = function(self)
		self.lastKey = nil
	end,

	-- caption bar across the top
	Def.ActorFrame {
		InitCommand = function(self)
			self:xy(-ox / s, -ecfnOY() / s):zoom(1 / s)
		end,
		vgCaptionBar(72 * s, "multiplayer"),
	},

	-- the Rooms window
	vgWindow(WX, WY, WW, WH, "Find rooms"),
}

-- filter tabs
for i, f in ipairs(filters) do
	local x = FX + (i - 1) * 166
	t[#t + 1] = Def.ActorFrame {
		Def.ActorFrame {
			RefreshCommand = function(self)
				self:visible(filterIndex ~= i)
			end,
			vgButtonFace(x, TABY, 160, 34, false),
		},
		Def.ActorFrame {
			RefreshCommand = function(self)
				self:visible(filterIndex == i)
			end,
			vgButtonFace(x, TABY, 160, 34, true),
		},
		T(rxFont.semibold, x + 80, TABY + 17, 16, 0.5, 150, function()
			local n = 0
			for _, r in ipairs(rooms) do
				if f.fn(r) then
					n = n + 1
				end
			end
			return string.format("%s (%d)", f.label, n)
		end, function()
			return filterIndex == i and rxColor("white") or rxColor("text")
		end),
		rxClick(x, TABY, 160, 34, function()
			filterIndex = i
			first = 0
			refresh()
		end),
	}
end
t[#t + 1] = T(rxFont.normal, FX + FW, TABY + 17, 15, 1, 500, function()
	local players = 0
	for _, r in ipairs(rooms) do
		players = players + #(r.players or {})
	end
	return string.format("%d rooms, %d players in rooms", #rooms, players)
end, rxColor("muted"))

-- the list field with its column headers
t[#t + 1] = vgField(FX, HY - 2, FW, LISTH, "panel")
for _, c in ipairs(cols) do
	t[#t + 1] = vgButtonFace(FX + 2 + c.x, HY, c.w - (c.key == "desc" and 4 or 0), 28, false)
	t[#t + 1] = rxLabel(rxFont.semibold, FX + 12 + c.x, HY + 14, 15, 0, c.label, rxColor("text"))
end
-- a padlock drawn in the lock column's header
t[#t + 1] = Def.ActorFrame {
	InitCommand = function(self)
		self:xy(FX + 2 + 20, HY + 14)
	end,
	rxBox(-6, -1, 12, 9, rxColor("muted")),
	rxBox(-4, -7, 1, 7, rxColor("muted")),
	rxBox(3, -7, 1, 7, rxColor("muted")),
	rxBox(-4, -8, 8, 1, rxColor("muted")),
}

local function stateText(r)
	if r.state == 2 then
		return "In game", rxColor("failed")
	end
	return "Waiting", rxColor("easy")
end

for i = 1, ROWS do
	local y = RY0 + (i - 1) * PITCH
	local function row()
		return rows[first + i]
	end
	t[#t + 1] = Def.ActorFrame {
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(FX + 3, y):zoomto(FW - 6, PITCH - 2)
			end,
			RefreshCommand = function(self)
				local r = row()
				if r and r.idx == selIdx then
					self:visible(true):diffuse(rxColor("select"))
				elseif r and hover == i then
					self:visible(true):diffuse(rxColor("hover"))
				else
					self:visible(i % 2 == 0):diffuse(rxColor("bg", 0.35))
				end
			end,
		},
		-- padlock for passworded rooms
		Def.ActorFrame {
			InitCommand = function(self)
				self:xy(FX + 2 + 20, y + PITCH / 2 + 1)
			end,
			RefreshCommand = function(self)
				local r = row()
				self:visible(r ~= nil and r.passworded == true)
			end,
			rxBox(-6, -1, 12, 9, rxColor("gold")),
			rxBox(-4, -7, 1, 7, rxColor("gold")),
			rxBox(3, -7, 1, 7, rxColor("gold")),
			rxBox(-4, -8, 8, 1, rxColor("gold")),
		},
		T(rxFont.semibold, FX + 12 + cols[2].x, y + PITCH / 2, 17, 0, cols[2].w - 20, function()
			local r = row()
			return r and r.name or ""
		end, function()
			local r = row()
			return (r and r.idx == selIdx) and rxColor("white") or rxColor("text")
		end),
		T(rxFont.normal, FX + 12 + cols[3].x, y + PITCH / 2, 16, 0, cols[3].w - 20, function()
			local r = row()
			return r and tostring(#(r.players or {})) or ""
		end, rxColor("text")),
		T(rxFont.normal, FX + 12 + cols[4].x, y + PITCH / 2, 16, 0, cols[4].w - 20, function()
			local r = row()
			return r and (stateText(r)) or ""
		end, function()
			local r = row()
			if not r then
				return rxColor("text")
			end
			local _, c = stateText(r)
			return c
		end),
		T(rxFont.normal, FX + 12 + cols[5].x, y + PITCH / 2, 16, 0, cols[5].w - 24, function()
			local r = row()
			return r and (r.description or "") or ""
		end, rxColor("muted")),
		rxClick(FX + 3, y, FW - 6, PITCH - 2, function(ev)
			local r = row()
			if not r then
				return
			end
			local now = GetTimeSinceStart()
			if lastClick.i == r.idx and now - lastClick.t < 0.4 then
				join(r)
				lastClick.t = -1
				return
			end
			lastClick.t, lastClick.i = now, r.idx
			moveTo(r.idx)
		end),
	}
end

-- empty list message
t[#t + 1] = T(rxFont.normal, FX + FW / 2, RY0 + 5 * PITCH, 18, 0.5, FW - 80, function()
	if #rows > 0 then
		return ""
	end
	if #rooms > 0 then
		return "No rooms match this filter."
	end
	return "No rooms on the server yet. Create one and others can join you."
end, rxColor("muted"))

-- scroll position on the right edge of the list
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(1):valign(0):x(FX + FW - 3)
	end,
	RefreshCommand = function(self)
		if #rows <= ROWS then
			self:visible(false)
			return
		end
		local h = ROWS * PITCH
		local bh = math.max(24, h * ROWS / #rows)
		self:visible(true):zoomto(6, bh):y(RY0 + (h - bh) * first / (#rows - ROWS)):diffuse(rxColor("line2"))
	end,
}

-- buttons
local function button(x, w, label, hot, fn, enabledFn)
	return Def.ActorFrame {
		vgButtonFace(x, BTNY, w, BTNH, false),
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(x + 3, BTNY + 3):zoomto(w - 6, BTNH - 6):diffuse(rxColor("select", 0.5))
				self:visible(hot == true)
			end,
		},
		T(rxFont.semibold, x + w / 2, BTNY + BTNH / 2, 17, 0.5, w - 16, function()
			return label
		end, function()
			if enabledFn and not enabledFn() then
				return rxColor("dim")
			end
			return hot and rxColor("white") or rxColor("text")
		end),
		rxClick(x, BTNY, w, BTNH, function()
			if not enabledFn or enabledFn() then
				fn()
			end
		end),
	}
end
t[#t + 1] = button(FX, 190, "Create room...", false, create)
t[#t + 1] = button(FX + FW - 152, 152, "Join", true, function()
	join(selected())
end, function()
	return selected() ~= nil
end)
t[#t + 1] = T(rxFont.normal, FX + 210, BTNY + BTNH / 2, 15, 0, FW - 400, function()
	return "Double click or Enter: join     Left/Right or wheel: pick     T: chat     Esc: back"
end, rxColor("dim"))

-- right column: the selected room, who is online, how a round goes
t[#t + 1] = vgWindow(CX, WY, CW, WH, "Room")
local GX, GW = CX + 14, CW - 28

t[#t + 1] = vgGroup(GX, WY + 52, GW, 344, "Selected room")
t[#t + 1] = T(rxFont.bold, GX + 18, WY + 92, 30, 0, GW - 36, function()
	local r = selected()
	return r and r.name or "No room picked"
end, rxColor("white"))
t[#t + 1] = LoadFont(rxFont.normal) .. {
	InitCommand = function(self)
		local z = rxZoom(rxFont.normal, 16)
		self:halign(0):valign(0):xy(GX + 18, WY + 116):zoom(z):wrapwidthpixels((GW - 36) / z):maxheight(44 / z)
		self:diffuse(rxColor("muted"))
	end,
	RefreshCommand = function(self)
		local r = selected()
		if r then
			self:settext(r.description ~= "" and r.description or "(no description)")
		else
			self:settext("Pick a room in the list, or press Create room to make your own.")
		end
	end,
}
t[#t + 1] = vgEtchH(GX + 18, WY + 170, GW - 36)
t[#t + 1] = T(rxFont.semibold, GX + 18, WY + 190, 16, 0, GW - 36, function()
	local r = selected()
	if not r then
		return ""
	end
	local st = stateText(r)
	return string.format("%s%s     %d player%s", st, r.passworded and "     PASSWORD" or "", #(r.players or {}),
		#(r.players or {}) == 1 and "" or "s")
end, function()
	local r = selected()
	if not r then
		return rxColor("text")
	end
	local _, c = stateText(r)
	return c
end)
for i = 1, 6 do
	t[#t + 1] = T(rxFont.normal, GX + 18 + ((i - 1) % 2) * 230, WY + 222 + math.floor((i - 1) / 2) * 26, 16, 0, 220,
		function()
			local r = selected()
			local p = r and r.players or {}
			if i == 6 and #p > 6 then
				return string.format("... and %d more", #p - 5)
			end
			return p[i] and ("- " .. p[i]) or ""
		end, rxColor("text"))
end
t[#t + 1] = button(GX + 18, GW - 36, "Join this room", false, function()
	join(selected())
end, function()
	return selected() ~= nil
end) .. {
	InitCommand = function(self)
		self:y(WY + 330 - BTNY)
	end,
}

t[#t + 1] = vgGroup(GX, WY + 414, GW, 300, "")
t[#t + 1] = Def.Quad { -- patch behind the online title, like vgGroup's
	InitCommand = function(self)
		self:halign(0):valign(0.5):xy(GX + 28, WY + 414):zoomto(120, 19):diffuse(rxColor("bg"))
	end,
}
t[#t + 1] = T(rxFont.semibold, GX + 36, WY + 414, 15, 0, 300, function()
	return string.format("Online (%d)", #(NSMAN:GetLobbyUserList() or {}))
end, rxColor("text"))
t[#t + 1] = vgField(GX + 14, WY + 434, GW - 28, 266, "panel")
local NON = 18
for i = 1, NON do
	t[#t + 1] = T(rxFont.normal, GX + 28 + ((i - 1) % 2) * 228, WY + 452 + math.floor((i - 1) / 2) * 27, 16, 0, 214,
		function()
			local list = {}
			for _, n in ipairs(NSMAN:GetLobbyUserList() or {}) do
				list[#list + 1] = n
			end
			table.sort(list, function(a, b)
				return a:lower() < b:lower()
			end)
			if i == NON and #list > NON then
				return string.format("... and %d more", #list - NON + 1)
			end
			return list[i] or ""
		end, function()
			local list = {}
			for _, n in ipairs(NSMAN:GetLobbyUserList() or {}) do
				list[#list + 1] = n
			end
			table.sort(list, function(a, b)
				return a:lower() < b:lower()
			end)
			return list[i] == NSMAN:GetLoggedInUsername() and rxColor("accent") or rxColor("text")
		end)
end

t[#t + 1] = vgGroup(GX, WY + 732, GW, 96, "How a round works")
local howTo = {
	"1. The room owner picks a chart.",
	"2. Everyone types /ready in the room chat (T).",
	"3. The owner starts it, all play together.",
}
for i, l in ipairs(howTo) do
	t[#t + 1] = rxLabel(rxFont.normal, GX + 18, WY + 760 + (i - 1) * 26, 15, 0, l, rxColor("muted"), GW - 36)
end

return t
