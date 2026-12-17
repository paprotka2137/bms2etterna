local t = Def.ActorFrame {}
local topFrameHeight = 35
local bottomFrameHeight = 54
local borderWidth = 4
-- 7k song select: see-through bars over the ECFN background
local ecfn = Var("ecfn") == true
local frameColor = ecfn and rxColor("bg", 0.97) or getMainColor("frames")
if ecfn then
	borderWidth = 1
end
local borderColor = ecfn and rxColor("line2") or getMainColor("highlight")
-- there the ECFN top bar replaces the top frame and the bottom one ends
-- before the wheel, which runs down the whole right side
-- the footer runs the whole width under the centered wheel
local bottomWidth = SCREEN_WIDTH

--Frames
if not ecfn then
	t[#t + 1] = UIElements.QuadButton(1, 1) .. {
		InitCommand = function(self)
			self:xy(0, 0):halign(0):valign(0):zoomto(SCREEN_WIDTH, topFrameHeight):diffuse(frameColor)
		end
	}
end

t[#t + 1] = UIElements.QuadButton(1, 1) .. {
	InitCommand = function(self)
		self:xy(0, SCREEN_HEIGHT):halign(0):valign(1):zoomto(bottomWidth, bottomFrameHeight):diffuse(frameColor)
	end
}

--FrameBorders
if not ecfn then
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:xy(0, topFrameHeight):halign(0):valign(1):zoomto(SCREEN_WIDTH, borderWidth):diffuse(borderColor):diffusealpha(
				0.5
			)
		end
	}
end

t[#t + 1] = Def.Quad {
	InitCommand = function(self)
		self:xy(0, SCREEN_HEIGHT - bottomFrameHeight):halign(0):valign(0):zoomto(bottomWidth, borderWidth):diffuse(borderColor):diffusealpha(ecfn and 1 or 0.5)
	end
}

-- 7k: the bottom bar as a bms1.6 status bar (user asked 2026-12-16): a
-- raised strip, the avatar in a sunken frame, the player's numbers in sunken
-- cells, an etched line, the Refresh songs button and a status cell on the
-- right (_PlayerInfo.lua writes the text). 1920x1080 layout units.
if ecfn then
	local s = ecfnScale()
	local bar = Def.ActorFrame {
		InitCommand = function(self)
			self:xy(ecfnOX(), SCREEN_HEIGHT - 1080 * s):zoom(s)
		end,
		vgEdges(-1000, 959, 3920, 122, false),
		vgEdges(18, 971, 94, 94, true),
		vgEtchV(800, 974, 92),
		vgButtonFace(1690, 974, 210, 38, false),
		vgField(1330, 1024, 570, 40),
	}
	for i = 1, 4 do
		bar[#bar + 1] = vgField(132 + (i - 1) * 164, 1016, 156, 52)
	end
	t[#t + 1] = bar
end

--[[
if themeConfig:get_data().global.TipType == 2 or themeConfig:get_data().global.TipType == 3 then
	t[#t + 1] =
		LoadFont("Common Normal") ..
		{
			InitCommand = function(self)
				self:xy(SCREEN_CENTER_X, SCREEN_BOTTOM - 7):zoom(0.35):settext(
					getRandomQuotes(themeConfig:get_data().global.TipType)
				):diffuse(borderColor):diffusealpha(0):zoomy(0):maxwidth((SCREEN_WIDTH - 350) / 0.35)
			end,
			BeginCommand = function(self)
				self:sleep(2)
				self:smooth(1)
				self:diffusealpha(1)
				self:zoomy(0.35)
			end
		}
end
]]

return t
