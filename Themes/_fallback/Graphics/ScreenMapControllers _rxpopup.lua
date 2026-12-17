-- Res Extensa key config: a Poster popup over the screen (r11). The warning,
-- the "menu keys not mapped" message and the empty set list prompt use it.
-- head: the lime line; body: the text (nil = given by a SetText command).
-- onCmd / offCmd: the engine's commands that show and hide it.
local head, body, onCmd, offCmd = ...
local W, H = 1920, 1080
local scale = math.min(SCREEN_HEIGHT / H, SCREEN_WIDTH / W)
local side = (SCREEN_WIDTH / scale - W) / 2 + 2
local vside = math.max(0, (SCREEN_HEIGHT / scale - H) / 2) + 2
local ink = color("#0a0a0a")

local function fadeIn(self, a)
	self:stoptweening():diffusealpha(0):decelerate(0.25):diffusealpha(a or 1)
end
local function fadeOut(self)
	self:stoptweening():linear(0.3):diffusealpha(0)
end

local box = Def.ActorFrame {
	InitCommand = function(self)
		-- over the screen's header and footer too
		self:draworder(150)
		self:xy((SCREEN_WIDTH - W * scale) / 2, (SCREEN_HEIGHT - H * scale) / 2):zoom(scale)
	end,
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(-side, -vside):zoomto(W + side * 2, H + vside * 2):diffuse(ink):diffusealpha(0)
		end,
		[onCmd .. "Command"] = function(self) fadeIn(self, 0.92) end,
		[offCmd .. "Command"] = fadeOut,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(120, 470):zoomto(1680, 2):diffuse(color("#ffffff")):diffusealpha(0)
		end,
		[onCmd .. "Command"] = function(self) fadeIn(self) end,
		[offCmd .. "Command"] = fadeOut,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(120, 464):zoomto(120, 14):diffuse(rxkcColor("lime")):diffusealpha(0)
		end,
		[onCmd .. "Command"] = function(self) fadeIn(self) end,
		[offCmd .. "Command"] = fadeOut,
	},
	LoadFont(rxkcFont.heavy) .. {
		InitCommand = function(self)
			self:halign(0):valign(1):xy(120, 440):zoom(rxkcZoom(rxkcFont.heavy, 44))
			self:settext(head):diffuse(rxkcColor("lime")):diffusealpha(0)
		end,
		[onCmd .. "Command"] = function(self) fadeIn(self) end,
		[offCmd .. "Command"] = fadeOut,
	},
}

-- the text; a SetText command can bring its own (param.Text)
local text = LoadFont(rxkcFont.heavy) .. {
	InitCommand = function(self)
		local z = rxkcZoom(rxkcFont.heavy, 28)
		self:halign(0):valign(0):xy(120, 510):zoom(z):wrapwidthpixels(1680 / z)
		self:settext(body or ""):diffuse(color("#ffffff")):diffusealpha(0)
	end,
}
text[onCmd .. "Command"] = function(self, param)
	if param and param.Text then
		self:settext(param.Text)
	end
	fadeIn(self)
end
text[offCmd .. "Command"] = fadeOut
box[#box + 1] = text

return box
