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
					self:y((575 + math.floor((i-1) / 6) * 28) * s)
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

-- r6 Poster (7k song select): the room's players in the empty bottom of the
-- left column, three to a row: a square and a word for the state, the name
local states = {
	[2] = {"PLAYING", "muted"},
	[3] = {"RESULTS", "white"},
	[4] = {"OPTIONS", "#6aa8ff"},
}
local function posterUser(i)
	local s = ecfnScale()
	local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
	local function state()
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
		return name, "NOT READY", color("#ff4545")
	end
	return Def.ActorFrame {
		InitCommand = function(self)
			self:xy(ecfnX(48 + 184 * col), (824 + 46 * row) * s)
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
		SetCommand = function(self)
			local name, word, c = state()
			self:visible(name ~= nil and row < 4)
			if not name then
				return
			end
			self:GetChild("Dot"):diffuse(c)
			self:GetChild("Name"):settext(name)
			self:GetChild("State"):settext(word):diffuse(c)
		end,
		Def.Quad {
			Name = "Dot",
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(0, -7 * s):zoomto(10 * s, 10 * s)
			end,
		},
		LoadFont("RX Heavy") .. {
			Name = "Name",
			InitCommand = function(self)
				local z = rxZoom("RX Heavy", 22 * s)
				self:halign(0):valign(0.5):xy(18 * s, -7 * s):zoom(z):maxwidth(160 * s / z):diffuse(rxColor("white"))
			end,
		},
		LoadFont("RX Heavy") .. {
			Name = "State",
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(18 * s, 13 * s):zoom(rxZoom("RX Heavy", 12 * s))
			end,
		},
	}
end

if hideMSD() then
	local s = ecfnScale()
	r[#r + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):xy(ecfnX(28), 772 * s):zoomto(592 * s, math.max(1, 2 * s)):diffuse(rxColor("white"))
		end,
	}
	r[#r + 1] = LoadFont("RX Heavy") .. {
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(ecfnX(48), 792 * s):zoom(rxZoom("RX Heavy", 14 * s)):diffuse(rxColor("muted")):settext("PLAYERS")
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
