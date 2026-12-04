-- bms1.6 theme: the window chrome every screen is built from, drawn in code
-- (no pictures). An early-2000s launcher look: olive windows with 1px
-- bevels, a slightly lighter title strip, flat buttons that sink when
-- pressed, sunken list fields and a mustard selection. Positions are from the
-- top left corner in whatever frame the actors are put in.

-- the four edges of a box: light on top and left, dark on the bottom and
-- right for a raised box, the other way round for a sunken one
function vgEdges(x, y, w, h, sunken, light, dark)
	local lt = light or rxColor("line2")
	local dk = dark or rxColor("line")
	if sunken then
		lt, dk = dk, lt
	end
	return Def.ActorFrame {
		rxBox(x, y, w, 1, lt),
		rxBox(x, y, 1, h, lt),
		rxBox(x, y + h - 1, w, 1, dk),
		rxBox(x + w - 1, y, 1, h, dk),
	}
end

-- a raised window: fill, light/dark bevel and an outer shadow line
function vgPanel(x, y, w, h, fill, alpha)
	return Def.ActorFrame {
		rxBox(x, y, w, h, rxColor(fill or "bg", alpha or 1)),
		rxBox(x + 1, y + h, w, 1, rxColor("shadow", 0.6)),
		rxBox(x + w, y + 1, 1, h, rxColor("shadow", 0.6)),
		vgEdges(x, y, w, h, false),
	}
end

-- a sunken field (lists, text boxes, the picture frame)
function vgField(x, y, w, h, fill, alpha)
	return Def.ActorFrame {
		rxBox(x, y, w, h, rxColor(fill or "panel", alpha or 1)),
		vgEdges(x, y, w, h, true),
	}
end

-- a 1px etched separator line (dark over light), like the group boxes
function vgEtchH(x, y, w)
	return Def.ActorFrame {
		rxBox(x, y, w, 1, rxColor("line")),
		rxBox(x, y + 1, w, 1, rxColor("line2", 0.5)),
	}
end
function vgEtchV(x, y, h)
	return Def.ActorFrame {
		rxBox(x, y, 1, h, rxColor("line")),
		rxBox(x + 1, y, 1, h, rxColor("line2", 0.5)),
	}
end

-- a window: raised panel with a title strip and its caption on the left
-- (and a small square close mark on the right, just a drawing)
function vgWindow(x, y, w, h, caption, titleH, px)
	local th = titleH or 22
	local p = px or 13
	return Def.ActorFrame {
		vgPanel(x, y, w, h),
		rxBox(x + 2, y + 2, w - 4, th, rxColor("title")),
		rxLabel(rxFont.semibold, x + 10, y + 2 + th / 2, p, 0, caption or "", rxColor("text"), w - 40),
		vgEdges(x + w - th - 2, y + 4, th - 4, th - 4, false),
		rxLabel(rxFont.normal, x + w - th / 2 - 4, y + 2 + th / 2, p, 0.5, "x", rxColor("muted")),
	}
end

-- a flat button face; draw the label over it. pressed sinks it and gives it
-- the selection color
function vgButtonFace(x, y, w, h, pressed)
	if pressed then
		return Def.ActorFrame {
			rxBox(x, y, w, h, rxColor("select")),
			vgEdges(x, y, w, h, true),
		}
	end
	return Def.ActorFrame {
		rxBox(x, y, w, h, rxColor("face")),
		vgEdges(x, y, w, h, false),
	}
end

-- the screen's ground: the desktop olive, a little darker at the bottom,
-- with a faint dither of horizontal scanlines so it doesn't read as flat paint
function vgGround()
	local t = Def.ActorFrame {
		Def.Quad {
			InitCommand = function(self)
				self:halign(0):valign(0):zoomto(SCREEN_WIDTH, SCREEN_HEIGHT)
				self:diffusetopedge(rxColor("bg")):diffusebottomedge(rxColor("ground"))
			end,
		},
	}
	-- every fourth line a hair darker
	t[#t + 1] = Def.ActorMultiVertex {
		InitCommand = function(self)
			local v = {}
			local c = {0, 0, 0, 0.05}
			for yy = 0, SCREEN_HEIGHT, 4 do
				rxQuad(v, 0, yy, SCREEN_WIDTH, yy + 1, c)
			end
			self:SetVertices(v)
			self:SetDrawState {Mode = "DrawMode_Quads", First = 1, Num = #v}
		end,
	}
	return t
end

-- the theme's mark: a small square badge, a gear-ish cross of bars over a
-- disc of quads, then "bms1.6" next to it. Drawn at (x, y), size s high.
function vgMark(x, y, s)
	local u = s / 16
	return Def.ActorFrame {
		InitCommand = function(self)
			self:xy(x, y)
		end,
		vgPanel(0, 0, 16 * u, 16 * u, "title"),
		rxBox(3 * u, 7 * u, 10 * u, 2 * u, rxColor("accent")),
		rxBox(7 * u, 3 * u, 2 * u, 10 * u, rxColor("accent")),
		rxBox(5 * u, 5 * u, 6 * u, 6 * u, rxColor("accent", 0.35)),
	}
end

-- a screen's caption bar across the top (screen space): the mark, "bms1.6"
-- and what the screen is on the right. h is its height in screen pixels.
function vgCaptionBar(h, right)
	local px = h / 44
	return Def.ActorFrame {
		rxBox(0, 0, SCREEN_WIDTH, h, rxColor("title")),
		rxBox(0, 0, SCREEN_WIDTH, 1, rxColor("line2")),
		rxBox(0, h, SCREEN_WIDTH, 1, rxColor("line")),
		vgMark(ecfnX(14), 10 * px, 24 * px),
		rxLabel(rxFont.semibold, ecfnX(48), h / 2, 18 * px, 0, "bms1.6", rxColor("text")),
		rxLabel(rxFont.normal, ecfnX(1880), h / 2, 15 * px, 1, right or "", rxColor("muted")),
	}
end

-- a group box: an etched frame (dark line, light line inside) with its title
-- set into the top edge on a patch of the window color
function vgGroup(x, y, w, h, title, px, fill)
	local p = px or 15
	local t = Def.ActorFrame {}
	if fill then
		t[#t + 1] = rxBox(x, y, w, h, rxColor(fill))
	end
	t[#t + 1] = rxBox(x, y, w, 1, rxColor("line"))
	t[#t + 1] = rxBox(x, y, 1, h, rxColor("line"))
	t[#t + 1] = rxBox(x, y + h - 2, w, 1, rxColor("line"))
	t[#t + 1] = rxBox(x + w - 2, y, 1, h, rxColor("line"))
	t[#t + 1] = rxBox(x + 1, y + 1, w - 3, 1, rxColor("line2", 0.6))
	t[#t + 1] = rxBox(x + 1, y + 1, 1, h - 3, rxColor("line2", 0.6))
	t[#t + 1] = rxBox(x, y + h - 1, w, 1, rxColor("line2", 0.6))
	t[#t + 1] = rxBox(x + w - 1, y, 1, h, rxColor("line2", 0.6))
	if title and title ~= "" then
		local f = LoadFont(rxFont.semibold) .. {
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(x + 22, y):zoom(rxZoom(rxFont.semibold, p)):settext(title):diffuse(rxColor("text"))
			end,
		}
		-- the patch behind the title, sized to it once it has its text
		t[#t + 1] = Def.Quad {
			Name = "GroupPatch",
			InitCommand = function(self)
				self:halign(0):valign(0.5):xy(x + 14, y):zoomto(0, p + 4):diffuse(rxColor(fill or "bg"))
			end,
			OnCommand = function(self)
				local label = self:GetParent():GetChild("GroupTitle")
				if label then
					self:zoomto(label:GetZoomedWidth() + 16, p + 4)
				end
			end,
		}
		t[#t + 1] = f .. {Name = "GroupTitle"}
	end
	return t
end
