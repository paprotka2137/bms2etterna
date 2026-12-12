local tzoom = 0.5
local pdh = 42 * tzoom
local ygap = 2
local packspaceY = pdh + ygap

-- the list fills the screen under the search box (ScreenPackDownloader
-- underlay.lua puts it at PACKLIST_X, PACKLIST_Y), with a footer line below
PACKLIST_X = 10
PACKLIST_Y = 104
local footerh = 26
local numpacks = math.max(5, math.floor((SCREEN_HEIGHT - PACKLIST_Y - footerh) / packspaceY) - 2)
local offx = 5
local width = SCREEN_WIDTH - PACKLIST_X * 2
local dwidth = width - offx * 2
local height = (numpacks + 2) * packspaceY
local accent = getMainColor("positive")
local tabw = 130
local lastDLRefresh = -1 -- GetTimeSinceStart() of the last refresh for a download
local tabh = 22

local adjx = 14
local c1x = 10
local c2x = c1x + (tzoom * 5 * adjx) -- guesswork adjustment for epxected text length
local c6x = dwidth -- right aligned cols
-- the Download column is wide enough for "Downloading..."
local downloadColW = 90
local c5x = c6x - downloadColW -- right aligned cols
local c4x = c5x - adjx - (tzoom * 4 * adjx) -- right aligned cols
local c3x = c4x - adjx - (tzoom * 6.6 * adjx) -- right aligned cols
local c2xc3x = (c3x - adjx - (tzoom * 6 * adjx))
local headeroff = packspaceY / 1.5

local hoverAlpha = 0.6

local translated_info = {
	Name = THEME:GetString("PacklistDisplay", "Name"),
	AverageDiff = THEME:GetString("PacklistDisplay", "AverageDiff"),
	Size = THEME:GetString("PacklistDisplay", "Size"),
	Installed = THEME:GetString("PacklistDisplay", "Installed"),
	Download = THEME:GetString("PacklistDisplay", "Download"),
	Mirror = THEME:GetString("PacklistDisplay", "Mirror"),
	MB = THEME:GetString("PacklistDisplay", "MB"),
	AwaitingRequest = THEME:GetString("PacklistDisplay", "AwaitingRequest"),
	NoPacks = THEME:GetString("PacklistDisplay", "NoPacks"),
	PackPlays = THEME:GetString("PacklistDisplay", "PackPlays"),
	SongCount = THEME:GetString("PacklistDisplay", "SongCount"),
	IsNSFW = THEME:GetString("PacklistDisplay", "IsNSFW"),
}

-- three sources: our convert packs from the ranking site
-- (ResExtensaPackList), osu!mania sets through the ranking site's osu! search
-- (OsuPackList), both in _fallback/Scripts, and EtternaOnline (PackList)
local sources = {
	{ name = "res extensa", list = ResExtensaPackList:new() },
	{ name = "osu!", list = OsuPackList:new() },
	-- r7: EtternaOnline's list removed (not needed, the user asked)
}
local sourceIndex = 1
local lastSearch = { name = "", tags = {}, tagsMatchAny = true }
local packlist = sources[sourceIndex].list
packlist:FilterAndSearch("", {}, true, numpacks)

local function setSource(i)
	sourceIndex = i
	packlist = sources[sourceIndex].list
	packlist:FilterAndSearch(lastSearch.name, lastSearch.tags, lastSearch.tagsMatchAny, numpacks)
end

-- a column title: the source's own, or EtternaOnline's
local function header(key)
	return packlist.headers and packlist.headers[key] or translated_info[key]
end

local o = Def.ActorFrame {
	Name = "PacklistDisplay",
	InitCommand = function(self)
		self:xy(0, 0)
	end,
	BeginCommand = function(self)
		SCREENMAN:GetTopScreen():AddInputCallback(function(event)
			if isOver(self:GetChild("BG")) then
				if event.type == "InputEventType_FirstPress" then
					if not packlist:IsAwaitingRequest() then
						if event.DeviceInput.button == "DeviceButton_mousewheel up" then
							packlist:PrevPage()
						elseif event.DeviceInput.button == "DeviceButton_mousewheel down" then
							packlist:NextPage()
						end
						self:queuecommand("Update")
					end
				end
			end
		end)
		self:queuecommand("PackTableRefresh")
	end,
	InvokePackSearchMessageCommand = function(self, params)
		lastSearch = { name = params.name, tags = params.tags, tagsMatchAny = params.tagsMatchAny }
		packlist:FilterAndSearch(params.name, params.tags, params.tagsMatchAny, numpacks)
		self:queuecommand("Update")
	end,
	PackTableRefreshCommand = function(self)
		self:queuecommand("Update")
	end,
	UpdateCommand = function(self)

	end,
	DFRFinishedMessageCommand = function(self)
		self:queuecommand("Update")
	end,
	-- the Download column shows Downloading / Queued / Installed
	PackDownloadedMessageCommand = function(self)
		self:queuecommand("Update")
	end,
	DownloadFailedMessageCommand = function(self)
		self:queuecommand("Update")
	end,
	AllDownloadsCompletedMessageCommand = function(self)
		self:queuecommand("Update")
	end,
	-- a queued pack starting: refresh at most twice a second
	DLProgressAndQueueUpdateMessageCommand = function(self)
		local now = GetTimeSinceStart()
		if now - lastDLRefresh > 0.5 then
			lastDLRefresh = now
			self:queuecommand("Update")
		end
	end,
	PackListRequestFinishedMessageCommand = function(self, params)
		self:queuecommand("Update")
	end,
	NextPageCommand = function(self)
		self:queuecommand("Update")
	end,
	PrevPageCommand = function(self)
		self:queuecommand("Update")
	end,
	Def.Quad {
		Name = "BG",
		InitCommand = function(self)
			self:zoomto(width, height - headeroff)
			self:halign(0):valign(0)
			self:diffuse(color("#000000")):diffusealpha(0.55)
		end
	},
	-- footer: page, the 2 GB note, osu!'s status filter
	LoadFont("Common Normal") .. {
		Name = "PageText",
		InitCommand = function(self)
			self:xy(offx, height - headeroff + footerh / 2)
			self:zoom(tzoom)
			self:halign(0)
			self:diffuse(color("#BBBBBB"))
		end,
		UpdateCommand = function(self)
			local more = packlist.HasMore and packlist:HasMore()
			-- the osu! tab needs the room for its filters
			self:settextf(packlist.isOsu and "Page %d / %d%s" or "Page %d / %d%s   (mouse wheel to scroll)", packlist:GetCurrentPage(), packlist:GetTotalPages(), more and "+" or "")
		end
	},
	LoadFont("Common Normal") .. {
		Name = "SizeNote",
		InitCommand = function(self)
			self:xy(width / 2, height - headeroff + footerh / 2)
			self:zoom(tzoom)
			self:diffuse(color("#888888"))
			self:maxwidth(width / 3 / tzoom)
			self:settext(THEME:GetString("ScreenPackDownloader", "ExplainSizeLimit"))
		end,
		UpdateCommand = function(self)
			self:visible(not packlist.isOsu)
		end
	},
	-- right click the list's top row (or a tab) to load it again
	LoadFont("Common Normal") .. {
		Name = "ReloadHint",
		InitCommand = function(self)
			self:xy(width - offx, -tabh / 2 - 2)
			self:zoom(tzoom * 0.85)
			self:halign(1)
			self:diffuse(color("#777777"))
			self:settext("right click a tab to refresh")
		end,
	},
	-- headers
	Def.Quad {
		Name = "HeaderBG",
		InitCommand = function(self)
			self:xy(offx, headeroff)
			self:zoomto(dwidth, pdh)
			self:halign(0)
			self:diffuse(color("#222222"))
		end
	},
	LoadFont("Common Normal") .. {
		Name = "TotalPacks",
		InitCommand = function(self)
			self:xy(c1x, headeroff)
			self:zoom(tzoom)
			self:halign(0)
		end,
		UpdateCommand = function(self)
			local more = packlist.HasMore and packlist:HasMore()
			self:settext(packlist:GetTotalResults() .. (more and "+" or ""))
		end
	},
	UIElements.TextToolTip(1, 1, "Common Normal") .. {
		Name = "NameHeader",
		InitCommand = function(self)
			self:xy(c2x, headeroff)
			self:zoom(tzoom)
			self:halign(0)
			self:settext(translated_info["Name"])
		end,
		MouseOverCommand = function(self)
			self:diffusealpha(hoverAlpha)
		end,
		MouseOutCommand = function(self)
			self:diffusealpha(1)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				packlist:SortByName()
				self:GetParent():queuecommand("Update")
			end
		end
	},
	UIElements.TextToolTip(1, 1, "Common Normal") .. {
		Name = "AverageDiffHeader",
		InitCommand = function(self)
			self:xy(c2xc3x, headeroff)
			self:zoom(tzoom)
			self:halign(1)
			self:settext(translated_info["AverageDiff"])
		end,
		UpdateCommand = function(self)
			self:settext(header("AverageDiff"))
		end,
		MouseOverCommand = function(self)
			self:diffusealpha(hoverAlpha)
		end,
		MouseOutCommand = function(self)
			self:diffusealpha(1)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				packlist:SortByOverall()
				self:GetParent():queuecommand("Update")
			end
		end
	},
	UIElements.TextToolTip(1, 1, "Common Normal") .. {
		Name = "SizeHeader",
		InitCommand = function(self)
			self:xy(c3x, headeroff)
			self:zoom(tzoom)
			self:halign(1)
			self:settext(translated_info["Size"])
		end,
		UpdateCommand = function(self)
			self:settext(header("Size"))
		end,
		MouseOverCommand = function(self)
			self:diffusealpha(hoverAlpha)
		end,
		MouseOutCommand = function(self)
			self:diffusealpha(1)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				packlist:SortBySize()
				self:GetParent():queuecommand("Update")
			end
		end
	},
	UIElements.TextToolTip(1, 1, "Common Normal") .. {
		Name = "PlaysHeader",
		InitCommand = function(self)
			self:xy(c4x, headeroff)
			self:zoom(tzoom)
			self:halign(1)
			self:settext(translated_info["PackPlays"])
		end,
		UpdateCommand = function(self)
			self:settext(header("PackPlays"))
		end,
		MouseOverCommand = function(self)
			self:diffusealpha(hoverAlpha)
		end,
		MouseOutCommand = function(self)
			self:diffusealpha(1)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				packlist:SortByPlays()
				self:GetParent():queuecommand("Update")
			end
		end
	},
	UIElements.TextToolTip(1, 1, "Common Normal") .. {
		Name = "SongCountHeader",
		InitCommand = function(self)
			self:xy(c5x, headeroff)
			self:zoom(tzoom)
			self:halign(1)
			self:settext(translated_info["SongCount"])
		end,
		UpdateCommand = function(self)
			self:settext(header("SongCount"))
		end,
		MouseOverCommand = function(self)
			self:diffusealpha(hoverAlpha)
		end,
		MouseOutCommand = function(self)
			self:diffusealpha(1)
		end,
		MouseDownCommand = function(self, params)
			if params.event == "DeviceButton_left mouse button" then
				packlist:SortBySongs()
				self:GetParent():queuecommand("Update")
			end
		end
	},
	LoadFont("Common Large") .. {
		Name = "AwaitingOrNoResults",
		InitCommand = function(self)
			self:xy(width/2, height/2)
			self:zoom(tzoom)
			self:maxwidth(width / tzoom)
		end,
		UpdateCommand = function(self)
			if packlist:IsAwaitingRequest() then
				self:settext(translated_info["AwaitingRequest"])
				self:visible(true)
			else
				if packlist.HasFailed and packlist:HasFailed() then
					self:visible(true)
					local why = packlist.GetErrorText and packlist:GetErrorText() or ""
					if why == "" then why = "Couldn't reach the ranking site" end
					self:settext(why .. " (right click the tab to retry)")
				elseif packlist:GetTotalResults() == 0 then
					self:visible(true)
					self:settext(translated_info["NoPacks"])
				else
					self:visible(false)
				end
			end
		end,
	},
}

-- source tabs above the list (sizes are set at the top)
local function makeTab(i)
	return UIElements.TextButton(1, 1, "Common Normal") .. {
		Name = "Tab" .. i,
		InitCommand = function(self)
			self.txt = self:GetChild("Text")
			self.bg = self:GetChild("BG")
			self:xy(offx + (i - 1) * (tabw + 4), -tabh - 2)
			self.bg:halign(0):valign(0)
			self.bg:zoomto(tabw, tabh)
			self.txt:xy(tabw / 2, tabh / 2)
			self.txt:zoom(tzoom * 1.1)
			self.txt:maxwidth((tabw - 8) / (tzoom * 1.1))
			self.txt:settext(sources[i].name)
		end,
		UpdateCommand = function(self)
			local active = i == sourceIndex
			if active then
				self.bg:diffuse(accent):diffusealpha(0.9)
				self.txt:diffuse(color("#FFFFFF"))
			else
				self.bg:diffuse(color("#222222")):diffusealpha(isOver(self.bg) and 0.9 or 0.6)
				self.txt:diffuse(color("#AAAAAA"))
			end
		end,
		RolloverUpdateCommand = function(self, params)
			self:playcommand("Update")
		end,
		ClickCommand = function(self, params)
			if params.update ~= "OnMouseDown" then return end
			if params.event == "DeviceButton_right mouse button" then
				if i == sourceIndex and packlist.Reload then
					packlist:Reload()
				end
			elseif i ~= sourceIndex then
				setSource(i)
			end
			self:GetParent():queuecommand("Update")
		end,
	}
end

-- DownloadablePack:IsDownloading() answers the opposite in this build, so ask
-- the list of running downloads instead
local function isDownloading(pack)
	local name = pack:GetName()
	for _, d in ipairs(DLMAN:GetDownloadingPacks()) do
		if d:GetName() == name then return true end
	end
	return false
end

-- osu! tab: the filter row in the footer (OsuPackList.Filters); click for the
-- next choice, right click for the previous one
local filterw = 112
local function makeFilter(i)
	return UIElements.TextToolTip(1, 1, "Common Normal") .. {
		Name = "Filter" .. i,
		InitCommand = function(self)
			local n = #OsuPackList.Filters
			self:xy(width - offx - (n - i) * filterw, height - headeroff + footerh / 2)
			self:zoom(tzoom * 0.85)
			self:halign(1)
			self:maxwidth((filterw - 8) / (tzoom * 0.85))
		end,
		UpdateCommand = function(self)
			self:visible(packlist.isOsu == true)
			if packlist.isOsu then
				self:settext(packlist:GetFilterText(i))
				-- a filter away from its default stands out
				self:diffuse(packlist:IsFilterSet(i) and accent or color("#CCCCCC"))
			end
		end,
		MouseOverCommand = function(self)
			self:diffusealpha(hoverAlpha)
		end,
		MouseOutCommand = function(self)
			self:diffusealpha(1)
		end,
		MouseDownCommand = function(self, params)
			if not packlist.isOsu or not self:GetVisible() then return end
			if params.event == "DeviceButton_left mouse button" then
				packlist:CycleFilter(i, 1)
			elseif params.event == "DeviceButton_right mouse button" then
				packlist:CycleFilter(i, -1)
			else
				return
			end
			self:GetParent():queuecommand("Update")
		end
	}
end

local function makePackDisplay(i)
	local packinfo
	local entry -- res extensa / osu! only: the source's own row, with .cols and .name
	local installed
	local o = Def.ActorFrame {
		Name = "Pack"..i,
		InitCommand = function(self)
			self:y(packspaceY * i + headeroff)
		end,
		UpdateCommand = function(self)
			if packlist:IsAwaitingRequest() then
				self:visible(false)
				return
			end

			packinfo = packlist:GetPacks()[i]
			entry = packlist.GetEntries and packlist:GetEntries()[i] or nil
			if packinfo then
				if packlist.IsInstalled then
					installed = packlist:IsInstalled(i)
				else
					installed = SONGMAN:DoesSongGroupExist(packinfo:GetName())
				end
				self:queuecommand("Display")
				self:visible(true)
			else
				self:visible(false)
			end
		end,
		Def.Quad {
			Name = "BG",
			InitCommand = function(self)
				self:x(offx)
				self:zoomto(dwidth, pdh)
				self:halign(0)
			end,
			DisplayCommand = function(self)
				if entry and entry.isTable then
					-- res extensa: a table's row, its folders under it
					self:diffuse(color("#20202ECC"))
				elseif installed then
					self:diffuse(color("#2A2A2ACC"))
				else
					self:diffuse(color("#111111CC"))
				end
			end
		},
		LoadFont("Common normal") .. {
			Name = "PackIndex",
			InitCommand = function(self)
				self:x(c1x)
				self:zoom(tzoom)
				self:halign(0)
			end,
			DisplayCommand = function(self)
				self:settextf("%i.", i + ((packlist:GetCurrentPage()-1) * numpacks))
			end
		},
		UIElements.TextToolTip(1, 1, "Common normal") .. {
			Name = "PackName",
			InitCommand = function(self)
				self:x(c2x)
				self:zoom(tzoom)

				 -- x of left aligned col 2 minus x of right aligned col 3 minus roughly how wide column 3 is plus margin
				self:maxwidth((c2xc3x - c2x - c2x*0.8) / tzoom)
				self:halign(0)
			end,
			DisplayCommand = function(self)
				if entry then
					self:settext(entry.name or packinfo:GetName())
					self:diffuse(entry.isTable and accent or color("#FFFFFF"))
				else
					self:settext(packinfo:GetName())
					self:diffuse(bySkillRange(packinfo:GetAvgDifficulty()))
				end
			end,
			MouseOverCommand = function(self)
				self:diffusealpha(hoverAlpha)
			end,
			MouseOutCommand = function(self)
				self:diffusealpha(1)
			end,
			MouseDownCommand = function(self, params)
				if params.event ~= "DeviceButton_left mouse button" then return end
				if entry and entry.onNameClick then
					-- res extensa table: open / close its folders
					entry.onNameClick()
					self:GetParent():GetParent():queuecommand("Update")
				elseif not entry then
					-- EtternaOnline's pack page; the other sources have none
					DLMAN:ShowPackPage(packinfo:GetID())
				end
			end
		},
		--[[ -- this is how you would load a banner via url, for example
		Def.Sprite {
			Name = "Banner",
			InitCommand = function(self)
				self:halign(0)
			end,
			DisplayCommand = function(self)
				self:Load(nil)
				packinfo:DownloadBanner(function(success, tex)
					if success then
						self:SetTexture(tex)
						self:scaletoclipped(dwidth / 2, pdh)
					else
						self:Load(nil)
					end
				end)
			end,
		},
		--]]
		LoadFont("Common normal") .. {
			Name = "PackAverageDiff",
			InitCommand = function(self)
				self:x(c2xc3x)
				self:zoom(tzoom)
				self:halign(1)
			end,
			DisplayCommand = function(self)
				if entry and entry.cols and entry.cols.AverageDiff then
					self:settext(entry.cols.AverageDiff)
					self:diffuse(color("#FFFFFF"))
					return
				end
				local avgdiff = packinfo:GetAvgDifficulty()
				self:settextf("%0.2f", avgdiff)
				self:diffuse(byMSD(avgdiff))
			end
		},
		LoadFont("Common normal") .. {
			Name = "PackSize",
			InitCommand = function(self)
				self:x(c3x):zoom(tzoom):halign(1)
			end,
			DisplayCommand = function(self)
				if entry and entry.cols and entry.cols.Size then
					self:settext(entry.cols.Size)
					self:diffuse(color("#FFFFFF"))
					return
				end
				local psize = packinfo:GetSize() / 1024 / 1024
				self:settextf("%i%s", psize, translated_info["MB"])
				self:diffuse(byFileSize(psize))
			end
		},
		LoadFont("Common normal") .. {
			Name = "PackPlays",
			InitCommand = function(self)
				self:x(c4x):zoom(tzoom):halign(1)
			end,
			DisplayCommand = function(self)
				if entry and entry.cols and entry.cols.PackPlays then
					self:settext(entry.cols.PackPlays)
				else
					self:settextf("%d", packinfo:GetPlayCount())
				end
			end
		},
		LoadFont("Common normal") .. {
			Name = "PackSongs",
			InitCommand = function(self)
				self:x(c5x):zoom(tzoom):halign(1)
			end,
			DisplayCommand = function(self)
				if entry and entry.cols and entry.cols.SongCount then
					self:settext(entry.cols.SongCount)
				else
					self:settextf("%d", packinfo:GetSongCount())
				end
			end
		},
		UIElements.TextToolTip(1, 1, "Common normal") .. {
			Name = "PackDownload",
			InitCommand = function(self)
				self:x(c6x)
				self:zoom(tzoom)
				self:halign(1)
				self:maxwidth((downloadColW - 10) / tzoom)
			end,
			DisplayCommand = function(self)
				if entry and type(entry.status) == "function" then
					-- a whole table: Download all / Getting 3/13 / Installed
					local text, kind = entry.status()
					self:settext(text)
					self:diffuse(kind == "download" and accent or color(kind == "busy" and "#AAAAAA" or "#777777"))
				elseif installed then
					self:settext(translated_info["Installed"])
					self:diffuse(color("#777777"))
				elseif isDownloading(packinfo) then
					self:settext("Downloading...")
					self:diffuse(color("#AAAAAA"))
				elseif packinfo:IsQueued() then
					self:settext("Queued")
					self:diffuse(color("#AAAAAA"))
				else
					self:settext(translated_info["Download"])
					self:diffuse(accent)
				end
			end,
			MouseOverCommand = function(self)
				self:diffusealpha(hoverAlpha)
				if not entry and packinfo:IsNSFW() and not installed then
					TOOLTIP:SetText(translated_info["IsNSFW"])
					TOOLTIP:Show()
				end
			end,
			MouseOutCommand = function(self)
				self:diffusealpha(1)
				TOOLTIP:Hide()
			end,
			MouseDownCommand = function(self, params)
				if params.event == "DeviceButton_left mouse button" then
					if entry and type(entry.download) == "function" then
						entry.download() -- every folder of the table, one after another
					elseif packinfo:GetSize() > 2000000000 then
						packinfo:DownloadExternally()
					else
						packinfo:DownloadAndInstall(false)
					end
					self:GetParent():GetParent():queuecommand("Update")
				end
			end
		},
	}
	return o
end

for i = 1, numpacks do
	o[#o + 1] = makePackDisplay(i)
end
for i = 1, #sources do
	o[#o + 1] = makeTab(i)
end
for i = 1, #OsuPackList.Filters do
	o[#o + 1] = makeFilter(i)
end

return o
