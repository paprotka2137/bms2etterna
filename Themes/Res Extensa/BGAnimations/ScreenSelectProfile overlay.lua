-- profile select in the look of the res extensa website ("Mono"): near black
-- page, 1px lines, Inter. The picked profile big on the left (avatar, name,
-- 7K rating), every profile as a plain list on the right. Sizes are in the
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

local ROW_H = 96
local LIST_X, LIST_W = 1040, 720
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

local t = Def.ActorFrame {}

t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT):diffuse(rxColor("bg"))
	end,
}

-- header and footer, like the title menu
t[#t + 1] = rxBox(0, px(72), SCREEN_WIDTH, 1, rxColor("line"))
t[#t + 1] = rxLabel(rxFont.semibold, ecfnX(40), px(36), px(22), 0, "res extensa", rxColor("text"))
t[#t + 1] = rxLabel(rxFont.normal, ecfnX(1880), px(36), px(18), 1, "select profile", rxColor("muted"))
t[#t + 1] = rxBox(0, SCREEN_HEIGHT - px(48), SCREEN_WIDTH, 1, rxColor("line"))
t[#t + 1] = rxLabel(rxFont.normal, ecfnX(40), SCREEN_HEIGHT - px(24), px(16), 0,
	"Game mode  " .. GAMESTATE:GetCurrentGame():GetName(), rxColor("dim"))
t[#t + 1] = rxLabel(rxFont.normal, ecfnX(1880), SCREEN_HEIGHT - px(24), px(16), 1,
	"Up / Down  select    Start  decide    Back  exit", rxColor("muted"))

---------------------------------------------------------------------------
-- the picked profile, left
---------------------------------------------------------------------------
local DX = 160
local AV = 200
local detail = Def.ActorFrame {
	Name = "Detail",
	OnCommand = function(self)
		self:diffusealpha(0):addx(-px(16)):decelerate(0.25):diffusealpha(1):addx(px(16))
	end,
	OffCommand = function(self)
		self:accelerate(0.15):diffusealpha(0)
	end,
}
detail[#detail + 1] = rxLabel(rxFont.normal, ecfnX(DX), px(176), px(16), 0, "PROFILE", rxColor("muted"))
-- avatar with a 1px frame
detail[#detail + 1] = rxBox(ecfnX(DX) - 1, px(208) - 1, px(AV) + 2, px(AV) + 2, rxColor("line2"))
detail[#detail + 1] = Def.Sprite {
	Name = "Avatar",
	InitCommand = function(self)
		self:halign(0):valign(0):xy(ecfnX(DX), px(208))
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
-- name and the line under it
detail[#detail + 1] = rxText(rxFont.bold, ecfnX(DX), px(472), px(72), 0, px(760), function()
	local e = picked()
	return e and e.name or translated_info.NoProfile
end, rxColor("white"))
detail[#detail + 1] = rxBox(ecfnX(DX), px(528), px(64), px(2), rxColor("white"))

-- rating, big
detail[#detail + 1] = rxLabel(rxFont.normal, ecfnX(DX), px(584), px(16), 0, "7K RATING", rxColor("muted"))
detail[#detail + 1] = rxText(rxFont.light, ecfnX(DX), px(652), px(96), 0, px(560), function()
	return ratingText(picked())
end, function()
	local e = picked()
	return (e and e.rating) and rxColor("white") or rxColor("dim")
end)

-- small stats in a row
local function stat(x, label, get)
	return Def.ActorFrame {
		rxLabel(rxFont.normal, ecfnX(DX + x), px(748), px(14), 0, label, rxColor("muted")),
		rxText(rxFont.semibold, ecfnX(DX + x), px(780), px(28), 0, px(220), get, rxColor("text")),
	}
end
detail[#detail + 1] = rxBox(ecfnX(DX), px(718), px(680), 1, rxColor("line"))
detail[#detail + 1] = stat(0, "RATED CLEARS", function()
	local e = picked()
	return (e and e.clears) and tostring(e.clears) or "-"
end)
detail[#detail + 1] = stat(240, "SONGS PLAYED", function()
	local e = picked()
	return e and tostring(e.plays) or "-"
end)
detail[#detail + 1] = stat(480, "PLAY TIME", function()
	local e = picked()
	return e and playTime(e.secs) or "-"
end)
detail[#detail + 1] = rxText(rxFont.normal, ecfnX(DX), px(840), px(16), 0, px(700), function()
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
		self:diffusealpha(0):addx(px(16)):decelerate(0.25):diffusealpha(1):addx(-px(16))
	end,
	OffCommand = function(self)
		self:accelerate(0.15):diffusealpha(0)
	end,
}
list[#list + 1] = rxLabel(rxFont.normal, ecfnX(LIST_X), px(LIST_Y - 24 + 0), px(16), 0, "PROFILES", rxColor("muted"))
list[#list + 1] = rxLabel(rxFont.normal, ecfnX(LIST_X + LIST_W), px(LIST_Y - 24), px(16), 1,
	tostring(#profiles), rxColor("dim"))
list[#list + 1] = rxBox(ecfnX(LIST_X), px(LIST_Y), px(LIST_W), 1, rxColor("line"))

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
	list[#list + 1] = Def.ActorFrame {
		Name = "Row" .. slot,
		InitCommand = function(self)
			self:xy(ecfnX(LIST_X), px(y))
		end,
		-- picked background and the white bar on its left
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(0, 1):zoomto(px(LIST_W), px(ROW_H) - 1):diffuse(rxColor("hover"))
			end,
			ShowCommand = function(self)
				local _, i = entry()
				self:visible(i == sel)
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(0, 1):zoomto(px(3), px(ROW_H) - 1):diffuse(rxColor("white"))
			end,
			ShowCommand = function(self)
				local _, i = entry()
				self:visible(i == sel)
			end,
		},
		Def.Sprite {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(px(24), px(ROW_H / 2))
			end,
			ShowCommand = function(self)
				local e, i = entry()
				if not e then
					self:visible(false)
					return
				end
				self:visible(true):Load(avatarOf(e)):zoomto(px(64), px(64))
				self:diffusealpha(i == sel and 1 or 0.6)
			end,
		},
		LoadFont(rxFont.semibold) .. {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(px(108), px(ROW_H / 2 - 13)):zoom(rxZoom(rxFont.semibold, px(28)))
				self:maxwidth(px(400) / rxZoom(rxFont.semibold, px(28)))
			end,
			ShowCommand = function(self)
				local e, i = entry()
				self:settext(e and e.name or "")
				self:diffuse(i == sel and rxColor("white") or rxColor("muted"))
			end,
		},
		LoadFont(rxFont.normal) .. {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(px(108), px(ROW_H / 2 + 17)):zoom(rxZoom(rxFont.normal, px(16)))
			end,
			ShowCommand = function(self)
				local e = entry()
				if not e then
					self:settext("")
					return
				end
				self:settextf("%d %s  ·  %s", e.plays, e.plays == 1 and "song" or "songs", playTime(e.secs))
				self:diffuse(rxColor("dim"))
			end,
		},
		-- rating on the right
		LoadFont(rxFont.semibold) .. {
			InitCommand = function(self)
				self:halign(1):valign(0.5):xy(px(LIST_W - 24), px(ROW_H / 2 - 8)):zoom(rxZoom(rxFont.semibold, px(30)))
			end,
			ShowCommand = function(self)
				local e, i = entry()
				self:settext(ratingText(e))
				if e and e.rating then
					self:diffuse(i == sel and rxColor("white") or rxColor("text"))
				else
					self:diffuse(rxColor("dim"))
				end
			end,
		},
		rxLabel(rxFont.normal, px(LIST_W - 24), px(ROW_H / 2 + 20), px(13), 1, "7K RATING", rxColor("dim")),
		rxBox(0, px(ROW_H), px(LIST_W), 1, rxColor("line")),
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

-- more rows than fit: a thin scroll bar
if #profiles > VISIBLE then
	list[#list + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):x(ecfnX(LIST_X + LIST_W + 12)):zoomto(px(2), px(VISIBLE * ROW_H * VISIBLE / #profiles))
			self:diffuse(rxColor("line2"))
		end,
		ShowCommand = function(self)
			local frac = (top - 1) / (#profiles - VISIBLE)
			self:y(px(LIST_Y + frac * VISIBLE * ROW_H * (1 - VISIBLE / #profiles)))
		end,
	}
end
t[#t + 1] = list

-- no profile at all
t[#t + 1] = LoadFont(rxFont.normal) .. {
	Name = "NoProfile",
	InitCommand = function(self)
		self:Center():zoom(rxZoom(rxFont.normal, px(22))):diffuse(rxColor("muted")):visible(false)
		self:settext(translated_info.NoProfile)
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
