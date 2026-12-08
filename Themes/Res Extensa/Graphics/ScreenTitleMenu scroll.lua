-- Poster title menu choice: a huge word. The selected one becomes a solid
-- white bar from the screen's left edge with the word in black and a lime
-- edge, and steps a little right. Sizes are in 1920x1080 space.
local gc = Var("GameCommand")
local s = ecfnScale()
local w, h = 880 * s, 66 * s
local ink = color("#0a0a0a")

return Def.ActorFrame {
	GainFocusCommand = function(self)
		self:finishtweening():decelerate(0.1):x(16 * s)
	end,
	LoseFocusCommand = function(self)
		self:finishtweening():decelerate(0.1):x(0)
	end,
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):x(-80 * s):zoomto(w, h):diffuse(rxColor("white")):visible(false)
		end,
		GainFocusCommand = function(self) self:visible(true) end,
		LoseFocusCommand = function(self) self:visible(false) end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):x(-96 * s):zoomto(14 * s, h):diffuse(rxColor("lime")):visible(false)
		end,
		GainFocusCommand = function(self) self:visible(true) end,
		LoseFocusCommand = function(self) self:visible(false) end,
	},
	LoadFont(rxFont.black) .. {
		Text = THEME:GetString("ScreenTitleMenu", gc:GetText()),
		InitCommand = function(self)
			local z = rxZoom(rxFont.black, 54 * s)
			self:halign(0):x(0):zoom(z):maxwidth((w - 120 * s) / z):diffuse(color("#e4e4e4"))
		end,
		GainFocusCommand = function(self) self:diffuse(ink) end,
		LoseFocusCommand = function(self) self:diffuse(color("#e4e4e4")) end,
	},
}
