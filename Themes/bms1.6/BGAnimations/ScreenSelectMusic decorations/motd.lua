-- bms1.6 addon: the message of the day (user asked 2026-12-16). Once per
-- game start, the first time the song select opens, a window like an old
-- game's MOTD panel: the date, the rivals who passed you on a chart (from the
-- ranking site, like the Rivals window), your rival count and a chart of the
-- day picked from your songs by the date. Any key or OK closes it. Off in
-- Player Options (Message of the Day).
if not hideMSD() or BMS16MotdShown then
	return Def.ActorFrame {}
end
local pc = playerConfig:get_data(pn_to_profile_slot(PLAYER_1))
if pc.MessageOfTheDay == false then
	return Def.ActorFrame {}
end
BMS16MotdShown = true
-- the chart browser takes no clicks while this is up (browser.lua)
BMS16MotdOpen = true

local s = ecfnScale()
local WX, WY, WW, WH = 560, 250, 800, 500
local lines = {}
local open = true

local function split(str, sep)
	local out, start = {}, 1
	while true do
		local i = str:find(sep, start, true)
		if not i then
			out[#out + 1] = str:sub(start)
			return out
		end
		out[#out + 1] = str:sub(start, i - 1)
		start = i + #sep
	end
end

-- the chart of the day: the same one all day, from the songs with 7k charts
local function chartOfTheDay()
	local songs = SONGMAN:GetAllSongs()
	if #songs == 0 then
		return nil
	end
	local d = tonumber(os.date("%Y%m%d")) or 0
	for k = 0, 40 do
		local song = songs[(d * 7919 + k * 104729) % #songs + 1]
		for _, st in ipairs(song:GetAllSteps()) do
			if st:GetStepsType() == "StepsType_Kb7_Single" then
				return song, st
			end
		end
	end
	return nil
end

local function build(passed, rivals)
	lines = {}
	if rivals then
		lines[#lines + 1] = {string.format("You have %d rival%s on the ranking site.", rivals, rivals == 1 and "" or "s"), "text"}
	end
	if passed and #passed > 0 then
		lines[#lines + 1] = {string.format("%d chart%s where a rival is ahead of you:", #passed, #passed == 1 and "" or "s"), "accent"}
		for i = 1, math.min(3, #passed) do
			local p = passed[i]
			lines[#lines + 1] = {string.format("   %s on %s %s  (EX %d vs your %d)", p.rival, p.title, p.lv, p.them, p.me), "text"}
		end
	elseif passed then
		lines[#lines + 1] = {"No rival is ahead of you on any chart.", "text"}
	end
	local song, st = chartOfTheDay()
	if song then
		lines[#lines + 1] = {"Chart of the day:", "accent"}
		local lamp = getBestBMSLamp and getBestBMSLamp(st:GetChartKey()) or nil
		lines[#lines + 1] = {string.format("   %s  ·  %s%s", song:GetDisplayMainTitle(), song:GetDisplayArtist(), lamp and lamp > 0 and "" or "  (not played yet)"), "text"}
	end
	if #lines == 0 then
		lines[#lines + 1] = {"Log in to the ranking site to see your rivals here.", "muted"}
	end
	MESSAGEMAN:Broadcast("BMS16Motd")
end

local function load()
	local logged = BMSRanking ~= nil and BMSRanking.loggedIn ~= nil and BMSRanking.loggedIn()
	if not logged or not DLMAN.BMSRequest then
		build(nil, nil)
		return
	end
	local passed, rivals
	local pending = 2
	local function done()
		pending = pending - 1
		if pending == 0 then
			build(passed, rivals)
		end
	end
	local function req(op, onLines)
		DLMAN:BMSRequest("POST", "/api/game/chat/rival", {op = op, name = ""}, function(status, body)
			if status == 200 then
				local ls = {}
				for _, l in ipairs(split((body or ""):gsub("\r", ""), "\n")) do
					if l ~= "" then
						ls[#ls + 1] = split(l, "\t")
					end
				end
				if ls[1] and ls[1][1] == "OK" then
					onLines(ls)
				end
			end
			done()
		end)
	end
	req("beaten", function(ls)
		passed = {}
		for i = 2, #ls do
			local f = ls[i]
			if f[1] == "B" then
				passed[#passed + 1] = {rival = f[2] or "?", title = f[4] or "", lv = f[5] or "", them = tonumber(f[7]) or 0, me = tonumber(f[8]) or 0}
			end
		end
	end)
	req("list", function(ls)
		rivals = #ls - 1
	end)
end

local f
local F -- the frame's actor (f is only its definition)
local function close()
	if open then
		open = false
		BMS16MotdOpen = false
		F:stoptweening():linear(0.15):diffusealpha(0):queuecommand("Hide")
	end
end

f = Def.ActorFrame {
	InitCommand = function(self)
		F = self
		self:xy(ecfnOX(), ecfnOY()):zoom(s):diffusealpha(0)
	end,
	OnCommand = function(self)
		build(nil, nil)
		load()
		self:sleep(0.3):linear(0.15):diffusealpha(1)
		SCREENMAN:GetTopScreen():AddInputCallback(function(event)
			if open and event.type == "InputEventType_FirstPress" and not tostring(event.DeviceInput.button):find("mouse") then
				close()
			end
			return false
		end)
	end,
	HideCommand = function(self)
		self:visible(false)
	end,
	-- a dim over the screen behind the window
	Def.Quad {
		InitCommand = function(self)
			self:xy(960, 540):zoomto(1920 * 2, 1080):diffuse(color("0,0,0,0.45"))
		end,
	},
	vgWindow(WX, WY, WW, WH, "Message of the day", 30, 16),
	vgField(WX + 14, WY + 44, WW - 28, WH - 110),
	LoadFont(rxFont.bold) .. {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(WX + 34, WY + 62):zoom(rxZoom(rxFont.bold, 24)):diffuse(rxColor("white"))
			self:settext(os.date("%A, %d %B"))
		end,
	},
	vgButtonFace(WX + WW - 150, WY + WH - 52, 130, 38, true),
	LoadFont(rxFont.semibold) .. {
		InitCommand = function(self)
			self:xy(WX + WW - 85, WY + WH - 33):zoom(rxZoom(rxFont.semibold, 17)):settext("OK"):diffuse(rxColor("accent"))
		end,
	},
	rxClick(WX + WW - 150, WY + WH - 52, 130, 38, function(event)
		if event == "DeviceButton_left mouse button" then
			close()
		end
	end),
	LoadFont(rxFont.normal) .. {
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(WX + 20, WY + WH - 33):zoom(rxZoom(rxFont.normal, 14)):diffuse(rxColor("muted"))
			self:settext("any key closes this")
		end,
	},
}
for i = 1, 8 do
	f[#f + 1] = LoadFont(rxFont.normal) .. {
		InitCommand = function(self)
			local z = rxZoom(rxFont.normal, 17)
			self:halign(0):valign(0):xy(WX + 34, WY + 104 + (i - 1) * 32):zoom(z):maxwidth((WW - 70) / z)
		end,
		BMS16MotdMessageCommand = function(self)
			local l = lines[i]
			self:settext(l and l[1] or ""):diffuse(rxColor(l and l[2] or "text"))
		end,
	}
end
return f
