-- The lane order this song plays on, as small keys next to the bottom of
-- the notefield (the same keys as the lane picker and the site: a key takes
-- the color of the chart lane on it, tall or short by where it sits).
-- 7K: 1 3 5 7 white, 2 4 6 blue. 9K: the pop'n colors (white yellow green
-- blue red blue green yellow white). 10K and DP: the keys of each side in
-- two groups (1P, 2P), the 10K sides with the 5 key colors (1 3 5 white,
-- 2 4 blue); the scratch lanes never move, so they are not shown.
-- Only for moved lanes (Mirror, Random, R-Random, custom); S-Random and
-- H-Random move notes one by one, so they just show their name. Customize
-- Gameplay moves it (key .) and sizes it (key ;).

if not hideMSD() or not isBMSStyle(GAMESTATE:GetCurrentStyle()) then
	return Def.ActorFrame {}
end

local KW, KG = 11, 2
local SIDE_GAP = 8 -- between the 1P and 2P keys of 10K and DP
local KH_WHITE, KH_BLUE = 16, 12
local C_WHITE = color("#e9ecf3")
local C_BLUE = color("#2f6fe0")
local C_YELLOW = color("#f2d64b")
local C_GREEN = color("#54c45e")
local C_RED = color("#e04848")
local C_DARK = color("0.07,0.08,0.11,1")
local C_MUTED = color("0.75,0.8,0.9,1")

-- keys of one side and how many sides, by the keymode
local cols = GAMESTATE:GetCurrentStyle():ColumnsPerPlayer()
local perSide, sides = 7, 1
if cols == 9 then
	perSide = 9
elseif cols == 10 then
	perSide, sides = 5, 2
elseif cols == 16 then
	perSide, sides = 7, 2
end
local numKeys = perSide * sides
local identity = string.sub("123456789", 1, perSide)
local identityOrder = sides == 2 and (identity .. " " .. identity) or identity

-- color of a chart lane d (1..perSide) and whether its number is dark
local POPN = {C_WHITE, C_YELLOW, C_GREEN, C_BLUE, C_RED, C_BLUE, C_GREEN, C_YELLOW, C_WHITE}
local function keyColor(d)
	if perSide == 9 then
		local c = POPN[d]
		return c, c ~= C_BLUE and c ~= C_RED
	end
	if d % 2 == 1 then
		return C_WHITE, true
	end
	return C_BLUE, false
end

-- left x of the key at position i (1..numKeys)
local function keyX(i)
	local side = math.floor((i - 1) / perSide)
	return (i - 1) * (KW + KG) + side * SIDE_GAP
end
local totalW = keyX(numKeys) + KW

local labels = {
	BMSArrange_Mirror = "MIRROR",
	BMSArrange_Random = "RANDOM",
	BMSArrange_CRandom = "RANDOM (COLORS)",
	BMSArrange_RRandom = "R-RANDOM",
	BMSArrange_SRandom = "S-RANDOM",
	BMSArrange_HRandom = "H-RANDOM",
	BMSArrange_Custom = "RANDOM", -- a picked lane order shows as RANDOM, like on the site
}

local allowedCustomization = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).CustomizeGameplay

local function current()
	local po = GAMESTATE:GetPlayerState():GetPlayerOptions("ModsLevel_Stage")
	local label = labels[po:ArrangeSetting()]
	-- 10K / DP: the 2P side's own option and FLIP
	if sides == 2 and po.BMSArrange2P and po:BMSArrange2P() then
		local l2 = labels[po:Arrange2PSetting()]
		if label or l2 then
			label = (label or "OFF") .. " / " .. (l2 or "OFF")
		end
	end
	if sides == 2 and po.BMSFlip and po:BMSFlip() then
		label = label and ("FLIP, " .. label) or "FLIP"
	end
	local order = GAMESTATE.GetBMSLaneOrder and GAMESTATE:GetBMSLaneOrder() or ""
	-- one digit per key, the sides one after the other
	order = order:gsub("%s", "")
	order = (#order == numKeys) and order or nil
	-- Customize Gameplay shows it even with the lanes off, so it can be moved
	if allowedCustomization and label == nil then
		return "LANE ORDER", (identityOrder:gsub("%s", ""))
	end
	return label, order
end

-- right edge and bottom of the notefield, the same sums as lanecover.lua
local function place(self)
	local cols = GAMESTATE:GetCurrentStyle():ColumnsPerPlayer()
	local mv = MovableValues or {}
	local scale = getNoteFieldScale and getNoteFieldScale(PLAYER_1) or 1
	local right = NotefieldLayout().right
	local x = SCREEN_CENTER_X
	local screen = SCREENMAN:GetTopScreen()
	local player = screen and screen:GetChild("PlayerP1")
	if player then
		x = player:GetX()
	end
	self:xy(x + right * scale + 8, SCREEN_BOTTOM - 40)
end

local t = Def.ActorFrame {
	Name = "LaneOrder",
	InitCommand = function(self)
		if allowedCustomization and Movable and Movable.DeviceButton_period then
			for _, key in ipairs({"DeviceButton_period", "DeviceButton_;"}) do
				if Movable[key] then
					Movable[key].element = self
					Movable[key].condition = true
					Movable[key].Border = self:GetChild("Border")
				end
			end
		end
	end,
	OnCommand = function(self)
		-- a position set in Customize Gameplay (key .), otherwise next to
		-- the notefield
		local mv = MovableValues or {}
		if mv.LaneOrderX and mv.LaneOrderY and mv.LaneOrderX >= 0 and mv.LaneOrderY >= 0 then
			self:xy(mv.LaneOrderX, mv.LaneOrderY)
		else
			place(self)
			-- the wide DP and 10K keys stay on the screen
			local z = (MovableValues and MovableValues.LaneOrderZoom) or 1
			local maxX = SCREEN_RIGHT - totalW * z - 4
			if self:GetX() > maxX then
				self:x(math.max(SCREEN_LEFT + 4, maxX))
			end
			if MovableValues then
				MovableValues.LaneOrderX = self:GetX()
				MovableValues.LaneOrderY = self:GetY()
			end
		end
		-- size set in Customize Gameplay (key ;)
		if MovableValues and MovableValues.LaneOrderZoom == nil then
			MovableValues.LaneOrderZoom = 1
		end
		self:zoom(mv.LaneOrderZoom or 1)
		self:playcommand("Show")
	end,
	DoneLoadingNextSongMessageCommand = function(self)
		self:playcommand("Show")
	end,
	ShowCommand = function(self)
		local label, order = current()
		self:visible(label ~= nil and MovableIsOn("LaneOrder"))
	end,
	LoadFont("Common Normal") .. {
		InitCommand = function(self)
			self:halign(0):valign(1):xy(0, -KH_WHITE - 4):zoom(0.3):diffuse(C_MUTED)
		end,
		ShowCommand = function(self)
			local label = current()
			self:settext(label or "")
		end,
	},
}

for k = 1, numKeys do
	local x = keyX(k)
	local pos = (k - 1) % perSide + 1
	local h = pos % 2 == 1 and KH_WHITE or KH_BLUE
	t[#t + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(x, -KH_WHITE):zoomto(KW, h)
		end,
		ShowCommand = function(self)
			local _, order = current()
			local d = order and tonumber(order:sub(k, k))
			self:visible(d ~= nil)
			if d then
				self:diffuse((keyColor(d)))
			end
		end,
	}
	t[#t + 1] = LoadFont("Common Normal") .. {
		InitCommand = function(self)
			self:xy(x + KW / 2, -KH_WHITE + h - 6):zoom(0.3)
		end,
		ShowCommand = function(self)
			local _, order = current()
			local d = order and order:sub(k, k)
			self:visible(d ~= nil)
			if d then
				local _, dark = keyColor(tonumber(d))
				self:settext(d):diffuse(dark and C_DARK or color("1,1,1,1"))
			end
		end,
	}
end

-- the outline Customize Gameplay drags it by (label and keys)
t[#t + 1] = MovableBorder(totalW, KH_WHITE + 14, 1, totalW / 2, -KH_WHITE / 2 - 6)

return t
