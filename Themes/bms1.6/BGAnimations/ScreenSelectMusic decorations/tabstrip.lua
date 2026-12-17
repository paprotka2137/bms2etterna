-- bms1.6 chart browser layout: the 1-8 window tabs (Ranking, Profile, ...)
-- drawn like the table's own tabs, in a row along the bottom of the browser
-- window, as wide as its table. tabs.lua keeps the keys and hides its own
-- strip in this layout; it hands its tab list over in BMS16Tabs.
if not hideMSD() or not BMS16Tabs then
	return Def.ActorFrame {}
end
local s = ecfnScale()
local T = BMS16Tabs
local list = T.list
local X0, W0, Y, H, GAP = 36, 1298, 884, 32, 4
local w = (W0 - GAP * (#list - 1)) / #list
local layout = false

local function windowOpen()
	local i = getTabIndex()
	return i ~= 0 and i ~= 3
end

local f = Def.ActorFrame {
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(s):visible(false)
	end,
	BMS16BrowserStateMessageCommand = function(self, params)
		layout = params.open
		self:visible(layout)
		self:playcommand("Set")
	end,
	TabChangedMessageCommand = function(self)
		self:playcommand("Set")
	end,
}
for pos, index in ipairs(list) do
	local x = X0 + (pos - 1) * (w + GAP)
	local function isOpen()
		return T.isOpen(index)
	end
	f[#f + 1] = Def.ActorFrame {
		BeginCommand = function(self)
			if index == T.download and T.multi() then
				self:visible(false)
			end
		end,
		Def.ActorFrame {
			vgButtonFace(x, Y, w, H, false),
			SetCommand = function(self)
				self:visible(not isOpen())
			end,
		},
		Def.ActorFrame {
			vgButtonFace(x, Y, w, H, true),
			SetCommand = function(self)
				self:visible(isOpen())
			end,
		},
		Def.Quad {
			Name = "Hover",
			InitCommand = function(self)
				self:halign(0):valign(0):xy(x + 1, Y + 1):zoomto(w - 2, H - 2):diffuse(rxColor("faceHi", 0.5)):visible(false)
			end,
		},
		LoadFont(rxFont.semibold) .. {
			InitCommand = function(self)
				local z = rxZoom(rxFont.semibold, 16)
				self:xy(x + w / 2, Y + H / 2):zoom(z):maxwidth((w - 12) / z)
				self:settext((T.keys[pos] or "") .. "  " .. T.label(index))
			end,
			SetCommand = function(self)
				self:diffuse(isOpen() and rxColor("accent") or rxColor("text"))
			end,
		},
		UIElements.QuadButton(1, 1) .. {
			InitCommand = function(self)
				self:halign(0):valign(0):xy(x, Y):zoomto(w, H):diffusealpha(0)
			end,
			MouseOverCommand = function(self)
				self:GetParent():GetChild("Hover"):visible(true)
			end,
			MouseOutCommand = function(self)
				self:GetParent():GetChild("Hover"):visible(false)
			end,
			MouseDownCommand = function(self, params)
				if layout and params.event == "DeviceButton_left mouse button" then
					T.click(index)
				end
			end,
		},
	}
end
return f
