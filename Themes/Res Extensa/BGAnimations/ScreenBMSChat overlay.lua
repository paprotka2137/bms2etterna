-- Chat of the BMS 7k ranking site (Scripts/BMSChat.lua holds the state).
-- T opens the panel from the bottom of the screen (song select, results,
-- title menu), Esc closes it. While it is closed, new messages show as a
-- small toast in the bottom right, also during songs.

local C = BMSChat
local R = BMSRanking

local W = SCREEN_WIDTH
local H = 210
local HEAD = 16
local CW = 120 -- channels column
local PW = 170 -- players column
local LINE = 11
local ROW = 14
local ZOOM = 0.35
local MX = CW + 6 -- message area
local MW = W - CW - PW - 12
local NMSG = math.floor((H - HEAD - 26) / LINE)
local NROW = math.floor((H - HEAD - 6) / ROW)
local TOAST_W = 230

local function mainColor(kind, fallback)
	local ok, c = pcall(getMainColor, kind)
	if ok and c then
		return c
	end
	return color(fallback)
end
-- Res Extensa look: near black, 1px lines, lime for what is yours or picked
local ACCENT = color("#d4ff3a")
local INK = color("#0c0c0c")
local LINEC = color("#262626")
local GREY = color("#8a8a8a")
local DIM = color("#5a5a5a")
local WHITE = color("#ffffff")
local ONLINE = color("#d4ff3a")
local REQUEST = color("#ffcc33")

local open = false
local typing = "" -- text in the input box
local histPos = nil
local scroll = 0 -- lines scrolled up from the newest
local screenName = ""
local registered = false
local panel, meas, frame, stepper
local msgRows, chanRows, chanBgs, chanHits, pplRows, pplDots, pplBgs = {}, {}, {}, {}, {}, {}, {}
local chanKeys, pplNames = {}, {}
-- the small menu of a clicked player: Message / Spectate / Add rival
local menu, menuFor, menuItems, menuBgs, menuTexts = nil, nil, {}, {}, {}
local MENU_W = 96
local MENU_ROWS = 3

local function ulen(s)
	return #(s:gsub("[\128-\191]", ""))
end

local function textWidth(s)
	meas:settext(s)
	return meas:GetZoomedWidth()
end

local function wrap(text, width)
	local out = {}
	local line = ""
	for word in text:gmatch("%S+") do
		local cand = line == "" and word or (line .. " " .. word)
		if textWidth(cand) <= width then
			line = cand
		else
			if line ~= "" then
				out[#out + 1] = line
				line = ""
			end
			-- a word wider than the box on its own is cut by characters
			while textWidth(word) > width do
				local cut = ""
				for ch in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
					if textWidth(cut .. ch) > width then
						break
					end
					cut = cut .. ch
				end
				if cut == "" then
					break
				end
				out[#out + 1] = cut
				word = word:sub(#cut + 1)
			end
			line = word
		end
	end
	if line ~= "" or #out == 0 then
		out[#out + 1] = line
	end
	return out
end

local function nameColor(name)
	if string.lower(name) == string.lower(C.myName()) then
		return ACCENT
	end
	local h = 0
	for i = 1, #name do
		h = (h * 31 + name:byte(i)) % 360
	end
	return HSV(h, 0.45, 1)
end

-- display lines of one message: {text, attrs = {{pos, len, color}}}
local function linesOf(m)
	if m._lines then
		return m._lines
	end
	local lines = {}
	if m.info then
		for i, l in ipairs(wrap("* " .. m.body, MW)) do
			lines[i] = {text = l, attrs = {{0, ulen(l), GREY}}}
		end
	else
		local time = os.date("%H:%M", m.t) .. " "
		local who = m.from .. ":"
		local w = wrap(time .. who .. " " .. m.body, MW)
		for i, l in ipairs(w) do
			lines[i] = {text = l, attrs = {}}
		end
		lines[1].attrs = {{0, ulen(time), DIM}, {ulen(time), ulen(who), nameColor(m.from)}}
	end
	m._lines = lines
	return lines
end

local function isGameplay(name)
	return name:find("Gameplay") ~= nil or name:find("StageInformation") ~= nil
end

local function canOpenOn(name)
	return name == "ScreenSelectMusic" or name == "ScreenNetSelectMusic" or name == "ScreenNetRoom" or
		name == "ScreenTitleMenu" or name:find("^ScreenEvaluation") ~= nil
end

local function statusText()
	local S = BMSSpectate
	if S and S.who and S.phase == "watching" and isGameplay(screenName) then
		return "watching " .. S.who
	end
	if isGameplay(screenName) then
		local song = GAMESTATE:GetCurrentSong()
		return song and ("playing " .. song:GetDisplayMainTitle()) or "playing"
	elseif screenName:find("^ScreenEvaluation") then
		return "results"
	elseif screenName == "ScreenSelectMusic" or screenName == "ScreenNetSelectMusic" then
		return "choosing a song"
	end
	return "in menus"
end

-- the rows on the right: friends, then requests, then everyone else online
local function peopleRows()
	local friends, requests, others = {}, {}, {}
	for _, p in ipairs(C.people) do
		if p.rel == "friend" or p.rel == "sent" then
			friends[#friends + 1] = p
		elseif p.rel == "request" then
			requests[#requests + 1] = p
		elseif p.online then
			others[#others + 1] = p
		end
	end
	local rows = {}
	local function section(title, list)
		if #list > 0 then
			rows[#rows + 1] = {header = title}
			for _, p in ipairs(list) do
				rows[#rows + 1] = p
			end
		end
	end
	section("Friends", friends)
	section("Friend requests (/add nick)", requests)
	section("Online", others)
	if #rows == 0 then
		rows[1] = {header = "Nobody else online"}
	end
	return rows
end

-- "# Global", "* Room: name" (multiplayer room) or "@ nick"
local function chanLabel(key, ch)
	if key == "" then
		return "# " .. ch.name
	elseif key == C.ROOM then
		return "* Room: " .. ch.name
	end
	return "@ " .. ch.name
end

local function render()
	if not panel then
		return
	end
	C.panelOpen = open
	local ch = C.channels[C.current] or C.channels[""]
	local header = panel:GetChild("Header")
	local title = chanLabel(C.current, ch)
	local info = string.format("   %d online", C.onlineCount or 0)
	if C.err then
		info = "   " .. C.err
	end
	header:settext(title .. info)
	header:ClearAttributes()
	header:AddAttribute(ulen(title), {Length = ulen(info), Diffuse = C.err and color("#ff6666") or GREY})

	-- messages, newest at the bottom
	local lines = {}
	if not C.loggedIn() and C.current ~= C.ROOM then
		lines = {
			{text = "You are not logged in to the ranking site.", attrs = {}},
			{text = "Press Enter to log in (same nick and password as on the site).", attrs = {{0, 99, GREY}}},
		}
		scroll = 0
	else
		local need = NMSG + scroll
		for i = #ch.msgs, 1, -1 do
			local ls = linesOf(ch.msgs[i])
			for j = #ls, 1, -1 do
				table.insert(lines, 1, ls[j])
			end
			if #lines >= need then
				break
			end
		end
		if #ch.msgs == 0 then
			lines = {{text = C.current == "" and "No messages yet. Say hi! (/help for commands)" or
				C.current == C.ROOM and "Room chat. /ready when you are set, /help for the room commands." or
				"No messages with " .. ch.name .. " yet.", attrs = {{0, 99, GREY}}}}
		end
		scroll = math.max(0, math.min(scroll, #lines - NMSG))
	end
	local last = #lines - scroll
	for i = 1, NMSG do
		local row = msgRows[i]
		local l = lines[last - NMSG + i]
		row:ClearAttributes()
		if l then
			row:settext(l.text)
			for _, a in ipairs(l.attrs) do
				row:AddAttribute(a[1], {Length = math.min(a[2], ulen(l.text) - a[1]), Diffuse = a[3]})
			end
		else
			row:settext("")
		end
	end
	panel:GetChild("ScrollHint"):visible(scroll > 0)

	-- channels
	chanKeys = {}
	for i, c in ipairs(C.channelList()) do
		if i > NROW then
			break
		end
		chanKeys[i] = c.key
	end
	for i = 1, NROW do
		local key = chanKeys[i]
		local row, bg = chanRows[i], chanBgs[i]
		row:ClearAttributes()
		if key then
			local c = C.channels[key]
			local label = chanLabel(key, c)
			local badge = c.unread > 0 and string.format(" (%d)", c.unread) or ""
			row:settext(label .. badge)
			row:diffuse(key == C.current and INK or GREY)
			if badge ~= "" then
				row:AddAttribute(ulen(label), {Length = ulen(badge), Diffuse = REQUEST})
			end
			bg:visible(key == C.current)
		else
			row:settext("")
			bg:visible(false)
		end
	end

	-- players
	local rows = C.loggedIn() and peopleRows() or {}
	pplNames = {}
	for i = 1, NROW do
		local p = rows[i]
		local row, dot = pplRows[i], pplDots[i]
		row:ClearAttributes()
		pplNames[i] = p and not p.header and p.name or nil
		if not p then
			row:settext("")
			dot:visible(false)
		elseif p.header then
			row:settext(string.upper(p.header)):x(4):diffuse(DIM)
			dot:visible(false)
		else
			local extra = ""
			if p.rel == "sent" then
				extra = "  request sent"
			elseif p.online and p.status ~= "" then
				extra = "  " .. p.status
			end
			row:settext(p.name .. extra):x(14):diffuse(p.online and WHITE or GREY)
			if extra ~= "" then
				row:AddAttribute(ulen(p.name), {Length = ulen(extra), Diffuse = DIM})
			end
			dot:visible(true):diffuse(p.rel == "request" and REQUEST or (p.online and ONLINE or DIM))
		end
	end

	-- input box
	local box = panel:GetChild("Input")
	if typing == "" then
		local where = C.current == "" and "#Global" or C.current == C.ROOM and ("room " .. ch.name) or ("@" .. ch.name)
		box:settext((C.loggedIn() or C.current == C.ROOM) and ("Message " .. where .. "   (/help)") or ""):diffuse(DIM)
		panel:GetChild("Caret"):x(MX + 4)
	else
		local shown = typing
		while textWidth(shown) > MW - 10 and #shown > 0 do
			-- drop the first character (always at least one byte, so this ends)
			local rest = shown:gsub("^[%z\1-\127\194-\244][\128-\191]*", "")
			shown = #rest < #shown and rest or shown:sub(2)
		end
		box:settext(shown):diffuse(WHITE)
		panel:GetChild("Caret"):x(MX + 4 + box:GetZoomedWidth() + 1)
	end
end

local function closeMenu()
	menuFor = nil
	if menu then
		menu:visible(false)
	end
end

-- the menu next to the clicked row of the players column
local function openMenu(i, name)
	menuFor = name
	local S = BMSSpectate
	menuItems = {
		{"Message", function()
			scroll = 0
			C.open(name, name)
		end},
	}
	if S and S.isFollowing(name) then
		menuItems[2] = {"Stop spectating", function()
			S.stop()
		end}
	elseif S then
		menuItems[2] = {"Spectate", function()
			S.start(name)
		end}
	end
	if C.rival then
		local rival = C.isRival(name)
		menuItems[#menuItems + 1] = {rival and "Remove rival" or "Add rival", function()
			C.rival(name, rival and "remove" or "add")
		end}
	end
	for k = 1, MENU_ROWS do
		local item = menuItems[k]
		menuBgs[k]:visible(item ~= nil)
		menuTexts[k]:settext(item and item[1] or "")
	end
	local y = HEAD + 3 + (i - 0.5) * ROW
	y = math.min(y, H - MENU_ROWS * ROW - 4)
	menu:xy(W - PW - MENU_W - 4, y - ROW / 2):visible(true)
end

local function setOpen(v)
	if open == v then
		return
	end
	closeMenu()
	open = v
	C.panelOpen = v
	scroll = 0
	histPos = nil
	frame:stoptweening():decelerate(0.18):y(v and SCREEN_HEIGHT - H or SCREEN_HEIGHT + 4)
	if v then
		local ch = C.channels[C.current]
		if ch then
			ch.unread = 0
		end
		frame:GetParent():GetChild("Toast"):stoptweening():diffusealpha(0)
		C.pollSoon()
	end
	render()
end

C.closePanel = function()
	setOpen(false)
end

local function switchChannel(dir)
	local list = C.channelList()
	local at = 1
	for i, c in ipairs(list) do
		if c.key == C.current then
			at = i
		end
	end
	at = (at - 1 + dir) % #list + 1
	scroll = 0
	C.open(list[at].key)
end

local function ctrl()
	return INPUTFILTER:IsBeingPressed("left ctrl") or INPUTFILTER:IsBeingPressed("right ctrl")
end
local function shift()
	return INPUTFILTER:IsBeingPressed("left shift") or INPUTFILTER:IsBeingPressed("right shift")
end

local function input(event)
	local b = event.DeviceInput.button
	local press = event.type == "InputEventType_FirstPress"
	local pressOrRepeat = press or event.type == "InputEventType_Repeat"

	if not open then
		-- a chat box inside the screen (multiplayer room and lobby,
		-- Scripts/BMSInlineChat.lua) takes the keys while it is typed in
		if BMSInlineChatInput then
			local ok, taken = pcall(BMSInlineChatInput, event)
			if ok and taken then
				return true
			end
		end
		if press and b == "DeviceButton_t" and canOpenOn(screenName) and not ctrl() and
			not INPUTFILTER:IsBeingPressed("left alt") and not INPUTFILTER:IsBeingPressed("right alt") and
			not SCREENMAN:get_input_redirected(PLAYER_1) then
			setOpen(true)
			return true
		end
		-- the multiplayer room view (BGAnimations/_netroom.lua) takes its keys
		-- here, before the song select under it gets them
		if BMSNetRoomInput then
			local ok, taken = pcall(BMSNetRoomInput, event)
			if ok and taken then
				return true
			end
		end
		return false
	end

	-- mouse: clicks on the panel stay in the panel, a click above it closes it
	if event.DeviceInput.is_mouse then
		if b == "DeviceButton_left mouse button" and press then
			if not isOver(panel:GetChild("Bg")) then
				setOpen(false)
				return false
			end
			if menuFor then
				for k = 1, MENU_ROWS do
					if menuItems[k] and isOver(menuBgs[k]) then
						local act = menuItems[k][2]
						closeMenu()
						act()
						render()
						return true
					end
				end
				closeMenu()
				return true
			end
			for i = 1, NROW do
				if chanKeys[i] and isOver(chanHits[i]) then
					scroll = 0
					C.open(chanKeys[i])
					return true
				end
				if pplNames[i] and isOver(pplBgs[i]) then
					openMenu(i, pplNames[i])
					return true
				end
			end
			return true
		end
		if (b == "DeviceButton_mousewheel up" or b == "DeviceButton_mousewheel down") and press then
			if isOver(panel:GetChild("Bg")) then
				scroll = math.max(0, scroll + (b == "DeviceButton_mousewheel up" and 2 or -2))
				render()
				return true
			end
			return false
		end
		return isOver(panel:GetChild("Bg"))
	end

	-- F keys (screenshots, reload and so on) still work
	if b:find("^DeviceButton_F%d") then
		return false
	end
	if not pressOrRepeat then
		return true
	end

	if b == "DeviceButton_escape" then
		if menuFor then
			closeMenu()
			return true
		end
		setOpen(false)
	elseif b == "DeviceButton_enter" or b == "DeviceButton_KP enter" then
		if not C.loggedIn() and C.current ~= C.ROOM then
			if press and R and R.askLogin then
				setOpen(false)
				R.askLogin(stepper)
			end
		elseif typing ~= "" then
			C.submit(typing)
			typing = ""
			histPos = nil
			scroll = 0
		end
	elseif b == "DeviceButton_tab" then
		switchChannel(shift() and -1 or 1)
	elseif b == "DeviceButton_backspace" then
		local rest = typing:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
		typing = #rest < #typing and rest or typing:sub(1, -2)
	elseif b == "DeviceButton_delete" then
		typing = ""
	elseif b == "DeviceButton_pgup" then
		scroll = scroll + NMSG - 2
	elseif b == "DeviceButton_pgdn" then
		scroll = math.max(0, scroll - (NMSG - 2))
	elseif b == "DeviceButton_up" and #C.history > 0 then
		histPos = math.max(1, (histPos or #C.history + 1) - 1)
		typing = C.history[histPos]
	elseif b == "DeviceButton_down" and histPos then
		histPos = histPos + 1
		typing = C.history[histPos] or ""
		if not C.history[histPos] then
			histPos = nil
		end
	elseif ctrl() and b == "DeviceButton_v" then
		local clip = Arch and Arch.getClipboard and Arch.getClipboard() or ""
		typing = C.toUTF8(typing .. clip, 300)
	elseif b == "DeviceButton_space" then
		typing = typing .. " "
	elseif not ctrl() and event.char and event.char:find("^[%w%p ]$") then
		if #typing < 300 then
			typing = typing .. event.char
		end
	end
	render()
	return true
end

local shownWatchers -- the watcher count the LIVE badge shows
local function update(self)
	local top = SCREENMAN:GetTopScreen()
	if top then
		local name = top:GetName()
		if name ~= screenName then
			screenName = name
			if open and not canOpenOn(name) then
				setOpen(false)
			end
		end
	end
	if not registered then
		for _, s in ipairs(SCREENMAN:GetOverlayScreens() or {}) do
			if s:GetName() == "ScreenBMSChat" then
				s:AddInputCallback(input)
				registered = true
			end
		end
	end
	C.syncRoom()
	if BMSSpectate then
		BMSSpectate.update(screenName)
		local banner = self:GetChild("SpectateBanner")
		local text = BMSSpectate.bannerText(screenName)
		if banner:GetChild("Text"):GetText() ~= text then
			banner:GetChild("Text"):settext(text)
			banner:GetChild("Bg"):zoomto(banner:GetChild("Text"):GetZoomedWidth() + 16, 14)
		end
		banner:visible(text ~= "")
		local live = self:GetChild("LiveBadge")
		local n = BMSSpectate.watchers or 0
		live:visible(n > 0 and isGameplay(screenName))
		-- performance: the badge text is set only when the count changes
		if n > 0 and n ~= shownWatchers then
			shownWatchers = n
			live:GetChild("Text"):settext(string.format("LIVE  %d watching", n))
		end
	end
	if C.loggedIn() and not C.polling then
		local every = open and 3 or (isGameplay(screenName) and 10 or 8)
		if GetTimeSinceStart() - C.lastPoll >= every then
			C.poll(statusText(), open)
		end
	end
end

local t = Def.ActorFrame {
	Name = "BMSChat",
	InitCommand = function(self)
		self:SetUpdateFunction(update)
		self:SetUpdateFunctionInterval(0.2)
	end,
	BMSLoginChangedMessageCommand = function(self)
		if BMSSpectate then
			BMSSpectate.stop(true)
		end
		C.reset()
		render()
	end,
	-- ScreenGameplaySpectate is done (the song ended or was left)
	LiveSpectateFinishedMessageCommand = function(self, params)
		if BMSSpectate then
			BMSSpectate.finished(params and params.BackedOut)
		end
	end,
	-- multiplayer room lines (ETTProtocol::handleReceiveChat)
	ChatMessageCommand = function(self, params)
		C.roomMessage(params)
	end,
}

-- the panel
local p = Def.ActorFrame {
	Name = "Panel",
	InitCommand = function(self)
		frame = self
		panel = self
		self:y(SCREEN_HEIGHT + 4)
	end,
	BeginCommand = function(self)
		render()
	end,
	BMSChatUpdatedMessageCommand = function(self)
		if open then
			render()
		end
	end,
	Def.Quad {
		Name = "Bg",
		InitCommand = function(self)
			self:halign(0):valign(0):zoomto(W, H):diffuse(color("#0c0c0c")):diffusealpha(0.97)
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):zoomto(W, 1.5):diffuse(color("#ededed"))
		end,
	},
	Def.Quad { -- column lines
		InitCommand = function(self)
			self:halign(0):valign(0):xy(CW, HEAD):zoomto(1, H - HEAD):diffuse(LINEC)
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(W - PW, HEAD):zoomto(1, H - HEAD):diffuse(LINEC)
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(0, HEAD):zoomto(W, 1):diffuse(LINEC)
		end,
	},
	LoadFont("RX Normal") .. {
		Name = "Header",
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(MX, HEAD / 2 + 1):zoom(ZOOM + 0.05):maxwidth((MW - 40) / (ZOOM + 0.05))
		end,
	},
	LoadFont("RX Normal") .. {
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(8, HEAD / 2 + 1):zoom(ZOOM - 0.04):diffuse(ACCENT):settext("C H A T")
		end,
	},
	LoadFont("RX Normal") .. {
		InitCommand = function(self)
			self:halign(1):valign(0.5):xy(W - 6, HEAD / 2 + 1):zoom(ZOOM - 0.05):diffuse(DIM)
				:settext("TAB  next channel      ESC  close")
		end,
	},
	LoadFont("RX Normal") .. {
		Name = "ScrollHint",
		InitCommand = function(self)
			self:halign(1):valign(0.5):xy(MX + MW, HEAD + 8):zoom(ZOOM - 0.05):diffuse(REQUEST)
				:settext("scrolled up - PgDn / wheel"):visible(false)
		end,
	},
	-- input box
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(MX, H - 21):zoomto(MW, 16):diffuse(LINEC)
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(MX + 1, H - 20):zoomto(MW - 2, 14):diffuse(color("#111111"))
		end,
	},
	LoadFont("RX Normal") .. {
		Name = "Input",
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(MX + 4, H - 13):zoom(ZOOM)
		end,
	},
	Def.Quad {
		Name = "Caret",
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(MX + 4, H - 13):zoomto(1, 10):diffuse(ACCENT)
				:diffuseblink():effectcolor1(color("#d4ff3aff")):effectcolor2(color("#d4ff3a00")):effectperiod(1)
		end,
	},
	-- invisible, measures text for wrapping
	LoadFont("RX Normal") .. {
		InitCommand = function(self)
			meas = self
			self:zoom(ZOOM):visible(false)
		end,
	},
}

for i = 1, NMSG do
	p[#p + 1] = LoadFont("RX Normal") .. {
		InitCommand = function(self)
			msgRows[i] = self
			self:halign(0):valign(0.5):xy(MX, HEAD + 6 + (i - 0.5) * LINE):zoom(ZOOM)
				:maxwidth(MW / ZOOM)
		end,
	}
end

for i = 1, NROW do
	local y = HEAD + 3 + (i - 0.5) * ROW
	p[#p + 1] = Def.Quad {
		InitCommand = function(self)
			chanBgs[i] = self
			self:halign(0):valign(0.5):xy(2, y):zoomto(CW - 4, ROW - 1):diffuse(ACCENT)
				:visible(false)
		end,
	}
	-- invisible hit box, so every row can be clicked (the quad above only shows on the open one)
	p[#p + 1] = Def.Quad {
		InitCommand = function(self)
			chanHits[i] = self
			self:halign(0):valign(0.5):xy(2, y):zoomto(CW - 4, ROW - 1):diffusealpha(0)
		end,
	}
	p[#p + 1] = LoadFont("RX Normal") .. {
		InitCommand = function(self)
			chanRows[i] = self
			self:halign(0):valign(0.5):xy(8, y):zoom(ZOOM):maxwidth((CW - 14) / ZOOM)
		end,
	}
	p[#p + 1] = Def.ActorFrame {
		InitCommand = function(self)
			self:xy(W - PW, y)
		end,
		Def.Quad {
			InitCommand = function(self)
				pplBgs[i] = self
				self:halign(0):valign(0.5):x(1):zoomto(PW - 2, ROW - 1):diffusealpha(0)
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				pplDots[i] = self
				self:xy(8, 0):zoomto(4, 4):visible(false)
			end,
		},
		LoadFont("RX Normal") .. {
			InitCommand = function(self)
				pplRows[i] = self
				self:halign(0):valign(0.5):x(14):zoom(ZOOM):maxwidth((PW - 20) / ZOOM)
			end,
		},
	}
end

-- the player menu (on top of the rows)
local m = Def.ActorFrame {
	InitCommand = function(self)
		menu = self
		self:visible(false)
	end,
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(-1, -1):zoomto(MENU_W + 2, MENU_ROWS * ROW + 2):diffuse(ACCENT)
		end,
	},
}
for k = 1, MENU_ROWS do
	m[#m + 1] = Def.Quad {
		InitCommand = function(self)
			menuBgs[k] = self
			self:halign(0):valign(0):xy(0, (k - 1) * ROW):zoomto(MENU_W, ROW):diffuse(color("#141414"))
		end,
	}
	m[#m + 1] = LoadFont("RX Normal") .. {
		InitCommand = function(self)
			menuTexts[k] = self
			self:halign(0):valign(0.5):xy(6, (k - 0.5) * ROW):zoom(ZOOM):diffuse(WHITE):maxwidth((MENU_W - 10) / ZOOM)
		end,
	}
end
p[#p + 1] = m

t[#t + 1] = p

-- "Spectating nick ..." at the top while following someone (BMSSpectate.lua)
t[#t + 1] = Def.ActorFrame {
	Name = "SpectateBanner",
	InitCommand = function(self)
		self:xy(SCREEN_CENTER_X, 10):visible(false)
	end,
	Def.Quad {
		Name = "Bg",
		InitCommand = function(self)
			self:zoomto(10, 14):diffuse(color("#0c0c0c")):diffusealpha(0.85)
		end,
	},
	LoadFont("RX Normal") .. {
		Name = "Text",
		InitCommand = function(self)
			self:zoom(ZOOM):diffuse(ACCENT):maxwidth((SCREEN_WIDTH - 40) / ZOOM)
		end,
	},
}

-- every frame: stutter diagnostics while a song is played (BMSSpectate.lua)
-- (an ActorFrame: a plain Actor has no SetUpdateFunction)
t[#t + 1] = Def.ActorFrame {
	InitCommand = function(self)
		self:SetUpdateFunction(function()
			if BMSSpectate and BMSSpectate.frameCheck then
				BMSSpectate.frameCheck()
			end
		end)
	end,
}

-- the player's corner sign while friends watch the song
t[#t + 1] = Def.ActorFrame {
	Name = "LiveBadge",
	InitCommand = function(self)
		self:xy(SCREEN_WIDTH - 6, 8):visible(false)
	end,
	Def.Quad {
		InitCommand = function(self)
			self:halign(1):zoomto(86, 12):diffuse(color("#0c0c0c")):diffusealpha(0.8)
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:xy(-80, 0):zoomto(5, 5):diffuse(color("#ff3b3b"))
				:diffuseblink():effectcolor1(color("#ff3b3b")):effectcolor2(color("#ff3b3b55")):effectperiod(1.2)
		end,
	},
	LoadFont("RX Normal") .. {
		Name = "Text",
		InitCommand = function(self)
			self:halign(1):x(-4):zoom(ZOOM - 0.05):diffuse(WHITE)
		end,
	},
}

-- R.askLogin waits a moment between the nick and the password boxes
t[#t + 1] = Def.Actor {
	InitCommand = function(self)
		stepper = self
	end,
	BMSLoginStep2Command = function(self)
		if R and R.step2 then
			R.step2()
		end
	end,
}

-- toast for new messages while the panel is closed
t[#t + 1] = Def.ActorFrame {
	Name = "Toast",
	InitCommand = function(self)
		self:xy(SCREEN_WIDTH - 8, SCREEN_HEIGHT - 8):diffusealpha(0)
	end,
	BMSChatMessageMessageCommand = function(self, params)
		if open then
			return
		end
		local title = params.dm and ("Message from " .. params.from) or
			params.room and ("Room " .. params.room .. "  " .. params.from) or ("#Global  " .. params.from)
		if (params.more or 0) > 0 then
			title = title .. string.format("  (+%d)", params.more)
		end
		self:GetChild("Title"):settext(title)
		self:GetChild("Body"):settext(params.body)
		self:GetChild("Hint"):visible(canOpenOn(screenName))
		self:stoptweening():linear(0.15):diffusealpha(1):sleep(params.dm and 6 or 4):linear(0.4):diffusealpha(0)
	end,
	Def.Quad {
		InitCommand = function(self)
			self:halign(1):valign(1):zoomto(TOAST_W, 34):diffuse(color("#0c0c0c")):diffusealpha(0.9)
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(1):valign(1):x(-TOAST_W + 2):zoomto(2, 34):diffuse(ACCENT)
		end,
	},
	LoadFont("RX Normal") .. {
		Name = "Title",
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(-TOAST_W + 8, -25):zoom(ZOOM):diffuse(ACCENT)
				:maxwidth((TOAST_W - 50) / ZOOM)
		end,
	},
	LoadFont("RX Normal") .. {
		Name = "Hint",
		InitCommand = function(self)
			self:halign(1):valign(0.5):xy(-6, -25):zoom(ZOOM - 0.05):diffuse(DIM):settext("T: open")
		end,
	},
	LoadFont("RX Normal") .. {
		Name = "Body",
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(-TOAST_W + 8, -11):zoom(ZOOM):diffuse(WHITE)
				:maxwidth((TOAST_W - 14) / ZOOM)
		end,
	},
}

-- In fullscreen the theme draws its own mouse pointer (TOOLTIP in _cursor.lua)
-- in the top screen's overlay, which sits under this overlay screen, so the
-- open panel and the toast hid it. Draw the same pointer again on top.
t[#t + 1] = Def.ActorFrame {
	InitCommand = function(self)
		-- the frame stays visible so this runs every frame, the quad shows only when needed.
		-- performance: the actors are found once and the window mode is read
		-- once a second, not every frame (this runs during songs too)
		local q, toast
		local fullscreen, checkIn = false, 0
		local shown
		self:SetUpdateFunction(function(f, dt)
			if q == nil then
				q = f:GetChild("Pointer")
				toast = f:GetParent():GetChild("Toast")
			end
			checkIn = checkIn - (dt or 0)
			if checkIn <= 0 then
				checkIn = 1
				-- same rule as _cursor.lua: the theme pointer is shown in exclusive fullscreen
				fullscreen = not PREFSMAN:GetPreference("Windowed") and
					not PREFSMAN:GetPreference("FullscreenIsBorderlessWindow")
			end
			local show = fullscreen and (open or toast:GetDiffuseAlpha() > 0)
			if show ~= shown then
				shown = show
				q:visible(show)
			end
			if show then
				q:xy(INPUTFILTER:GetMouseX(), INPUTFILTER:GetMouseY())
			end
		end)
	end,
	Def.Quad {
		Name = "Pointer",
		InitCommand = function(self)
			self:rotationz(45):zoomto(5, 5):visible(false)
		end,
	},
}

return t
