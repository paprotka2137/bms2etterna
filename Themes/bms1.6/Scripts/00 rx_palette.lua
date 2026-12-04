-- bms1.6 theme palette: an early-2000s game launcher look. Olive and khaki
-- panels, 1px bevels (light top-left, dark bottom-right), small sans text,
-- flat-tone buttons and a mustard selection. Color that means something
-- (lamps, judgments, gauges) stays as it was, a little toned down.
--
-- The names are the ones the Res Extensa screens use, so the screens follow
-- this file: bg is the window ground, panel a sunken list/field, line the
-- dark bevel edge, line2 the light one, white the brightest text.
rxPalette = {
	bg = "#4c5844",
	panel = "#3e4637",
	hover = "#5a6851",
	line = "#292e23",
	line2 = "#8c9781",
	text = "#dedfd6",
	muted = "#a9b49c",
	dim = "#7a8670",
	white = "#f2f2e8",
	-- the window chrome
	title = "#5d6b53", -- a window's title strip
	face = "#4c5844", -- a button's face
	faceHi = "#5f6e55", -- a button under the mouse
	select = "#958831", -- a picked row / pressed tab
	accent = "#c4b550", -- the mustard text of a picked or active thing
	shadow = "#1d2119", -- outermost dark edge
	ground = "#3a4233", -- the desktop behind the windows
	-- lamps
	fc = "#7fe6e6",
	exhard = "#f2d33a",
	hard = "#f2f2e8",
	clear = "#5aa6ec",
	easy = "#86e26a",
	assist = "#b98ae6",
	failed = "#d8432f",
	noplay = "#3a4233",
	-- judgments
	pg = "#a8eef8",
	gr = "#f2cf4a",
	gd = "#86e26a",
	bd = "#b98ae6",
	pr = "#e0553e",
	fast = "#5aa6ec",
	slow = "#ee9446",
	-- medals
	gold = "#e8c84a",
	silver = "#c4c8bc",
	bronze = "#c88a4a",
}

-- a palette color, optionally with an alpha 0..1
function rxColor(name, alpha)
	local c = color(rxPalette[name] or name)
	if alpha then
		c[4] = alpha
	end
	return c
end

-- the theme's fonts (Fonts/bms16: DejaVu Sans Condensed, a Tahoma-like sans, with the
-- gothic font's Japanese)
rxFont = {
	normal = "RX Normal",
	semibold = "RX SemiBold",
	large = "RX Large",
	light = "RX Light",
	bold = "RX Bold",
}
