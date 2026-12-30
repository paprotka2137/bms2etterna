-- res extensa: the main menu's options screens (ScreenOptionsService and the
-- screens it opens) look the same in every theme, in Res Extensa's "Poster"
-- style: near-black ground, white text, one lime accent, Inter / Inter Tight
-- (Fonts/rxo). They are drawn here in _fallback so a theme doesn't change
-- them: metrics.ini [ScreenOptionsSimpleService] / [ScreenOptionsServiceChild]
-- with the OptionRowRX* groups, and the BGAnimations / Graphics named after
-- those two screens. Laid out in a 1920x1080 space scaled to the screen.

RXO = {
	bg = color("#0c0c0c"),
	band = color("#1a1a1a"),
	line = color("#333333"),
	text = color("#ededed"),
	muted = color("#8a8a8a"),
	dim = color("#5a5a5a"),
	white = color("#ffffff"),
	lime = color("#d4ff3a"),
	ink = color("#0a0a0a"),
	-- left edge of the lists, where the values start, right edge
	left = 160,
	values = 820,
	right = 1760,
}

local fontEm = {["RXO Normal"] = 24, ["RXO SemiBold"] = 24, ["RXO Heavy"] = 48, ["RXO Black"] = 96}

-- 1920x1080 -> screen
-- fitted into the screen whatever its aspect: fills the height on 16:9 and
-- wider, the width on 16:10 / 4:3 / square (then centered vertically)
function rxoScale()
	return math.min(SCREEN_HEIGHT / 1080, SCREEN_WIDTH / 1920)
end
function rxoX(px)
	return (SCREEN_WIDTH - 1920 * rxoScale()) / 2 + px * rxoScale()
end
-- a size (or a y in the header bar, which stays at the top of the screen)
function rxoY(px)
	return px * rxoScale()
end
-- a y position in the centered 1920x1080 frame
function rxoTop(px)
	return (SCREEN_HEIGHT - 1080 * rxoScale()) / 2 + px * rxoScale()
end
-- the zoom that draws a RXO font at px pixels of the 1920x1080 space
function rxoZoom(font, px)
	return px / (fontEm[font] or 24) * rxoScale()
end

-- the title of an options screen, big at the top
local titles = {
	ScreenOptionsService = "OPTIONS",
	ScreenOptionsGraphicsSound = "GRAPHICS / SOUND",
	ScreenOptionsAdvanced = "ADVANCED",
	ScreenOptionsTheme = "THEME",
	ScreenOptionsInputSub = "INPUT",
	ScreenOptionsInput = "INPUT OPTIONS",
	ScreenOptionsDisplaySub = "DISPLAY",
	ScreenOptionsUI = "UI",
	ScreenAppearanceOptions = "APPEARANCE",
	ScreenNetworkOptions = "NETWORK",
	ScreenOptionsManageProfiles = "PROFILES",
	ScreenOptionsEditProfile = "PROFILE",
	ScreenOptionsExtended = "MORE OPTIONS",
	ScreenOptionsSystemDirection = "SYSTEM",
}
function rxoTitle(name)
	-- a theme can name its own screens (Res Extensa: Scripts/03 RXSettings.lua)
	if rxoThemeTitle then
		local s = rxoThemeTitle(name)
		if s then
			return s
		end
	end
	if titles[name] then
		return titles[name]
	end
	-- "ScreenOptionsSomeThing" -> "SOME THING"
	local s = (name or ""):gsub("^Screen", ""):gsub("^Options", ""):gsub("Options$", "")
	s = s:gsub("(%l)(%u)", "%1 %2")
	return s ~= "" and string.upper(s) or "OPTIONS"
end

-- the ground under the options (underlay)
function rxoUnderlay()
	return Def.ActorFrame {
		Def.Quad {
			InitCommand = function(self)
				self:FullScreen():diffuse(RXO.bg)
			end,
		},
		-- a faint lime glow at the top left, like the menu's
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(0, 0):zoomto(SCREEN_WIDTH, rxoY(420))
				self:diffusetopedge(color("0.83,1,0.23,0.06")):diffusebottomedge(color("0.83,1,0.23,0"))
			end,
		},
	}
end

local function label(font, x, y, px, align, text, c, framed)
	return LoadFont(font) .. {
		InitCommand = function(self)
			self:halign(align or 0):valign(0.5):xy(rxoX(x), framed and rxoTop(y) or rxoY(y)):zoom(rxoZoom(font, px))
			self:settext(text or ""):diffuse(c or RXO.text)
		end,
	}
end

-- the header, the screen's title and the keys at the bottom (overlay).
-- help: {{key, what}, ...}
function rxoOverlay(help)
	local W = 1920
	local t = Def.ActorFrame {}
	-- header bar
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(0, 0):zoomto(SCREEN_WIDTH, rxoY(72)):diffuse(RXO.ink):diffusealpha(0.95)
		end,
	}
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(0, rxoY(72)):zoomto(SCREEN_WIDTH, math.max(1, rxoY(1))):diffuse(RXO.white):diffusealpha(0.9)
		end,
	}
	t[#t + 1] = label("RXO Heavy", 48, 36, 26, 0, "res extensa", RXO.white)
	t[#t + 1] = label("RXO Heavy", 260, 36, 18, 0, "", RXO.muted) .. {
		OnCommand = function(self)
			local s = SCREENMAN:GetTopScreen()
			local name = s and s:GetName() or ""
			self:settext(name == "ScreenOptionsService" and "OPTIONS" or ("OPTIONS  /  " .. rxoTitle(name)))
		end,
	}
	-- the title
	t[#t + 1] = LoadFont("RXO Black") .. {
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(rxoX(RXO.left - 6), rxoTop(160)):zoom(rxoZoom("RXO Black", 96))
			self:diffuse(RXO.white):maxwidth((RXO.right - RXO.left) * rxoScale() / rxoZoom("RXO Black", 96))
		end,
		OnCommand = function(self)
			local s = SCREENMAN:GetTopScreen()
			self:settext(rxoTitle(s and s:GetName() or ""))
			self:addx(rxoY(30)):diffusealpha(0):decelerate(0.35):addx(-rxoY(30)):diffusealpha(1)
		end,
	}
	-- a lime rule under the title
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(rxoX(RXO.left), rxoTop(222)):zoomto(0, rxoY(6)):diffuse(RXO.lime)
		end,
		OnCommand = function(self)
			self:sleep(0.05):decelerate(0.5):zoomto(rxoY(90), rxoY(6))
		end,
	}
	-- keys help
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(rxoX(RXO.left), rxoTop(1004)):zoomto((RXO.right - RXO.left) * rxoScale(), math.max(1, rxoY(1))):diffuse(RXO.line)
		end,
	}
	-- each key right after the one before it
	local keys = Def.ActorFrame {
		OnCommand = function(self)
			local x = rxoX(RXO.left)
			for i = 1, #(help or {}) do
				local k, w = self:GetChild("Key" .. i), self:GetChild("What" .. i)
				k:x(x)
				x = x + k:GetZoomedWidth() + rxoY(10)
				w:x(x)
				x = x + w:GetZoomedWidth() + rxoY(48)
			end
		end,
	}
	for i, p in ipairs(help or {}) do
		keys[#keys + 1] = label("RXO Heavy", RXO.left, 1040, 18, 0, p[1], RXO.lime, true) .. {Name = "Key" .. i}
		keys[#keys + 1] = label("RXO Heavy", RXO.left, 1040, 18, 0, p[2], RXO.muted, true) .. {Name = "What" .. i}
	end
	t[#t + 1] = keys
	return t
end

-- the band behind the focused row (LineHighlight); w: its width in 1920 px
function rxoLineHighlight(h)
	local w = RXO.right - RXO.left + 80
	return Def.ActorFrame {
		Def.Quad {
			InitCommand = function(self)
				self:zoomto(w * rxoScale(), rxoY(h)):diffuse(RXO.band)
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):x(-w / 2 * rxoScale()):zoomto(rxoY(8), rxoY(h)):diffuse(RXO.lime)
			end,
		},
	}
end
