-- Res Extensa key config (ScreenMapControllers), Poster style (r11): the
-- header with the title and the slot groups, and the keys help at the
-- bottom. The rows are the engine's, laid out by Scripts/RXKeyConfig.lua.
-- 1920x1080 space, scaled.
local W, H = 1920, 1080
local scale = SCREEN_HEIGHT / H
local side = (SCREEN_WIDTH / scale - W) / 2 + 2
local ink = color("#0a0a0a")
local K = rxKC

local t = Def.ActorFrame {
	InitCommand = function(self)
		self:xy((SCREEN_WIDTH - W * scale) / 2, 0):zoom(scale)
	end,
}

-- header bar
t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:halign(0):valign(0):xy(-side, 0):zoomto(W + side * 2, 72):diffuse(ink):diffusealpha(0.95)
	end,
}
t[#t + 1] = rxHLine(-side, 72, W + side * 2, rxColor("white", 0.9))
t[#t + 1] = rxLabel(rxFont.heavy, 48, 36, 26, 0, "res extensa", rxColor("white"))
t[#t + 1] = rxLabel(rxFont.heavy, 260, 36, 18, 0, "OPTIONS  /  KEY CONFIG", rxColor("muted"))

-- the title
t[#t + 1] = LoadFont(rxFont.black) .. {
	InitCommand = function(self)
		self:halign(0):valign(0.5):xy(K.LEFT - 6, 150):zoom(rxZoom(rxFont.black, 96))
		self:settext("KEY CONFIG"):diffuse(rxColor("white"))
	end,
	OnCommand = function(self)
		self:addx(30):diffusealpha(0):decelerate(0.35):addx(-30):diffusealpha(1)
	end,
}
t[#t + 1] = rxLabel(rxFont.heavy, K.LEFT, 214, 22, 0, "7K  ·  9K  ·  10K  ·  DP", rxColor("lime"))

-- the input devices (the engine's list is placed by the metrics under this)
t[#t + 1] = rxLabel(rxFont.heavy, K.GROUP2, 128, 14, 0, "DEVICES", rxColor("lime"))

-- column captions and the two sides
local capY = 268
t[#t + 1] = rxLabel(rxFont.heavy, K.LEFT, capY, 14, 0, "MODE", rxColor("muted"))
t[#t + 1] = rxLabel(rxFont.heavy, K.NAMEX, capY, 14, 0, "BUTTON", rxColor("muted"))
t[#t + 1] = rxLabel(rxFont.heavy, K.MENUX, capY, 14, 0, "IN MENUS", rxColor("muted"))
local function sideHead(x, label, note)
	local f = Def.ActorFrame {
		rxLabel(rxFont.heavy, x, capY - 4, 24, 0, label, rxColor("white")),
		rxLabel(rxFont.heavy, x + K.GROUPW, capY - 2, 14, 1, note, rxColor("muted")),
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(x, capY + 20):zoomto(0, 2):diffuse(rxColor("white"))
			end,
			OnCommand = function(self)
				self:sleep(0.05):decelerate(0.5):zoomto(K.GROUPW, 2)
			end,
		},
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(x, capY + 15):zoomto(0, 12):diffuse(rxColor("lime"))
			end,
			OnCommand = function(self)
				self:sleep(0.05):decelerate(0.5):zoomto(60, 12)
			end,
		},
	}
	return f
end
t[#t + 1] = sideHead(K.GROUP1, "1P SIDE", "ALL MODES")
t[#t + 1] = sideHead(K.GROUP2, "2P SIDE", "DP + 10K ONLY")

-- keys help
local footY = 1036
t[#t + 1] = rxHLine(K.LEFT, 1000, K.RIGHT - K.LEFT, rxColor("line2"))
local help = {
	{"ARROWS", "MOVE"},
	{"ENTER", "SET KEY"},
	{"DELETE", "CLEAR"},
	{"M", "MARK"},
	{"ESC", "EXIT"},
}
local hx = K.LEFT
for _, p in ipairs(help) do
	local key, what = p[1], p[2]
	local x = hx
	t[#t + 1] = Def.ActorFrame {
		-- the action right after its key
		OnCommand = function(self)
			local k = self:GetChild("Key")
			self:GetChild("What"):x(x + k:GetZoomedWidth() + 10)
		end,
		LoadFont(rxFont.heavy) .. {
			Name = "Key",
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(x, footY):zoom(rxZoom(rxFont.heavy, 18))
				self:settext(key):diffuse(rxColor("lime"))
			end,
		},
		LoadFont(rxFont.heavy) .. {
			Name = "What",
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(x + 80, footY):zoom(rxZoom(rxFont.heavy, 18))
				self:settext(what):diffuse(rxColor("muted"))
			end,
		},
	}
	hx = hx + 230
end

return t
