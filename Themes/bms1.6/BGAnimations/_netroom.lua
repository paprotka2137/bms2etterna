-- 7k multiplayer room, osu! style. ScreenNetSelectMusic opens on this room
-- view, drawn over the whole song select: the picked chart, how many are
-- ready, a card per player (rating, state, best on the picked chart), the
-- room chat, this room's rounds and wins, and buttons.
--   Enter  pick a song: the song select under it (the "picker") is shown
--   R      ready / unready (/ready)        S  start (the owner)
--   F      force start (/force)            T  chat       Esc  leave the room
-- In the picker, Esc comes back here, and so does the room's song changing
-- (NSMANSelectedSong), so picking a song with Enter brings everyone back.
-- Keys reach this view before the screen through the chat overlay
-- (BGAnimations/ScreenBMSChat overlay.lua calls BMSNetRoomInput), which can
-- keep them from the song select. Same view as the Res Extensa theme's, in
-- this theme's colours and fonts.
local s = ecfnScale()
local OX, OY = ecfnOX(), ecfnOY()
-- the bms1.6 look (Scripts/00 rx_palette.lua): olive panels, khaki lines,
-- mustard for what is picked or ready
local WHITE = rxColor("white")
local TEXT = rxColor("text")
local GREY = rxColor("muted")
local DIM = rxColor("dim")
local LINE = rxColor("line")
local LINE2 = rxColor("line2")
local LIME = rxColor("accent")
local BG = rxColor("bg")
local INK = rxColor("shadow")
local O2C = rxColor("fc")
local RED = rxColor("failed")
local FONT = {normal = "RX Normal", semibold = "RX SemiBold", heavy = "RX Bold"}
local EM = {["RX Normal"] = 24, ["RX SemiBold"] = 24, ["RX Bold"] = 48}
local THEMELABEL = "bms 1.6"
local CHATSTYLE = {font = "RX Normal", em = 24, accent = LIME, text = TEXT, notice = GREY, dim = DIM, frame = LINE2, typed = WHITE}

-- drawing helpers for this theme (the Res Extensa names, kept local)
local rxFont = FONT
local function rxZoom(font, px)
	return px / (EM[font] or 24)
end
local function rxBox(x, y, w, h, c)
	return Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(x, y):zoomto(w, h):diffuse(c or LINE)
		end,
	}
end
local function rxHLine(x, y, w, c)
	return rxBox(x, y, w, 1, c)
end
local function rxVLine(x, y, h, c)
	return rxBox(x, y, 1, h, c)
end
local function rxLabel(font, x, y, px, align, text, c, maxw)
	local z = rxZoom(font, px)
	return LoadFont(font) .. {
		InitCommand = function(self)
			self:xy(x, y):halign(align or 0):valign(0.5):zoom(z):diffuse(c or GREY)
			if maxw then
				self:maxwidth(maxw / z)
			end
			self:settext(text)
		end,
	}
end
local CARDS = 8

BMSNetRoom = BMSNetRoom or {rounds = {}, wins = {}, room = nil}
local NR = BMSNetRoom
local mode = "room"
local view -- the ActorFrame

-- a new room starts a new history
local function syncRoom()
	local r = NSMAN:GetCurrentRoomName() or ""
	if NR.room ~= r then
		NR.room = r
		NR.rounds = {}
		NR.wins = {}
	end
end

local function top()
	local t = SCREENMAN:GetTopScreen()
	if t and t:GetName() == "ScreenNetSelectMusic" then
		return t
	end
	return nil
end

-- the room's players: {name, state word, state colour, ready}
local states = {[2] = {"PLAYING", GREY}, [3] = {"RESULTS", WHITE}, [4] = {"OPTIONS", color("#6aa8ff")}}
local function players()
	local out = {}
	local t = top()
	if not t then
		return out
	end
	for i = 1, t:GetUserQty() do
		local st = t:GetUserState(i)
		local ready = t:GetUserReady(i)
		local word, c
		if states[st] then
			word, c = states[st][1], states[st][2]
		elseif ready then
			word, c = "READY", LIME
		else
			word, c = "NOT READY", RED
		end
		out[#out + 1] = {name = t:GetUser(i), word = word, c = c, ready = ready}
	end
	return out
end
local function amReady()
	local me = NSMAN:GetLoggedInUsername()
	for _, p in ipairs(players()) do
		if p.name == me then
			return p.ready
		end
	end
	return false
end

local function onO2()
	return isO2JamPlay ~= nil and isO2JamPlay()
end

-- the picked chart, worked out once per chart
local chart = {}
local function readChart()
	local song, steps = GAMESTATE:GetCurrentSong(), GAMESTATE:GetCurrentSteps()
	local key = steps and steps:GetChartKey() or ""
	if chart.key == key and chart.song == song then
		return
	end
	chart = {key = key, song = song, steps = steps}
	if not song or not steps then
		return
	end
	chart.title = song:GetDisplayMainTitle() or ""
	chart.sub = song:GetDisplaySubTitle() or ""
	chart.artist = song:GetDisplayArtist() or ""
	chart.notes = steps:GetRadarValues(PLAYER_1):GetValue("RadarCategory_Notes") or 0
	chart.len = song:GetStepsSeconds() or song:MusicLengthSeconds() or 0
	local b = song:GetDisplayBpms() or {}
	chart.bpm = b[1] and (math.abs((b[2] or b[1]) - b[1]) < 0.5 and string.format("%d", b[1] + 0.5) or string.format("%d-%d", b[1] + 0.5, b[2] + 0.5)) or "-"
	chart.o2 = onO2()
	if chart.o2 then
		local ok, v = pcall(function() return getO2JamCalcLevel and getO2JamCalcLevel(steps, 1) end)
		chart.level = ok and v and string.format("Lv %.1f", v) or "-"
		chart.levelLabel = "O2JAM LEVEL"
	else
		local gr = BMSSiteRating and BMSSiteRating.goodRatings and BMSSiteRating.goodRatings() or {}
		local g = gr[key]
		chart.level = g and string.format("%.2f / %.2f", g[1], g[2]) or "-"
		chart.levelLabel = "EASY / HARD"
	end
end

local function rateText()
	local so = GAMESTATE:GetSongOptionsObject("ModsLevel_Preferred")
	local r = so and so:MusicRate() or 1
	return string.format("%.2fx", r)
end

local function lenText(sec)
	sec = math.floor(sec or 0)
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

-- best on the picked chart from the ranking site ("" while asking)
local function bestOf(name)
	if not (chart.steps and BMSRanking and BMSRanking.chart) then
		return ""
	end
	local board = BMSRanking.chart(chart.key)
	if not board then
		return "..."
	end
	if board.err then
		return "-"
	end
	local me = string.lower(name)
	for _, row in ipairs(board.rows or {}) do
		if string.lower(row.name) == me then
			return BMSRanking.rate(board, row)
		end
	end
	return "no play"
end

local function send(cmd)
	NSMAN:SendChatMsg(cmd, 1, NSMAN:GetCurrentRoomName() or "")
end

local function setMode(m)
	mode = m
	if m ~= "room" and BMSInlineChat then
		BMSInlineChat.stop()
	end
	if view then
		view:visible(m == "room")
		if m == "room" then
			view:playcommand("Refresh")
		end
	end
end

-- force start is a server toggle: read its state from the room chat notices
local function forceOn()
	local C = BMSChat
	local ch = C and C.channels and C.channels[C.ROOM or "#room"]
	local msgs = ch and ch.msgs or {}
	for i = #msgs, 1, -1 do
		local body = string.lower(msgs[i].body or "")
		if body:find("disabled force start", 1, true) then
			return false
		elseif body:find("enabled force start", 1, true) then
			return true
		end
	end
	return false
end

-- a button lights up for a moment when it is pressed
local function flash(name)
	if view then
		local b = view:GetChild("Btn" .. name)
		if b then
			b:playcommand("Flash")
		end
	end
end

local actions = {
	pick = function() setMode("pick") end,
	ready = function() send("/ready") end,
	start = function()
		local t = top()
		if t and GAMESTATE:GetCurrentSong() then
			t:SelectUserSong()
		end
	end,
	force = function() send("/force") end,
}

-- buttons at the bottom: {action, label, key, x, w}
local buttons = {
	{"pick", "PICK SONG", "Enter", 60, 300},
	{"ready", "READY", "R", 380, 260},
	{"start", "START", "S", 660, 260},
	{"force", "FORCE START", "F", 940, 320},
}
local BY, BH = 930, 64

local function mouse()
	return (INPUTFILTER:GetMouseX() - OX) / s, (INPUTFILTER:GetMouseY() - OY) / s
end

local function click()
	local mx, my = mouse()
	if BMSInlineChat and BMSInlineChat.onBox(mx, my, 1360, 150, 520, 370) then
		BMSInlineChat.start()
		return
	end
	if my < BY or my > BY + BH then
		return
	end
	for _, b in ipairs(buttons) do
		if mx >= b[4] and mx <= b[4] + b[5] then
			flash(b[1])
			actions[b[1]]()
			return
		end
	end
end

-- keys from the chat overlay; true keeps them from the song select
function BMSNetRoomInput(event)
	if not top() or not view then
		return false
	end
	if SCREENMAN:get_input_redirected(PLAYER_1) then
		return false
	end
	local b = event.DeviceInput.button or ""
	local press = event.type == "InputEventType_FirstPress"
	if b:find("^DeviceButton_F%d") then
		return false
	end
	local back = b == "DeviceButton_escape" or event.GameButton == "Back"
	if mode == "pick" then
		if back and press then
			-- up a folder of the table browser first (Songs / Tables)
			local wheel = top():GetMusicWheel()
			if wheel and wheel.IsBrowsing and wheel:IsBrowsing() and wheel:BrowseBack() then
				return true
			end
			setMode("room")
			return true
		end
		return false
	end
	-- room view: Esc leaves the room the normal way
	if back then
		-- not up a folder of the song wheel under this view
		local screen = top()
		if screen.SetBackLeavesRoom then
			screen:SetBackLeavesRoom(true)
		end
		return false
	end
	if event.DeviceInput.is_mouse then
		if press and b == "DeviceButton_left mouse button" then
			click()
		end
		return true
	end
	if not press then
		return true
	end
	local key
	if b == "DeviceButton_enter" or event.GameButton == "Start" then
		key = "pick"
	elseif b == "DeviceButton_r" then
		key = "ready"
	elseif b == "DeviceButton_s" then
		key = "start"
	elseif b == "DeviceButton_f" then
		key = "force"
	end
	if key then
		flash(key)
		actions[key]()
	end
	return true
end

-- typing in the room chat box (Scripts/BMSInlineChat.lua)
local function chatInput(event)
	if not top() or not view or mode ~= "room" or not BMSInlineChat then
		return false
	end
	return BMSInlineChat.handle(event, BMSChat and BMSChat.ROOM or "#room")
end

local function Text(name, x, y, px, c, maxw, align, font)
	font = font or rxFont.normal
	local z = rxZoom(font, px)
	return LoadFont(font) .. {
		Name = name,
		InitCommand = function(self)
			self:halign(align or 0):valign(0.5):xy(x, y):zoom(z):diffuse(c or TEXT)
			if maxw then
				self:maxwidth(maxw / z)
			end
			self:settext("")
		end,
	}
end
local function named(a, n)
	a.Name = n
	return a
end
-- a 1px frame
local function frame(x, y, w, h, c, name)
	return Def.ActorFrame {
		Name = name,
		rxBox(x, y, w, 1, c), rxBox(x, y + h - 1, w, 1, c),
		rxBox(x, y, 1, h, c), rxBox(x + w - 1, y, 1, h, c),
	}
end

local t = Def.ActorFrame {
	Name = "NetRoomView",
	InitCommand = function(self)
		view = self
		self:xy(OX, OY):zoom(s)
	end,
	OnCommand = function(self)
		syncRoom()
		setMode("room")
		BMSInlineChatInput = chatInput
	end,
	EndCommand = function(self)
		view = nil
		if BMSInlineChatInput == chatInput then
			BMSInlineChatInput = nil
		end
	end,
	OffCommand = function(self)
		view = nil
		if BMSInlineChatInput == chatInput then
			BMSInlineChatInput = nil
		end
		if BMSInlineChat then
			BMSInlineChat.stop()
		end
	end,
	RefreshCommand = function(self)
		readChart()
	end,
	UsersUpdateMessageCommand = function(self) self:queuecommand("Refresh") end,
	BMSMPInfoLoadedMessageCommand = function(self) self:queuecommand("Refresh") end,
	BMSBoardLoadedMessageCommand = function(self) self:queuecommand("Refresh") end,
	BMSChatUpdatedMessageCommand = function(self) self:queuecommand("Refresh") end,
	CurrentSongChangedMessageCommand = function(self) self:queuecommand("Refresh") end,
	CurrentStepsChangedMessageCommand = function(self) self:queuecommand("Refresh") end,
	CurrentRateChangedMessageCommand = function(self) self:queuecommand("Refresh") end,
	NSMANSelectedSongMessageCommand = function(self, params)
		syncRoom()
		if params and params.start then
			-- a round starts: remember it for the room history
			local song = params.song
			NR.rounds[#NR.rounds + 1] = {title = song and song:GetDisplayMainTitle() or "?", o2 = onO2()}
		else
			setMode("room")
		end
		self:queuecommand("Refresh")
	end,

	-- the page, over the song select
	rxBox(-1920, -1080, 1920 * 3, 1080 * 3, BG),
	rxBox(-1920, 0, 1920 * 3, 72, BG),
	rxHLine(-1920, 72, 1920 * 3, LINE),
	rxLabel(rxFont.semibold, 40, 36, 22, 0, THEMELABEL, TEXT, 160),
	Text("Where", 210, 36, 18, GREY, 900) .. {
		RefreshCommand = function(self)
			self:settext("multiplayer  ·  " .. (NSMAN:GetCurrentRoomName() or ""))
		end,
	},
	rxLabel(rxFont.normal, 1880, 36, 15, 1, "ROOM", LIME),
	rxVLine(1320, 72, 1008, LINE),

	-- the picked chart
	Text("Label", 60, 128, 15, GREY, 1000) .. {
		RefreshCommand = function(self)
			if not chart.song then
				self:settext("NO SONG PICKED")
			else
				self:settext((chart.o2 and "PICKED   ·   O2JAM" or "PICKED   ·   BMS") .. "   ·   " .. (chart.artist or ""))
			end
		end,
	},
	Text("Title", 60, 192, 64, WHITE, 1000, 0, rxFont.heavy) .. {
		RefreshCommand = function(self)
			self:settext(chart.song and chart.title or "Pick a song")
		end,
	},
	Text("Sub", 60, 252, 22, GREY, 1000) .. {
		RefreshCommand = function(self)
			if not chart.song then
				self:settext("Press Enter (or PICK SONG) to choose one from the song list.")
			else
				self:settext(string.format("%s%s notes   ·   %s   ·   %s BPM", chart.sub ~= "" and (chart.sub .. "   ·   ") or "", chart.notes, lenText(chart.len), chart.bpm))
			end
		end,
	},
	rxLabel(rxFont.normal, 1280, 128, 15, 1, "READY", GREY),
	Text("Ready", 1280, 192, 80, WHITE, 300, 1, rxFont.heavy) .. {
		RefreshCommand = function(self)
			local p = players()
			local n = 0
			for _, x in ipairs(p) do
				if x.ready then
					n = n + 1
				end
			end
			local a = tostring(n)
			self:settext(a .. "/" .. #p)
			self:ClearAttributes()
			self:diffuse(GREY)
			self:AddAttribute(0, {Length = #a, Diffuse = (n == #p and n > 0) and LIME or WHITE})
		end,
	},
}

-- the chart's numbers
local cells = {{"LEVEL", 60, 330}, {"NOTES", 390, 220}, {"LENGTH", 610, 200}, {"BPM", 810, 230}, {"RATE", 1040, 240}}
local box = Def.ActorFrame {
	Name = "Cells",
	RefreshCommand = function(self)
		self:visible(chart.song ~= nil)
	end,
	frame(60, 296, 1220, 64, LINE2),
}
for i, c in ipairs(cells) do
	if i > 1 then
		box[#box + 1] = rxVLine(c[2], 296, 64, LINE2)
	end
	box[#box + 1] = Text("CellK" .. i, c[2] + 16, 314, 11, GREY, c[3] - 30) .. {
		RefreshCommand = function(self)
			self:settext(i == 1 and (chart.levelLabel or "LEVEL") or c[1])
		end,
	}
	box[#box + 1] = Text("CellV" .. i, c[2] + 16, 340, 24, TEXT, c[3] - 30, 0, rxFont.semibold) .. {
		RefreshCommand = function(self)
			if not chart.song then
				return
			end
			local v = ({chart.level or "-", tostring(chart.notes), lenText(chart.len), chart.bpm, rateText()})[i]
			self:settext(v):diffuse(i == 1 and (chart.o2 and O2C or LIME) or TEXT)
		end,
	}
end
t[#t + 1] = box

t[#t + 1] = Text("PlayersHead", 60, 408, 15, GREY) .. {
	RefreshCommand = function(self)
		self:settext(string.format("PLAYERS   ·   %d", #players()))
	end,
}

-- a player card
local CW, CH, CG = 293, 200, 16
local function card(i)
	local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
	local x, y = 60 + col * (CW + CG), 432 + row * (CH + CG)
	return Def.ActorFrame {
		Name = "Card" .. i,
		RefreshCommand = function(self)
			local p = players()
			local e = p[i]
			local more = i == CARDS and #p > CARDS
			local used = self:GetChild("Used")
			self:GetChild("Empty"):visible(e == nil)
			used:visible(e ~= nil)
			if not e then
				return
			end
			local c = e.ready and LIME or LINE2
			for _, side in ipairs({"T", "B", "L", "R"}) do
				used:GetChild(side):diffuse(c)
			end
			used:GetChild("Initial"):settext(more and "+" or string.upper(e.name:sub(1, 1)))
			used:GetChild("PName"):settext(more and string.format("and %d more", #p - CARDS + 1) or e.name)
			used:GetChild("PName"):diffuse(e.name == NSMAN:GetLoggedInUsername() and LIME or WHITE)
			local info = BMSMPInfo and BMSMPInfo.get(e.name)
			local o2 = chart.o2
			local r = o2 and BMSMPInfo.o2Text(info and info.o2) or BMSMPInfo.bmsText(info and info.bms)
			used:GetChild("Rating"):settext((o2 and "O2 " or "BMS ") .. r):diffuse(o2 and O2C or LIME)
			used:GetChild("Best"):settext(more and "" or bestOf(e.name))
			used:GetChild("BestK"):settext(more and "" or "BEST ON THIS CHART")
			-- state chip: lime filled when ready, outlined otherwise
			used:GetChild("ChipBg"):diffuse(e.c)
			used:GetChild("ChipIn"):diffuse(e.ready and e.c or BG)
			used:GetChild("ChipT"):settext(e.word):diffuse(e.ready and INK or e.c)
		end,
		Def.ActorFrame {
			Name = "Empty",
			frame(x, y, CW, CH, LINE),
			rxLabel(rxFont.normal, x + CW / 2, y + CH / 2, 14, 0.5, "EMPTY SLOT", DIM),
		},
		Def.ActorFrame {
			Name = "Used",
			named(rxBox(x, y, CW, 1, LINE2), "T"),
			named(rxBox(x, y + CH - 1, CW, 1, LINE2), "B"),
			named(rxBox(x, y, 1, CH, LINE2), "L"),
			named(rxBox(x + CW - 1, y, 1, CH, LINE2), "R"),
			rxBox(x + 20, y + 20, 64, 64, LINE2),
			Text("Initial", x + 52, y + 52, 28, GREY, 60, 0.5, rxFont.heavy),
			Text("PName", x + 100, y + 38, 26, WHITE, CW - 116, 0, rxFont.heavy),
			Text("Rating", x + 100, y + 68, 15, LIME, CW - 116, 0, rxFont.semibold),
			Text("BestK", x + 20, y + 100, 11, GREY, CW - 40),
			Text("Best", x + 20, y + 128, 22, WHITE, CW - 40, 0, rxFont.heavy),
			named(rxBox(x + 20, y + CH - 40, CW - 40, 26, LIME), "ChipBg"),
			named(rxBox(x + 21, y + CH - 39, CW - 42, 24, BG), "ChipIn"),
			Text("ChipT", x + CW / 2, y + CH - 27, 13, INK, CW - 60, 0.5, rxFont.semibold),
		},
	}
end
for i = 1, CARDS do
	t[#t + 1] = card(i)
end

-- buttons
for _, b in ipairs(buttons) do
	local x, w = b[4], b[5]
	t[#t + 1] = Def.ActorFrame {
		Name = "Btn" .. b[1],
		RefreshCommand = function(self)
			if b[1] == "ready" then
				local on = amReady()
				self:GetChild("Bg"):diffuse(on and LIME or WHITE)
				self:GetChild("L"):settext(on and "UNREADY" or "READY")
			elseif b[1] == "force" then
				local on = forceOn()
				self:GetChild("Bg"):diffuse(on and LIME or WHITE)
				self:GetChild("L"):settext(on and "FORCE START  ON" or "FORCE START")
			end
		end,
		FlashCommand = function(self)
			-- lime over a white button, white over a lit one
			local lit = (b[1] == "ready" and amReady()) or (b[1] == "force" and forceOn())
			self:GetChild("Hit"):stoptweening():diffuse(lit and WHITE or LIME):diffusealpha(1):sleep(0.12):linear(0.3):diffusealpha(0)
		end,
		named(rxBox(x, BY, w, BH, WHITE), "Bg"),
		named(rxBox(x, BY, w, BH, LIME), "Hit") .. {
			BeginCommand = function(self) self:diffusealpha(0) end,
		},
		named(rxLabel(rxFont.heavy, x + w / 2, BY + BH / 2 - 2, 24, 0.5, b[2], INK, w - 20), "L"),
		rxLabel(rxFont.normal, x + w - 10, BY + 12, 11, 1, b[3], DIM),
	}
end
t[#t + 1] = rxLabel(rxFont.normal, 60, 1030, 14, 0, "Enter: pick a song      R: ready      S: start (owner)      F: force start      T: chat      Esc: leave the room", DIM, 1220)

-- right column: room chat, rounds, wins
local RX, RW = 1360, 520
local CHATY, CHATH = 150, 370
t[#t + 1] = rxLabel(rxFont.normal, RX, 122, 15, 0, "ROOM CHAT", GREY)
t[#t + 1] = BMSInlineChat.panel(RX, CHATY, RW, CHATH, function() return BMSChat and BMSChat.ROOM or "#room" end, CHATSTYLE)

t[#t + 1] = rxLabel(rxFont.normal, RX, 560, 15, 0, "ROUNDS IN THIS ROOM", GREY)
for i = 1, 5 do
	t[#t + 1] = Def.ActorFrame {
		Name = "Round" .. i,
		RefreshCommand = function(self)
			local n = #NR.rounds
			local r = NR.rounds[n - i + 1]
			self:GetChild("RT"):settext(r and r.title or (i == 1 and n == 0 and "None yet." or "")):diffuse(r and (r.o2 and O2C or TEXT) or DIM)
			self:GetChild("RW"):settext(r and r.winner or "")
			self:GetChild("RN"):settext(r and string.format("%d", n - i + 1) or "")
		end,
		Text("RN", RX, 598 + (i - 1) * 32, 14, DIM, 30),
		Text("RT", RX + 36, 598 + (i - 1) * 32, 16, TEXT, 330),
		Text("RW", RX + RW, 598 + (i - 1) * 32, 15, GREY, 140, 1),
	}
end

t[#t + 1] = rxLabel(rxFont.normal, RX, 790, 15, 0, "WINS IN THIS ROOM", GREY)
for i = 1, 5 do
	local y = 828 + (i - 1) * 34
	t[#t + 1] = Def.ActorFrame {
		Name = "Win" .. i,
		RefreshCommand = function(self)
			local list = {}
			for _, p in ipairs(players()) do
				list[#list + 1] = {name = p.name, n = NR.wins[string.lower(p.name)] or 0}
			end
			table.sort(list, function(a, b)
				if a.n ~= b.n then
					return a.n > b.n
				end
				return a.name:lower() < b.name:lower()
			end)
			local e = list[i]
			self:visible(e ~= nil)
			if not e then
				return
			end
			local max = math.max(1, list[1].n)
			self:GetChild("WN"):settext(e.name)
			self:GetChild("WC"):settext(tostring(e.n))
			self:GetChild("WBar"):zoomto(math.max(0, 260 * e.n / max), 8):diffuse(i == 1 and e.n > 0 and LIME or TEXT)
		end,
		Text("WN", RX, y, 16, TEXT, 130),
		rxBox(RX + 150, y - 4, 260, 8, LINE),
		named(rxBox(RX + 150, y - 4, 0, 8, TEXT), "WBar"),
		Text("WC", RX + RW, y, 16, TEXT, 60, 1, rxFont.semibold),
	}
end

-- the winner of a round, from the results screen (MPscoreboard.lua)
function BMSNetRoomResult(scores)
	if not scores or #scores == 0 then
		return
	end
	local r = NR.rounds[#NR.rounds]
	local w = scores[1].user
	if not r or not w or r.winner == w then
		return
	end
	-- the scores come in one by one: the leader can change while they do
	if r.winner then
		local old = string.lower(r.winner)
		NR.wins[old] = math.max(0, (NR.wins[old] or 1) - 1)
	end
	r.winner = w
	local k = string.lower(w)
	NR.wins[k] = (NR.wins[k] or 0) + 1
end

return t
