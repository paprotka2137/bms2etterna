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
					self:y(ecfnY(575 + math.floor((i-1) / 6) * 28))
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

-- 7k room (r6 Poster song select): the room's players in the bottom of the
-- left column, three to a row: a square in the colour of the state, the name,
-- and under it the state, the player's rating (O2rating on an O2Jam chart,
-- BMSMPInfo) and their best on the picked chart from the ranking site
local states = {
	[2] = {"PLAYING", "muted"},
	[3] = {"RESULTS", "white"},
	[4] = {"OPTIONS", "#6aa8ff"},
}
local function roomUser(i)
	local tp = SCREENMAN:GetTopScreen()
	if not tp or tp:GetName() ~= "ScreenNetSelectMusic" or i > tp:GetUserQty() then
		return nil
	end
	local st = tp:GetUserState(i)
	local name = tp:GetUser(i)
	if states[st] then
		return name, states[st][1], rxColor(states[st][2])
	end
	if tp:GetUserReady(i) then
		return name, "READY", rxColor("lime")
	end
	return name, "NOT READY", color("#ff6a55")
end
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
local function posterUser(i)
	local s = ecfnScale()
	local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
	return Def.ActorFrame {
		InitCommand = function(self)
			self:xy(ecfnX(48 + 184 * col), ecfnY(820 + 48 * row))
		end,
		BeginCommand = function(self)
			self:queuecommand("Set")
		end,
		UsersUpdateMessageCommand = function(self)
			self:queuecommand("Set")
		end,
		PlayerJoinedMessageCommand = function(self)
			self:queuecommand("Set")
		end,
		PlayerUnjoinedMessageCommand = function(self)
			self:queuecommand("Set")
		end,
		BMSMPInfoLoadedMessageCommand = function(self)
			self:queuecommand("Set")
		end,
		BMSBoardLoadedMessageCommand = function(self)
			self:queuecommand("Set")
		end,
		CurrentStepsChangedMessageCommand = function(self)
			self:queuecommand("Set")
		end,
		CurrentStepsP1ChangedMessageCommand = function(self)
			self:queuecommand("Set")
		end,
		SetCommand = function(self)
			local name, word, c = roomUser(i)
			self:visible(name ~= nil and row < 4)
			if not name then
				return
			end
			local e = BMSMPInfo and BMSMPInfo.get(name)
			local o2 = onO2()
			local rating = o2 and BMSMPInfo.o2Text(e and e.o2) or BMSMPInfo.bmsText(e and e.bms)
			local best = bestOnChart(name)
			self:GetChild("Dot"):diffuse(c)
			self:GetChild("Name"):settext(name):diffuse(name == NSMAN:GetLoggedInUsername() and rxColor("lime") or rxColor("white"))
			local line = word .. "   " .. rating .. (best ~= "" and ("   " .. best) or "")
			local sub = self:GetChild("State")
			sub:settext(line):diffuse(rxColor("muted"))
			sub:ClearAttributes()
			sub:AddAttribute(0, {Length = #word, Diffuse = c})
			sub:AddAttribute(#word + 3, {Length = #rating, Diffuse = o2 and color("#5ec8ff") or rxColor("lime")})
		end,
		Def.Quad {
			Name = "Dot",
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(0, -8 * s):zoomto(10 * s, 10 * s)
			end,
		},
		LoadFont("RX Heavy") .. {
			Name = "Name",
			InitCommand = function(self)
				local z = rxZoom("RX Heavy", 20 * s)
				self:halign(0):valign(0.5):xy(18 * s, -8 * s):zoom(z):maxwidth(160 * s / z):diffuse(rxColor("white"))
			end,
		},
		LoadFont("RX SemiBold") .. {
			Name = "State",
			InitCommand = function(self)
				local z = rxZoom("RX SemiBold", 12 * s)
				self:halign(0):valign(0.5):xy(18 * s, 12 * s):zoom(z):maxwidth(162 * s / z)
			end,
		},
	}
end

if hideMSD() then
	local s = ecfnScale()
	r[#r + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(ecfnX(28), ecfnY(772)):zoomto(592 * s, math.max(1, 2 * s)):diffuse(rxColor("white"))
		end,
	}
	r[#r + 1] = LoadFont("RX Heavy") .. {
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(ecfnX(48), ecfnY(792)):zoom(rxZoom("RX Heavy", 14 * s)):diffuse(rxColor("muted")):settext("PLAYERS")
		end,
	}
	-- how many are ready, on the right of the PLAYERS line
	r[#r + 1] = LoadFont("RX Heavy") .. {
		InitCommand = function(self)
			self:halign(1):valign(0.5):xy(ecfnX(600), ecfnY(792)):zoom(rxZoom("RX Heavy", 14 * s)):diffuse(rxColor("muted"))
		end,
		BeginCommand = function(self)
			self:queuecommand("Set")
		end,
		UsersUpdateMessageCommand = function(self)
			self:queuecommand("Set")
		end,
		SetCommand = function(self)
			local tp = SCREENMAN:GetTopScreen()
			if not tp or tp:GetName() ~= "ScreenNetSelectMusic" then
				self:settext("")
				return
			end
			local n, ready = tp:GetUserQty(), 0
			for i = 1, n do
				if tp:GetUserReady(i) then
					ready = ready + 1
				end
			end
			local a = tostring(ready)
			self:settext("READY " .. a .. " / " .. n)
			self:ClearAttributes()
			self:AddAttribute(6, {Length = #a, Diffuse = ready == n and n > 0 and rxColor("lime") or rxColor("white")})
		end,
	}
	for i = 1, 12 do
		r[#r + 1] = posterUser(i)
	end
else
	for i = 1,20  do
		r[#r + 1] = userLabel(i)
	end
end

return r
