-- bms1.6: a title menu choice as a flat launcher button: a raised olive
-- face with its bevel, the focused one sunk in the mustard selection.
-- Sizes are in 1920x1080 space.
local gc = Var("GameCommand")
local s = ecfnScale()
local index = (gc.GetIndex and gc:GetIndex() or 0) + 1
local w, h = 620 * s, 48 * s

local function edge(name, x, y, ew, eh)
	return Def.Quad {
		Name = name,
		InitCommand = function(self)
			self:halign(0):valign(0):xy(x, y):zoomto(ew, eh)
		end,
	}
end

local function paint(self, on)
	local lt, dk = rxColor("line2"), rxColor("line")
	if on then
		lt, dk = dk, lt
	end
	self:GetChild("Face"):diffuse(on and rxColor("select") or rxColor("face"))
	self:GetChild("T"):diffuse(lt)
	self:GetChild("L"):diffuse(lt)
	self:GetChild("B"):diffuse(dk)
	self:GetChild("R"):diffuse(dk)
	self:GetChild("Num"):diffuse(on and rxColor("text") or rxColor("dim"))
	self:GetChild("Name"):diffuse(on and rxColor("white") or rxColor("text"))
end

local one = math.max(1, s)
return Def.ActorFrame {
	InitCommand = function(self)
		paint(self, false)
	end,
	GainFocusCommand = function(self)
		paint(self, true)
	end,
	LoseFocusCommand = function(self)
		paint(self, false)
	end,
	edge("Face", 0, -h / 2, w, h),
	edge("T", 0, -h / 2, w, one),
	edge("L", 0, -h / 2, one, h),
	edge("B", 0, h / 2 - one, w, one),
	edge("R", w - one, -h / 2, one, h),
	LoadFont(rxFont.normal) .. {
		Name = "Num",
		Text = string.format("%02d", index),
		InitCommand = function(self)
			self:halign(0):x(20 * s):zoom(rxZoom(rxFont.normal, 16 * s))
		end,
	},
	LoadFont(rxFont.semibold) .. {
		Name = "Name",
		Text = THEME:GetString("ScreenTitleMenu", gc:GetText()),
		InitCommand = function(self)
			local z = rxZoom(rxFont.semibold, 20 * s)
			self:halign(0):x(64 * s):zoom(z):maxwidth((w - 90 * s) / z)
		end,
	},
}
