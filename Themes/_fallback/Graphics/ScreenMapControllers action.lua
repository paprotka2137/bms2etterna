-- Res Extensa key config: an action row under the buttons (reset, reload,
-- save, assign marked keys, exit). The screen names the actor after the
-- action; the text is ScreenMapControllers' Action<name> string. A lime box
-- behind it when the cursor is on it.
local s = math.min(SCREEN_HEIGHT / 1080, SCREEN_WIDTH / 1920)
local K = rxKC
local ink = color("#0a0a0a")
local h = K.ROWH * s

return Def.ActorFrame {
	OnCommand = function(self)
		local name = self:GetName()
		local text = self:GetChild("Text")
		text:settext(string.upper(THEME:GetString("ScreenMapControllers", "Action" .. name)))
		self:GetChild("Box"):zoomto(text:GetZoomedWidth() + 28 * s, K.SLOTH * s)
		-- a white rule over the first action
		self:GetChild("Rule"):visible(name == "Clear")
	end,
	GainFocusCommand = function(self)
		self:GetChild("Box"):diffusealpha(1)
		self:GetChild("Text"):diffuse(ink)
	end,
	LoseFocusCommand = function(self)
		self:GetChild("Box"):diffusealpha(0)
		self:GetChild("Text"):diffuse(color("#ffffff"))
	end,

	Def.Quad {
		Name = "Rule",
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(rxKCX(K.LEFT), -h / 2)
			self:zoomto((K.RIGHT - K.LEFT) * s, 2 * s):diffuse(rxkcColor("white", 0.85)):visible(false)
		end,
	},
	Def.Quad {
		Name = "Box",
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(rxKCX(K.NAMEX - 14), 0)
			self:zoomto(200 * s, K.SLOTH * s):diffuse(rxkcColor("lime")):diffusealpha(0)
		end,
	},
	LoadFont("RXO Heavy") .. {
		Name = "Text",
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(rxKCX(K.NAMEX), 0):zoom(rxKCZoom(22))
			self:diffuse(color("#ffffff"))
		end,
	},
}
