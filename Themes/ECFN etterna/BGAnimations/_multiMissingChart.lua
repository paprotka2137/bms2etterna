-- Multiplayer: when the room picks a chart this player doesn't have, offer to
-- download it. osu! charts come with their set id ("osuset", sent by the
-- picker's game) and are fetched from the osu! mirrors the ranking site names;
-- charts from our convert packs ("BMS2SM - ...") download their whole pack.
-- After the install the game looks for the chart again
-- (NSMAN:RecheckSelectedChart) and tells the room it has it now.

local w = 440
local h = 62
local pad = 10
local accent = getMainColor("positive")

local info = nil -- the missing chart (MultiChartMissing params)
local pack = nil -- DownloadablePack to get
local state = "hidden" -- hidden, looking, offer, downloading, installing, failed, none
local note = ""
local osuMirrors, osuName = nil, nil -- to start an osu! download over from the first mirror
local installed = {} -- pack names installed from here, so a recheck that still misses doesn't loop

local function isDownloading(p)
	local name = p:GetName()
	for _, d in ipairs(DLMAN:GetDownloadingPacks()) do
		if d:GetName() == name then return d end
	end
	return nil
end

local function splitOn(s, sep)
	local out, from = {}, 1
	while true do
		local a, b = s:find(sep, from, true)
		if not a then out[#out + 1] = s:sub(from) return out end
		out[#out + 1] = s:sub(from, a - 1)
		from = b + 1
	end
end

local t = Def.ActorFrame {
	Name = "MultiMissingChart",
	InitCommand = function(self)
		self:xy(SCREEN_CENTER_X - w / 2, 64)
		self:visible(false)
	end,
	SetCommand = function(self)
		self:visible(state ~= "hidden")
	end,
	MultiChartFoundMessageCommand = function(self)
		info, pack, state = nil, nil, "hidden"
		self:playcommand("Set")
	end,
	MultiChartMissingMessageCommand = function(self, params)
		info = {
			title = params.title or "", artist = params.artist or "", subtitle = params.subtitle or "",
			pack = params.pack or "", difficulty = params.difficulty or "", osuset = tonumber(params.osuset) or 0,
		}
		pack = nil
		local frame = self
		if info.osuset > 0 then
			if installed["osu" .. info.osuset] then
				state, note = "none", "Downloaded the osu! set, but this exact chart isn't in it (an older or newer version?)"
			else
				state, note = "looking", "Looking the set up on osu!..."
				DLMAN:BMSRequest("GET", "/api/osu/set/" .. info.osuset, {}, function(status, body)
					if not info or info.osuset == 0 then return end
					if status ~= 200 then
						state = "none"
						note = status == 404 and "This osu! set is gone from osu!" or "Couldn't look the set up (the ranking site didn't answer)"
						frame:playcommand("Set")
						return
					end
					local mirrors, set = {}, nil
					for _, line in ipairs(splitOn(body, "\n")) do
						local f = splitOn(line, "\t")
						if f[1] == "mirrors" then
							for i = 2, #f do mirrors[#mirrors + 1] = f[i] end
						elseif f[1] == "set" and #f >= 12 then
							set = f
						end
					end
					if set then
						osuMirrors, osuName = mirrors, string.format("%d %s - %s", info.osuset, set[3], set[4])
						pack = DLMAN:BMSAddOsuSet(info.osuset, osuName, mirrors, 7)
					end
					if pack then
						state, note = "offer", string.format("osu! set by %s, %s 7K chart%s", set[5], set[12], set[12] == "1" and "" or "s")
					else
						state, note = "none", "This osu! set has no 7K charts"
					end
					frame:playcommand("Set")
				end)
			end
		elseif info.pack:find("^BMS2SM") then
			if installed[info.pack] then
				state, note = "none", "Downloaded " .. info.pack .. ", but this exact chart isn't in it (the pack changed?)"
			else
				state, note = "looking", "Looking for " .. info.pack .. "..."
				DLMAN:BMSRefreshPacks(function(ok)
					if not info then return end
					for _, e in ipairs(DLMAN:BMSGetPacks()) do
						if e.pack:GetName() == info.pack then pack = e.pack end
					end
					if pack then
						state, note = "offer", string.format("res extensa convert pack, %d MB", math.floor(pack:GetSize() / 1048576))
					else
						state, note = "none", ok and (info.pack .. " isn't on the pack list") or "Couldn't reach the ranking site"
					end
					frame:playcommand("Set")
				end)
			end
		else
			state, note = "none", info.pack ~= "" and ("Not downloadable from here (pack: " .. info.pack .. ")") or "Not downloadable from here"
		end
		self:playcommand("Set")
	end,
	PackDownloadedMessageCommand = function(self, params)
		if pack and state == "downloading" and params and params.pack and params.pack:GetName() == pack:GetName() then
			-- the song list reloads now (DFRFinished below)
			state, note = "installing", "Installed, looking for the chart..."
			installed[info.osuset > 0 and ("osu" .. info.osuset) or info.pack] = true
			self:playcommand("Set")
		end
	end,
	DFRFinishedMessageCommand = function(self)
		if state == "installing" then
			NSMAN:RecheckSelectedChart()
		end
	end,
	DownloadFailedMessageCommand = function(self, params)
		if pack and state == "downloading" and not isDownloading(pack) and not pack:IsQueued() then
			state, note = "failed", "Download failed (no mirror had it?)"
			self:playcommand("Set")
		end
	end,

	Def.Quad {
		Name = "BG",
		InitCommand = function(self)
			self:halign(0):valign(0)
			self:zoomto(w, h)
			self:diffuse(color("#000000")):diffusealpha(0.85)
		end
	},
	Def.Quad {
		Name = "Edge",
		InitCommand = function(self)
			self:halign(0):valign(0)
			self:zoomto(3, h)
			self:diffuse(accent)
		end
	},
	LoadFont("Common Normal") .. {
		Name = "Title",
		InitCommand = function(self)
			self:xy(pad, pad + 4)
			self:halign(0)
			self:zoom(0.45)
			self:maxwidth((w - pad * 2) / 0.45)
		end,
		SetCommand = function(self)
			if not info then return end
			local sub = info.subtitle ~= "" and (" " .. info.subtitle) or ""
			self:settextf("You don't have: %s - %s%s [%s]", info.artist, info.title, sub, info.difficulty)
		end
	},
	LoadFont("Common Normal") .. {
		Name = "Note",
		InitCommand = function(self)
			self:xy(pad, h - pad - 6)
			self:halign(0)
			self:zoom(0.38)
			self:diffuse(color("#AAAAAA"))
			self:maxwidth((w - pad * 3 - 110) / 0.38)
		end,
		SetCommand = function(self)
			self:settext(note)
		end,
		BeginCommand = function(self)
			-- download progress (a text actor has no SetUpdateFunction, only an
			-- ActorFrame does: the frame this text sits in runs it)
			local text = self
			self:GetParent():SetUpdateFunction(function()
				local self = text
				if state ~= "downloading" or not pack then return end
				local d = isDownloading(pack)
				local dl = d and d:GetDownload()
				if dl and dl:GetTotalKB() > 0 then
					self:settextf("Downloading... %d%%  (%d KB/s)", math.floor(dl:GetKBDownloaded() * 100 / dl:GetTotalKB()), dl:GetKBPerSecond())
				elseif pack:IsQueued() then
					self:settext("Waiting in the download queue...")
				else
					self:settext("Downloading...")
				end
			end)
			self:GetParent():SetUpdateFunctionInterval(0.25)
		end
	},
	UIElements.TextButton(1, 1, "Common Normal") .. {
		Name = "DownloadButton",
		InitCommand = function(self)
			self.txt = self:GetChild("Text")
			self.bg = self:GetChild("BG")
			self:xy(w - pad - 110, h - pad - 20)
			self.bg:halign(0):valign(0)
			self.bg:zoomto(110, 20)
			self.bg:diffuse(accent):diffusealpha(0.8)
			self.txt:xy(55, 10)
			self.txt:zoom(0.4)
			self.txt:maxwidth(100 / 0.4)
		end,
		SetCommand = function(self)
			self:visible(state == "offer" or state == "failed")
			self.txt:settext(state == "failed" and "Try again" or "Download")
		end,
		RolloverUpdateCommand = function(self, params)
			self.bg:diffusealpha(params.update == "in" and 1 or 0.8)
		end,
		ClickCommand = function(self, params)
			if params.update ~= "OnMouseDown" or params.event ~= "DeviceButton_left mouse button" then return end
			if not pack or not (state == "offer" or state == "failed") then return end
			if state == "failed" and info.osuset > 0 and osuMirrors then
				-- back to the first mirror
				pack = DLMAN:BMSAddOsuSet(info.osuset, osuName, osuMirrors, 7) or pack
			end
			pack:DownloadAndInstall(false)
			state, note = "downloading", "Downloading..."
			self:GetParent():playcommand("Set")
		end,
	},
	UIElements.TextButton(1, 1, "Common Normal") .. {
		Name = "CloseButton",
		InitCommand = function(self)
			self.txt = self:GetChild("Text")
			self.bg = self:GetChild("BG")
			self:xy(w - 18, 2)
			self.bg:halign(0):valign(0)
			self.bg:zoomto(16, 16)
			self.bg:diffusealpha(0)
			self.txt:xy(8, 8)
			self.txt:zoom(0.4)
			self.txt:settext("x")
		end,
		ClickCommand = function(self, params)
			if params.update ~= "OnMouseDown" then return end
			-- hides the box; a download already started keeps going
			if state ~= "downloading" and state ~= "installing" then
				state = "hidden"
			end
			self:GetParent():visible(false)
		end,
	},
}

return t
