-- Res Extensa key config: what is drawn behind one button's row (added by
-- rxKCLine in Scripts/RXKeyConfig.lua): the mode chip, the six slot cells,
-- the rule under the row and the white rule over the first row of a mode.
-- It also shows the engine's key names short ("Key J" -> J, unmapped empty).
local s = math.min(SCREEN_HEIGHT / 1080, SCREEN_WIDTH / 1920)
local K = rxKC
local ink = color("#0a0a0a")
local cellC = color("#181818")
local clear = color("0,0,0,0")
local h = K.ROWH * s

local function unusedSlot(row, i)
	return i == 3 or i == 6 or (row and row.oneSide and i >= 4)
end

local function slots(self)
	if self.slotList then
		return self.slotList
	end
	local line = self:GetParent()
	local kids = line and line:GetChildren().MappedTo
	if kids == nil then
		return {}
	end
	-- several children of one name come as a list (with a metatable that
	-- passes calls on, so test the length, not a method)
	if #kids == 0 then
		kids = {kids}
	end
	self.slotList = kids
	return kids
end

-- the engine's names to the short ones. The engine rewrites every slot's
-- text on each input event, and input is handled after the update and before
-- the draw, so an update function alone leaves one frame of the raw text
-- ("Key ;", "-----------") on every arrow press: a ghost behind the labels.
-- The Sync child below runs this while the row is drawn, before the slots.
local function syncSlots(row)
	for _, b in ipairs(slots(row)) do
		local was = b:GetText()
		-- the slot waiting for a key keeps its prompt (Refresh writes the old key)
		local now = b.rxWait and "PRESS A KEY" or rxKCKeyText(was)
		if now ~= was then
			b:settext(now)
		end
	end
end

local t = Def.ActorFrame {
	Name = "RXRow",
	InitCommand = function(self)
		self:SetUpdateFunction(syncSlots)
	end,

	-- draws nothing: fixes the slot texts in the same frame the engine set
	-- them (this row is drawn before the line's slot texts, draworder -1)
	Def.ActorFrame {
		Name = "Sync",
		InitCommand = function(self)
			self:SetDrawFunction(function(a)
				syncSlots(a:GetParent())
			end)
		end,
	},
	SetupCommand = function(self, params)
		local row = params and params.row
		self.row = row
		local first = row ~= nil and row.first
		self:GetChild("Chip"):visible(first)
		self:GetChild("Tag"):settext(row and row.tag or ""):diffuse(first and ink or rxkcColor("dim"))
		self:GetChild("GroupRule"):visible(first)
		for i = 1, 6 do
			self:GetChild("Cell" .. i):diffuse(unusedSlot(row, i) and clear or cellC)
		end
	end,
	CellCommand = function(self, p)
		local i = p.slot
		local cell = self:GetChild("Cell" .. i)
		if not cell then
			return
		end
		cell:stoptweening():stopeffect()
		if p.wait then
			cell:diffuse(color("#ffffff")):diffuseshift():effectperiod(0.6)
			cell:effectcolor1(color("#ffffff")):effectcolor2(rxkcColor("lime"))
		elseif p.focus then
			cell:diffuse(rxkcColor("lime"))
		else
			cell:diffuse(unusedSlot(self.row, i) and clear or cellC)
		end
		self:GetChild("Mark" .. i):visible(p.mark and true or false)
	end,

	-- rule under the row
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(rxKCX(K.LEFT), h / 2)
			self:zoomto((K.RIGHT - K.LEFT) * s, math.max(1, s)):diffuse(color("#1e1e1e"))
		end,
	},
	-- the first row of a mode: a white rule over it
	Def.Quad {
		Name = "GroupRule",
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(rxKCX(K.LEFT), -h / 2)
			self:zoomto((K.RIGHT - K.LEFT) * s, 2 * s):diffuse(rxkcColor("white", 0.85)):visible(false)
		end,
	},
	-- the mode chip: lime on the mode's first row, a dim tag on the others
	Def.Quad {
		Name = "Chip",
		InitCommand = function(self)
			self:halign(0):valign(0.5):xy(rxKCX(K.LEFT), 0)
			self:zoomto(K.TAGW * s, 26 * s):diffuse(rxkcColor("lime")):visible(false)
		end,
	},
	LoadFont("RXO Heavy") .. {
		Name = "Tag",
		InitCommand = function(self)
			self:halign(0.5):valign(0.5):xy(rxKCX(K.LEFT + K.TAGW / 2), 0)
			self:zoom(rxKCZoom(16)):diffuse(rxkcColor("dim"))
		end,
	},
}

for i = 1, 6 do
	t[#t + 1] = Def.Quad {
		Name = "Cell" .. i,
		InitCommand = function(self)
			self:xy(rxKCX(K.slotX[i]), 0):zoomto(K.SLOTW * s, K.SLOTH * s):diffuse(cellC)
		end,
	}
	-- marked for "assign marked keys" (M)
	t[#t + 1] = Def.Quad {
		Name = "Mark" .. i,
		InitCommand = function(self)
			self:valign(1):xy(rxKCX(K.slotX[i]), K.SLOTH * s / 2)
			self:zoomto(K.SLOTW * s, 4 * s):diffuse(rxkcColor("lime")):visible(false)
		end,
	}
end

return t
