--[[ Screen Filter ]]
local allowedCustomization = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).CustomizeGameplay
local padding = 20 -- 10px on each side
local arrowWidth = 64 -- until noteskin metrics are implemented...

--moving notefield shenanigans
local rPressed = false
local tPressed = false
local noteFieldWidth = MovableValues.NotefieldWidth
local notefieldX = MovableValues.NotefieldX
local oldWidth = noteFieldWidth
local oldspacing = MovableValues.NotefieldSpacing
local filter
local cbContainer

-- this happens when not in gameplay
if noteFieldWidth == nil then
	return Def.ActorFrame {}
end

-- customize: follow notefield width / column spacing changes (sent by
-- Scripts/02 CustomizeGameplay.lua after each change)
local function movableChanged(self, params)
	if params == nil or params.name ~= "Notefield" then
		return
	end
	if params.prop == "Width" or params.prop == "Spacing" or params.prop == "Gap" then
		self:playcommand("Update")
		oldWidth = noteFieldWidth
		oldspacing = MovableValues.NotefieldSpacing
	end
end

local style = GAMESTATE:GetCurrentStyle()
-- no style set yet (it happens when a screen loads before the theme set one):
-- draw no board instead of stopping with a Lua error
if style == nil then
	return Def.ActorFrame {}
end
local cols = style:ColumnsPerPlayer()
local hCols = math.floor(cols / 2)
local evenCols = cols - cols%2
local filterWidth = (arrowWidth * cols) + padding

local judgeThreshold = Enum.Reverse(TapNoteScore)[ComboContinue()]
local enabled = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).CBHighlight
local alpha = 0.4

local function laneHighlight()
	local pn = PLAYER_1
	local r = Def.ActorFrame {
		InitCommand = function(self)
			cbContainer = self
		end
	}
	local width = style:GetWidth(pn)
	local colWidth = width/cols
	local border = 4
	
	if not enabled then
		return r
	end
	
	for i=1,cols do
		r[#r+1] = Def.Quad{
			InitCommand = function(self)
				local reverse = GAMESTATE:GetPlayerState():GetCurrentPlayerOptions():UsingReverse()
				local receptor = reverse and THEME:GetMetric("Player", "ReceptorArrowsYStandard") or THEME:GetMetric("Player", "ReceptorArrowsYReverse")
				-- column centre and width from the notefield layout (spacing,
				-- DP gap, wide scratch: Scripts/02 CustomizeGameplay.lua)
				local L = NotefieldLayout()
				self:zoomto(L.width[i] - border * noteFieldWidth, SCREEN_HEIGHT * 2)
				self:xy(L.x[i], -receptor)
				self:diffusealpha(alpha)
				self:fadebottom(0.6):fadetop(0.6)
				self:visible(false)
			end,
			JudgmentMessageCommand=function(self,params)
				local notes = params.Notes
				local firstTrack = params.FirstTrack+1
				if params.HoldNoteScore then return end
				if params.Player == pn and params.TapNoteScore then
					local enum  = Enum.Reverse(TapNoteScore)[params.TapNoteScore]
					if enum < judgeThreshold and enum > 3 and i == firstTrack then
						self:stoptweening()
						self:visible(true)
						self:diffuse(byJudgment(params.TapNoteScore))
						self:diffusealpha(alpha)
						self:tween(0.25, "TweenType_Bezier",{0,0,0.5,0,1,1,1,1})
						self:diffusealpha(0)
					end
				end
			end,
			UpdateCommand = function(self)
				noteFieldWidth = MovableValues.NotefieldWidth
				local L = NotefieldLayout()
				self:zoomtowidth(L.width[i] - border * noteFieldWidth)
				self:x(L.x[i])
			end
		}
	end

	return r
end

local t =
	Def.ActorFrame {
	OnCommand = function()
		if (allowedCustomization) then
			-- this isnt really necessary but it stops lua errors
			-- basically this just triggers if we exit playeroptions into gameplay
			-- and i dont want to investigate what causes it
			-- but it doesnt break anything when it happens
			-- so this just stops the lua error and breaks nothing else
			if SCREENMAN:GetTopScreen() == nil then return end
		end
	end,
	MovableChangedMessageCommand = function(self, params)
		if allowedCustomization then
			movableChanged(self, params)
		end
	end
}

local filterColor = getGameplayColor("NoteFieldBG")
local filterAlphas = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).ScreenFilter
if filterAlphas == nil then
	filterAlphas = 0
else
	filterAlphas = tonumber(filterAlphas)
end

-- the screen filter behind the columns: one quad, or one per half on DP /
-- 10K so the gap between the halves stays clear
local function filterRects()
	local L = NotefieldLayout()
	local pad = padding / 2 * noteFieldWidth
	if not L.halves then
		return {{L.left - pad, L.right + pad}}
	end
	-- inner edges: padding only as far as the gap allows
	local inner = math.min(pad, L.gap / 2)
	return {
		{L.left - pad, L.halves[1].right + inner},
		{L.halves[2].left - inner, L.right + pad}
	}
end

local function placeFilter(self, k)
	local r = filterRects()[k]
	self:visible(r ~= nil)
	if r then
		self:x((r[1] + r[2]) / 2)
		self:zoomto(r[2] - r[1], SCREEN_HEIGHT * 2)
	end
end

for k = 1, 2 do
	t[#t + 1] =
		Def.Quad {
		Name = k == 1 and "SinglePlayerFilter" or "SinglePlayerFilter2",
		InitCommand = function(self)
			self:diffusecolor(filterColor)
			self:diffusealpha(filterAlphas)
			placeFilter(self, k)
			if k == 1 then
				filter = self
			end
		end,
		UpdateCommand = function(self)
			noteFieldWidth = MovableValues.NotefieldWidth
			placeFilter(self, k)
		end
	}
end

t[#t+1] = laneHighlight()

-- DP (14K, 10K): a line between the 1P and the 2P side
if isBMSDoubleStyle and isBMSDoubleStyle(style) then
	t[#t + 1] = Def.Quad {
		Name = "DPDivider",
		InitCommand = function(self)
			self:zoomto(3, SCREEN_HEIGHT * 2)
			self:diffuse(color("0.85,0.88,0.95,0.55"))
			self:playcommand("Update")
		end,
		-- in the middle between the halves; a gap already parts them
		UpdateCommand = function(self)
			local L = NotefieldLayout()
			if L.halves then
				self:x((L.halves[1].right + L.halves[2].left) / 2)
			end
			self:visible(L.gap < 1)
		end
	}
end

return t
