-- profile select in the look of the beatoraja ECFN skin: its select
-- background and vignette, ":SELECT PROFILE" top left, the picked profile in
-- the skin's grey window on the left and every profile as a silver wheel bar
-- on the right (the title menu's bars and glowing cursor). Sizes are in the
-- skin's 1920x1080 space scaled to the screen (ecfnScale / ecfnX).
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
local dir = THEME:GetCurrentThemeDirectory()
if dir:sub(1, 1) ~= "/" then
	dir = "/" .. dir
end
dir = dir .. "BGAnimations/ScreenSelectMusic decorations/ecfn/"

local BAR_X, BAR_W, BAR_H = 1158, 730, 52
local ROW_H = 64
local LIST_Y = 200
local VISIBLE = 10

local LABEL = color("#a0bef0")
local SOFT = color("#aab9d7")
local LIT = color("#9fd0ff")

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

-- text fitted to a height in skin pixels (the title menu's fit)
local function fit(self, h)
	local txt = self:GetText()
	self:settext("Ag")
	local z = h * s * 0.8 / self:GetHeight()
	self:settext(txt):zoom(z)
	return z
end

-- text in an ECFN font: fixed, or get() on Refresh
local function text(font, x, y, h, align, c, value, maxw)
	return LoadFont(font) .. {
		InitCommand = function(self)
			self:settext("Ag")
			self.z = fit(self, h)
			self:halign(align or 0):valign(0.5):xy(x, y):diffuse(c or color("#ffffff"))
			self:shadowlength(2 * s):shadowcolor(color("0,0,0,0.6"))
			if maxw then
				self:maxwidth(maxw / self.z)
			end
			self:settext(type(value) == "string" and value or "")
		end,
		RefreshCommand = function(self)
			if type(value) == "function" then
				local v, c2 = value()
				self:settext(v or "")
				if c2 then
					self:diffuse(c2)
				end
			end
		end,
	}
end

local t = Def.ActorFrame {}

t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT):diffuse(color("0,0,0,1"))
	end,
}
t[#t + 1] = Def.Sprite {
	Texture = dir .. "background.png",
	InitCommand = function(self)
		self:halign(0):valign(0):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT)
	end,
}
t[#t + 1] = Def.Sprite {
	Texture = dir .. "shadow.png",
	InitCommand = function(self)
		self:halign(0):valign(0):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT)
	end,
}

-- top left screen name, strips and footer like the title menu
t[#t + 1] = text("ECFN Normal", ecfnX(14), ecfnY(40), 26, 0, color("#ffffff"), ":SELECT PROFILE")
local function strip(y)
	return Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(0, y):zoomto(SCREEN_WIDTH, 2 * s)
			self:diffuseleftedge(color("#c8d2e0")):diffuserightedge(color("#3f9fff")):diffusealpha(0.55)
		end,
	}
end
t[#t + 1] = strip(px(72))
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(0, SCREEN_HEIGHT - px(40)):zoomto(SCREEN_WIDTH, px(40)):diffuse(color("0,0,0,0.55"))
	end,
}
t[#t + 1] = strip(SCREEN_HEIGHT - px(40))
t[#t + 1] = text("ECFN Normal", ecfnX(20), SCREEN_HEIGHT - px(20), 16, 0, SOFT,
	"MODE  " .. string.upper(GAMESTATE:GetCurrentGame():GetName()))
t[#t + 1] = text("ECFN Normal", ecfnX(1900), SCREEN_HEIGHT - px(20), 16, 1, SOFT,
	"UP / DOWN  SELECT        START  DECIDE        BACK  EXIT")

---------------------------------------------------------------------------
-- the picked profile in the skin's window, left
---------------------------------------------------------------------------
local WX, WY, WW, WH = 150, 200, 640, 562
local detail = Def.ActorFrame {
	Name = "Detail",
	OnCommand = function(self)
		self:diffusealpha(0):addx(-px(30)):decelerate(0.25):diffusealpha(1):addx(px(30))
	end,
	OffCommand = function(self)
		self:accelerate(0.15):diffusealpha(0)
	end,
}
detail[#detail + 1] = text("ECFN Normal", ecfnX(WX + 4), ecfnY(WY - 18), 18, 0, LABEL, "PLAYER DATA")
detail[#detail + 1] = Def.Sprite {
	Texture = dir .. "win_profile.png",
	InitCommand = function(self)
		self:halign(0):valign(0):xy(ecfnX(WX), ecfnY(WY)):zoomto(px(WW), px(WH))
	end,
}
-- avatar with a dark frame
local AX, AY, AV = WX + 32, WY + 48, 200
detail[#detail + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(ecfnX(AX - 3), ecfnY(AY - 3)):zoomto(px(AV + 6), px(AV + 6)):diffuse(color("#1a1d24"))
	end,
}
detail[#detail + 1] = Def.Sprite {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(ecfnX(AX), ecfnY(AY))
	end,
	ShowCommand = function(self)
		local e = picked()
		if not e then
			self:visible(false)
			return
		end
		self:visible(true):Load(avatarOf(e)):zoomto(px(AV), px(AV))
	end,
}
-- name, rating right of the avatar
local NX = AX + AV + 28
detail[#detail + 1] = text("ECFN Normal", ecfnX(NX), ecfnY(AY + 12), 16, 0, LABEL, "NAME")
detail[#detail + 1] = text("ECFN Bar", ecfnX(NX), ecfnY(AY + 52), 40, 0, color("#ffffff"), function()
	local e = picked()
	return e and e.name or translated_info.NoProfile
end, px(WX + WW - 24 - NX))
detail[#detail + 1] = Def.Sprite {
	Texture = dir .. "name_line.png",
	InitCommand = function(self)
		self:halign(0):xy(ecfnX(NX - 6), ecfnY(AY + 84)):zoomto(px(WX + WW - 16 - NX), px(12))
	end,
}
detail[#detail + 1] = text("ECFN Normal", ecfnX(NX), ecfnY(AY + 118), 16, 0, LABEL, "7K RATING")
detail[#detail + 1] = text("ECFN Large", ecfnX(NX), ecfnY(AY + 168), 60, 0, LIT, function()
	local e = picked()
	return ratingText(e), (e and e.rating) and LIT or color("#6a7488")
end)

-- stats, a row each, under the avatar
local SY = AY + AV + 40
local function statRow(i, label, get)
	local y = SY + (i - 1) * 56
	return Def.ActorFrame {
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(ecfnX(AX), ecfnY(y)):zoomto(px(WW - 64), px(46)):diffuse(color("0,0,0,0.28"))
			end,
		},
		text("ECFN Normal", ecfnX(AX + 16), ecfnY(y + 23), 18, 0, SOFT, label),
		text("ECFN Bar", ecfnX(AX + WW - 64 - 16), ecfnY(y + 23), 26, 1, color("#ffffff"), get),
	}
end
detail[#detail + 1] = statRow(1, "RATED CLEARS", function()
	local e = picked()
	return (e and e.clears) and tostring(e.clears) or "-"
end)
detail[#detail + 1] = statRow(2, "SONGS PLAYED", function()
	local e = picked()
	return e and tostring(e.plays) or "-"
end)
detail[#detail + 1] = statRow(3, "PLAY TIME", function()
	local e = picked()
	return e and playTime(e.secs) or "-"
end)
detail[#detail + 1] = text("ECFN Normal", ecfnX(WX + 4), ecfnY(WY + WH + 26), 15, 0, SOFT, function()
	local e = picked()
	if e and not e.rating then
		return "NO RATING YET: IT IS WORKED OUT WHEN THIS PROFILE OPENS THE SONG SELECT"
	end
	return "LOCAL RATING FROM THIS COMPUTER'S BEST LAMPS, AS OF THE LAST SONG SELECT"
end, px(WW))
t[#t + 1] = detail

---------------------------------------------------------------------------
-- every profile as a wheel bar, right
---------------------------------------------------------------------------
local list = Def.ActorFrame {
	Name = "List",
	OnCommand = function(self)
		self:diffusealpha(0):addx(px(40)):decelerate(0.25):diffusealpha(1):addx(-px(40))
	end,
	OffCommand = function(self)
		self:accelerate(0.15):diffusealpha(0)
	end,
}
list[#list + 1] = text("ECFN Normal", ecfnX(BAR_X + 4), ecfnY(LIST_Y - 18), 18, 0, LABEL,
	string.format("PROFILES  %d", #profiles))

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

local cursor = dir .. "cursor.png"
for slot = 1, math.min(VISIBLE, #profiles) do
	local y = LIST_Y + 12 + (slot - 1) * ROW_H + BAR_H / 2
	local function entry()
		return profiles[top + slot - 1], top + slot - 1
	end
	local function isSel()
		local _, i = entry()
		return i == sel
	end
	list[#list + 1] = Def.ActorFrame {
		Name = "Row" .. slot,
		InitCommand = function(self)
			self:xy(ecfnX(BAR_X), ecfnY(y))
		end,
		-- the picked bar slides left inside the glowing cursor
		ShowCommand = function(self)
			self:finishtweening():decelerate(0.1):x(ecfnX(BAR_X) - (isSel() and px(40) or 0))
		end,
		Def.Sprite {
			Texture = THEME:GetPathG("", "_title bar 1x2"),
			InitCommand = function(self)
				self:animate(false):setstate(0):halign(0):zoomto(px(BAR_W), px(BAR_H))
			end,
			ShowCommand = function(self)
				self:setstate(isSel() and 1 or 0)
			end,
		},
		Def.Sprite {
			Texture = cursor,
			InitCommand = function(self)
				self:halign(0):x(-px(10)):zoomto(px(712), px(83)):visible(false)
			end,
			ShowCommand = function(self)
				self:visible(isSel())
			end,
		},
		Def.Sprite {
			Texture = cursor,
			InitCommand = function(self)
				self:halign(0):x(-px(10)):zoomto(px(712), px(83)):blend("BlendMode_Add"):visible(false)
				self:diffuseshift():effectcolor1(color("1,1,1,0")):effectcolor2(color("1,1,1,0.6")):effectperiod(2.5)
			end,
			ShowCommand = function(self)
				self:visible(isSel())
			end,
		},
		-- small avatar in the bar's left end
		Def.Sprite {
			InitCommand = function(self)
				self:halign(0):x(px(44))
			end,
			ShowCommand = function(self)
				local e = entry()
				if not e then
					self:visible(false)
					return
				end
				self:visible(true):Load(avatarOf(e)):zoomto(px(38), px(38))
			end,
		},
		LoadFont("ECFN Bar") .. {
			InitCommand = function(self)
				self:settext("Ag")
				self.z = fit(self, 26)
				self:halign(0):x(px(96)):y(px(1)):shadowlength(2 * s):shadowcolor(color("0,0,0,0.75"))
				self:maxwidth(px(300) / self.z)
			end,
			ShowCommand = function(self)
				local e = entry()
				self:settext(e and e.name or "")
				self:diffuse(isSel() and color("#ffffff") or color("#e8eef8"))
			end,
		},
		-- rating at the silver part's right end
		LoadFont("ECFN Bar") .. {
			InitCommand = function(self)
				self:settext("Ag")
				self.z = fit(self, 24)
				self:halign(1):x(px(515)):y(px(1)):shadowlength(2 * s):shadowcolor(color("0,0,0,0.75"))
			end,
			ShowCommand = function(self)
				local e = entry()
				self:settext(ratingText(e))
				if e and e.rating then
					self:diffuse(isSel() and LIT or color("#d0dcf0"))
				else
					self:diffuse(color("#8a94a8"))
				end
			end,
		},
		-- songs played on the dark tail
		LoadFont("ECFN Normal") .. {
			InitCommand = function(self)
				self:settext("Ag")
				self.z = fit(self, 15)
				self:halign(1):x(px(BAR_W - 18)):y(px(1)):maxwidth(px(170) / self.z)
			end,
			ShowCommand = function(self)
				local e = entry()
				self:settext(e and string.format("%d PLAYS", e.plays) or "")
				self:diffuse(SOFT)
			end,
		},
		-- mouse: hover picks, click decides
		UIElements.QuadButton(1, 1) .. {
			InitCommand = function(self)
				self:halign(0):zoomto(px(BAR_W), px(BAR_H)):diffusealpha(0)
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

-- more rows than fit: arrows above and under the list
if #profiles > VISIBLE then
	list[#list + 1] = text("ECFN Normal", ecfnX(BAR_X + BAR_W / 2), ecfnY(LIST_Y + 2), 16, 0.5, SOFT, function()
		return top > 1 and "MORE ABOVE" or ""
	end)
	list[#list + 1] = text("ECFN Normal", ecfnX(BAR_X + BAR_W / 2), ecfnY(LIST_Y + 24 + VISIBLE * ROW_H), 16, 0.5, SOFT, function()
		return top + VISIBLE - 1 < #profiles and "MORE BELOW" or ""
	end)
end
t[#t + 1] = list

-- no profile at all
t[#t + 1] = LoadFont("ECFN Normal") .. {
	Name = "NoProfile",
	InitCommand = function(self)
		self:settext(translated_info.NoProfile)
		fit(self, 24)
		self:Center():diffuse(SOFT):visible(false)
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
