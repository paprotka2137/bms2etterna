-- title menu: once per game start, a note when an installed theme or
-- noteskin has an update on the site. Clicking it opens Updates & Addons
-- (ScreenBMSAddons, see Scripts/BMSAddons.lua).

if not BMSAddons or not DLMAN.BMSUpdateGet or not DLMAN.BMSAddonsFromSite then
	return Def.ActorFrame {}
end

local frame
local count = 0

local function show(n)
	if not frame then
		return
	end
	count = n
	frame:GetChild("Text"):settext(n .. (n == 1 and " addon update" or " addon updates") .. " waiting: Updates & Addons")
	frame:visible(true):diffusealpha(0):decelerate(0.3):diffusealpha(1)
end

return Def.ActorFrame {
	InitCommand = function(self)
		frame = self
		self:xy(SCREEN_WIDTH - 16, SCREEN_HEIGHT - 18):visible(false)
	end,
	BeginCommand = function(self)
		if BMSAddonsCount then
			if BMSAddonsCount > 0 then
				show(BMSAddonsCount)
			end
		elseif not BMSAddonsChecked then
			BMSAddonsChecked = true
			BMSAddons.fetch(function(list)
				BMSAddonsCount = BMSAddons.updates(list)
				if BMSAddonsCount > 0 then
					show(BMSAddonsCount)
				end
			end)
		end
		SCREENMAN:GetTopScreen():AddInputCallback(function(event)
			if count > 0 and frame and frame:GetVisible() and event.type == "InputEventType_FirstPress"
				and event.DeviceInput.button == "DeviceButton_left mouse button"
				and isOver(frame:GetChild("Back")) then
				SCREENMAN:SetNewScreen("ScreenBMSAddons")
			end
		end)
	end,
	OffCommand = function(self)
		frame = nil
	end,
	Def.Quad {
		Name = "Back",
		InitCommand = function(self)
			self:halign(1):zoomto(330, 22):diffuse(color("0.05,0.06,0.09,0.85"))
		end,
	},
	Def.Quad {
		InitCommand = function(self)
			self:halign(1):x(-328):zoomto(2, 22):diffuse(color("#ffcc66"))
		end,
	},
	LoadFont("Common Normal") .. {
		Name = "Text",
		InitCommand = function(self)
			self:halign(1):x(-10):zoom(0.36):maxwidth(310 / 0.36):diffuse(color("#ffcc66"))
		end,
	},
}
