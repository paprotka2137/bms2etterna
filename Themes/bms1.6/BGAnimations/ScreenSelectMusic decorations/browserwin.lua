-- bms1.6 chart browser layout: the Charts window itself (frame and title),
-- drawn under everything that opens in it: the tab windows (mono.lua and
-- the 1-8 windows), the chart preview (previewbg.lua, wifeTwirl.lua) and the
-- table (browser.lua, drawn last, its tabs stay clickable over them).
if not hideMSD() then
	return Def.ActorFrame {}
end
local s = ecfnScale()
return Def.ActorFrame {
	InitCommand = function(self)
		self:xy(ecfnOX(), ecfnOY()):zoom(s):visible(false)
	end,
	BMS16BrowserStateMessageCommand = function(self, params)
		self:visible(params.open)
	end,
	vgWindow(24, 92, 1322, 840, "Charts", 30, 16),
}
