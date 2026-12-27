-- 7k Poster: the selected bar is solid white with its title in black, the
-- lamp of the song as a wide strip on its left and a lime marker on the right
-- that pulses on the beat. The highlight is drawn over the bar, so it writes
-- the title itself. Only effects here, no tweens: the wheel stops placing its
-- items while anything in it is tweening.
if hideMSD() then
	local s = ecfnScale()
	local BW, BH = 640, 76

	local function songLamp(song)
		-- lamps go by the play mode and rate picked now: another one starts
		-- the wheel's lamp cache over (like the bars do)
		if ecfnLampCache and getBMSViewKey then
			local v = getBMSViewKey()
			if ecfnLampCacheView ~= v then
				for k in pairs(ecfnLampCache) do
					ecfnLampCache[k] = nil
				end
				ecfnLampCacheView = v
			end
		end
		local key = song:GetSongDir()
		local frame = ecfnLampCache and ecfnLampCache[key]
		if frame ~= nil then
			return frame
		end
		frame = 0
		for _, st in ipairs(getBMSRowCharts(song)) do
			frame = math.max(frame, getBestBMSLampFrame(st:GetChartKey()))
		end
		if ecfnLampCache then
			ecfnLampCache[key] = frame
		end
		return frame
	end

	local function paint(self)
		local song = GAMESTATE:GetCurrentSong()
		local text, lamp
		if song then
			text = (song:GetDisplayMainTitle():gsub("[\r\n]+", " "))
			lamp = songLamp(song)
		else
			local top = SCREENMAN:GetTopScreen()
			local wheel = top and top.GetMusicWheel and top:GetMusicWheel()
			local sec = wheel and wheel.GetSelectedSection and wheel:GetSelectedSection() or ""
			if sec ~= "" then
				text = sec
			end
		end
		local on = text ~= nil
		-- r3: a cleared song's bar takes its clear's color, white otherwise
		local fill = rxColor("white")
		-- r4: FAILED too (red), only a song never played stays white
		if lamp and lamp > 0 then
			fill = rxLampColor(lamp)
		end
		self:GetChild("Fill"):diffuse(on and fill or rxColor("white", 0.06))
		local wide = rxIsWide(text)
		self:GetChild("Title"):visible(on and not wide):settext(text or "")
		self:GetChild("TitleJ"):visible(on and wide):settext(text or "")
		local strip = self:GetChild("Lamp")
		-- only a FAILED song keeps the strip, a cleared one is all that color
		strip:visible(false)
		if lamp and lamp > 0 then
			strip:diffuse(rxLampColor(lamp))
		end
		local lime = rxColor("lime")
		self:GetChild("Marker"):diffuse(lime):effectclock("beat"):diffuseshift()
			:effectcolor1(lime):effectcolor2(rxColor("lime", 0.35)):effectperiod(1)
	end
	return Def.ActorFrame {
		BeginCommand = paint,
		CurrentSongChangedMessageCommand = paint,
		CurrentStepsChangedMessageCommand = paint,
		-- another rate or play mode: the song's lamp there (none without a score)
		CurrentRateChangedMessageCommand = paint,
		BMSOptionChangedMessageCommand = paint,
		Def.Quad {
			Name = "Fill",
			InitCommand = function(self)
				-- from the white rule on the wheel's left edge (x 1240-1242)
				self:halign(0):x(-2 * s):zoomto((BW + 2) * s, BH * s):diffuse(rxColor("white"))
			end,
		},
		Def.Quad {
			Name = "Lamp",
			InitCommand = function(self)
				self:halign(0):zoomto(18 * s, BH * s)
			end,
		},
		LoadFont(rxFont.black) .. {
			Name = "Title",
			InitCommand = function(self)
				local z = rxZoom(rxFont.black, 36) * s
				self:halign(0):x(48 * s):zoom(z):maxwidth(560 * s / z):diffuse(color("#0a0a0a"))
			end,
		},
		-- Japanese titles: RX Black draws them at half size (Scripts/RXDraw.lua)
		LoadFont(rxFont.heavy) .. {
			Name = "TitleJ",
			InitCommand = function(self)
				local z = rxZoom(rxFont.heavy, 36) * s
				self:halign(0):x(48 * s):zoom(z):maxwidth(560 * s / z):diffuse(color("#0a0a0a"))
			end,
		},
		Def.Quad {
			Name = "Marker",
			InitCommand = function(self)
				self:halign(1):x(BW * s):zoomto(8 * s, BH * s):diffuse(rxColor("lime"))
			end,
		},
	}
end

return Def.ActorFrame {
	Def.Quad {
		Name = "Horizontal",
		InitCommand = function(self)
			self:xy(0, -2):zoomto(854, 34):halign(0)
		end,
		SetCommand = function(self)
			self:diffuseramp()
			self:effectcolor1(color("#FFFFFF33"))
			self:effectcolor2(color("#FFFFFF33"))
		end,
		BeginCommand = function(self)
			self:queuecommand("Set")
		end,
		OffCommand = function(self)
			self:visible(false)
		end
	}
}
