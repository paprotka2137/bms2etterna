local allowedCustomization = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).CustomizeGameplay
local c
local enabledCombo = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).ComboText or allowedCustomization
local CenterCombo = CenteredComboEnabled()
local CTEnabled = ComboTweensEnabled()


local function numberZoom()
    return math.max((MovableValues.ComboZoom) - 0.1, 0)
end

local function labelZoom()
    return math.max(MovableValues.ComboZoom, 0)
end

--[[
	-- old Pulse function from [Combo]:
	%function(self,param) self:stoptweening(); self:zoom(1.1*param.Zoom); self:linear(0.05); self:zoom(param.Zoom); end
]]
local Pulse = function(self, param)
	self:stoptweening()
	self:zoom(1.125 * param.Zoom * numberZoom())
	self:linear(0.05)
	self:zoom(param.Zoom * numberZoom())
end
local PulseLabel = function(self, param)
	self:stoptweening()
	self:zoom(1.125 * param.LabelZoom * labelZoom())
	self:linear(0.05)
	self:zoom(param.LabelZoom * labelZoom())
end

local function arbitraryComboX(value)
	c.Label:x(value)
	if not CenterCombo then
		c.Number:x(value - 4)
	else
		c.Number:x(value - 24)
	end
	c.Border:x(value)
  end

local function arbitraryComboZoom(value)
	c.Label:zoom(value)
	c.Number:zoom(value - 0.1)
	if allowedCustomization then
		c.Border:playcommand("ChangeWidth", {val = c.Number:GetZoomedWidth() + c.Label:GetZoomedWidth()})
		c.Border:playcommand("ChangeHeight", {val = c.Number:GetZoomedHeight()})
	end
end

local ShowComboAt = THEME:GetMetric("Combo", "ShowComboAt")
local labelColor = getComboColor("ComboLabel")
local mfcNumbers = getComboColor("Marv_FullCombo")
local pfcNumbers = getComboColor("Perf_FullCombo")
local fcNumbers = getComboColor("FullCombo")
local regNumbers = getComboColor("RegularCombo")

local translated_combo = THEME:GetString("ScreenGameplay", "ComboText")

-- DP / 10K with Split Judgment on: a second number and label under the 2P
-- side, the one of the side judged last shows the combo
local style = GAMESTATE:GetCurrentStyle()
local split = hideMSD() and playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).SplitJudgment == true
	and isBMSDoubleStyle ~= nil and isBMSDoubleStyle(style)
local halfCols = style and math.floor(style:ColumnsPerPlayer() / 2) or 0
local comboSide = 1
-- 7k: Combo Style BMS (the number goes with the judgment)
-- (or a combo skin picked: its digits go with the judgment too)
local bmsComboStyle = hideMSD() and (playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).ComboStyle == 1 or
	(getPlayerComboSkin ~= nil and getPlayerComboSkin(PLAYER_1) ~= nil))
local function sideX(side)
	local L = NotefieldLayout()
	local h = L.halves and L.halves[side]
	if not h then
		return 0
	end
	local scale = getNoteFieldScale and getNoteFieldScale(PLAYER_1) or 1
	return (h.left + h.right) / 2 * scale
end
-- performance: colors made once, and the label text set only when it changes
local labelBottom = color("0.75,0.75,0.75,1")
local missNumbers = color("#ff0000")
local missLabel = Color("Red")
local missLabelBottom = color("0.5,0,0,1")
local labelText

local t = Def.ActorFrame {
	InitCommand = function(self)
		self:vertalign(bottom)
	end,
	LoadFont("Combo", "numbers") .. {
		Name = "Number",
		InitCommand = function(self)
			if not CenterCombo then
				self:halign(1):valign(1):skewx(-0.125)
				self:xy(MovableValues.ComboX - 4, MovableValues.ComboY)
				self:visible(false)
			else
				self:halign(0.5):valign(1):skewx(-0.125)
				self:xy(MovableValues.ComboX - 24, MovableValues.ComboY)
				self:visible(false)
			end
		end
	},
	LoadFont("Common Normal") .. {
		Name = "Label",
		InitCommand = function(self)
			self:halign(0):valign(1)
			self:xy(MovableValues.ComboX, MovableValues.ComboY)
			self:diffusebottomedge(color("0.75,0.75,0.75,1"))
			self:visible(false)
		end
	},
	InitCommand = function(self)
		c = self:GetChildren()
		if (allowedCustomization) then
			Movable.DeviceButton_3.element = c
			Movable.DeviceButton_4.element = c
			Movable.DeviceButton_3.condition = enabledCombo
			Movable.DeviceButton_4.condition = enabledCombo
			Movable.DeviceButton_3.Border = self:GetChild("Border")
			Movable.DeviceButton_3.DeviceButton_left.arbitraryFunction = arbitraryComboX
			Movable.DeviceButton_3.DeviceButton_right.arbitraryFunction = arbitraryComboX
			Movable.DeviceButton_4.DeviceButton_up.arbitraryFunction = arbitraryComboZoom
			Movable.DeviceButton_4.DeviceButton_down.arbitraryFunction = arbitraryComboZoom
		end
	end,
	OnCommand = function(self)
		if (allowedCustomization) then
			c.Number:visible(true)
			c.Number:settext(1000)
			c.Label:visible(not CenterCombo)
			c.Label:settext(translated_combo)

			Movable.DeviceButton_3.propertyOffsets = {self:GetTrueX() -6, self:GetTrueY()}	-- centered to screen/valigned
			setBorderAlignment(c.Border, 0.5, 1)
		end
		arbitraryComboZoom(MovableValues.ComboZoom)
		if split then
			-- each side's pair keeps the Customize Gameplay offset from its middle
			for side, suffix in ipairs({"", "2"}) do
				local dx = sideX(side)
				c["Number" .. suffix]:x((CenterCombo and MovableValues.ComboX - 24 or MovableValues.ComboX - 4) + dx)
				c["Label" .. suffix]:x(MovableValues.ComboX + dx)
			end
			c.Number2:zoom(c.Number:GetZoom())
			c.Label2:zoom(c.Label:GetZoom())
			c.Label:settext(translated_combo)
			c.Label2:settext(translated_combo)
			labelText = translated_combo
		end
	end,
	ComboCommand = function(self, param)
		local iCombo = param.Combo
		-- BMS style: the judgment draws the number right after its name
		-- (Player judgment), this one stays hidden
		if bmsComboStyle then
			c.Number:visible(false)
			c.Label:visible(false)
			if split then
				c.Number2:visible(false)
				c.Label2:visible(false)
			end
			MESSAGEMAN:Broadcast("BMSCombo", {combo = (iCombo and iCombo >= ShowComboAt and MovableIsOn("Combo")) and iCombo or 0})
			return
		end
		-- DP split: the combo shows under the side of the last judgment
		local n, l = c.Number, c.Label
		if split then
			if comboSide == 2 then
				n, l = c.Number2, c.Label2
				c.Number:stoptweening():visible(false)
				c.Label:stoptweening():visible(false)
			else
				c.Number2:stoptweening():visible(false)
				c.Label2:stoptweening():visible(false)
			end
		end
		if not iCombo or iCombo < ShowComboAt then
			n:visible(false)
			l:visible(false)
			return
		end

		n:visible(true)
		n:settext(iCombo)
		l:visible(not CenterCombo)
		if labelText ~= translated_combo then
			l:settext(translated_combo)
			labelText = translated_combo
		end

		-- FullCombo Rewards
		if param.FullComboW1 then
			n:diffuse(mfcNumbers)
			n:glowshift()
		elseif param.FullComboW2 then
			n:diffuse(pfcNumbers)
			n:glowshift()
		elseif param.FullComboW3 then
			n:diffuse(fcNumbers)
			n:stopeffect()
		elseif param.Combo then
			n:diffuse(regNumbers)
			n:stopeffect()
			l:diffuse(labelColor)
			l:diffusebottomedge(labelBottom)
		else
			-- I actually don't know what this is.
			-- It's probably for if you want to fade out the combo after a miss.
			-- Oh well; Til death doesn't care.		-poco
			n:diffuse(missNumbers)
			n:stopeffect()
			l:diffuse(missLabel)
			l:diffusebottomedge(missLabelBottom)
		end

		--Animations
		if CTEnabled then
			local lb = 0.9
			local ub = 1.1
			local maxcombo = 100
			param.LabelZoom = scale( iCombo, 0, maxcombo, lb, ub )
			param.LabelZoom = clamp( param.LabelZoom, lb, ub )
			param.Zoom = scale( iCombo, 0, maxcombo, lb, ub )
			param.Zoom = clamp( param.Zoom, lb, ub )
			Pulse(n, param)
			PulseLabel(l, param)
		end
	end,
	-- the side of the note judged last (the combo changes right after)
	JudgmentMessageCommand = function(self, param)
		if split and not param.HoldNoteScore and param.FirstTrack ~= nil then
			comboSide = param.FirstTrack < halfCols and 1 or 2
		end
	end,
	MovableBorder(0, 0, 1, MovableValues.ComboX, MovableValues.ComboY),
}

if split then
	-- copies of Number and Label for the 2P side
	t[#t + 1] = LoadFont("Combo", "numbers") .. {
		Name = "Number2",
		InitCommand = function(self)
			self:halign(CenterCombo and 0.5 or 1):valign(1):skewx(-0.125)
			self:xy(MovableValues.ComboX - (CenterCombo and 24 or 4), MovableValues.ComboY)
			self:visible(false)
		end
	}
	t[#t + 1] = LoadFont("Common Normal") .. {
		Name = "Label2",
		InitCommand = function(self)
			self:halign(0):valign(1)
			self:xy(MovableValues.ComboX, MovableValues.ComboY)
			self:diffusebottomedge(color("0.75,0.75,0.75,1"))
			self:visible(false)
		end
	}
end

if enabledCombo then
	return t
end

return Def.ActorFrame {}
