-- 7k multiplayer lobby in the mono look of the song select. The engine's room
-- wheel (metrics [ScreenNetRoom]) still takes the keys but is hidden: with a
-- few rooms it repeated them down the whole column. This draws everything in
-- 1920x1080 space (scaled):
--   top bar      rooms and players online
--   left         the selected room: name, state, its players with their BMS
--                rating and O2rating (BMSMPInfo), the room's average and spread
--   middle       who is online and which room each one is in, and the
--                #Global chat under it (Scripts/BMSInlineChat.lua)
--   right        the room list: number, name, description, state, players
local s = ecfnScale()
local WHITE = rxColor("white")
local TEXT = rxColor("text")
local GREY = rxColor("muted")
local DIM = rxColor("dim")
local LIME = rxColor("lime")
local O2C = color("#5ec8ff")
local LIVE = color("#ff6a55")
local LOCKED = rxColor("exhard")
local BG = rxColor("bg")
local NPLAY = 6 -- player rows in the preview
local NONLINE = 10 -- names in the online list (the lobby chat is under it)
local LISTX, LISTW = 1340, 580
local ROWY, ROWH, NROWS = 132, 76, 10

local sel = {} -- the selected room (or {create = true})
local cur = 0 -- the wheel's index (0 = Create Room)
local rooms = {}

local function wheel()
	local top = SCREENMAN:GetTopScreen()
	return top and top.GetRoomWheel and top:GetRoomWheel() or nil
end

local function read()
	local w = wheel()
	if not w then
		return
	end
	rooms = w:GetRooms() or {}
	cur = w:GetCurrentIndex() or 0
	if cur == 0 then
		sel = {create = true}
	else
		sel = rooms[cur] or {}
	end
end

-- the room each online player is in (lower case name -> room)
local function roomOf()
	local out = {}
	for _, r in ipairs(rooms) do
		for _, p in ipairs(r.players or {}) do
			out[string.lower(p)] = r.name
		end
	end
	return out
end

local function named(a, n)
	a.Name = n
	return a
end

local function Text(name, x, y, h, c, maxw, align, font)
	font = font or (h >= 40 and rxFont.bold or rxFont.normal)
	return LoadFont(font) .. {
		Name = name,
		InitCommand = function(self)
			self:halign(align or 0):valign(0.5):xy(x, y)
			local z = rxZoom(font, h)
			self:zoom(z):diffuse(c or TEXT)
			if maxw then
				self:maxwidth(maxw / z)
			end
			self:settext("")
		end,
	}
end

local function stateOf(r)
	if r.state == 2 then
		return "IN GAME", LIVE
	elseif r.passworded then
		return "PASSWORD", LOCKED
	end
	return "OPEN", LIME
end

-- the room's average BMS rating and the lowest and highest ("" while unknown)
local function roomRatings(r)
	local sum, n, lo, hi = 0, 0, nil, nil
	for _, p in ipairs(r.players or {}) do
		local e = BMSMPInfo.get(p)
		if e and e.bms then
			sum, n = sum + e.bms, n + 1
			lo = lo and math.min(lo, e.bms) or e.bms
			hi = hi and math.max(hi, e.bms) or e.bms
		end
	end
	if n == 0 then
		return "-", "-"
	end
	return string.format("%.2f", sum / n), n > 1 and string.format("%.1f - %.1f", lo, hi) or string.format("%.2f", lo)
end

-- the lobby chat box (#Global): T or a click on it to type
local CHATX, CHATY, CHATW, CHATH = 970, 562, 330, 468
local function onLobby()
	local top = SCREENMAN:GetTopScreen()
	return top and top:GetName() == "ScreenNetRoom"
end
local function chatInput(event)
	if not onLobby() or not BMSInlineChat then
		return false
	end
	local IC = BMSInlineChat
	if event.DeviceInput.is_mouse then
		if event.type == "InputEventType_FirstPress" and event.DeviceInput.button == "DeviceButton_left mouse button" then
			local mx = (INPUTFILTER:GetMouseX() - ecfnOX()) / s
			local my = (INPUTFILTER:GetMouseY() - ecfnOY()) / s
			if IC.onBox(mx, my, CHATX, CHATY, CHATW, CHATH) then
				IC.start()
				return true
			end
		end
		return false
	end
	return IC.handle(event, "")
end

local t = Def.ActorFrame {
	Name = "ECFNLobby",
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(s)
		self:SetUpdateFunction(function(af)
			read()
			local key = tostring(cur) .. "\1" .. #rooms
			for _, r in ipairs(rooms) do
				key = key .. "\1" .. (r.name or "") .. (r.state or 0) .. #(r.players or {}) .. (r.description or "")
			end
			if key ~= af.lastKey then
				af.lastKey = key
				af:playcommand("Refresh")
			end
		end)
		self:SetUpdateFunctionInterval(0.1)
	end,
	BeginCommand = function(self)
		read()
		self:playcommand("Refresh")
	end,
	OnCommand = function(self)
		BMSInlineChatInput = chatInput
	end,
	OffCommand = function(self)
		if BMSInlineChatInput == chatInput then
			BMSInlineChatInput = nil
		end
		if BMSInlineChat then
			BMSInlineChat.stop()
		end
	end,
	EndCommand = function(self)
		if BMSInlineChatInput == chatInput then
			BMSInlineChatInput = nil
		end
	end,
	RoomListUpdatedMessageCommand = function(self)
		self.lastKey = nil
	end,
	UsersUpdateMessageCommand = function(self)
		self:playcommand("Refresh")
	end,
	BMSMPInfoLoadedMessageCommand = function(self)
		self:playcommand("Refresh")
	end,

	-- top bar like the song select's
	rxBox(-1920, 0, 1920 * 3, 72, BG),
	rxHLine(-1920, 72, 1920 * 3, rxColor("line")),
	rxLabel(rxFont.semibold, 40, 36, 22, 0, "res extensa", TEXT),
	rxLabel(rxFont.normal, 210, 36, 18, 0, "multiplayer", GREY),
	Text("TopStats", 1700, 36, 15, GREY, 500, 1) .. {
		RefreshCommand = function(self)
			self:settext(string.format("ROOMS %d      ONLINE %d", #rooms, #(NSMAN:GetLobbyUserList() or {})))
		end,
	},
	rxLabel(rxFont.normal, 1880, 36, 15, 1, "CONNECTED", LIME),
	rxBox(1762, 32, 8, 8, LIME),

	-- columns
	rxVLine(930, 72, 1008, rxColor("line")),
	rxVLine(LISTX, 72, 1008, rxColor("line")),

	-- the selected room
	Text("Label", 60, 140, 15, GREY, 820) .. {
		RefreshCommand = function(self)
			if sel.create then
				self:settext("NEW ROOM")
			elseif sel.name then
				local st = stateOf(sel)
				local n = #(sel.players or {})
				self:settext(string.format("ROOM %02d   ·   %d PLAYER%s   ·   %s", cur, n, n == 1 and "" or "S", st))
			else
				self:settext("")
			end
		end,
	},
	Text("Name", 60, 196, 60, rxColor("white"), 840, 0, rxFont.heavy) .. {
		RefreshCommand = function(self)
			self:settext(sel.create and "Create Room" or (sel.name or ""))
		end,
	},
	Text("Desc", 60, 256, 22, GREY, 840) .. {
		RefreshCommand = function(self)
			if sel.create then
				self:settext("Press Enter, give it a name (and a password if you like).")
			elseif sel.state == 2 then
				self:settext("Playing a song now. You can join and wait for the next one.")
			else
				self:settext((sel.description and sel.description ~= "") and sel.description or "Press Enter to join.")
			end
		end,
	},
}

-- the room's numbers: average rating, spread, state, players
local cells = {{"ROOM AVG", 60}, {"SPREAD", 270}, {"STATE", 500}, {"PLAYERS", 700}}
local box = Def.ActorFrame {
	Name = "Cells",
	RefreshCommand = function(self)
		self:visible(sel.name ~= nil and not sel.create)
	end,
	rxHLine(60, 296, 820, rxColor("line2")),
	rxHLine(60, 356, 820, rxColor("line2")),
	rxVLine(60, 296, 60, rxColor("line2")),
	rxVLine(880, 296, 60, rxColor("line2")),
}
for i, c in ipairs(cells) do
	if i > 1 then
		box[#box + 1] = rxVLine(c[2], 296, 60, rxColor("line2"))
	end
	box[#box + 1] = rxLabel(rxFont.normal, c[2] + 14, 312, 11, 0, c[1], GREY)
	box[#box + 1] = Text("Cell" .. i, c[2] + 14, 336, 22, TEXT, 180, 0, rxFont.semibold) .. {
		RefreshCommand = function(self)
			if not sel.name then
				return
			end
			local avg, spread = roomRatings(sel)
			local st, sc = stateOf(sel)
			local v = ({avg, spread, st, tostring(#(sel.players or {}))})[i]
			self:settext(v):diffuse(i == 1 and LIME or (i == 3 and sc or TEXT))
		end,
	}
end
t[#t + 1] = box

t[#t + 1] = Text("PlayersHead", 60, 402, 15, GREY) .. {
	RefreshCommand = function(self)
		self:settext(sel.create and "HOW IT WORKS" or (sel.name and "PLAYERS" or ""))
	end,
}

local howTo = {
	"1. The owner picks a song with Enter.",
	"2. Everyone types /ready in the room chat (or clicks Ready).",
	"3. The owner presses Enter on it again, everybody starts together.",
	"",
	"Everyone needs the same chart. If you don't have it,",
	"the room offers a download.",
	"/help in the room chat lists the commands.",
}
for i = 1, #howTo do
	t[#t + 1] = Text("How" .. i, 60, 440 + (i - 1) * 34, 20, GREY, 820) .. {
		RefreshCommand = function(self)
			self:settext(sel.create and howTo[i] or "")
		end,
	}
end

-- a player of the selected room: a square with the first letter, the name,
-- the BMS rating and the O2rating
local function playerRow(i)
	local y = 420 + (i - 1) * 84
	return Def.ActorFrame {
		Name = "Player" .. i,
		RefreshCommand = function(self)
			local p = not sel.create and sel.players or {}
			local name = p[i]
			self:visible(name ~= nil)
			if not name then
				return
			end
			local more = i == NPLAY and #p > NPLAY
			local e = BMSMPInfo.get(name)
			self:GetChild("Initial"):settext(more and "+" or string.upper(name:sub(1, 1)))
			self:GetChild("PName"):settext(more and string.format("and %d more", #p - NPLAY + 1) or name)
			self:GetChild("PName"):diffuse(name == NSMAN:GetLoggedInUsername() and LIME or WHITE)
			local r = self:GetChild("Ratings")
			if more then
				r:settext("")
			elseif not e then
				r:settext("BMS ...    O2 ..."):diffuse(DIM)
			else
				local b, o = BMSMPInfo.bmsText(e.bms), BMSMPInfo.o2Text(e.o2)
				r:settext("BMS " .. b .. "    O2 " .. o):diffuse(GREY)
				r:ClearAttributes()
				r:AddAttribute(4, {Length = #b, Diffuse = LIME})
				r:AddAttribute(4 + #b + 7, {Length = #o, Diffuse = O2C})
			end
		end,
		rxBox(60, y, 56, 56, rxColor("line2")),
		Text("Initial", 88, y + 28, 24, GREY, 50, 0.5, rxFont.heavy),
		Text("PName", 136, y + 16, 24, WHITE, 560, 0, rxFont.semibold),
		Text("Ratings", 136, y + 44, 15, GREY, 560),
		rxHLine(60, y + 70, 820, rxColor("line")),
	}
end
for i = 1, NPLAY do
	t[#t + 1] = playerRow(i)
end

-- who is online and where
t[#t + 1] = Text("OnlineHead", 970, 140, 15, GREY) .. {
	RefreshCommand = function(self)
		self:settext(string.format("ONLINE   ·   %d", #(NSMAN:GetLobbyUserList() or {})))
	end,
}
for i = 1, NONLINE do
	local y = 180 + (i - 1) * 34
	t[#t + 1] = Def.ActorFrame {
		Name = "Online" .. i,
		RefreshCommand = function(self)
			local list = {}
			for _, name in ipairs(NSMAN:GetLobbyUserList() or {}) do
				list[#list + 1] = name
			end
			local where = roomOf()
			-- people in the selected room first, then in a room, then the lobby
			local rank = function(n)
				local r = where[string.lower(n)]
				return (r and sel.name and r == sel.name) and 0 or (r and 1 or 2)
			end
			table.sort(list, function(a, b)
				local ra, rb = rank(a), rank(b)
				if ra ~= rb then
					return ra < rb
				end
				return a:lower() < b:lower()
			end)
			local n, r = self:GetChild("N"), self:GetChild("R")
			if i == NONLINE and #list > NONLINE then
				n:settext(string.format("+%d more", #list - NONLINE + 1)):diffuse(GREY)
				r:settext("")
				return
			end
			local name = list[i]
			n:settext(name or ""):diffuse(name == NSMAN:GetLoggedInUsername() and LIME or TEXT)
			local room = name and where[string.lower(name)]
			r:settext(name and (room or "lobby") or "")
			r:diffuse(not room and DIM or (room == sel.name and LIME or GREY))
		end,
		Text("N", 970, y, 17, TEXT, 170),
		Text("R", 1300, y, 15, GREY, 150, 1),
	}
end

-- the lobby chat
t[#t + 1] = rxHLine(970, CHATY - 52, CHATW, rxColor("line"))
t[#t + 1] = rxLabel(rxFont.normal, 970, CHATY - 24, 15, 0, "LOBBY CHAT", GREY)
if BMSInlineChat then
	t[#t + 1] = BMSInlineChat.panel(CHATX, CHATY, CHATW, CHATH, function() return "" end)
end

-- the room list: Create Room, then the rooms; the selected row is lime
t[#t + 1] = rxLabel(rxFont.normal, LISTX + 24, 104, 14, 0, "ROOMS", GREY)
t[#t + 1] = rxLabel(rxFont.normal, LISTX + LISTW - 24, 104, 13, 1, "Up / Down to pick, Enter to join", DIM)
t[#t + 1] = rxHLine(LISTX, ROWY - 1, LISTW, rxColor("line"))

local function listRow(i)
	local y = ROWY + (i - 1) * ROWH
	return Def.ActorFrame {
		Name = "Row" .. i,
		RefreshCommand = function(self)
			local total = #rooms + 1
			local first = math.max(0, math.min(cur - math.floor(NROWS / 2), total - NROWS))
			local idx = first + i - 1
			self:visible(idx < total)
			if idx >= total then
				return
			end
			local on = idx == cur
			local ink = on and BG or WHITE
			local sub = on and color("#2b3300") or GREY
			self:GetChild("Bg"):diffuse(on and LIME or BG)
			local num, name, desc = self:GetChild("Num"), self:GetChild("RName"), self:GetChild("Desc")
			local chip, chipIn, chipT = self:GetChild("Chip"), self:GetChild("ChipIn"), self:GetChild("ChipT")
			local count = self:GetChild("Count")
			if idx == 0 then
				num:settext("+"):diffuse(on and BG or LIME)
				name:settext("Create Room"):diffuse(ink)
				desc:settext("A new room: a name and, if you like, a password"):diffuse(sub)
				chip:visible(false) chipIn:visible(false) chipT:visible(false)
				count:settext("")
				for d = 1, 8 do
					self:GetChild("Dot" .. d):visible(false)
				end
				return
			end
			local r = rooms[idx] or {}
			local n = #(r.players or {})
			num:settext(string.format("%02d", idx)):diffuse(sub)
			name:settext(r.name or ""):diffuse(ink)
			local d = (r.description and r.description ~= "") and r.description or (r.state == 2 and "playing a song" or "waiting in the room")
			desc:settext(d):diffuse(sub)
			local st, sc = stateOf(r)
			chip:visible(true):diffuse(on and BG or sc)
			chipIn:visible(true):diffuse(on and LIME or BG)
			chipT:visible(true):settext(st):diffuse(on and BG or sc)
			count:settext(tostring(n)):diffuse(ink)
			for k = 1, 8 do
				self:GetChild("Dot" .. k):visible(k <= math.min(n, 8)):diffuse(ink)
			end
		end,
		named(rxBox(LISTX + 1, y, LISTW, ROWH - 1, BG), "Bg"),
		Text("Num", LISTX + 34, y + ROWH / 2, 14, GREY, 40, 0.5),
		Text("RName", LISTX + 64, y + 26, 24, WHITE, 300, 0, rxFont.semibold),
		Text("Desc", LISTX + 64, y + 52, 15, GREY, 330),
		named(rxBox(LISTX + 400, y + 26, 100, 24, LIME), "Chip"),
		named(rxBox(LISTX + 401, y + 27, 98, 22, BG), "ChipIn"),
		Text("ChipT", LISTX + 450, y + 38, 12, LIME, 92, 0.5, rxFont.semibold),
		Text("Count", LISTX + LISTW - 22, y + 28, 20, WHITE, 60, 1, rxFont.semibold),
		rxHLine(LISTX, y + ROWH - 1, LISTW, rxColor("line")),
	}
end
for i = 1, NROWS do
	local row = listRow(i)
	local y = ROWY + (i - 1) * ROWH
	for d = 1, 8 do
		row[#row + 1] = named(rxBox(LISTX + LISTW - 22 - (9 - d) * 9, y + 46, 6, 6, WHITE), "Dot" .. d)
	end
	t[#t + 1] = row
end

-- help at the bottom of the left column
t[#t + 1] = rxLabel(rxFont.normal, 60, 1000, 15, 0, "Enter: join / create      Esc: back      T: type in the lobby chat", DIM, 840)

return t
