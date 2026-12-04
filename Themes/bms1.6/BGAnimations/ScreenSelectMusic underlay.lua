-- 7k: the song's picture over the whole screen under a dark veil, like the
-- result screen; everything else gets the song background of Til Death
if not hideMSD() then
	local t = LoadActor("_songbg")
	return t
end

-- the picture of the song under the wheel, loaded once the wheel has rested
-- a moment so scrolling does not load every picture on the way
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
			local tex = self:GetTexture()
			local w, h = tex:GetSourceWidth(), tex:GetSourceHeight()
			local z = math.max(SCREEN_WIDTH / math.max(w, 1), SCREEN_HEIGHT / math.max(h, 1))
			-- a little bigger than the screen so it can slide in and pulse
			self:zoomto(w * z, h * z)
			-- bms1.6: no slide or pulse, it just fades in under the olive veil
			self:xy(SCREEN_CENTER_X, SCREEN_CENTER_Y):diffusealpha(0)
			self:linear(0.2):diffusealpha(1)
		end,
	},
	-- the veil: dark enough on the left for the panel, a bit lighter in the
	-- middle, and a darker band under the centered wheel so its rows read
	Def.Quad {
		InitCommand = function(self)
			self:halign(0):valign(0):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT)
			self:diffuse(rxColor("bg", 0.84))
		end,
	},
	-- bms1.6: the wheel is a list box: a raised frame, the column header
	-- and the sunken list the rows scroll in (1920x1080 space)
	Def.ActorFrame {
		InitCommand = function(self)
			local s = ecfnScale()
			self:xy((SCREEN_WIDTH - 1920 * s) / 2, 0):zoom(s)
		end,
		vgPanel(1226, 62, 682, 844),
		vgField(1234, 70, 666, 828, "panel"),
		vgButtonFace(1235, 71, 30, 22),
		vgButtonFace(1265, 71, 552, 22),
		vgButtonFace(1817, 71, 59, 22),
		rxLabel(rxFont.semibold, 1275, 82, 13, 0, "Title", rxColor("text")),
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
