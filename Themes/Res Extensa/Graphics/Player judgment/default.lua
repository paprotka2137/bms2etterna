local allowedCustomization = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).CustomizeGameplay
local c
local enabledJudgment = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).JudgmentText or allowedCustomization
local JTEnabled = JudgementTweensEnabled()

--[[
-- old commands from metrics [Judgment]:
JudgmentW1Command=shadowlength,0;diffusealpha,1;zoom,1.3;linear,0.05;zoom,1;sleep,0.8;smooth,0.1;zoomy,0.5;zoomx,2;diffusealpha,0;glowblink;effectperiod,0.05;effectcolor1,color("1,1,1,0");effectcolor2,color("1,1,1,0.25")
JudgmentW2Command=shadowlength,0;diffusealpha,1;zoom,1.2;linear,0.05;zoom,1;sleep,0.8;smooth,0.1;zoomy,0.5;zoomx,2;diffusealpha,0
JudgmentW3Command=shadowlength,0;diffusealpha,1;zoom,1.2;linear,0.05;zoom,1;sleep,0.8;smooth,0.1;zoomy,0.5;zoomx,2;diffusealpha,0;
JudgmentW4Command=shadowlength,0;diffusealpha,1;zoom,1.1;linear,0.05;zoom,1;sleep,0.8;smooth,0.1;zoomy,0.5;zoomx,2;diffusealpha,0;
JudgmentW5Command=shadowlength,0;diffusealpha,1;zoom,1.05;linear,0.05;zoom,1;sleep,0.8;smooth,0.1;zoomy,0.5;zoomx,2;diffusealpha,0;
JudgmentMissCommand=shadowlength,0;diffusealpha,1;zoom,1.05;linear,0.05;zoom,1;sleep,0.8;smooth,0.1;zoomy,0.5;zoomx,2;diffusealpha,0;
]]

local JudgeCmds = {
	TapNoteScore_W1 = function(self)
		local jz = MovableValues.JudgeZoom or 1
		self:shadowlength(0):diffusealpha(1):zoom(1.3 * jz)
		self:linear(0.05)
		self:zoom(1 * jz)
		self:sleep(0.8):smooth(0.1)
		self:zoomy(0.5 * jz):zoomx(2 * jz):diffusealpha(0)
		self:glowblink():effectperiod(0.05):effectcolor1(color("1,1,1,0")):effectcolor2(color("1,1,1,0.25"))
	end,
	TapNoteScore_W2 = function(self)
		local jz = MovableValues.JudgeZoom or 1
		self:shadowlength(0):diffusealpha(1):zoom(1.2 * jz)
		self:linear(0.05)
		self:zoom(1 * jz)
		self:sleep(0.8):smooth(0.1)
		self:zoomy(0.5 * jz):zoomx(2 * jz):diffusealpha(0)
	end,
	TapNoteScore_W3 = function(self)
		local jz = MovableValues.JudgeZoom or 1
		self:shadowlength(0):diffusealpha(1):zoom(1.2 * jz)
		self:linear(0.05)
		self:zoom(1 * jz)
		self:sleep(0.8):smooth(0.1)
		self:zoomy(0.5 * jz):zoomx(2 * jz):diffusealpha(0)
	end,
	TapNoteScore_W4 = function(self)
		local jz = MovableValues.JudgeZoom or 1
		self:shadowlength(0):diffusealpha(1):zoom(1.1 * jz)
		self:linear(0.05)
		self:zoom(1 * jz)
		self:sleep(0.8):smooth(0.1)
		self:zoomy(0.5 * jz):zoomx(2 * jz):diffusealpha(0)
	end,
	TapNoteScore_W5 = function(self)
		local jz = MovableValues.JudgeZoom or 1
		self:shadowlength(0):diffusealpha(1):zoom(1.05 * jz)
		self:linear(0.05)
		self:zoom(1 * jz)
		self:sleep(0.8):smooth(0.1)
		self:zoomy(0.5 * jz):zoomx(2 * jz):diffusealpha(0)
	end,
	TapNoteScore_Miss = function(self)
		local jz = MovableValues.JudgeZoom or 1
		self:shadowlength(0):diffusealpha(1):zoom(1.05 * jz)
		self:linear(0.05)
		self:zoom(1 * jz)
		self:sleep(0.8):smooth(0.1)
		self:zoomy(0.5 * jz):zoomx(2 * jz):diffusealpha(0)
	end,
}

local TNSFrames = {
	TapNoteScore_W1 = 0,
	TapNoteScore_W2 = 1,
	TapNoteScore_W3 = 2,
	TapNoteScore_W4 = 3,
	TapNoteScore_W5 = 4,
	TapNoteScore_Miss = 5
}

local function judgmentZoom(value)
    c.Judgment:zoom(value)
    if allowedCustomization then
	    c.Border:playcommand("ChangeWidth", {val = c.Judgment:GetZoomedWidth()})
	    c.Border:playcommand("ChangeHeight", {val = c.Judgment:GetZoomedHeight()})
	end
end

-- 7k shows LR2 judgment names as text instead of the judgment graphic
local bms = hideMSD()

-- the judgment skin picked in Player Options (Scripts/BMSJudgmentSkins.lua),
-- nil keeps the LR2 style text
local skinFiles = bms and getJudgmentSkinFiles(getPlayerJudgmentSkin(PLAYER_1)) or nil

-- performance: judge names (O2Jam or LR2) are looked up once per chart
-- instead of checking the play mode on every judgment, the W1 shimmer colors
-- are made once, and only the picture shown last is hidden again
local judgeNames = {}
local function cacheJudgeNames()
	for tns in pairs(TNSFrames) do
		judgeNames[tns] = getBMSJudgeName(tns)
	end
end
local w1Color1, w1Color2 = color("#80e8ff"), color("#ffffa0")
-- per judgment frame (two with the DP split): its children, found once, the
-- child shown by the last judgment and the text the Text child has now
local frameState = {}
-- Combo Style BMS (7k): the combo number right after the judgment, like
-- LR2; the frame shown last gets it (Player combo sends BMSCombo)
-- a combo skin (ComboSkins/, Scripts/BMSComboSkins.lua) draws its digits
-- there too, whatever Combo Style says
local comboSkin = bms and getComboSkinFiles and getComboSkinFiles(getPlayerComboSkin(PLAYER_1)) or nil
local bmsComboStyle = bms and (playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).ComboStyle == 1 or comboSkin ~= nil)
local MAX_DIGITS = 5
local lastFrame
local COMBO_GAP = 18
-- the combo the engine sent last. O2Jam long note tails count for the combo
-- before their judgment comes, so every judgment draws it again after it
-- shows (the BMSCombo of a normal note still comes after and wins)
local lastCombo = 0
local drawBMSCombo

-- LR2 style judgment: quick pop, then hold and fade. Shows the skin's picture
-- for the judgment, or the text when the skin has none for it.
local function showBMSJudgment(frame, tns, emptyPoor)
	local jz = MovableValues.JudgeZoom or 1
	local name = judgeNames[tns]
	local key = getJudgmentSkinKey(skinFiles, emptyPoor and "EMPTYPOOR" or name)
	frame:finishtweening():visible(true):diffusealpha(1)
	local st = frameState[frame]
	if st == nil then
		st = {kids = frame:GetChildren()}
		frameState[frame] = st
		for k, a in pairs(st.kids) do
			a:stopeffect():visible(false)
		end
	elseif st.shown then
		st.shown:stopeffect():visible(false)
	end
	local bmsKids = st.kids
	lastFrame = frame
	if bmsKids.Combo then
		bmsKids.Combo:stopeffect():visible(false)
	end
	for _, key in ipairs(comboSkin and getComboSkinKeys() or {}) do
		if bmsKids["ComboSkin" .. key] then
			bmsKids["ComboSkin" .. key]:visible(false)
		end
	end
	local skin = key and bmsKids["Skin" .. key]
	if skin then
		skin:visible(true):setstate(0):x(0)
		st.shown = skin
	else
		local text = bmsKids.Text
		text:visible(true):x(0)
		if st.text ~= name then
			text:settext(name)
			st.text = name
		end
		text:diffuse(getBMSJudgeColor(tns)):diffusealpha(1)
		if tns == "TapNoteScore_W1" then
			text:diffuseshift():effectperiod(0.08):effectcolor1(w1Color1):effectcolor2(w1Color2)
		end
		st.shown = text
	end
	st.tns = tns
	if JTEnabled then
		frame:zoom(1.15 * jz):linear(0.05):zoom(1 * jz):sleep(0.5):linear(0.1):diffusealpha(0)
	else
		frame:zoom(jz)
	end
end

-- size of the judgment for the Customize Gameplay border
local function sizeBMSJudgment(frame)
	local kids = frame:GetChildren()
	local ref = kids.SkinPGREAT or kids.SkinCOOL or kids.Text
	frame:SetWidth(ref:GetWidth())
	frame:SetHeight(ref:GetHeight())
end

-- DP / 10K with Split Judgment on: one judgment per side, each under the
-- middle of its side, showing only the notes of that side
local style = GAMESTATE:GetCurrentStyle()
local split = bms and playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).SplitJudgment == true
	and isBMSDoubleStyle ~= nil and isBMSDoubleStyle(style)
local halfCols = style and math.floor(style:ColumnsPerPlayer() / 2) or 0
-- x of each side's middle, from the notefield layout (gap, wide scratch)
local function sideX(side)
	local L = NotefieldLayout()
	local h = L.halves and L.halves[side]
	if not h then
		return 0
	end
	local scale = getNoteFieldScale and getNoteFieldScale(PLAYER_1) or 1
	return (h.left + h.right) / 2 * scale
end
-- 1 or 2 from a 0-based column
local function sideOf(col)
	if col == nil then
		return 1
	end
	return col < halfCols and 1 or 2
end

local function makeBMSJudgment(name)
	local a = Def.ActorFrame {
		Name = name,
		InitCommand = function(self)
			self:visible(false):xy(MovableValues.JudgeX, MovableValues.JudgeY)
		end,
		ResetCommand = function(self)
			self:finishtweening():visible(false)
		end,
		LoadFont("Common Large") .. {
			Name = "Text",
			InitCommand = function(self)
				self:shadowlength(1):settext("PGREAT")
			end
		}
	}
	if bmsComboStyle then
		a[#a + 1] = LoadFont("Common Large") .. {
			Name = "Combo",
			InitCommand = function(self)
				self:halign(0):shadowlength(1):visible(false)
			end
		}
	end
	-- combo skin: per judgment a row of digit sprites (state = frame row *
	-- columns + digit), the frame rows run as the animation
	if comboSkin then
		for _, key in ipairs(getComboSkinKeys()) do
			local f = comboSkin[key]
			if f then
				local d = Def.ActorFrame {
					Name = "ComboSkin" .. key,
					InitCommand = function(self)
						self:visible(false)
						self.info = f
						self:SetUpdateFunction(function(af)
							if not af:GetVisible() or f.rows <= 1 or f.ms <= 0 then
								return
							end
							local t = (GetTimeSinceStart() - (af.shownAt or 0)) * 1000
							local row = math.floor(t / (f.ms / f.rows)) % f.rows
							if row ~= af.row then
								af.row = row
								for i = 1, MAX_DIGITS do
									local sp = af:GetChild("D" .. i)
									if sp and sp.digit then
										sp:setstate(row * f.cols + sp.digit)
									end
								end
							end
						end)
					end,
				}
				for i = 1, MAX_DIGITS do
					d[#d + 1] = Def.Sprite {
						Name = "D" .. i,
						InitCommand = function(self)
							self:Load(f.path):animate(false):halign(0):visible(false)
							if f.resW then
								self:zoom(f.resW / f.cols / self:GetWidth())
							end
						end,
					}
				end
				a[#a + 1] = d
			end
		end
	end
	if skinFiles then
		for _, key in ipairs(getJudgmentSkinKeys()) do
			local path = skinFiles[key]
			if path then
				a[#a + 1] = Def.Sprite {
					Name = "Skin" .. key,
					InitCommand = function(self)
						self:Load(path):visible(false)
						-- "100ms" in the file name: one loop of all frames takes that long
						local ms = tonumber(path:lower():match("[%s_](%d+)ms[%s%.%(_]"))
						if ms and ms > 0 and self:GetNumStates() > 1 then
							self:SetAllStateDelays(ms / 1000 / self:GetNumStates())
						end
					end
				}
			end
		end
	end
	return a
end

local judgmentActor
if bms then
	judgmentActor = makeBMSJudgment("Judgment")
else
	judgmentActor = Def.Sprite {
		Texture = "../../../../" .. getAssetPath("judgment"),
		Name = "Judgment",
		InitCommand = function(self)
			self:pause():visible(false):xy(MovableValues.JudgeX, MovableValues.JudgeY)
		end,
		ResetCommand = function(self)
			self:finishtweening():stopeffect():visible(false)
		end
	}
end

-- the judgment frame a judgment of this column shows on
local function judgmentFor(col)
	if split then
		return sideOf(col) == 1 and c.Judgment or c.Judgment2
	end
	return c.Judgment
end

-- Combo Style BMS: the combo right after the judgment shown last, the
-- two centered together; none on a break (combo 0)
drawBMSCombo = function(n)
	if not bmsComboStyle or not lastFrame then
		return
	end
	local st = frameState[lastFrame]
	local combo = st and st.kids.Combo
	if not combo or not st.shown then
		return
	end
	-- a combo skin's digits for this judgment (none for BAD / POOR)
	local skinKey = comboSkin and getComboSkinKey(comboSkin, judgeNames[st.tns or ""])
	for _, key in ipairs(comboSkin and getComboSkinKeys() or {}) do
		local d = st.kids["ComboSkin" .. key]
		if d then
			d:visible(false)
		end
	end
	if n <= 0 or (comboSkin and not skinKey) then
		combo:visible(false)
		st.shown:x(0)
		return
	end
	local digits = skinKey and st.kids["ComboSkin" .. skinKey]
	if digits then
		combo:visible(false)
		local f = digits.info
		local str = tostring(n)
		if #str > MAX_DIGITS then
			str = str:sub(-MAX_DIGITS)
		end
		local x, dw = 0, 0
		for i = 1, MAX_DIGITS do
			local sp = digits:GetChild("D" .. i)
			local ch = str:sub(i, i)
			if ch ~= "" then
				sp.digit = tonumber(ch)
				sp:setstate(sp.digit):visible(true):x(x)
				dw = sp:GetZoomedWidth()
				x = x + dw
			else
				sp.digit = nil
				sp:visible(false)
			end
		end
		digits.shownAt = GetTimeSinceStart()
		digits.row = 0
		local judgeW = st.shown:GetZoomedWidth()
		local gap = COMBO_GAP / 2
		local total = judgeW + gap + x
		st.shown:x(-total / 2 + judgeW / 2)
		digits:x(-total / 2 + judgeW + gap):visible(true)
		return
	end
	combo:settext(tostring(n)):visible(true):stopeffect()
	local judgeW = st.shown:GetZoomedWidth()
	local comboW = combo:GetZoomedWidth()
	local total = judgeW + COMBO_GAP + comboW
	-- the judgment is centered on its x, the number starts at its left
	st.shown:x(-total / 2 + judgeW / 2)
	combo:x(-total / 2 + judgeW + COMBO_GAP)
	local tns = st.tns or "TapNoteScore_W1"
	combo:diffuse(getBMSJudgeColor(tns)):diffusealpha(1)
	if tns == "TapNoteScore_W1" then
		combo:diffuseshift():effectperiod(0.08):effectcolor1(w1Color1):effectcolor2(w1Color2)
	end
end

local t = Def.ActorFrame {
	judgmentActor,
	OnCommand = function(self)
		c = self:GetChildren()
		if bms then
			cacheJudgeNames()
			sizeBMSJudgment(c.Judgment)
		end
		-- the two sides: the Customize Gameplay position moves both, as an
		-- offset from each side's middle
		if split then
			sizeBMSJudgment(c.Judgment2)
			c.Judgment:x(MovableValues.JudgeX + sideX(1))
			c.Judgment2:x(MovableValues.JudgeX + sideX(2))
			c.Judgment2:zoom(MovableValues.JudgeZoom or 1)
		end
		judgmentZoom(MovableValues.JudgeZoom)
		if allowedCustomization then
			Movable.DeviceButton_1.element = c
			Movable.DeviceButton_2.element = c
			Movable.DeviceButton_1.condition = enabledJudgment
			Movable.DeviceButton_2.condition = enabledJudgment
			Movable.DeviceButton_2.DeviceButton_up.arbitraryFunction = judgmentZoom
			Movable.DeviceButton_2.DeviceButton_down.arbitraryFunction = judgmentZoom
			Movable.DeviceButton_1.propertyOffsets = {self:GetTrueX() , self:GetTrueY()}	-- centered to screen/valigned
		end
	end,
	JudgmentMessageCommand = function(self, param)
		if param.HoldNoteScore or param.FromReplay then
			return
		end
		if bms then
			if judgeNames[param.TapNoteScore] then
				showBMSJudgment(judgmentFor(param.FirstTrack), param.TapNoteScore)
				if bmsComboStyle then
					drawBMSCombo(lastCombo)
				end
			end
			return
		end
		local iNumStates = c.Judgment:GetNumStates()
		local iFrame = TNSFrames[param.TapNoteScore]
		if not iFrame then
			return
		end
		if iNumStates == 12 then
			iFrame = iFrame * 2
			if not param.Early then
				iFrame = iFrame + 1
			end
		end

		self:playcommand("Reset")
		c.Judgment:visible(true)
		c.Judgment:setstate(iFrame)
		if JTEnabled then
			JudgeCmds[param.TapNoteScore](c.Judgment)
		end
	end,
	-- a playlist or course can go on to a chart that plays by other rules
	DoneLoadingNextSongMessageCommand = function(self)
		if bms then
			cacheJudgeNames()
		end
	end,
	-- LR2 BAD that leaves the note in the lane
	LR2BadMessageCommand = function(self, param)
		if bms then
			showBMSJudgment(judgmentFor(param and param.Column), "TapNoteScore_W4")
		end
	end,
	-- Combo Style BMS: the combo right after the judgment shown last, the
	-- two centered together; none on a break (combo 0)
	BMSComboMessageCommand = function(self, param)
		lastCombo = param and param.combo or 0
		drawBMSCombo(lastCombo)
	end,
	-- LR2 empty POOR: a press with no note to hit, the combo stays
	EmptyPoorMessageCommand = function(self, param)
		if bms then
			showBMSJudgment(judgmentFor(param and param.Column), "TapNoteScore_Miss", true)
		end
	end,
	MovableBorder(0, 0, 1, MovableValues.JudgeX, MovableValues.JudgeY)
}

if split then
	table.insert(t, 2, makeBMSJudgment("Judgment2"))
end

if enabledJudgment then
	return t
end

return Def.ActorFrame {}
