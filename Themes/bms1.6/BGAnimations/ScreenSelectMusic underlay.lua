-- 7k: the song's picture over the whole screen under a dark veil, like the
-- result screen; everything else gets the song background of Til Death
if not hideMSD() then
	local t = LoadActor("_songbg")
	return t
end

-- the picture of the song under the wheel, loaded once the wheel has rested
-- a moment so scrolling does not load every picture on the way
-- bms1.6 cinema: the picture fills only the area left of the list, between
-- the top bar and the bottom info bar (1920x1080 layout units)
local function picRect()
	local s = ecfnScale()
	local ox = (SCREEN_WIDTH - 1920 * s) / 2
	-- the chart browser layout (browser.lua): a picture card on top of the
	-- right column
	if BMS16BrowserLayout then
		return ox + 1374 * s, 92 * s, 522 * s, 248 * s
	end
	local x0, y0 = 0, 56 * s
	local x1, y1 = ox + 1346 * s, 730 * s
	return x0, y0, x1 - x0, y1 - y0
end

local function songPicture()
	local song = GAMESTATE:GetCurrentSong()
	return song and (song:GetBackgroundPath() or song:GetJacketPath() or song:GetBannerPath())
end

return Def.ActorFrame {
	-- bms1.6: the olive desktop under everything
	vgGround(),
	Def.Sprite {
		Name = "SongPicture",
		BeginCommand = function(self)
			self:queuecommand("Wait")
		end,
		CurrentSongChangedMessageCommand = function(self)
			self:queuecommand("Wait")
		end,
		BMS16BrowserStateMessageCommand = function(self, params)
			BMS16BrowserLayout = params.open
			self.want = songPicture()
			self:stoptweening()
			self:queuecommand("Load")
		end,
		WaitCommand = function(self)
			self.want = songPicture()
			if self.want ~= self.pic then
				self:stoptweening():linear(0.12):diffusealpha(0):sleep(0.12):queuecommand("Load")
			elseif self.pic then
				-- back on the song shown: undo a fade that had started
				self:stoptweening():linear(0.1):diffusealpha(1)
			end
		end,
		LoadCommand = function(self)
			local pic = songPicture()
			if pic ~= self.want then
				return
			end
			self.pic = pic
			if not pic then
				self:visible(false)
				return
			end
			self:visible(true):LoadBackground(pic)
			-- fills the area, the rest of the picture is cut off
			local x, y, w, h = picRect()
			self:CropTo(w, h)
			self:xy(x + w / 2, y + h / 2):diffusealpha(0)
			self:linear(0.2):diffusealpha(1)
		end,
	},
	-- a tint over the picture so the title and labels on it read
	Def.Quad {
		InitCommand = function(self)
			local x, y, w, h = picRect()
			self:halign(0):valign(0):xy(x, y):zoomto(w, h)
			self:diffuse(color("0,0,0,0.38"))
		end,
		BMS16BrowserStateMessageCommand = function(self, params)
			BMS16BrowserLayout = params.open
			local x, y, w, h = picRect()
			self:xy(x, y):zoomto(w, h)
		end,
	},
	-- bms1.6: the wheel is a list box: a raised frame, the column header
	-- and the sunken list the rows scroll in (1920x1080 space)
	Def.ActorFrame {
		InitCommand = function(self)
			local s = ecfnScale()
			self:xy((SCREEN_WIDTH - 1920 * s) / 2, 0):zoom(s)
		end,
		-- gone with the wheel in the chart browser layout
		BMS16BrowserStateMessageCommand = function(self, params)
			self:visible(not params.open)
		end,
		-- the cinema layout: a narrower list box, see-through
		vgPanel(1358, 62, 550, 844, "bg", 0.8),
		vgField(1366, 70, 534, 828, "panel", 0.4),
		vgButtonFace(1367, 71, 30, 22),
		vgButtonFace(1397, 71, 420, 22),
		vgButtonFace(1817, 71, 59, 22),
		rxLabel(rxFont.semibold, 1407, 82, 13, 0, "Title", rxColor("text")),
		rxLabel(rxFont.semibold, 1846, 82, 13, 0.5, "Type", rxColor("text")),
	},
	-- a fullscreen button for right click pausing so your right clicks dont pause accidentally
	UIElements.QuadButton(-1000, 1) .. {
		InitCommand = function(self)
			self:valign(0):halign(0)
			self:zoomto(SCREEN_WIDTH, SCREEN_HEIGHT)
			self:diffusealpha(0)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_right mouse button" then
				SCREENMAN:GetTopScreen():PauseSampleMusic()
				MESSAGEMAN:Broadcast("MusicPauseToggled")
			end
		end
	},
}
