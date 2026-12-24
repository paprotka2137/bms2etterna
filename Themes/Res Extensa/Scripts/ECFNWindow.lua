-- The windows of the 7k song select (keys 1-7: Ranking, Profile, Goals,
-- Playlists, Dan, Recommend, Rivals) and the parts they are made of.
-- They open like the options on Shift (shiftoptions.lua): a white bar runs out
-- of the song wheel's picked row to the left edge of the screen, goes up and
-- becomes the window's title, and the window's lines drop in under it one
-- after another. Letting the key go sends the bar back into the wheel.
--
-- W.stage (tabs.lua draws it once, under all windows) is the bar with the
-- title and the dark ground. W.frame is one window. Positions are in the
-- 1920x1080 frame of the other Poster panels, sizes of text in its pixels.
--
-- Commands of a window's parts:
--   Show  what it says has changed
--   Hold  the window opens, everything waits for the bar
--   Drop  come in; base is how long the bar still needs
ECFNWindow = {
	LEFT = 48, RIGHT = 1200,
	-- the rule beside the song wheel, where the windows end
	END = 1240,
	TOP = 72, BOTTOM = 1013,
	-- the title bar, and the middle of the line of buttons under it
	HEAD = 84, CONTROLS = 200,
	-- the middle of the last line (pages)
	FOOT = 966,
	ROW = 42,
	ink = color("#0a0a0a"),
	white = color("#ffffff"),
	pale = color("#ededed"),
	gray = color("#8a8a8a"),
	dim = color("#5a5a5a"),
	lime = color("#d4ff3a"),
	green = color("#66ff66"),
	red = color("#ff5a5a"),
	gold = color("#ffd91a"),
}
local W = ECFNWindow
local HEAVY, BLACK = "RX Heavy", "RX Black"
local MIDDLE = W.TOP + W.HEAD / 2
-- the wheel's picked row
local ROW_Y, ROW_H = 444, 76

-- the screen's left edge, past the frame on screens wider than 16:9
function W.edge()
	return -ecfnOX() / ecfnScale()
end

function W.alpha(c, a)
	return {c[1], c[2], c[3], a}
end

local function leftClick(params)
	return params.event == "DeviceButton_left mouse button"
end

-- a window is up and waits for the bar
local waiting = false
-- [tab] = what the mouse wheel does over that window, called with -1 or 1
local scrolls = {}

function W.onScroll(tab, f)
	scrolls[tab] = f
end

---------------------------------------------------------------------------
-- the bar
---------------------------------------------------------------------------

-- nameOf(tab): the title of a tab's window, nil for a tab without one
function W.stage(nameOf)
	-- the bar is up; the title on it
	local up = false
	local shown
	-- frames until it starts. A window works out what it shows when it opens
	-- (all the scores on Profile), and that frame can be a long one: a tween
	-- started in it would be over in the next one.
	local wait

	local function input(event)
		local button = event.DeviceInput.button
		local delta = button == "DeviceButton_mousewheel up" and -1 or button == "DeviceButton_mousewheel down" and 1
		local f = delta and up and scrolls[getTabIndex()]
		if not f or SCREENMAN:get_input_redirected(PLAYER_1) or INPUTFILTER:GetMouseX() >= ecfnX(W.END) then
			return false
		end
		if event.type == "InputEventType_FirstPress" then
			f(delta)
		end
		-- the song wheel stays where it is
		return true
	end

	local t = Def.ActorFrame {
		Name = "TabStage",
		InitCommand = function(self)
			self:xy(ecfnOX(), ecfnOY()):zoom(ecfnScale()):visible(false)
			self:SetUpdateFunction(function(af)
				if not wait then
					return
				end
				wait = wait - 1
				if wait > 0 then
					return
				end
				wait = nil
				waiting = false
				local fresh = not af.out
				af.out = true
				af:playcommand(fresh and "BarOut" or "BarSwap")
				MESSAGEMAN:Broadcast("RXTabDrop", {base = fresh and 0.2 or 0.02})
			end)
		end,
		BeginCommand = function(self)
			up, shown, wait, waiting = false, nil, nil, false
			SCREENMAN:GetTopScreen():AddInputCallback(input)
		end,
		TabChangedMessageCommand = function(self)
			local name = nameOf(getTabIndex())
			if name then
				if name ~= shown then
					wait = 2
				end
				up, shown = true, name
				self:stoptweening():visible(true)
			elseif up then
				up, shown, wait, waiting = false, nil, nil, false
				self.out = false
				self:stoptweening():playcommand("BarBack")
				self:sleep(0.24):queuecommand("Gone")
			end
		end,
		GoneCommand = function(self)
			self:visible(up)
		end,
	}
	t[#t + 1] = Def.Quad {
		Name = "Ground",
		InitCommand = function(self)
			self:halign(0):valign(0):xy(W.edge(), W.TOP):zoomto(W.END - W.edge(), W.BOTTOM - W.TOP):diffuse(rxColor("bg", 0))
		end,
		BarOutCommand = function(self)
			self:stoptweening():decelerate(0.22):diffusealpha(0.93)
		end,
		BarBackCommand = function(self)
			self:stoptweening():linear(0.2):diffusealpha(0)
		end,
	}
	-- the end of the wheel's picked row, which reaches over the rule: the
	-- ground would cover it
	t[#t + 1] = Def.Quad {
		Name = "Stub",
		InitCommand = function(self)
			self:halign(1):valign(0):xy(W.END, ROW_Y):zoomto(12, ROW_H):diffuse(W.white)
		end,
	}
	t[#t + 1] = Def.Quad {
		Name = "Bar",
		InitCommand = function(self)
			self:halign(1):valign(0):xy(W.END, ROW_Y):zoomto(0, ROW_H):diffuse(W.white)
		end,
		BarOutCommand = function(self)
			self:stoptweening():y(ROW_Y):zoomto(0, ROW_H)
			self:decelerate(0.15):zoomto(W.END - W.edge(), ROW_H)
			self:decelerate(0.16):y(W.TOP):zoomto(W.END - W.edge(), W.HEAD)
		end,
		BarBackCommand = function(self)
			self:stoptweening():accelerate(0.2):y(ROW_Y):zoomto(0, ROW_H)
		end,
	}
	t[#t + 1] = LoadFont(BLACK) .. {
		Name = "Title",
		InitCommand = function(self)
			local z = rxZoom(BLACK, 62)
			self:halign(0):x(W.LEFT - 4):zoom(z):maxwidth(620 / z):diffuse(W.alpha(W.ink, 0))
		end,
		-- black on the dark ground: it shows where the bar gets to
		BarOutCommand = function(self)
			self:stoptweening():settext(shown or ""):diffusealpha(1):y(ROW_Y + ROW_H / 2)
			self:sleep(0.15):decelerate(0.16):y(MIDDLE)
		end,
		BarSwapCommand = function(self)
			self:stoptweening():settext(shown or ""):diffusealpha(0):y(MIDDLE + 26)
			self:decelerate(0.16):y(MIDDLE):diffusealpha(1)
		end,
		BarBackCommand = function(self)
			self:stoptweening():diffusealpha(0)
		end,
	}
	-- lime at the bar's front end; for another window it runs over the bar again
	t[#t + 1] = Def.Quad {
		Name = "Front",
		InitCommand = function(self)
			self:halign(0):valign(0):xy(W.END, ROW_Y):zoomto(12, ROW_H):diffuse(W.alpha(W.lime, 0))
		end,
		BarOutCommand = function(self)
			self:stoptweening():diffusealpha(1):xy(W.END - 12, ROW_Y):zoomto(12, ROW_H)
			self:decelerate(0.15):x(W.edge())
			self:decelerate(0.16):y(W.TOP):zoomto(12, W.HEAD)
		end,
		BarSwapCommand = function(self)
			self:stoptweening():diffusealpha(1):xy(W.END - 12, W.TOP):zoomto(12, W.HEAD):decelerate(0.24):x(W.edge())
		end,
		BarBackCommand = function(self)
			self:stoptweening():accelerate(0.2):xy(W.END - 12, ROW_Y):zoomto(12, ROW_H):linear(0.04):diffusealpha(0)
		end,
	}
	return t
end

---------------------------------------------------------------------------
-- a window
---------------------------------------------------------------------------

-- tab: the tab index; onShow(self) runs each time the window opens
function W.frame(tab, name, onShow)
	return Def.ActorFrame {
		Name = name,
		InitCommand = function(self)
			self.open = false
			self:xy(ecfnOX(), ecfnOY()):zoom(ecfnScale()):visible(false)
		end,
		TabChangedMessageCommand = function(self)
			if getTabIndex() == tab then
				local was = self.open
				self.open = true
				waiting = waiting or not was
				if onShow then
					onShow(self)
				end
				self:stoptweening():diffusealpha(1):visible(true)
				self:playcommand("Show")
				if not was then
					self:playcommand("Hold")
				end
			elseif self.open then
				self.open = false
				self:stoptweening():linear(0.08):diffusealpha(0):queuecommand("Gone")
			end
		end,
		GoneCommand = function(self)
			self:visible(self.open)
		end,
		RXTabDropMessageCommand = function(self, params)
			if self.open then
				self:playcommand("Drop", params)
			end
		end,
	}
end

-- parts that come in together, `after` seconds after the first ones
function W.drop(after, t)
	t.HoldCommand = function(self)
		self:finishtweening():diffusealpha(0)
	end
	t.DropCommand = function(self, params)
		self:finishtweening():y(-34):diffusealpha(0)
		self:sleep((params and params.base or 0) + after):decelerate(0.2):y(0):diffusealpha(1)
	end
	return Def.ActorFrame(t)
end

---------------------------------------------------------------------------
-- parts
---------------------------------------------------------------------------

-- text: x, y (its middle), px, align (0 left, 0.5, 1 right), font, w (the most
-- it may take), color, and what it says: text, or get() giving text and color
function W.text(o)
	local font = o.font or HEAVY
	local z = rxZoom(font, o.px)
	local t = LoadFont(font) .. {
		Name = o.name,
		InitCommand = function(self)
			self:xy(o.x, o.y):halign(o.align or 0):zoom(z):diffuse(o.color or W.white):settext(o.text or "")
			if o.w then
				self:maxwidth(o.w / z)
			end
		end,
	}
	if o.get then
		t.ShowCommand = function(self)
			local s, c = o.get()
			self:settext(s or ""):diffuse(c or o.color or W.white)
		end
	end
	return t
end

-- what is written on the right of the title bar
function W.info(get)
	return W.drop(0.06, {
		W.text {x = W.RIGHT, y = MIDDLE, px = 26, align = 1, w = 560, color = W.ink, get = get},
	})
end

-- a button: x is its left end (right end with align 1), y its middle, w, h,
-- label (text or a function), click, and optional: enabled(), shown(), lit()
-- (white), main (lime, the one thing to do here)
function W.button(o)
	local z = rxZoom(HEAVY, o.px or 19)
	local left = o.align == 1 and o.x - o.w or o.x
	local function on()
		return not o.enabled or o.enabled()
	end
	local function lit()
		return o.lit and o.lit()
	end
	return Def.ActorFrame {
		ShowCommand = function(self)
			if o.shown then
				self:visible(o.shown())
			end
		end,
		UIElements.QuadButton(2, 1) .. {
			InitCommand = function(self)
				self:halign(0):xy(left, o.y):zoomto(o.w, o.h or 40)
			end,
			ShowCommand = function(self)
				if on() and o.main then
					self:diffuse(W.lime)
				elseif lit() then
					self:diffuse(W.white)
				else
					self:diffuse(W.alpha(W.white, on() and 0.12 or 0.04))
				end
			end,
			MouseOverCommand = function(self)
				if on() and o.main then
					self:diffuse(W.white)
				elseif on() and not lit() then
					self:diffusealpha(0.28)
				end
			end,
			MouseOutCommand = function(self)
				self:playcommand("Show")
			end,
			MouseDownCommand = function(self, params)
				if leftClick(params) and on() then
					o.click()
				end
			end,
		},
		LoadFont(HEAVY) .. {
			InitCommand = function(self)
				self:xy(left + o.w / 2, o.y):zoom(z):maxwidth((o.w - 16) / z)
			end,
			ShowCommand = function(self)
				self:settext(type(o.label) == "function" and o.label() or o.label)
				self:diffuse(not on() and W.dim or (o.main or lit()) and W.ink or W.white)
			end,
		},
	}
end

-- a few words to pick one of, the picked one white over a lime line that
-- slides to it. items: {{key, text}, ...} (text can be a function giving text
-- and color); get(), set(key); x the left end, or the right one with align 1;
-- enabled(key) and shown() optional
function W.switch(o)
	local px, gap = o.px or 32, o.gap or 34
	local z = rxZoom(HEAVY, px)
	local function on(key)
		return not o.enabled or o.enabled(key)
	end
	local f = Def.ActorFrame {
		ShowCommand = function(self)
			if o.shown then
				self:visible(o.shown())
			end
			self:playcommand("Word")
			-- side by side, as wide as they are
			local widths, all = {}, 0
			for i in ipairs(o.items) do
				widths[i] = self:GetChild("Word" .. i):GetWidth() * z
				all = all + widths[i] + (i > 1 and gap or 0)
			end
			local x = o.align == 1 and o.x - all or o.x
			local line = self:GetChild("Line")
			local picked = false
			for i, item in ipairs(o.items) do
				self:GetChild("Word" .. i):x(x)
				self:GetChild("Area" .. i):x(x - gap / 2):zoomto(widths[i] + gap, px + 26)
				if o.get() == item[1] then
					picked = true
					line:stoptweening()
					if line.placed and not waiting then
						line:decelerate(0.16)
					end
					line:x(x):zoomto(widths[i], 5):diffusealpha(1)
				end
				x = x + widths[i] + gap
			end
			if not picked then
				line:stoptweening():diffusealpha(0)
			end
			line.placed = picked
		end,
		Def.Quad {
			Name = "Line",
			InitCommand = function(self)
				self:halign(0):y(o.y + px / 2 + 9):zoomto(0, 5):diffuse(W.alpha(W.lime, 0))
			end,
		},
	}
	for i, item in ipairs(o.items) do
		f[#f + 1] = UIElements.QuadButton(1, 1) .. {
			Name = "Area" .. i,
			InitCommand = function(self)
				self:halign(0):y(o.y):zoomto(1, 1):diffusealpha(0)
			end,
			MouseOverCommand = function(self)
				if on(item[1]) then
					self:GetParent():GetChild("Word" .. i):diffuse(W.white)
				end
			end,
			MouseOutCommand = function(self)
				self:GetParent():GetChild("Word" .. i):playcommand("Word")
			end,
			MouseDownCommand = function(self, params)
				if leftClick(params) and on(item[1]) then
					o.set(item[1])
				end
			end,
		}
		f[#f + 1] = LoadFont(HEAVY) .. {
			Name = "Word" .. i,
			InitCommand = function(self)
				self:halign(0):y(o.y):zoom(z)
			end,
			WordCommand = function(self)
				local s, c = item[2], nil
				if type(s) == "function" then
					s, c = s()
				end
				self:settext(s)
				if not on(item[1]) then
					self:diffuse(W.alpha(W.dim, 0.6))
				else
					self:diffuse(o.get() == item[1] and W.white or c or W.gray)
				end
			end,
		}
	end
	return f
end

-- lamps by the site's numbers, 1 FULL COMBO to 6 FAILED (nil: not played)
local lampNames = {"FULL COMBO", "EX HARD", "HARD", "CLEAR", "EASY", "FAILED"}
function W.lampName(lamp)
	return lampNames[lamp or 0] or "NO PLAY"
end
-- the color of text on a lamp's color
function W.lampInk(lamp)
	return not lamp and W.gray or lamp == 6 and W.white or W.ink
end

-- the lines of a list under a white rule at y. entry(i): what line i shows, or
-- nil; rows: how many; click(e, i); picked(e, i) (white, its text black);
-- lamp(e): the color at the left edge; id(): another one than before drops the
-- lines in again (another page, or an answer from the site); shown(). x, w: a
-- list narrower than the window (the lines' left end and width).
-- cols: x, align, px, font, w, head (or a function), get(e, i) giving text and
-- color; chip(e, i) giving text, ground and text color for a colored box;
-- make(i, y) an actor of its own
function W.list(o)
	local rowH = o.rowH or W.ROW
	local right = o.x and o.x + o.w or W.END
	local function left()
		return o.x or W.edge()
	end
	local f = Def.ActorFrame {
		ShowCommand = function(self)
			local shown = not o.shown or o.shown()
			self:visible(shown)
			local id = shown and o.id and o.id() or nil
			if id ~= self.id then
				self.id = id
				if id and not waiting then
					self:playcommand("Again")
				end
			end
		end,
	}
	-- the rule comes from the wheel's side like the bar
	f[#f + 1] = Def.Quad {
		InitCommand = function(self)
			self:halign(1):xy(right, o.y):zoomto(right - left(), 2):diffuse(W.white)
		end,
		HoldCommand = function(self)
			self:finishtweening():zoomto(0, 2)
		end,
		DropCommand = function(self, params)
			self:finishtweening():zoomto(0, 2):sleep(params and params.base or 0):decelerate(0.24):zoomto(right - left(), 2)
		end,
	}
	local heads = {}
	for _, c in ipairs(o.cols) do
		if type(c.head) == "function" then
			heads[#heads + 1] = W.text {x = c.x, y = o.y - 17, px = 14, align = c.align, color = W.gray, get = c.head}
		elseif c.head then
			heads[#heads + 1] = W.text {x = c.x, y = o.y - 17, px = 14, align = c.align, color = W.gray, text = c.head}
		end
	end
	f[#f + 1] = W.drop(0, heads)

	for i = 1, o.rows do
		local y = o.y + 1 + rowH * (i - 0.5)
		local row = Def.ActorFrame {
			ShowCommand = function(self)
				local e = (not o.shown or o.shown()) and o.entry(i) or nil
				self:visible(e ~= nil)
				if e then
					self:playcommand("Row", {e = e, on = o.picked and o.picked(e, i) or false})
				end
			end,
			HoldCommand = function(self)
				self:finishtweening():diffusealpha(0)
			end,
			DropCommand = function(self, params)
				self:finishtweening():y(-34):diffusealpha(0)
				self:sleep((params and params.base or 0) + 0.02 + i * 0.013):decelerate(0.2):y(0):diffusealpha(1)
			end,
			AgainCommand = function(self)
				self:finishtweening():y(-16):diffusealpha(0):sleep(i * 0.008):decelerate(0.14):y(0):diffusealpha(1)
			end,
			UIElements.QuadButton(1, 1) .. {
				Name = "Band",
				InitCommand = function(self)
					self:halign(0):xy(left(), y):zoomto(right - left(), rowH):diffusealpha(0)
				end,
				RowCommand = function(self, params)
					self.on = params.on
					self:diffusealpha(self.on and 1 or self.over and 0.12 or 0)
				end,
				MouseOverCommand = function(self)
					self.over = true
					self:diffusealpha(self.on and 1 or 0.12)
				end,
				MouseOutCommand = function(self)
					self.over = false
					self:diffusealpha(self.on and 1 or 0)
				end,
				MouseDownCommand = function(self, params)
					local e = o.entry(i)
					if leftClick(params) and e and o.click then
						o.click(e, i)
					end
				end,
			},
			Def.Quad {
				InitCommand = function(self)
					self:halign(0):xy(left(), y + rowH / 2):zoomto(right - left(), 1):diffuse(rxColor("white", 0.09))
				end,
			},
		}
		if o.lamp then
			row[#row + 1] = Def.Quad {
				InitCommand = function(self)
					self:halign(0):xy(left(), y):zoomto(12, rowH - 2)
				end,
				RowCommand = function(self, params)
					self:diffuse(o.lamp(params.e, i))
				end,
			}
		end
		for _, c in ipairs(o.cols) do
			if c.chip then
				local cx = c.x + (0.5 - (c.align or 0)) * c.w
				-- a white box on a white line would not be seen
				local function chip(params)
					local s, ground, ink = c.chip(params.e, i)
					if params.on and s and ground[1] + ground[2] + ground[3] > 2.9 then
						return s, W.ink, W.white
					end
					return s, ground, ink
				end
				row[#row + 1] = Def.Quad {
					InitCommand = function(self)
						self:xy(cx, y):zoomto(c.w, rowH - 14)
					end,
					RowCommand = function(self, params)
						local s, ground = chip(params)
						self:visible(s ~= nil)
						if s then
							self:diffuse(ground)
						end
					end,
				}
				local z = rxZoom(HEAVY, c.px or 16)
				row[#row + 1] = LoadFont(HEAVY) .. {
					InitCommand = function(self)
						self:xy(cx, y):zoom(z):maxwidth((c.w - 12) / z)
					end,
					RowCommand = function(self, params)
						local s, _, ink = chip(params)
						self:settext(s or ""):diffuse(ink or W.ink)
					end,
				}
			elseif c.make then
				row[#row + 1] = c.make(i, y)
			else
				local font = c.font or HEAVY
				local z = rxZoom(font, c.px or 22)
				row[#row + 1] = LoadFont(font) .. {
					InitCommand = function(self)
						self:halign(c.align or 0):xy(c.x, y):zoom(z)
						if c.w then
							self:maxwidth(c.w / z)
						end
					end,
					RowCommand = function(self, params)
						local s, col = c.get(params.e, i)
						self:settext(s or ""):diffuse(params.on and W.ink or col or W.white)
					end,
				}
			end
		end
		f[#f + 1] = row
	end
	return f
end

-- a column with a lamp in a box of its color, x its middle
function W.lampCol(x, w, get)
	return {x = x, w = w, align = 0.5, head = "LAMP", chip = function(e)
		local lamp = get(e)
		return W.lampName(lamp), rxSiteLampColor(lamp), W.lampInk(lamp)
	end}
end

-- an X at the end of a line that takes it out
function W.deleteCol(x, click)
	return {make = function(i, y)
		return Def.ActorFrame {
			UIElements.QuadButton(3, 1) .. {
				InitCommand = function(self)
					self:xy(x, y):zoomto(46, W.ROW - 4):diffusealpha(0)
				end,
				MouseOverCommand = function(self)
					self:GetParent():GetChild("X"):diffuse(W.red)
				end,
				MouseOutCommand = function(self)
					self:GetParent():GetChild("X"):diffuse(W.dim)
				end,
				MouseDownCommand = function(self, params)
					if leftClick(params) then
						click(i)
					end
				end,
			},
			W.text {name = "X", x = x, y = y, px = 20, align = 0.5, color = W.dim, text = "X"},
		}
	end}
end

-- words in place of an empty list's lines
function W.empty(y, get, x, w)
	return W.drop(0.05, {
		W.text {x = x or W.LEFT, y = y, px = 34, w = w or W.RIGHT - W.LEFT, color = W.gray, get = get},
	})
end

-- the pages of a list at the bottom, when it has more than one, turned with
-- the buttons or the mouse wheel. count(): how many lines there are, rows: how many fit, get() and
-- set(page) (from 0); more(): words after the numbers; tab: the window's
-- (its mouse wheel turns these pages); shown(); x, y
function W.pager(o)
	local x, y = o.x or W.LEFT, o.y or W.FOOT
	local function pages()
		return math.max(1, math.ceil(o.count() / o.rows))
	end
	local function many()
		return (not o.shown or o.shown()) and pages() > 1
	end
	if o.tab then
		W.onScroll(o.tab, function(delta)
			local to = o.get() + delta
			if many() and to >= 0 and to < pages() then
				o.set(to)
			end
		end)
	end
	return W.drop(0.1, {
		W.button {x = x, y = y, w = 90, label = "PREV", shown = many, click = function()
			o.set((o.get() - 1) % pages())
		end},
		W.button {x = x + 98, y = y, w = 90, label = "NEXT", shown = many, click = function()
			o.set((o.get() + 1) % pages())
		end},
		LoadFont(HEAVY) .. {
			InitCommand = function(self)
				self:halign(0):y(y):zoom(rxZoom(HEAVY, 20)):diffuse(W.gray)
			end,
			ShowCommand = function(self)
				local n = o.count()
				local more = o.more and o.more() or ""
				local shown = many() or (more ~= "" and n > 0)
				self:visible(shown):x(many() and x + 210 or x)
				if shown then
					local first = o.get() * o.rows + 1
					self:settext(string.format("%d-%d of %d", first, math.min(n, first + o.rows - 1), n) .. more)
				end
			end,
		},
	})
end

-- one quiet line on the right of the last line
function W.hint(get, w, y)
	return W.drop(0.12, {
		W.text {x = W.RIGHT, y = y or W.FOOT, px = 17, font = "RX SemiBold", align = 1, w = w or 700, color = W.gray, get = get},
	})
end

---------------------------------------------------------------------------

-- moves the music wheel to a song (and to its chart, when steps are given).
-- A song the wheel doesn't show (a search, a filter or the sort hides it) is
-- brought back: the search and the filters are dropped, then the Group sort,
-- like the multiplayer lobby does. Returns whether the wheel got there.
function ECFNWindow.pickSong(song, steps)
	local top = SCREENMAN:GetTopScreen()
	if not (song and top and top.GetMusicWheel) then
		return false
	end
	local w = top:GetMusicWheel()
	-- a chart of another key mode than the picked one: the wheel only has the
	-- songs of that one, so its mode is picked first
	local mode = getPickedKeyMode()
	local stt = steps and steps:GetStepsType()
	if mode and stt and stt ~= mode and isBMSStepsType(stt) then
		FILTERMAN:SetKeyModeFilter(stt)
		w:ReloadSongList()
		MESSAGEMAN:Broadcast("RXKeyModeChanged")
	end
	if steps then
		-- the screen picks the chart closest to this difficulty
		GAMESTATE:SetPreferredDifficulty(PLAYER_1, steps:GetDifficulty())
	end
	if w:SelectSong(song) then
		return true
	end
	MESSAGEMAN:Broadcast("SetSearchString", {searchstring = ""})
	FILTERMAN:ResetAllFilters()
	if FILTERMAN:GetFilteringCommonPacks() then
		FILTERMAN:ToggleCommonPackFilter()
	end
	MESSAGEMAN:Broadcast("UpdateFilter")
	MESSAGEMAN:Broadcast("MaxFilterRateChanged")
	w:SongSearch("")
	if w:SelectSong(song) then
		return true
	end
	if GAMESTATE:GetSortOrder() ~= "SortOrder_Group" then
		w:ChangeSort("SortOrder_Group")
		return w:SelectSong(song)
	end
	return false
end
