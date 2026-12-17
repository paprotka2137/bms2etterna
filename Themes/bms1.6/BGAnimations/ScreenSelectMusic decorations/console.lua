-- bms1.6 addon: a drop-down console in song select (user asked 2026-12-16),
-- like the ~ console of the old shooters. The ` / ~ key opens and closes it.
-- Commands: help, clear, rate <x>, random, gauge <name>, find <text>,
-- status, close. Off in Player Options (Console).
if not hideMSD() then
	return Def.ActorFrame {}
end
local pc = playerConfig:get_data(pn_to_profile_slot(PLAYER_1))
if pc.Console == false then
	return Def.ActorFrame {}
end

local s = ecfnScale()
local H = 420           -- band height in 1080 space
local LH = 26           -- line height
local ROWS = 13         -- log rows shown
local open = false
local typing = ""
local log = {}
local history = {}
local histPos = nil
local f
local F -- the frame's actor (f is only its definition)

local function push(text, kind)
	log[#log + 1] = {text, kind or "text"}
	while #log > 200 do
		table.remove(log, 1)
	end
end

local function redraw()
	MESSAGEMAN:Broadcast("BMS16Console")
end

local function wheel()
	local top = SCREENMAN:GetTopScreen()
	return top and top.GetMusicWheel and top:GetMusicWheel() or nil
end

local function fmtRate(r)
	return (string.format("%.2f", r):gsub("0$", "")) .. "x"
end

local commands
commands = {
	help = {"list the commands", function()
		local names = {}
		for k in pairs(commands) do
			names[#names + 1] = k
		end
		table.sort(names)
		for _, k in ipairs(names) do
			push(string.format("  %-8s %s", k, commands[k][1]), "muted")
		end
	end},
	clear = {"clear the console", function()
		log = {}
	end},
	close = {"close the console (or press ~)", function()
		F:playcommand("Toggle")
	end},
	rate = {"rate <0.7 .. 3.0>  set the music rate", function(arg)
		local r = tonumber(arg)
		if not r then
			push("rate is " .. fmtRate(getCurRateValue()), "text")
			return
		end
		r = math.floor(math.min(math.max(r, 0.7), 3.0) * 20 + 0.5) / 20
		GAMESTATE:GetSongOptionsObject("ModsLevel_Preferred"):MusicRate(r)
		GAMESTATE:GetSongOptionsObject("ModsLevel_Song"):MusicRate(r)
		GAMESTATE:GetSongOptionsObject("ModsLevel_Current"):MusicRate(r)
		MESSAGEMAN:Broadcast("CurrentRateChanged")
		push("rate set to " .. fmtRate(r), "accent")
	end},
	random = {"jump to a random song in the list", function()
		local w = wheel()
		local songs = w and w:GetSongs() or {}
		if #songs == 0 then
			push("no songs in the list", "bad")
			return
		end
		local song = songs[math.random(#songs)]
		if w:SelectSong(song) then
			push("random: " .. song:GetDisplayMainTitle(), "accent")
		else
			push("random: that song is filtered out, try again", "bad")
		end
	end},
	gauge = {"gauge <easy|normal|hard|exhard|death>", function(arg)
		if not arg or arg == "" then
			push("gauge is " .. getBMSOptionName("Gauge"), "text")
			return
		end
		arg = arg:lower():gsub("[%s%-_]", "")
		for i = 1, 5 do
			local name = getBMSOptionName("Gauge", i)
			if name and name:lower():gsub("[%s%-_]", ""):find("^" .. arg) then
				changeBMSOption("Gauge", i - getBMSOption("Gauge"))
				push("gauge set to " .. getBMSOptionName("Gauge"), "accent")
				return
			end
		end
		push("unknown gauge: " .. arg, "bad")
	end},
	find = {"find <text>  search the song list (find with no text clears)", function(arg)
		local w = wheel()
		if not w then
			return
		end
		w:SongSearch(arg or "")
		push(arg and arg ~= "" and ("searching for \"" .. arg .. "\"") or "search cleared", "accent")
	end},
	status = {"show the selected chart and options", function()
		local song = GAMESTATE:GetCurrentSong()
		local st = GAMESTATE:GetCurrentSteps()
		if song then
			push(song:GetDisplayMainTitle() .. "  /  " .. song:GetDisplayArtist(), "text")
		end
		if st then
			push(string.format("  level %s   notes %d   %s", tostring(st:GetMeter()), st:GetRadarValues(PLAYER_1):GetValue("RadarCategory_Notes"), ToEnumShortString(st:GetStepsType())), "muted")
		end
		push(string.format("  rate %s   gauge %s", fmtRate(getCurRateValue()), getBMSOptionName("Gauge")), "muted")
	end},
}

local function run(line)
	line = line:gsub("^%s+", ""):gsub("%s+$", "")
	if line == "" then
		return
	end
	push("] " .. line, "echo")
	history[#history + 1] = line
	histPos = nil
	local cmd, arg = line:match("^(%S+)%s*(.*)$")
	local c = commands[cmd:lower()]
	if not c then
		push("Unknown command \"" .. cmd .. "\". Type help.", "bad")
		return
	end
	local ok, err = pcall(c[2], arg ~= "" and arg or nil)
	if not ok then
		push("error: " .. tostring(err), "bad")
	end
end

local function isToggleKey(event)
	local b = event.DeviceInput.button
	return b == "DeviceButton_`" or b == "DeviceButton_~" or event.char == "`" or event.char == "~"
end

local function input(event)
	if event.type == "InputEventType_Release" or event.DeviceInput.is_mouse then
		return false
	end
	local press = event.type == "InputEventType_FirstPress"
	if not open then
		if press and isToggleKey(event) and not SCREENMAN:get_input_redirected(PLAYER_1) then
			F:playcommand("Toggle")
			return true
		end
		return false
	end
	local b = event.DeviceInput.button
	if press and (isToggleKey(event) or b == "DeviceButton_escape") then
		F:playcommand("Toggle")
	elseif press and (b == "DeviceButton_enter" or b == "DeviceButton_KP enter") then
		local line = typing
		typing = ""
		run(line)
	elseif b == "DeviceButton_backspace" then
		typing = typing:sub(1, -2)
	elseif press and b == "DeviceButton_up" and #history > 0 then
		histPos = math.max(1, (histPos or #history + 1) - 1)
		typing = history[histPos]
	elseif press and b == "DeviceButton_down" and histPos then
		histPos = histPos + 1
		if histPos > #history then
			histPos = nil
			typing = ""
		else
			typing = history[histPos]
		end
	elseif press and b == "DeviceButton_tab" then
		-- complete the command name
		for k in pairs(commands) do
			if typing ~= "" and k:find("^" .. typing:lower():gsub("%p", "%%%0")) then
				typing = k .. " "
				break
			end
		end
	elseif event.char and event.char:find("^[%w%p ]$") and #typing < 80 then
		typing = typing .. event.char
	end
	redraw()
	return true
end

f = Def.ActorFrame {
	InitCommand = function(self)
		F = self
		self:xy((SCREEN_WIDTH - 1920 * s) / 2, -H * s):zoom(s):visible(false)
	end,
	OnCommand = function(self)
		push("Console ready. Type help for the commands, ~ closes it.", "muted")
		SCREENMAN:GetTopScreen():AddInputCallback(input)
	end,
	OffCommand = function(self)
		if open then
			SCREENMAN:set_input_redirected(PLAYER_1, false)
		end
	end,
	ToggleCommand = function(self)
		open = not open
		SCREENMAN:set_input_redirected(PLAYER_1, open)
		self:stoptweening()
		if open then
			self:visible(true):decelerate(0.15):y(0)
		else
			self:accelerate(0.12):y(-H * s):queuecommand("Hide")
		end
		redraw()
	end,
	HideCommand = function(self)
		if not open then
			self:visible(false)
		end
	end,
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(-960, 0):zoomto(1920 * 2, H):diffuse(rxColor("shadow")):diffusealpha(0.94)
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(-960, H - 2):zoomto(1920 * 2, 2):diffuse(rxColor("line2"))
		end,
	},
	vgField(20, H - 52, 1880, 38),
	LoadFont(rxFont.normal) .. {
		Name = "Input",
		InitCommand = function(self)
			local z = rxZoom(rxFont.normal, 18)
			self:halign(0):valign(0.5):xy(34, H - 33):zoom(z):maxwidth(1840 / z):diffuse(rxColor("white"))
		end,
		BMS16ConsoleMessageCommand = function(self)
			self:settext("] " .. typing .. "_")
		end,
	},
	LoadFont(rxFont.normal) .. {
		InitCommand = function(self)
			self:halign(1):valign(0.5):xy(1890, 18):zoom(rxZoom(rxFont.normal, 14)):diffuse(rxColor("dim"))
			self:settext("bms1.6 console")
		end,
	},
}
local colors = {text = "text", muted = "muted", accent = "accent", echo = "white", bad = "pr"}
for i = 1, ROWS do
	f[#f + 1] = LoadFont(rxFont.normal) .. {
		InitCommand = function(self)
			local z = rxZoom(rxFont.normal, 17)
			self:halign(0):valign(0.5):xy(34, H - 66 - (ROWS - i) * LH):zoom(z):maxwidth(1840 / z)
		end,
		BMS16ConsoleMessageCommand = function(self)
			local l = log[#log - ROWS + i]
			self:settext(l and l[1] or "")
			local c = l and colors[l[2]] or "text"
			local ok, col = pcall(rxColor, c)
			self:diffuse(ok and col or rxColor("text"))
		end,
	}
end
return f
