-- (a game that was already running when this script came doesn't have it)
if rxO2Wait == nil then
	dofile(THEME:GetCurrentThemeDirectory() .. "Scripts/RXWheelO2.lua")
end
local lastclick = GetTimeSinceStart()
local requiredtimegap = 0.1

-- the number of bars on the wheel (metrics.ini); clicks were off by rows
-- once the 7k wheel went from 11 to 17 bars
local numItems
local function wheelItems()
    if not numItems then
        local ok, v = pcall(THEME.GetMetric, THEME, "MusicWheel", "NumWheelItems")
        numItems = ok and tonumber(v) or (hideMSD() and 17 or 15)
    end
    return numItems
end

-- clicking an item moves the wheel to it, clicking the selected one picks it
local function clickItem(index, numwheelitems, params)
    if params.event == "DeviceButton_left mouse button" then
        local now = GetTimeSinceStart()
        if now - lastclick < requiredtimegap then return end
        lastclick = now

        local middle = math.ceil(numwheelitems / 2)
        local top = SCREENMAN:GetTopScreen()
        local we = top:GetMusicWheel()
        if we then
            local dist = index - middle
            if dist == 0 and we:IsSettled() then
                -- clicked current item
                top:SelectCurrent()
            else
                local itemtype = we:MoveAndCheckType(index - middle)
                we:Move(0)
                if itemtype == "WheelItemDataType_Section" then
                    -- clicked a group
                    top:SelectCurrent()
                end
            end
        end
    elseif params.event == "DeviceButton_right mouse button" then
        -- right click opens playlists
        local tind = getTabIndex()
        setTabIndex(7)
        MESSAGEMAN:Broadcast("TabChanged", {from = tind, to = 7})
    end
end

-- 7k: a flat bar in the look of the res extensa website: lamp strip, level,
-- title, LN tag; folders with their lamp spread under the name. 640x76 in
-- the 1920x1080 select space (metrics.ini places the wheel at x 975).
if hideMSD() then
    local s = ecfnScale()
    local BW, BH = 640, 76

    -- folder: the wheel folder the row sits in (params.Text); its own table
    -- is left out of the row's tables ("st6 dy1" in dy1 shows "st6")
    local function barInfo(song, folder)
        local skip = folder and rxFolderTables and rxFolderTables(folder)
        -- (the key mode picked decides which chart the row shows)
        local key = song:GetSongDir() .. "|" .. (getPickedKeyMode() or "") .. (skip and ("|" .. folder) or "")
        local cache = ecfnBarCache
        local info = cache and cache[key]
        if info == nil then
            local st = getBMSRowSteps(song)
            local level, row = getBMSLevelDisplay(song, st)
            local holds = 0
            if st then
                local rv = st:GetRadarValues(PLAYER_1)
                holds = rv:GetValue("RadarCategory_Holds") + rv:GetValue("RadarCategory_Rolls")
            end
            local tables
            -- in a table's own folder: a chart in no other table shows nothing
            -- (no rating, no O2Jam level, no DP folder text)
            local onlyFolder = false
            if st and rxChartTablesText then
                local ok, txt = pcall(rxChartTablesText, st, song, skip)
                if skip and ok and not txt then
                    local ok2, all = pcall(rxChartTablesText, st, song)
                    onlyFolder = ok2 and all ~= nil
                end
                if ok and txt and txt ~= "" then
                    -- the first two tables, the row is narrow
                    local parts = {}
                    for part in txt:gmatch("[^·]+") do
                        part = part:gsub("^%s+", ""):gsub("%s+$", "")
                        if part ~= "" and #parts < 2 then
                            parts[#parts + 1] = part
                        end
                    end
                    tables = table.concat(parts, " ")
                end
            end
            -- r4: a chart in no table shows its good enough rating (EASY,
            -- insane star, the game's own cached numbers) or its O2Jam level
            local rating, ratingLater
            local o2File = st ~= nil and isO2JamSteps ~= nil and isO2JamSteps(st)
            -- a DP 14K chart: its DP table (δ / ★ folder) and the DP calc's EASY
            -- (Scripts/DPClearCalc.lua, cached by the game)
            if st and isDPSteps and isDPSteps(st) then
                local _, name = getBMSLevel(song, st)
                local inTable = name and (name:find("\206\180", 1, true) or name:find("\226\152\133", 1, true))
                -- (only from the song cache: the calc is too slow for the wheel)
                if getDPSiteRating and st.GetBMSClearCache and st:GetBMSClearCache() == DPClearCalcVersion then
                    local ok, e = pcall(getDPSiteRating, st)
                    if ok and e then
                        rating = DPLevelText(e, "%.1f", name and name:find("\206\180", 1, true) ~= nil)
                    end
                end
                -- "δ5  δ5.3": the folder's level, then the calc's
                if not tables and inTable and not onlyFolder then
                    tables = rating and (name .. "  " .. rating) or name
                end
            elseif st and not tables and not onlyFolder then
                if o2File and getO2JamCalcLevel then
                    -- worked out by rxO2Work, the row shows it a moment later
                    ratingLater = true
                elseif getBMSSiteRating and st.GetBMSClearCache
                    and st:GetBMSClearCache() == BMSClearCalcVersion then
                    -- r8: from the game's cached numbers right away
                    local ok, e = pcall(getBMSSiteRating, st)
                    if ok and e then
                        rating = BMSStarText(e, "%.1f")
                    end
                end
                -- (r9 tried working the uncached ones out by the row: the
                -- clear calc runs in Lua over every note and lagged the wheel)
            end
            -- r9: a BMS chart in no table also shows its O2Jam level (worked out
            -- later, by the row, so scrolling doesn't wait for it)
            -- (r9: in any play mode, every chart that isn't an O2Jam file)
            local wantO2 = st ~= nil and not tables and not onlyFolder and not o2File and getO2JamCalcLevel ~= nil
            info = {level = level, row = row, ln = holds > 0, tables = tables, rating = rating,
                ratingLater = ratingLater, wantO2 = wantO2, steps = st}
            if cache then
                cache[key] = info
            end
        end
        return info
    end

    -- lamps go by the play mode and rate picked now: another one starts the
    -- cache over
    local function checkLampView()
        if ecfnLampCache and getBMSViewKey then
            local v = getBMSViewKey()
            if ecfnLampCacheView ~= v then
                for k in pairs(ecfnLampCache) do
                    ecfnLampCache[k] = nil
                end
                ecfnLampCacheView = v
            end
        end
    end

    local function songLamp(song)
        checkLampView()
        local key = song:GetSongDir()
        local frame = ecfnLampCache and ecfnLampCache[key]
        if frame == nil then
            frame = 0
            for _, st in ipairs(getBMSRowCharts(song)) do
                frame = math.max(frame, getBestBMSLampFrame(st:GetChartKey()))
            end
            if ecfnLampCache then
                ecfnLampCache[key] = frame
            end
        end
        return frame
    end

    -- a folder's lamp is the lowest of its songs (none while any is unplayed)
    local function folderLamps(group)
        checkLampView()
        local key = "folder:" .. group
        local f = ecfnLampCache and ecfnLampCache[key]
        if f == nil then
            f = {lamp = 10, counts = {}, total = 0}
            for i = 0, 10 do
                f.counts[i] = 0
            end
            local songs = SONGMAN:GetSongsInGroup(group) or {}
            if #songs == 0 then
                -- a level of the table browser: its songs are the wheel's
                local top = SCREENMAN:GetTopScreen()
                local wheel = top and top.GetMusicWheel and top:GetMusicWheel()
                if wheel and wheel.IsBrowsingTables and wheel:IsBrowsingTables() then
                    songs = wheel:GetSongsInGroup(group) or {}
                end
            end
            for _, song in ipairs(songs) do
                local l = songLamp(song)
                f.counts[l] = f.counts[l] + 1
                f.total = f.total + 1
                f.lamp = math.min(f.lamp, l)
            end
            if f.total == 0 then
                f.lamp = 0
            end
            if ecfnLampCache then
                ecfnLampCache[key] = f
            end
        end
        return f
    end
    local isFolder = {SectionCollapsed = true, SectionExpanded = true}

    local function txt(font, px, x, maxw)
        local z = rxZoom(font, px * s)
        return LoadFont(font) .. {
            InitCommand = function(self)
                self:halign(0):x(x * s):zoom(z):maxwidth(maxw * s / z)
            end,
        }
    end

    local t = Def.ActorFrame {
        -- folders sit on the panel color
        -- the wheel is curved (metrics.ini), so the bars' right ends are
        -- staggered: the panel and the line fade out over the right part
        Def.Quad {
            Name = "Bg",
            InitCommand = function(self)
                self:halign(0):zoomto(BW * 0.6 * s, (BH - 2) * s):diffuse(rxColor("panel"))
            end,
            SetCommand = function(self, params)
                self:visible(isFolder[params.Type] or params.Type == "Sort" or false)
            end,
        },
        Def.Quad {
            Name = "BgFade",
            InitCommand = function(self)
                self:halign(0):x(BW * 0.6 * s):zoomto(BW * 0.4 * s, (BH - 2) * s):diffuse(rxColor("panel"))
                self:diffuserightedge(rxColor("panel", 0))
            end,
            SetCommand = function(self, params)
                self:visible(isFolder[params.Type] or params.Type == "Sort" or false)
            end,
        },
        Def.Quad {
            Name = "Sep",
            InitCommand = function(self)
                self:halign(0):valign(0):y(-BH / 2 * s):zoomto(BW * s, math.max(1, s)):diffuse(rxColor("hover"))
                self:diffuserightedge(rxColor("hover", 0))
            end,
        },
        -- the lamp's color over the whole bar, strongest at the left edge, so
        -- lamps read at a glance (user asked 2026-12-15, it was a 260px wash);
        -- none for unplayed charts
        Def.Quad {
            Name = "LampGlow",
            InitCommand = function(self)
                self:halign(0):zoomto(BW * s, (BH - 2) * s)
            end,
            SetCommand = function(self, params)
                local frame = 0
                if params.Type == "Song" and params.Song then
                    frame = songLamp(params.Song)
                elseif isFolder[params.Type] and params.Text and params.Text ~= "" then
                    frame = folderLamps(params.Text).lamp
                end
                self:visible(frame > 0 and params.Type ~= "Sort" and params.Type ~= "Custom")
                local c = rxLampColor(frame)
                self:diffuseleftedge({c[1], c[2], c[3], frame == 1 and 0.32 or 0.45})
                self:diffuserightedge({c[1], c[2], c[3], frame == 1 and 0.06 or 0.1})
            end,
        },
        Def.Quad {
            Name = "Lamp",
            InitCommand = function(self)
                self:halign(0):x(0):zoomto(16 * s, (BH - 2) * s)
            end,
            SetCommand = function(self, params)
                local frame = 0
                if params.Type == "Song" and params.Song then
                    frame = songLamp(params.Song)
                elseif isFolder[params.Type] and params.Text and params.Text ~= "" then
                    frame = folderLamps(params.Text).lamp
                end
                self:visible(params.Type ~= "Sort" and params.Type ~= "Custom")
                -- unplayed: a faint strip, so the curve of the wheel isn't a
                -- staircase of gray blocks
                self:diffuse(rxLampColor(frame))
                if frame == 0 then
                    self:diffusealpha(0.3)
                end
                -- an effect, not tweens: the wheel stops placing its items while
                -- anything in it is tweening
                if frame >= 9 then
                    self:diffuseshift():effectcolor1(rxLampColor(frame)):effectcolor2(color("#ffffff")):effectperiod(1)
                else
                    self:stopeffect()
                end
            end,
        },
        txt("RX Bold", 24, 56, 60) .. {
            Name = "Level",
            SetCommand = function(self, params)
                if params.Type ~= "Song" or not params.Song then
                    self:visible(false)
                    return
                end
                -- no level numbers on the wheel: the table line shows them
                self:visible(false)
                do return end
                local info = barInfo(params.Song, params.Text)
                if info.level == nil then
                    self:settext("?"):diffuse(rxLevelColor(5))
                else
                    self:settext(tostring(math.max(0, math.min(99, info.level)))):diffuse(rxLevelAccent(info.level, info.row))
                end
            end,
        },
        txt("RX Heavy", 27, 40, 440) .. {
            Name = "Title",
            SetCommand = function(self, params)
                self:y(params.Type == "Song" and -11 * s or 0)
                if params.Type == "Song" and params.Song then
                    self:visible(true):settext(params.Song:GetDisplayFullTitle()):diffuse(rxColor("white"))
                elseif params.Type == "Custom" then
                    -- a table's chart that isn't in Songs
                    local c = rxColor("muted")
                    self:visible(true):settext(params.Label or ""):diffuse({c[1], c[2], c[3], 0.7})
                else
                    self:visible(false)
                end
            end,
        },
        txt("RX Normal", 16, 40, 440) .. {
            Name = "Artist",
            SetCommand = function(self, params)
                self:y(18 * s)
                if params.Type == "Song" and params.Song then
                    self:visible(true):settext(params.Song:GetDisplayArtist() or ""):diffuse(rxColor("muted"))
                else
                    self:visible(false)
                end
            end,
        },
        -- the tables in lime and the lamp's word, on the right
        LoadFont("RX Heavy") .. {
            Name = "Tables",
            InitCommand = function(self)
                local z = rxZoom("RX Heavy", 19 * s)
                self:halign(1):xy((BW - 22) * s, -11 * s):zoom(z):maxwidth(140 * s / z)
            end,
            SetCommand = function(self, params)
                local info = params.Type == "Song" and params.Song and barInfo(params.Song, params.Text)
                if info and info.ratingLater then
                    info.rating = info.o2 or nil
                    if info.o2 == nil then
                        rxO2Wait(self, info)
                    end
                end
                self.o2Info = info
                local txt = info and (info.tables or info.rating)
                self:visible(txt ~= nil)
                self:settext(txt or ""):diffuse(info and info.tables and rxColor("lime") or rxColor("text"))
            end,
        },
        -- r9: the O2Jam level under the good enough rating (no lamp word: the
        -- row's color already shows the clear). Worked out a moment after the
        -- wheel stops (rxO2Work), once per chart, so scrolling never waits for it.
        LoadFont("RX Heavy") .. {
            Name = "O2Line",
            InitCommand = function(self)
                local z = rxZoom("RX Heavy", 19 * s)
                self:halign(1):xy((BW - 22) * s, 15 * s):zoom(z):maxwidth(140 * s / z)
                self:diffuse(rxColor("text"))
            end,
            SetCommand = function(self, params)
                -- not right away: a level that isn't in the song cache (or is there from
                -- an older calc) means reading the chart's file, 5-30 ms a row
                local info = params.Type == "Song" and params.Song and barInfo(params.Song, params.Text)
                self.o2Info = info
                if not (info and info.wantO2) then
                    self:visible(false)
                    return
                end
                if info.o2 == nil then
                    rxO2Wait(self, info)
                end
                self:visible(info.o2 and true or false):settext(info.o2 or "")
            end,
        },
        -- a folder's song count in lime
        LoadFont("RX Heavy") .. {
            Name = "Count",
            InitCommand = function(self)
                local z = rxZoom("RX Heavy", 24 * s)
                self:halign(1):xy((BW - 24) * s, -4 * s):zoom(z)
            end,
            SetCommand = function(self, params)
                local f = isFolder[params.Type] and params.Text and params.Text ~= "" and folderLamps(params.Text)
                self:visible(f and f.total > 0 or false)
                if f then
                    self:settext(tostring(f.total)):diffuse(rxColor("lime"))
                end
            end,
        },
        txt("RX Black", 30, 40, 470) .. {
            Name = "Folder",
            SetCommand = function(self, params)
                if isFolder[params.Type] then
                    local open = params.Type == "SectionExpanded"
                    -- no arrow: Inter has no ▾ ▸ and they came out as "?"
                    self:visible(true):settext(params.Text or "")
                    self:diffuse(open and rxColor("white") or rxColor("text"))
                elseif params.Type == "Sort" then
                    self:visible(true):settext(params.Label or ""):diffuse(rxColor("muted"))
                else
                    self:visible(false)
                end
                local shown = isFolder[params.Type] and params.Text or (params.Type == "Sort" and params.Label) or ""
                if not (not rxIsWide(shown)) then
                    self:visible(false)
                end
            end,
        },
        -- Japanese folder names: RX Black draws them at half size
        txt("RX Heavy", 30, 40, 470) .. {
            Name = "FolderJ",
            SetCommand = function(self, params)
                if isFolder[params.Type] then
                    local open = params.Type == "SectionExpanded"
                    -- no arrow: Inter has no ▾ ▸ and they came out as "?"
                    self:visible(true):settext(params.Text or "")
                    self:diffuse(open and rxColor("white") or rxColor("text"))
                elseif params.Type == "Sort" then
                    self:visible(true):settext(params.Label or ""):diffuse(rxColor("muted"))
                else
                    self:visible(false)
                end
                local shown = isFolder[params.Type] and params.Text or (params.Type == "Sort" and params.Label) or ""
                if not (rxIsWide(shown)) then
                    self:visible(false)
                end
            end,
        },
        LoadFont("RX SemiBold") .. {
            Name = "LN",
            InitCommand = function(self)
                self:halign(1):xy((BW - 170) * s, -11 * s):zoom(rxZoom("RX SemiBold", 13 * s)):settext("LN"):diffuse(rxColor("muted"))
            end,
            SetCommand = function(self, params)
                self:visible(params.Type == "Song" and params.Song and barInfo(params.Song, params.Text).ln or false)
            end,
        },
        LoadFont("RX SemiBold") .. {
            Name = "Missing",
            InitCommand = function(self)
                self:halign(1):x((BW - 24) * s):zoom(rxZoom("RX SemiBold", 13 * s)):settext("MISSING"):diffuse(rxColor("muted"))
            end,
            SetCommand = function(self, params)
                self:visible(params.Type == "Custom" and params.Unavailable or false)
            end,
        },
    }

    -- a folder's lamp spread, best lamps first, along the bottom of the bar
    local graph = Def.ActorFrame {
        Name = "LampGraph",
        SetCommand = function(self, params)
            local f = isFolder[params.Type] and params.Text and params.Text ~= "" and folderLamps(params.Text)
            self:visible(f and f.total > 0 or false)
            if not f or f.total == 0 then
                return
            end
            local x = 40 * s
            for l = 10, 0, -1 do
                local w = 470 * s * f.counts[l] / f.total
                self:GetChild("G" .. l):x(x):zoomto(w, 3 * s)
                x = x + w
            end
        end,
    }
    for l = 0, 10 do
        graph[#graph + 1] = Def.Quad {
            Name = "G" .. l,
            InitCommand = function(self)
                self:halign(0):y(26 * s):diffuse(rxLampColor(l))
            end,
        }
    end
    t[#t + 1] = graph

    t[#t + 1] = UIElements.QuadButton(1, 1) .. {
        InitCommand = function(self)
            self:halign(0):diffusealpha(0):zoomto(BW * s, BH * s)
        end,
        SetCommand = function(self, params)
            self.index = params.DrawIndex
        end,
        MouseDownCommand = function(self, params)
            clickItem(self.index, wheelItems(), params) -- r6: was fixed at 11
        end,
    }
    return t
end

return Def.ActorFrame {
    -- 7k songs: background behind the title in the color of the best gauge cleared
    Def.Quad {
        InitCommand = function(self)
            self:halign(0):xy(0, -2):zoomto(854, 34)
            self:diffusealpha(0)
        end,
        SetCommand = function(self, params)
            local lamp = params.Song and getBestBMSLampForSong(params.Song)
            if lamp then
                local c = getBMSLampInfo(lamp, 2)
                self:diffuseleftedge({c[1], c[2], c[3], 0.45})
                self:diffuserightedge({c[1], c[2], c[3], 0.08})
            else
                self:diffusealpha(0)
            end
        end,
    },
    UIElements.QuadButton(1, 1) .. {
		InitCommand = function(self)
			self:halign(0)
			self:xy(0,0)
			self:diffusealpha(0)
			self:zoomto(854, 38)
		end,
        SetCommand = function(self, params)
            self.index = params.DrawIndex
        end,
		MouseDownCommand = function(self, params)
            clickItem(self.index, wheelItems(), params) -- r6: was fixed at 11
		end,
	},
}
