-- bms1.6 chart browser layout: the chart preview (wifeTwirl.lua,
-- _chartpreview.lua) opens inside the Charts window, under its tabs, on a
-- sunken field with the song's title. The table hides while it is on and a
-- click on one of the table's tabs closes it (browser.lua).
if not hideMSD() then
	return Def.ActorFrame {}
end
local s = ecfnScale()
local preview, layout = false, false
return Def.ActorFrame {
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(s):visible(false)
	end,
	BMS16BrowserStateMessageCommand = function(self, params)
		layout = params.open
		self:visible(layout and preview)
	end,
	ChartPreviewOnMessageCommand = function(self)
		preview = true
		self:visible(layout)
		self:playcommand("Refresh")
	end,
	ChartPreviewOffMessageCommand = function(self)
		preview = false
		self:visible(false)
	end,
	CurrentSongChangedMessageCommand = function(self)
		self:playcommand("Refresh")
	end,
	vgField(36, 172, 1298, 706),
	rxText(rxFont.semibold, 1320, 192, 16, 1, 280, function()
		local song = GAMESTATE:GetCurrentSong()
		return song and song:GetDisplayMainTitle() or ""
	end, rxColor("text")),
	rxLabel(rxFont.normal, 1320, 216, 13, 1, "CHART PREVIEW", rxColor("muted")),
	rxLabel(rxFont.normal, 1320, 864, 13, 1, "click the song's title or a tab above to close", rxColor("dim")),
}
