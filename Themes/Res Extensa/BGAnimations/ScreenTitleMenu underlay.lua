if IsSMOnlineLoggedIn() then
	CloseConnection()
end

-- Poster title menu: the name as a poster ("res" solid, "extensa" outlined)
-- with the version stamped on it, the choices as huge words at the bottom
-- left (Graphics/ScreenTitleMenu scroll.lua), the player on the right. One
-- lime accent. Sizes are in 1920x1080 space.
local t = Def.ActorFrame {}
local s = ecfnScale()
local function px(n)
	return n * s
end
local ink = color("#0a0a0a")
local lime = rxColor("lime")

t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT):diffuse(ink)
	end,
}

-- text with an outline: eight copies around it in c, the middle in fill
local function Outlined(font, x, y, size, text, c, fill, d)
	local f = Def.ActorFrame {
		InitCommand = function(self)
			self:xy(x, y)
		end,
	}
	local z = rxZoom(font, size)
	local offs = {{-d, -d}, {0, -d}, {d, -d}, {-d, 0}, {d, 0}, {-d, d}, {0, d}, {d, d}, {0, 0}}
	for i, o in ipairs(offs) do
		f[#f + 1] = LoadFont(font) .. {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(o[1], o[2]):zoom(z):settext(text)
				self:diffuse(i == #offs and fill or c)
			end,
		}
	end
	return f
end

local logoX = ecfnX(40)
t[#t + 1] = LoadFont(rxFont.black) .. {
	Name = "Logo",
	Text = "res",
	InitCommand = function(self)
		self:halign(0):valign(0.5):xy(logoX, ecfnY(150)):zoom(rxZoom(rxFont.black, px(300))):diffuse(rxColor("white"))
	end,
	OnCommand = function(self)
		self:diffusealpha(0):addx(px(-60)):decelerate(0.35):addx(px(60)):diffusealpha(1)
	end,
	PlayingMusicMessageCommand = function(self, params)
		if params.file ~= "" and params.file:find("_missing") == nil then
			self:effectclock("beat"):diffuseshift():effectcolor1(rxColor("white")):effectcolor2(lime)
		end
	end,
	StoppedMusicMessageCommand = function(self)
		self:stopeffect()
	end,
}
t[#t + 1] = LoadFont(rxFont.outline) .. {
	Text = "extensa",
	InitCommand = function(self)
		self:halign(0):valign(0.5):xy(logoX, ecfnY(372)):zoom(rxZoom(rxFont.outline, px(300))):diffuse(rxColor("white"))
	end,
	OnCommand = function(self)
		self:diffusealpha(0):addx(px(-60)):sleep(0.08):decelerate(0.35):addx(px(60)):diffusealpha(1)
	end,
}

-- the version, stamped at an angle
t[#t + 1] = Def.ActorFrame {
	InitCommand = function(self)
		self:xy(ecfnX(730), ecfnY(118)):rotationz(-6)
	end,
	OnCommand = function(self)
		self:diffusealpha(0):zoom(1.4):sleep(0.35):decelerate(0.15):zoom(1):diffusealpha(1)
	end,
	BeginCommand = function(self)
		local w = self:GetChild("V"):GetZoomedWidth() + px(40)
		local h = px(62)
		self:GetChild("T"):zoomto(w, px(4)):y(-h / 2)
		self:GetChild("B"):zoomto(w, px(4)):y(h / 2)
		self:GetChild("L"):zoomto(px(4), h + px(4)):x(-w / 2)
		self:GetChild("R"):zoomto(px(4), h + px(4)):x(w / 2)
	end,
	Def.Quad {Name = "T", InitCommand = function(self) self:diffuse(lime) end},
	Def.Quad {Name = "B", InitCommand = function(self) self:diffuse(lime) end},
	Def.Quad {Name = "L", InitCommand = function(self) self:diffuse(lime) end},
	Def.Quad {Name = "R", InitCommand = function(self) self:diffuse(lime) end},
	LoadFont(rxFont.heavy) .. {
		Name = "V",
		InitCommand = function(self)
			self:zoom(rxZoom(rxFont.heavy, px(34))):settext("v" .. getThemeVersion()):diffuse(lime)
		end,
	},
}

-- the player, right
do
	local x = ecfnX(1240)
	local profile = PROFILEMAN:GetProfile(PLAYER_1)
	t[#t + 1] = rxBox(x, ecfnY(600), px(620), px(2), rxColor("white"))
	t[#t + 1] = rxLabel(rxFont.heavy, x, ecfnY(628), px(16), 0, "PLAYER", rxColor("muted"))
	t[#t + 1] = rxLabel(rxFont.black, x - px(4), ecfnY(696), px(76), 0, profile and profile:GetDisplayName() or "", rxColor("white"), px(620))
	local function rating()
		if BMSSiteRating and BMSSiteRating.text then
			local ok, v = pcall(BMSSiteRating.text)
			if ok and v and v ~= "" then
				return v
			end
		end
		return profile and string.format("%.2f", profile:GetPlayerRating()) or "–"
	end
	local stats = {
		{rating(), "RATING", lime},
		{profile and tostring(profile:GetTotalNumSongsPlayed()) or "–", "PLAYS", rxColor("white")},
		{profile and (math.floor(profile:GetTotalSessionSeconds() / 3600) .. "h") or "–", "PLAYTIME", rxColor("white")},
	}
	for i, st in ipairs(stats) do
		local sx = x + px(220) * (i - 1)
		t[#t + 1] = rxLabel(rxFont.black, sx, ecfnY(800), px(58), 0, st[1], st[3], px(210))
		t[#t + 1] = rxLabel(rxFont.heavy, sx + px(2), ecfnY(852), px(15), 0, st[2], rxColor("muted"))
	end
end

-- footer: what plays, or how to play something
t[#t + 1] = rxBox(0, ecfnY(1000), SCREEN_WIDTH, px(2), rxColor("white"))
t[#t + 1] = rxLabel(rxFont.heavy, ecfnX(56), ecfnY(1040), px(20), 0, "NOW PLAYING", lime)
t[#t + 1] = LoadFont(rxFont.semibold) .. {
	Name = "NowPlaying",
	InitCommand = function(self)
		self:halign(0):valign(0.5):xy(ecfnX(240), ecfnY(1040)):zoom(rxZoom(rxFont.semibold, px(20)))
		self:maxwidth(px(900) / rxZoom(rxFont.semibold, px(20))):diffuse(rxColor("muted"))
		self:settext("nothing  ·  click the logo for random music, right click stops it")
	end,
	RXNowPlayingMessageCommand = function(self, params)
		self:settext(params.text or ""):diffuse(params.text and rxColor("text") or rxColor("muted"))
	end,
}
t[#t + 1] = rxLabel(rxFont.semibold, ecfnX(1864), ecfnY(1040), px(18), 1,
	"Up / Down  select    Start  decide    Back  exit", rxColor("muted"))

local playingMusic = {}
local playingMusicCounter = 1
t[#t + 1] = UIElements.QuadButton(1, 1) .. {
	InitCommand = function(self)
		self:z(2):halign(0):valign(0):xy(logoX, ecfnY(30)):zoomto(px(1150), px(470)):diffusealpha(0)
	end,
	MouseOverCommand = function(self)
		local logo = self:GetParent():GetChild("Logo")
		if logo then logo:diffusealpha(0.8) end
	end,
	MouseOutCommand = function(self)
		local logo = self:GetParent():GetChild("Logo")
		if logo then logo:diffusealpha(1) end
	end,
	MouseDownCommand = function(self, params)
		if params.event == "DeviceButton_left mouse button" then
			local function startSong()
				local sngs = SONGMAN:GetAllSongs()
				if #sngs == 0 then ms.ok("No songs to play") return end

				local song = sngs[math.random(#sngs)]
				local p = song:GetMusicPath()
				local l = song:MusicLengthSeconds()
				local top = SCREENMAN:GetTopScreen()

				local thisSong = playingMusicCounter
				playingMusic[thisSong] = true

				SOUND:StopMusic()
				SOUND:PlayMusicPart(p, 0, l)
				MESSAGEMAN:Broadcast("RXNowPlaying", {text = song:GetDisplayMainTitle() .. "  —  " .. song:GetDisplayArtist() .. "   " .. SecondsToMMSS(l)})

				top:setTimeout(
					function()
						if not playingMusic[thisSong] then return end
						playingMusicCounter = playingMusicCounter + 1
						startSong()
					end,
					l
				)
			end

			SCREENMAN:GetTopScreen():setTimeout(function()
					playingMusic[playingMusicCounter] = false
					playingMusicCounter = playingMusicCounter + 1
					startSong()
				end,
			0.1)
		else
			SOUND:StopMusic()
			playingMusic = {}
			playingMusicCounter = playingMusicCounter + 1
			MESSAGEMAN:Broadcast("RXNowPlaying", {})
		end
	end,
}

-- the Etterna "update available" button is gone: it pointed at upstream
-- Etterna. New res extensa releases come up in _bmsUpdate.lua (overlay).

local function mysplit(inputstr, sep)
	local out = {}
	for str in string.gmatch(inputstr, "([^" .. sep .. "]+)") do
		out[#out + 1] = str
	end
	return out
end

local scrollerX = THEME:GetMetric("ScreenTitleMenu", "ScrollerX")
local scrollerY = THEME:GetMetric("ScreenTitleMenu", "ScrollerY")
local choices = mysplit(THEME:GetMetric("ScreenTitleMenu", "ChoiceNames"), ",")
local choiceCount = #choices
for i = 1, choiceCount do
	-- same place as the row of the choice (metrics ScrollerTransform)
	t[#t + 1] = UIElements.QuadButton(1, 1) .. {
		OnCommand = function(self)
			self:halign(0):zoomto(px(880), px(66))
			self:xy(scrollerX - px(80), scrollerY + px(70) * ((i - 1) - (choiceCount - 1) / 2))
			self:diffusealpha(0)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				SCREENMAN:GetTopScreen():playcommand("MadeChoicePlayer_1")
				SCREENMAN:GetTopScreen():playcommand("Choose")
				if choices[i] == "Multi" or choices[i] == "GameStart" then
					GAMESTATE:JoinPlayer()
				end
				GAMESTATE:ApplyGameCommand(THEME:GetMetric("ScreenTitleMenu", "Choice" .. choices[i]))
			end
		end
	}
end

-- r10: the song select starts on the key mode picked last time (7K the
-- first time; the key mode button there picks 9K, 10K, DP or every mode),
-- once per game start
t[#t + 1] = Def.Actor {
	InitCommand = function(self)
		if RXKeyModeDefaulted or not (FILTERMAN and FILTERMAN.SetKeyModeFilter) then
			return
		end
		RXKeyModeDefaulted = true
		-- the key mode picked last time (ecfnsearch.lua saves it), 7K at first
		local last = themeConfig:get_data().global.LastKeyMode or "StepsType_Kb7_Single"
		if last == "ALL" then
			last = nil
		end
		pcall(FILTERMAN.SetKeyModeFilter, FILTERMAN, last)
	end,
}

-- r4: the difficulty "sort" tables (Scripts/RXDiffTables.lua), once per game
-- start, before the song select reads the tables
t[#t + 1] = Def.Actor {
	OnCommand = function(self)
		self:sleep(0.2):queuecommand("Write")
	end,
	-- a few songs a frame (Scripts/RXDiffTables.lua), the menu keeps running
	WriteCommand = function(self)
		if not RXDiffTablesStep then
			return
		end
		local ok, done = pcall(RXDiffTablesStep)
		if ok and not done then
			self:sleep(0.001):queuecommand("Write")
		end
	end,
}

return t
