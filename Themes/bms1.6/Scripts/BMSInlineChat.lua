-- A chat box inside a screen (the multiplayer room view and the lobby), next
-- to the chat panel that T opens elsewhere. The screen sets
-- BMSInlineChatInput to a function that calls BMSInlineChat.handle with the
-- channel it shows; the chat overlay (BGAnimations/ScreenBMSChat overlay.lua)
-- hands it every key first, so the screen under it gets nothing while you type.
--   T or a click on the box  start typing      Enter  send      Esc  stop
-- Changes come as the BMSInlineChatChanged message.

BMSInlineChat = BMSInlineChat or {}
local IC = BMSInlineChat
IC.active = false
IC.text = ""

local function changed()
	MESSAGEMAN:Broadcast("BMSInlineChatChanged")
end

function IC.start()
	IC.active = true
	changed()
end

function IC.stop()
	IC.active = false
	IC.text = ""
	changed()
end

local function ctrl()
	return INPUTFILTER:IsBeingPressed("left ctrl") or INPUTFILTER:IsBeingPressed("right ctrl")
end

-- true when the key was taken. channel: BMSChat's key of the channel the box
-- writes to ("" = #Global, BMSChat.ROOM = the multiplayer room)
function IC.handle(event, channel)
	local C = BMSChat
	if not C then
		return false
	end
	local b = event.DeviceInput.button or ""
	local press = event.type == "InputEventType_FirstPress"
	local pressOrRepeat = press or event.type == "InputEventType_Repeat"
	if b:find("^DeviceButton_F%d") or event.DeviceInput.is_mouse then
		return false
	end
	if not IC.active then
		if press and b == "DeviceButton_t" and not ctrl() and not SCREENMAN:get_input_redirected(PLAYER_1) then
			IC.start()
			return true
		end
		return false
	end
	if not pressOrRepeat then
		return true
	end
	if b == "DeviceButton_escape" then
		IC.stop()
		return true
	elseif b == "DeviceButton_enter" or b == "DeviceButton_KP enter" then
		local text = IC.text
		IC.text = ""
		if text ~= "" then
			if C.current ~= channel then
				C.open(channel)
			end
			C.submit(text)
		else
			IC.active = false
		end
	elseif b == "DeviceButton_backspace" then
		local rest = IC.text:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
		IC.text = #rest < #IC.text and rest or IC.text:sub(1, -2)
	elseif b == "DeviceButton_delete" then
		IC.text = ""
	elseif ctrl() and b == "DeviceButton_v" then
		local clip = Arch and Arch.getClipboard and Arch.getClipboard() or ""
		IC.text = C.toUTF8(IC.text .. clip, 300)
	elseif b == "DeviceButton_space" then
		IC.text = IC.text .. " "
	elseif not ctrl() and event.char and event.char:find("^[%w%p ]$") then
		if #IC.text < 300 then
			IC.text = IC.text .. event.char
		end
	end
	changed()
	return true
end

-- the last messages of a channel as display lines: {text, from} (from = nil for notices)
function IC.messages(channel, n)
	local C = BMSChat
	local ch = C and C.channels and C.channels[channel]
	local msgs = ch and ch.msgs or {}
	local out = {}
	for i = math.max(1, #msgs - n + 1), #msgs do
		local m = msgs[i]
		if m.info or (m.from or "") == "" then
			out[#out + 1] = {text = m.body or ""}
		else
			out[#out + 1] = {text = (m.from or "?") .. "  " .. (m.body or ""), from = m.from}
		end
	end
	return out
end

-- the box as actors, in the frame it is put in (1920x1080 px): messages
-- newest at the bottom, wrapped to the width, the input line under them.
-- channel() gives the channel key (read on every refresh). style (optional,
-- for themes other than Res Extensa): {font, em (the font's size in px at
-- zoom 1), text, notice, dim, frame, accent, caret, typed}
function IC.panel(x, y, w, h, channel, style)
	local st = style or {}
	local FONT = st.font or (rxFont and rxFont.normal) or "Common Normal"
	local EM = st.em or 24
	local N = 14
	local PX = 16
	local z = PX / EM
	local BOXH = 44
	local LIME = st.accent or color("#d4ff3a")
	local TEXTC = st.text or color("#ededed")
	local NOTICE = st.notice or color("#8a8a8a")
	local HINT = st.dim or color("#5a5a5a")
	local FRAMEC = st.frame or color("#333333")
	local TYPED = st.typed or color("#ffffff")
	local CARET = st.caret or LIME
	local f = Def.ActorFrame {
		Name = "InlineChat",
		BeginCommand = function(self)
			self:playcommand("ChatRefresh")
		end,
		BMSChatUpdatedMessageCommand = function(self)
			self:playcommand("ChatRefresh")
		end,
		BMSInlineChatChangedMessageCommand = function(self)
			self:playcommand("ChatRefresh")
		end,
		ChatRefreshCommand = function(self)
			local list = IC.messages(channel(), N)
			local bottom = y + h - BOXH - 14
			local k = #list
			for i = N, 1, -1 do
				local a = self:GetChild("M" .. i)
				local m = list[k]
				k = k - 1
				a:ClearAttributes()
				if not m or bottom < y then
					a:visible(false)
				else
					a:visible(true):settext(m.text)
					if m.from then
						a:diffuse(TEXTC)
						a:AddAttribute(0, {Length = #m.from, Diffuse = LIME})
					else
						a:diffuse(NOTICE)
					end
					local hh = a:GetZoomedHeight()
					if bottom - hh < y then
						-- no room left above: older messages stay hidden
						a:visible(false)
						bottom = y - 1
					else
						a:y(bottom)
						bottom = bottom - hh - 6
					end
				end
			end
			local none = self:GetChild("None")
			none:visible(#list == 0)
			local box = self:GetChild("Text")
			local frameC = IC.active and LIME or FRAMEC
			for _, side in ipairs({"BT", "BB", "BL", "BR"}) do
				self:GetChild(side):diffuse(frameC)
			end
			if IC.active then
				box:settext(IC.text):diffuse(TYPED)
				-- the start of a long line scrolls out on the left
				while box:GetZoomedWidth() > w - 40 and #box:GetText() > 0 do
					box:settext(box:GetText():sub(2))
				end
				self:GetChild("Caret"):visible(true):x(x + 14 + box:GetZoomedWidth() + 1)
			else
				box:settext("T to chat   ·   Enter to send   ·   /help"):diffuse(HINT)
				self:GetChild("Caret"):visible(false)
			end
		end,
		LoadFont(FONT) .. {
			Name = "None",
			InitCommand = function(self)
				self:halign(0):valign(0):xy(x, y):zoom(z):diffuse(HINT):settext("No messages yet.")
			end,
		},
		Def.Quad {Name = "BT", InitCommand = function(self) self:halign(0):valign(0):xy(x, y + h - BOXH):zoomto(w, 1) end},
		Def.Quad {Name = "BB", InitCommand = function(self) self:halign(0):valign(0):xy(x, y + h - 1):zoomto(w, 1) end},
		Def.Quad {Name = "BL", InitCommand = function(self) self:halign(0):valign(0):xy(x, y + h - BOXH):zoomto(1, BOXH) end},
		Def.Quad {Name = "BR", InitCommand = function(self) self:halign(0):valign(0):xy(x + w - 1, y + h - BOXH):zoomto(1, BOXH) end},
		LoadFont(FONT) .. {
			Name = "Text",
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(x + 14, y + h - BOXH / 2):zoom(15 / EM)
			end,
		},
		Def.Quad {
			Name = "Caret",
			InitCommand = function(self)
				local c1, c0 = {CARET[1], CARET[2], CARET[3], 1}, {CARET[1], CARET[2], CARET[3], 0}
				self:halign(0):valign(0.5):xy(x + 14, y + h - BOXH / 2):zoomto(2, 20):diffuse(CARET)
					:diffuseblink():effectcolor1(c1):effectcolor2(c0):effectperiod(1):visible(false)
			end,
		},
	}
	for i = 1, N do
		f[#f + 1] = LoadFont(FONT) .. {
			Name = "M" .. i,
			InitCommand = function(self)
				-- valign 1: y is the bottom of the (wrapped) message
				self:halign(0):valign(1):x(x):zoom(z):wrapwidthpixels(w / z):visible(false)
			end,
		}
	end
	return f
end

-- true when (mx, my) in the frame's px is on the input line of a panel at x, y, w, h
function IC.onBox(mx, my, x, y, w, h)
	return mx >= x and mx <= x + w and my >= y + h - 44 and my <= y + h
end
