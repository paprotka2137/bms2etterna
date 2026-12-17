-- profile select, "Poster" look: ink page, white rules, lime accents, the
-- picked profile's name huge on the left (avatar or a lime letter square,
-- 7K rating), every profile as a numbered list on the right. Sizes are in the
-- 1920x1080 space scaled to the screen (ecfnScale / ecfnX).
--
-- The rating is this computer's 7K rating of the profile (BMSSiteRating's
-- local rating: best lamps, Easy / Hard values, Etterna-style aggregate). A
-- profile's scores are read only after it is picked, so the value is the one
-- kept the last time that profile opened the song select
-- (BMSSiteRating.profileRating). The engine's player rating is 0.01 for 7K.

local translated_info = {
	NoProfile = THEME:GetString("GeneralInfo", "NoProfile"),
}

local s = ecfnScale()
local function px(n)
	return n * s
end

local ROW_H = 100
local LIST_X, LIST_W = 1060, 780
local LIST_Y = 176
local VISIBLE = 8

-- every local profile, read once
local profiles = {}
for p = 0, PROFILEMAN:GetNumLocalProfiles() - 1 do
	local profile = PROFILEMAN:GetLocalProfileFromIndex(p)
	local e = {
		id = PROFILEMAN:GetLocalProfileIDFromIndex(p),
		name = profile:GetDisplayName(),
		plays = profile:GetNumTotalSongsPlayed(),
		secs = 0,
	}
	local ok, secs = pcall(function() return profile:GetTotalSessionSeconds() end)
	e.secs = ok and tonumber(secs) or 0
	if BMSSiteRating and BMSSiteRating.profileRating then
		local ok2, r = pcall(BMSSiteRating.profileRating, profile)
		if ok2 and r then
			e.rating = r.rating
			e.clears = r.clears
		end
	end
	profiles[#profiles + 1] = e
end

local sel = 1 -- 1-based picked profile
local top = 1 -- first row shown

local function picked()
	return profiles[sel]
end

local function ratingText(e)
	if e and e.rating then
		return string.format("%.2f", e.rating)
	end
	return "-"
end

local function playTime(secs)
	secs = math.floor(secs or 0)
	local h = math.floor(secs / 3600)
	local m = math.floor((secs % 3600) / 60)
	return string.format("%dh %02dm", h, m)
end

local function avatarOf(e)
	return getAssetPathFromProfileID("avatar", e.id)
end

local function screen()
	return SCREENMAN:GetTopScreen()
end

-- no avatar picked: a lime square with the first letter of the name
-- r3: the avatar always shows (the default "NO AVATAR" picture too), in a
-- lime frame; the letter square is kept for a profile with no picture at all
local function hasAvatar(e)
	local p = e and avatarOf(e)
	return p ~= nil and p ~= ""
end
local function initial(e)
	local n = e and e.name or ""
	local c = n:match("^[%z\1-\127\194-\244][\128-\191]*") or "?"
	return string.upper(c)
end

local ink = color("#0a0a0a")
local t = Def.ActorFrame {}

t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT):diffuse(ink)
	end,
}

-- header and footer (poster look, like the title menu)
t[#t + 1] = rxLabel(rxFont.black, ecfnX(40), ecfnY(50), px(34), 0, "res extensa", rxColor("white"))
t[#t + 1] = rxLabel(rxFont.heavy, ecfnX(1880), ecfnY(50), px(18), 1, "SELECT PROFILE", rxColor("lime"))
t[#t + 1] = rxBox(ecfnX(40), ecfnY(90), ecfnX(1880) - ecfnX(40), px(2), rxColor("white"))
t[#t + 1] = rxBox(ecfnX(40), ecfnY(1030), ecfnX(1880) - ecfnX(40), px(2), rxColor("white"))
t[#t + 1] = rxLabel(rxFont.heavy, ecfnX(40), ecfnY(1054), px(15), 0,
	"GAME MODE  " .. string.upper(GAMESTATE:GetCurrentGame():GetName()), rxColor("muted"))
t[#t + 1] = rxLabel(rxFont.heavy, ecfnX(1880), ecfnY(1054), px(15), 1,
	"UP / DOWN  SELECT     START  DECIDE     BACK  EXIT", rxColor("muted"))

---------------------------------------------------------------------------
-- the picked profile, left: the name is the headline
---------------------------------------------------------------------------
local DX = 96
local AV = 180
local detail = Def.ActorFrame {
	Name = "Detail",
	OnCommand = function(self)
		self:diffusealpha(0):addx(-px(40)):decelerate(0.3):diffusealpha(1):addx(px(40))
	end,
	OffCommand = function(self)
		self:accelerate(0.15):diffusealpha(0)
	end,
}
detail[#detail + 1] = rxLabel(rxFont.heavy, ecfnX(DX), ecfnY(150), px(18), 0, "PLAYER", rxColor("muted"))
-- avatar, or the lime letter square
detail[#detail + 1] = rxBox(ecfnX(DX), ecfnY(180), px(AV), px(AV), rxColor("lime"))
detail[#detail + 1] = Def.ActorFrame {
	LoadFont(rxFont.black) .. {
		Name = "Letter",
		InitCommand = function(self)
			self:xy(ecfnX(DX) + px(AV / 2), ecfnY(180 + AV / 2)):zoom(rxZoom(rxFont.black, px(150))):diffuse(ink)
		end,
		ShowCommand = function(self)
			local e = picked()
			local c = initial(e)
			self:visible(e ~= nil and not hasAvatar(e) and not rxIsWide(c)):settext(c)
		end,
	},
	LoadFont(rxFont.heavy) .. {
		Name = "LetterJ",
		InitCommand = function(self)
			self:xy(ecfnX(DX) + px(AV / 2), ecfnY(180 + AV / 2)):zoom(rxZoom(rxFont.heavy, px(110))):diffuse(ink)
		end,
		ShowCommand = function(self)
			local e = picked()
			local c = initial(e)
			self:visible(e ~= nil and not hasAvatar(e) and rxIsWide(c)):settext(c)
		end,
	},
	Def.Sprite {
		Name = "Avatar",
		InitCommand = function(self)
			self:halign(0):valign(0):xy(ecfnX(DX) + px(6), ecfnY(186))
		end,
		ShowCommand = function(self)
			local e = picked()
			if not e or not hasAvatar(e) then
				self:visible(false)
				return
			end
			self:visible(true):Load(avatarOf(e)):zoomto(px(AV - 12), px(AV - 12))
		end,
	},
}
-- rating next to the square
detail[#detail + 1] = rxLabel(rxFont.heavy, ecfnX(DX + AV + 40), ecfnY(200), px(18), 0, "7K RATING", rxColor("muted"))
detail[#detail + 1] = rxText(rxFont.black, ecfnX(DX + AV + 32), ecfnY(292), px(140), 0, px(620), function()
	return ratingText(picked())
end, function()
	local e = picked()
	return (e and e.rating) and rxColor("lime") or rxColor("dim")
end)

-- the name, huge
detail[#detail + 1] = rxText(rxFont.black, ecfnX(DX - 6), ecfnY(486), px(150), 0, px(860), function()
	local e = picked()
	return e and e.name or translated_info.NoProfile
end, rxColor("white"))
detail[#detail + 1] = rxBox(ecfnX(DX), ecfnY(574), px(120), px(8), rxColor("lime"))

-- stats in a row
local function stat(x, label, get)
	return Def.ActorFrame {
		rxLabel(rxFont.heavy, ecfnX(DX + x), ecfnY(640), px(16), 0, label, rxColor("muted")),
		rxText(rxFont.heavy, ecfnX(DX + x), ecfnY(690), px(48), 0, px(270), get, rxColor("white")),
	}
end
detail[#detail + 1] = stat(0, "RATED CLEARS", function()
	local e = picked()
	return (e and e.clears) and tostring(e.clears) or "-"
end)
detail[#detail + 1] = stat(290, "SONGS PLAYED", function()
	local e = picked()
	return e and tostring(e.plays) or "-"
end)
detail[#detail + 1] = stat(580, "PLAY TIME", function()
	local e = picked()
	return e and playTime(e.secs) or "-"
end)
detail[#detail + 1] = rxBox(ecfnX(DX), ecfnY(746), px(840), px(2), rxColor("line2"))
detail[#detail + 1] = rxText(rxFont.normal, ecfnX(DX), ecfnY(780), px(17), 0, px(840), function()
	local e = picked()
	if e and not e.rating then
		return "No rating yet: it is worked out when this profile opens the song select."
	end
	return "Local rating from this computer's best lamps, as of the last song select."
end, rxColor("dim"))
t[#t + 1] = detail

---------------------------------------------------------------------------
-- every profile, right
---------------------------------------------------------------------------
local list = Def.ActorFrame {
	Name = "List",
	OnCommand = function(self)
		self:diffusealpha(0):addx(px(40)):decelerate(0.3):diffusealpha(1):addx(-px(40))
	end,
	OffCommand = function(self)
		self:accelerate(0.15):diffusealpha(0)
	end,
}
list[#list + 1] = rxLabel(rxFont.heavy, ecfnX(LIST_X), ecfnY(LIST_Y - 26), px(18), 0, "PROFILES", rxColor("muted"))
list[#list + 1] = rxLabel(rxFont.heavy, ecfnX(LIST_X + LIST_W), ecfnY(LIST_Y - 26), px(18), 1,
	tostring(#profiles), rxColor("lime"))
list[#list + 1] = rxBox(ecfnX(LIST_X), ecfnY(LIST_Y), px(LIST_W), px(2), rxColor("white"))

local function pick(i, finish)
	if not profiles[i] then
		return
	end
	if i ~= sel then
		if screen():SetProfileIndex(PLAYER_1, i) then
			MESSAGEMAN:Broadcast("DirectionButton")
		end
	end
	if finish then
		MESSAGEMAN:Broadcast("StartButton")
		screen():Finish()
	end
end

for slot = 1, math.min(VISIBLE, #profiles) do
	local y = LIST_Y + (slot - 1) * ROW_H
	local function entry()
		return profiles[top + slot - 1], top + slot - 1
	end
	local function on()
		local _, i = entry()
		return i == sel
	end
	list[#list + 1] = Def.ActorFrame {
		Name = "Row" .. slot,
		InitCommand = function(self)
			self:xy(ecfnX(LIST_X), ecfnY(y))
		end,
		-- picked: a white bar with a lime edge, text turns ink
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(0, px(4)):zoomto(px(LIST_W), px(ROW_H - 8)):diffuse(rxColor("white"))
			end,
			ShowCommand = function(self)
				self:visible(on())
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(0, px(4)):zoomto(px(12), px(ROW_H - 8)):diffuse(rxColor("lime"))
			end,
			ShowCommand = function(self)
				self:visible(on())
			end,
		},
		-- the row's number, hollow
		LoadFont(rxFont.outline) .. {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(px(30), px(ROW_H / 2)):zoom(rxZoom(rxFont.outline, px(64)))
			end,
			ShowCommand = function(self)
				local e, i = entry()
				self:settext(e and string.format("%02d", i) or "")
				self:diffuse(on() and ink or rxColor("white", 0.45))
			end,
		},
		LoadFont(rxFont.heavy) .. {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(px(130), px(ROW_H / 2 - 12)):zoom(rxZoom(rxFont.heavy, px(34)))
				self:maxwidth(px(420) / rxZoom(rxFont.heavy, px(34)))
			end,
			ShowCommand = function(self)
				local e = entry()
				self:settext(e and e.name or "")
				self:diffuse(on() and ink or rxColor("white"))
			end,
		},
		LoadFont(rxFont.heavy) .. {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(px(130), px(ROW_H / 2 + 22)):zoom(rxZoom(rxFont.heavy, px(15)))
			end,
			ShowCommand = function(self)
				local e = entry()
				if not e then
					self:settext("")
					return
				end
				self:settextf("%d %s   %s", e.plays, e.plays == 1 and "SONG" or "SONGS", string.upper(playTime(e.secs)))
				self:diffuse(on() and color("#555555") or rxColor("muted"))
			end,
		},
		-- rating on the right
		LoadFont(rxFont.heavy) .. {
			InitCommand = function(self)
				self:halign(1):valign(0.5):xy(px(LIST_W - 28), px(ROW_H / 2 - 8)):zoom(rxZoom(rxFont.heavy, px(40)))
			end,
			ShowCommand = function(self)
				local e = entry()
				self:settext(ratingText(e))
				if on() then
					self:diffuse(ink)
				elseif e and e.rating then
					self:diffuse(rxColor("lime"))
				else
					self:diffuse(rxColor("dim"))
				end
			end,
		},
		LoadFont(rxFont.heavy) .. {
			InitCommand = function(self)
				self:halign(1):valign(0.5):xy(px(LIST_W - 28), px(ROW_H / 2 + 24)):zoom(rxZoom(rxFont.heavy, px(12))):settext("7K RATING")
			end,
			ShowCommand = function(self)
				self:diffuse(on() and color("#555555") or rxColor("dim"))
			end,
		},
		rxBox(0, px(ROW_H) - 1, px(LIST_W), 1, rxColor("line2")),
		-- mouse: hover picks, click decides
		UIElements.QuadButton(1, 1) .. {
			InitCommand = function(self)
				self:halign(0):valign(0):zoomto(px(LIST_W), px(ROW_H)):diffusealpha(0)
			end,
			MouseOverCommand = function(self)
				local _, i = entry()
				pick(i, false)
			end,
			MouseDownCommand = function(self, params)
				if params.event == "DeviceButton_left mouse button" then
					local _, i = entry()
					pick(i, true)
				end
			end,
		},
	}
end

-- more rows than fit: a lime scroll bar
if #profiles > VISIBLE then
	list[#list + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):x(ecfnX(LIST_X + LIST_W + 14)):zoomto(px(4), px(VISIBLE * ROW_H * VISIBLE / #profiles))
			self:diffuse(rxColor("lime"))
		end,
		ShowCommand = function(self)
			local frac = (top - 1) / (#profiles - VISIBLE)
			self:y(ecfnY(LIST_Y + frac * VISIBLE * ROW_H * (1 - VISIBLE / #profiles)))
		end,
	}
end
t[#t + 1] = list

-- no profile at all
t[#t + 1] = LoadFont(rxFont.heavy) .. {
	Name = "NoProfile",
	InitCommand = function(self)
		self:Center():zoom(rxZoom(rxFont.heavy, px(28))):diffuse(rxColor("muted")):visible(false)
		self:settext(string.upper(translated_info.NoProfile))
	end,
}

---------------------------------------------------------------------------
-- state and input (same rules as the stock screen)
---------------------------------------------------------------------------
local function update(self)
	local top_ = screen()
	local ind = top_:GetProfileIndex(PLAYER_1)
	if ind <= 0 then
		if top_:SetProfileIndex(PLAYER_1, 1) then
			ind = 1
		end
	end
	local none = ind <= 0 or #profiles == 0
	self:GetChild("NoProfile"):visible(none)
	self:GetChild("List"):visible(not none)
	self:GetChild("Detail"):visible(not none)
	if none then
		return
	end
	sel = ind
	if sel < top then
		top = sel
	elseif sel > top + VISIBLE - 1 then
		top = sel - VISIBLE + 1
	end
	self:playcommand("Show")
	self:playcommand("Refresh")
end

local function move(self, d)
	if not GAMESTATE:IsHumanPlayer() then
		return
	end
	local ind = screen():GetProfileIndex(PLAYER_1)
	if ind > 0 and profiles[ind + d] and screen():SetProfileIndex(PLAYER_1, ind + d) then
		MESSAGEMAN:Broadcast("DirectionButton")
		self:queuecommand("Update")
	end
end

t.BeginCommand = function(self)
	screen():AddInputCallback(function(event)
		if event.type ~= "InputEventType_FirstPress" and event.type ~= "InputEventType_Repeat" then
			return
		end
		local dev = event.DeviceInput and event.DeviceInput.button
		if event.button == "MenuUp" or event.button == "Up" or dev == "DeviceButton_mousewheel up" then
			move(self, -1)
		elseif event.button == "MenuDown" or event.button == "Down" or dev == "DeviceButton_mousewheel down" then
			move(self, 1)
		elseif event.type == "InputEventType_FirstPress" then
			if event.button == "Start" then
				MESSAGEMAN:Broadcast("StartButton")
				if not GAMESTATE:IsHumanPlayer() then
					screen():SetProfileIndex(PLAYER_1, -1)
				else
					screen():Finish()
				end
			elseif event.button == "Back" then
				screen():Cancel()
			end
		end
	end)
end
t.OnCommand = function(self)
	self:queuecommand("Update")
end
t.UpdateCommand = update
t.StorageDevicesChangedMessageCommand = function(self)
	self:queuecommand("Update")
end
t.PlayerJoinedMessageCommand = function(self)
	self:queuecommand("Update")
end
t.PlayerUnjoinedMessageCommand = function(self)
	self:queuecommand("Update")
end
-- hover changed the pick
t.DirectionButtonMessageCommand = function(self)
	self:queuecommand("Update")
end

-- sounds
t[#t + 1] = LoadActor(THEME:GetPathS("Common", "start")) .. {
	StartButtonMessageCommand = function(self)
		self:play()
	end,
}
t[#t + 1] = LoadActor(THEME:GetPathS("Common", "cancel")) .. {
	BackButtonMessageCommand = function(self)
		self:play()
	end,
}
t[#t + 1] = LoadActor(THEME:GetPathS("Common", "value")) .. {
	DirectionButtonMessageCommand = function(self)
		self:play()
	end,
}

t[#t + 1] = LoadActor("_cursor")

return t
