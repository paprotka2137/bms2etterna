local usersZoom = 0.45
local usersWidth = capWideScale(50,66)
local usersWidthSmall = capWideScale(36,48)
local usersWidthZoom = usersWidth * (1 / usersZoom)
local usersWidthSmallZoom = usersWidthSmall * (1 / usersZoom)
local usersRowSize = 7
local usersRowSizeSmall = 10
local usersX = 6
local usersY = SCREEN_TOP + 40
local usersXGap = 3
local usersYGap = 4
local usersHeight = 8

local top = SCREENMAN:GetTopScreen()
local qty = 0
local posit = getMainColor("positive")
local negat = getMainColor("negative")
local enable = getMainColor("enabled")
local disabled = getMainColor("disabled")
local highlight = getMainColor("highlight")

local r =
	Def.ActorFrame {
	BeginCommand = function(self)
		self:queuecommand("Set")
	end,
	InitCommand = function(self)
		self:queuecommand("Set")
	end,
	SetCommand = function(self)
		top = SCREENMAN:GetTopScreen()
	end,
	UsersUpdateMessageCommand = function(self)
		self:queuecommand("Set")
	end
}

local function userLabel(i)
	local aux =
		LoadFont("Common Normal") ..
		{
			Name = i,
			BeginCommand = function(self)
				self:halign(0)
				self:zoom(usersZoom):diffuse(posit):queuecommand("Set")
			end,
			SetCommand = function(self)
				if SCREENMAN:GetTopScreen():GetName() ~= "ScreenNetSelectMusic" then
					return
				end
				local num = self:GetName() + 0
				qty = top:GetUserQty()
				if num <= qty then
					local str = ""
					str = str .. top:GetUser(num)
					self:settext(str)
					local state = top:GetUserState(num)
					if state == 3 then
						-- eval
						self:diffuse(posit)
					elseif state == 2 then
						-- playing
						self:diffuse(disabled)
					elseif state == 4 then
						-- options
						self:diffuse(highlight)
					else -- 1 == can play
						local ready = top:GetUserReady(num)
						if ready then
							self:diffuse(enable)
						else
							self:diffuse(negat)
						end
					end
				else
					self:settext("")
				end
				if hideMSD() then
					-- 7k: the free strip between the chart graph and the score
					-- panels of the ECFN layout, 6 names per row
					local s = ecfnScale()
					self:x(ecfnX(25 + 150 * ((i-1) % 6)))
					self:y(ecfnY(575 + math.floor((i-1) / 6) * 42))
					self:maxwidth(140 * s / usersZoom)
				elseif qty < 8 then
					self:x(usersX + (usersWidth + usersXGap) * ((i-1) % usersRowSize))
					self:y(usersY + 6.5)
					self:maxwidth(usersWidthZoom)
				elseif qty < 15 then
					self:x(usersX + (usersWidth + usersXGap) * ((i-1) % usersRowSize))
					self:y(usersY + math.floor((i-1) / usersRowSize) * (usersHeight + usersYGap))
					self:maxwidth(usersWidthZoom)
				else
					self:x(usersX + (usersWidthSmall + usersXGap/3) * ((i-1) % usersRowSizeSmall))
					self:y(usersY + math.floor((i-1) / usersRowSizeSmall) * (usersHeight + usersYGap))
					self:maxwidth(usersWidthSmallZoom)
				end
			end,
			PlayerJoinedMessageCommand = function(self)
				self:queuecommand("Set")
			end,
			PlayerUnjoinedMessageCommand = function(self)
				self:queuecommand("Set")
			end,
			UsersUpdateMessageCommand = function(self)
				self:queuecommand("Set")
			end
		}
	return aux
end

-- 7k: under each name the player's rating (O2rating on an O2Jam chart,
-- BMSMPInfo) and their best on the picked chart from the ranking site
local function onO2()
	return isO2JamPlay ~= nil and isO2JamPlay()
end
-- the player's best on the picked chart ("" while the site has not answered)
local function bestOnChart(name)
	local steps = GAMESTATE:GetCurrentSteps()
	if not (steps and BMSRanking and BMSRanking.chart) then
		return ""
	end
	local board = BMSRanking.chart(steps:GetChartKey())
	if not board or board.err then
		return ""
	end
	local me = string.lower(name)
	for _, row in ipairs(board.rows or {}) do
		if string.lower(row.name) == me then
			return BMSRanking.rate(board, row)
		end
	end
	return "no play"
end
local function statsText(name)
	if not BMSMPInfo then
		return bestOnChart(name)
	end
	local e = BMSMPInfo.get(name)
	local rating = onO2() and BMSMPInfo.o2Text(e and e.o2) or BMSMPInfo.bmsText(e and e.bms)
	local best = bestOnChart(name)
	return rating .. (best ~= "" and ("  " .. best) or "")
end
local function userStats(i)
	local function set(self)
		self:queuecommand("Set")
	end
	return LoadFont("Common Normal") .. {
		InitCommand = function(self)
			self:halign(0):diffuse(color("0.8,0.85,0.9,1"))
		end,
		BeginCommand = set,
		UsersUpdateMessageCommand = set,
		PlayerJoinedMessageCommand = set,
		PlayerUnjoinedMessageCommand = set,
		BMSMPInfoLoadedMessageCommand = set,
		BMSBoardLoadedMessageCommand = set,
		CurrentStepsChangedMessageCommand = set,
		CurrentStepsP1ChangedMessageCommand = set,
		SetCommand = function(self)
			local tp = SCREENMAN:GetTopScreen()
			if not hideMSD() or not tp or tp:GetName() ~= "ScreenNetSelectMusic" or i > tp:GetUserQty() then
				self:settext("")
				return
			end
			local s = ecfnScale()
			self:x(ecfnX(25 + 150 * ((i-1) % 6)))
			self:y(ecfnY(594 + math.floor((i-1) / 6) * 42))
			self:zoom(0.3):maxwidth(140 * s / 0.3)
			self:settext(statsText(tp:GetUser(i)))
		end,
	}
end

for i = 1,20  do
	r[#r + 1] = userLabel(i)
	r[#r + 1] = userStats(i)
end

return r
