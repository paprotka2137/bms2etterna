-- Updates & Addons (title menu): the game itself, then every theme and
-- noteskin on the site's Addons page plus the game's own theme and noteskin.
-- Each row says what you have and what the site has; tick the ones to
-- install or update (updates come ticked) and press Install.
-- Up/Down pick, Space or a click ticks, Enter installs, Esc goes back.
-- The work is in Scripts/BMSAddons.lua.

local A = BMSAddons

local W = math.min(SCREEN_WIDTH - 60, 820)
local H = SCREEN_HEIGHT - 70
local ROW_H = 38
local TOP = -H / 2 + 92 -- first addon row
local ROWS = math.max(3, math.floor((H - 92 - 70) / ROW_H))

-- bms1.6 palette
local C_PANEL = rxColor("bg", 0.98)
local C_LINE = rxColor("line")
local C_ACCENT = rxColor("accent")
local C_TEXT = rxColor("text")
local C_MUTED = rxColor("muted")
local C_DARK = rxColor("panel")
local C_ROW = rxColor("title")
local C_GOOD = rxColor("easy")
local C_WARN = rxColor("exhard")
local C_BAD = rxColor("pr")

local list = nil -- the site's addons, nil while loading
local loadError = nil
local ticked = {}
local sel = 1
local scroll = 0
local busy = false
local message = "Asking the site for its addons..."
local messageColor = C_MUTED
local installedAny = false
local gameLatest = nil -- newest release, nil while unknown
local checkout = DLMAN.BMSUpdateIsCheckout and DLMAN:BMSUpdateIsCheckout()

local root
local function refresh()
	if root then
		root:playcommand("Refresh")
	end
end

local function mb(bytes)
	bytes = bytes or 0
	if bytes >= 1048576 then
		return string.format("%.1f MB", bytes / 1048576)
	end
	return string.format("%d KB", math.max(1, math.floor(bytes / 1024 + 0.5)))
end

local STATUS = {
	new = { "Not installed", C_MUTED },
	ok = { "Up to date", C_GOOD },
	update = { "Update available", C_WARN },
	unknown = { "Installed, version unknown", C_MUTED },
	["local"] = { "Yours is newer than the published one", C_MUTED },
	needsgame = { "Needs the game update first", C_BAD },
}

local function statusText(a)
	local s = STATUS[a.status] or { a.status, C_MUTED }
	local text = s[1]
	if a.status == "update" then
		text = text .. ": " .. (a.updated or "") .. " (you have " .. ((a.have and a.have.updated) or "?") .. ")"
	elseif a.status == "needsgame" then
		text = "Needs res extensa " .. tostring(a.build) .. " (update the game first)"
	elseif a.status == "unknown" then
		text = text .. ", newest is from " .. (a.updated or "?")
	end
	return text, s[2]
end

local function canTick(a)
	return a.status ~= "ok" and a.status ~= "needsgame"
end

local function tickedList()
	local out, size = {}, 0
	for _, a in ipairs(list or {}) do
		if ticked[a.id] then
			out[#out + 1] = a
			size = size + (a.size or 0)
		end
	end
	return out, size
end

local function setMessage(text, c)
	message = text
	messageColor = c or C_MUTED
end

local function load()
	A.fetch(function(l, err, why)
		if not root then
			return
		end
		if not l then
			loadError = err
			setMessage(why == "needsgame" and err or (err .. " Check the connection and open this screen again."), C_BAD)
			refresh()
			return
		end
		-- the game's own pieces first, then themes, then noteskins
		table.sort(l, function(x, y)
			if (x.builtin and 1 or 0) ~= (y.builtin and 1 or 0) then
				return x.builtin and true or false
			end
			if x.kind ~= y.kind then
				return x.kind == "theme"
			end
			return x.name:lower() < y.name:lower()
		end)
		list = l
		for _, a in ipairs(list) do
			ticked[a.id] = a.status == "update"
		end
		local n = A.updates(list)
		if checkout then
			setMessage("Source checkout: addons can't be installed here, update with git.", C_WARN)
		elseif n > 0 then
			setMessage(n .. (n == 1 and " update is" or " updates are") .. " ticked. Enter installs them.", C_WARN)
		else
			setMessage("Everything you have is up to date. Tick an addon to install it.", C_MUTED)
		end
		refresh()
	end)
	A.latestGame(function(v)
		gameLatest = v or false
		refresh()
	end)
end

local function gameVersion()
	return ResExtensaVersion or getThemeVersion()
end

local function gameHasUpdate()
	return gameLatest and A.newer(gameLatest, gameVersion())
end

local function toggle(i)
	local a = list and list[i]
	if busy or not a then
		return
	end
	if not canTick(a) then
		SCREENMAN:PlayInvalidSound()
		return
	end
	ticked[a.id] = not ticked[a.id]
	refresh()
end

local function close()
	if busy then
		return
	end
	SCREENMAN:set_input_redirected(PLAYER_1, false)
	SCREENMAN:GetTopScreen():Cancel()
end

local function install()
	if busy or not list then
		return
	end
	if checkout then
		SCREENMAN:PlayInvalidSound()
		return
	end
	local todo = tickedList()
	if #todo == 0 then
		SCREENMAN:PlayInvalidSound()
		setMessage("Nothing is ticked.", C_WARN)
		refresh()
		return
	end
	busy = true
	local done, failed = 0, {}
	local i = 0
	local function nextOne()
		i = i + 1
		local a = todo[i]
		if not a then
			busy = false
			root:SetUpdateFunction(nil)
			for _, x in ipairs(list) do
				x.status = A.status(x)
				ticked[x.id] = false
			end
			if #failed > 0 then
				setMessage(done .. " installed, " .. #failed .. " failed: " .. table.concat(failed, "; ")
					.. ". Logs/update.log has the details.", C_BAD)
			else
				setMessage(done .. " installed. Restart the game to use "
					.. (done == 1 and "it" or "them") .. " (R or the Restart button).", C_GOOD)
			end
			installedAny = installedAny or done > 0
			refresh()
			return
		end
		setMessage("Downloading " .. a.name .. " (" .. i .. " of " .. #todo .. ")...", C_ACCENT)
		refresh()
		A.install(a, function(ok, why)
			if ok then
				done = done + 1
			else
				failed[#failed + 1] = a.name .. ": " .. tostring(why)
			end
			nextOne()
		end)
	end
	root:SetUpdateFunction(function()
		local now, total = DLMAN:BMSUpdateProgress()
		local a = todo[i]
		if a and total and total > 0 then
			setMessage(string.format("Downloading %s (%d of %d): %s / %s", a.name, i, #todo, mb(now), mb(total)), C_ACCENT)
			root:GetChild("Message"):playcommand("Refresh")
		end
	end)
	nextOne()
end

local function restart()
	if busy then
		return
	end
	setMessage("Restarting...", C_ACCENT)
	refresh()
	root:sleep(0.3):queuecommand("Restart")
end

local function move(d)
	if not list or #list == 0 then
		return
	end
	sel = math.max(1, math.min(#list, sel + d))
	if sel <= scroll then
		scroll = sel - 1
	elseif sel > scroll + ROWS then
		scroll = sel - ROWS
	end
	refresh()
end

-- clickable areas
local hits = {}
local function addHit(actor, fn)
	hits[#hits + 1] = { actor = actor, fn = fn }
end

local function input(event)
	local b = event.DeviceInput.button
	if event.type == "InputEventType_Release" then
		return true
	end
	local first = event.type == "InputEventType_FirstPress"
	if b == "DeviceButton_left mouse button" then
		if first then
			for _, h in ipairs(hits) do
				if h.actor:GetVisible() and isOver(h.actor) then
					h.fn()
					break
				end
			end
		end
	elseif b == "DeviceButton_mousewheel up" then
		move(-1)
	elseif b == "DeviceButton_mousewheel down" then
		move(1)
	elseif b == "DeviceButton_escape" or b == "DeviceButton_right mouse button" or event.button == "Back" then
		if first then
			close()
		end
	elseif b == "DeviceButton_up" or event.button == "MenuUp" or event.button == "Up" then
		move(-1)
	elseif b == "DeviceButton_down" or event.button == "MenuDown" or event.button == "Down" then
		move(1)
	elseif b == "DeviceButton_space" then
		if first then
			toggle(sel)
		end
	elseif b == "DeviceButton_enter" or b == "DeviceButton_KP enter" or event.button == "Start" then
		if first then
			install()
		end
	elseif first and (event.charNoModifiers or ""):lower() == "r" and installedAny then
		restart()
	elseif first and (event.charNoModifiers or ""):lower() == "g" and gameHasUpdate() then
		A.openGameUpdate()
	end
	return true
end

local function txt()
	return LoadFont("Common Normal")
end

local t = Def.ActorFrame {
	InitCommand = function(self)
		root = self
		self:Center()
	end,
	BeginCommand = function(self)
		SCREENMAN:set_input_redirected(PLAYER_1, true)
		SCREENMAN:GetTopScreen():AddInputCallback(input)
		load()
		self:playcommand("Refresh")
	end,
	OffCommand = function(self)
		root = nil
	end,
	RestartCommand = function(self)
		if not A.restart() then
			setMessage("The game couldn't restart itself: close it and start it again.", C_BAD)
			refresh()
		end
	end,
	-- hover highlight
	OnCommand = function(self)
		self:diffusealpha(0):decelerate(0.15):diffusealpha(1)
		local last = 0
		self:GetChild("Hover"):SetUpdateFunction(function()
			local now = GetTimeSinceStart()
			if now - last > 0.08 then
				last = now
				self:playcommand("Hover")
			end
		end)
	end,
	Def.ActorFrame { Name = "Hover" },
	Def.Quad {
		InitCommand = function(self)
			self:zoomto(SCREEN_WIDTH, SCREEN_HEIGHT):diffuse(color("0,0,0,0.75"))
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:zoomto(W, H):diffuse(C_PANEL)
		end,
	},
	-- bms1.6: the window's bevel and its caption strip
	vgEdges(-W / 2, -H / 2, W, H, false),
	Def.Quad {
		InitCommand = function(self)
			self:zoomto(W - 4, 32):y(-H / 2 + 18):diffuse(rxColor("title"))
		end,
	},
	txt() .. {
		InitCommand = function(self)
			self:xy(-W / 2 + 16, -H / 2 + 18):halign(0):zoom(0.5):diffuse(C_TEXT):settext("UPDATES & ADDONS")
		end,
	},
	txt() .. {
		InitCommand = function(self)
			self:xy(W / 2 - 16, -H / 2 + 18):halign(1):zoom(0.32):diffuse(C_MUTED)
			self:settext("Up / Down pick     Space tick     Enter install     Esc back")
		end,
	},
	-- the game itself
	Def.Quad {
		Name = "GameRow",
		InitCommand = function(self)
			self:xy(0, -H / 2 + 52):zoomto(W - 24, 36):diffuse(C_ROW)
			addHit(self, function()
				if gameHasUpdate() then
					A.openGameUpdate()
				end
			end)
		end,
		HoverCommand = function(self)
			self:diffuse(gameHasUpdate() and isOver(self) and rxColor("select") or C_ROW)
		end,
	},
	txt() .. {
		InitCommand = function(self)
			self:xy(-W / 2 + 28, -H / 2 + 46):halign(0):zoom(0.42):diffuse(C_TEXT)
		end,
		RefreshCommand = function(self)
			self:settext("res extensa " .. gameVersion() .. "  (the game)")
		end,
	},
	txt() .. {
		InitCommand = function(self)
			self:xy(-W / 2 + 28, -H / 2 + 60):halign(0):zoom(0.32)
		end,
		RefreshCommand = function(self)
			if gameLatest == nil then
				self:settext("Checking GitHub for a new release..."):diffuse(C_MUTED)
			elseif gameLatest == false then
				self:settext("GitHub didn't answer."):diffuse(C_MUTED)
			elseif gameHasUpdate() then
				self:settext(gameLatest .. " is out: G or click here to update the game (the updater picks a quick or full update)"):diffuse(C_WARN)
			else
				self:settext("Up to date"):diffuse(C_GOOD)
			end
		end,
	},
}

-- addon rows
for r = 1, ROWS do
	local y = TOP + (r - 1) * ROW_H + ROW_H / 2
	local function item()
		return list and list[scroll + r]
	end
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:xy(0, y):zoomto(W - 24, ROW_H - 4)
			addHit(self, function()
				if item() then
					sel = scroll + r
					toggle(sel)
				end
			end)
		end,
		RefreshCommand = function(self)
			self:visible(item() ~= nil)
			self:diffuse(scroll + r == sel and rxColor("select") or C_ROW)
		end,
		HoverCommand = function(self)
			if item() then
				self:diffusealpha(isOver(self) and 1 or (scroll + r == sel and 1 or 0.85))
			end
		end,
	}
	-- tick box
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:xy(-W / 2 + 34, y):zoomto(14, 14)
		end,
		RefreshCommand = function(self)
			local a = item()
			self:visible(a ~= nil)
			if a then
				self:diffuse(ticked[a.id] and C_ACCENT or (canTick(a) and C_MUTED or C_LINE))
			end
		end,
	}
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:xy(-W / 2 + 34, y):zoomto(10, 10):diffuse(C_ROW)
		end,
		RefreshCommand = function(self)
			local a = item()
			self:visible(a ~= nil and not ticked[a.id])
		end,
	}
	t[#t + 1] = txt() .. {
		InitCommand = function(self)
			self:xy(-W / 2 + 52, y - 7):halign(0):zoom(0.42):diffuse(C_TEXT):maxwidth((W * 0.5) / 0.42)
		end,
		RefreshCommand = function(self)
			local a = item()
			self:visible(a ~= nil)
			if a then
				local kind = a.kind == "theme" and "theme" or "noteskin"
				self:settext(a.name .. "   " .. kind .. (a.builtin and ", comes with the game" or ""))
			end
		end,
	}
	t[#t + 1] = txt() .. {
		InitCommand = function(self)
			self:xy(-W / 2 + 52, y + 8):halign(0):zoom(0.3):maxwidth((W - 160) / 0.3)
		end,
		RefreshCommand = function(self)
			local a = item()
			self:visible(a ~= nil)
			if a then
				local s, c = statusText(a)
				self:settext(s):diffuse(c)
			end
		end,
	}
	t[#t + 1] = txt() .. {
		InitCommand = function(self)
			self:xy(W / 2 - 28, y):halign(1):zoom(0.34):diffuse(C_MUTED)
		end,
		RefreshCommand = function(self)
			local a = item()
			self:visible(a ~= nil)
			if a then
				self:settext(mb(a.size))
			end
		end,
	}
end

-- scroll hint
t[#t + 1] = txt() .. {
	InitCommand = function(self)
		self:xy(0, TOP + ROWS * ROW_H + 4):zoom(0.3):diffuse(C_MUTED)
	end,
	RefreshCommand = function(self)
		local n = list and #list or 0
		self:visible(n > ROWS)
		self:settext(string.format("%d-%d of %d   (scroll for more)", scroll + 1, math.min(n, scroll + ROWS), n))
	end,
}

-- what's happening
t[#t + 1] = txt() .. {
	Name = "Message",
	InitCommand = function(self)
		self:xy(-W / 2 + 16, H / 2 - 52):halign(0):zoom(0.36):maxwidth((W - 32) / 0.36)
	end,
	RefreshCommand = function(self)
		self:settext(message):diffuse(messageColor)
	end,
}

-- buttons
do
	local buttons = {
		{
			label = function()
				local l, size = tickedList()
				return #l > 0 and string.format("Enter  Install %d (%s)", #l, mb(size)) or "Enter  Install"
			end,
			fn = install,
			main = function() return not busy and #tickedList() > 0 end,
		},
		{
			label = function() return "R  Restart game" end,
			fn = restart,
			main = function() return installedAny and not busy end,
			shown = function() return installedAny end,
		},
		{ label = function() return "Esc  Back" end, fn = close },
	}
	local bw, bg, bh = 170, 10, 24
	local y = H / 2 - 22
	for i, b in ipairs(buttons) do
		local x = W / 2 - 16 - (#buttons - i) * (bw + bg) - bw / 2
		t[#t + 1] = Def.Quad {
			InitCommand = function(self)
				self:xy(x, y):zoomto(bw, bh)
				addHit(self, b.fn)
			end,
			RefreshCommand = function(self)
				self:visible(not b.shown or b.shown())
				self:diffuse(b.main and b.main() and C_ACCENT or C_LINE)
			end,
			HoverCommand = function(self)
				self:diffusealpha(isOver(self) and 1 or 0.8)
			end,
		}
		t[#t + 1] = txt() .. {
			InitCommand = function(self)
				self:xy(x, y):zoom(0.36):maxwidth((bw - 10) / 0.36)
			end,
			RefreshCommand = function(self)
				self:visible(not b.shown or b.shown())
				self:settext(b.label())
				self:diffuse(b.main and b.main() and C_DARK or C_TEXT)
			end,
		}
	end
end

t[#t + 1] = LoadActor("_cursor")
return t
